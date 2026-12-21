import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'common.dart';
import 'dashboard_screen.dart';
import 'receipt_screens.dart';
import 'settings_screens.dart';
import 'ticket_screens.dart';
import 'announcements.dart';
import 'payment_reports.dart';
import 'reports_screen.dart';

class AdminHome extends StatefulWidget {
  const AdminHome({super.key});

  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  int _tab = 0;
  final _keys = List.generate(8, (_) => UniqueKey());

  void _goTo(int i) {
    // On phones, the extra sections open as their own screens.
    if (i >= 5 && !isWide(context)) {
      final page = switch (i) {
        5 => const ReportsPage(),
        6 => const PaymentReportsPage(),
        7 => const AnnouncementsPage(),
        _ => const SettingsPage(isAdmin: true),
      };
      Navigator.push(context, pageRoute((_) => page));
      return;
    }
    setState(() => _tab = i);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardPage(key: _keys[0], onOpenTab: _goTo),
      CustomersPage(key: _keys[1]),
      BillsPage(key: _keys[2]),
      TicketsPage(key: _keys[3], isAdmin: true),
      PlansPage(key: _keys[4]),
      // PC sidebar only ("More")
      ReportsPage(key: _keys[5]),
      PaymentReportsPage(key: _keys[6]),
      AnnouncementsPage(key: _keys[7]),
    ];
    return AppShell(
      pages: pages,
      selected: _tab,
      onTap: _goTo,
      roleLabel: 'Administrator',
      settingsPage: const SettingsPage(isAdmin: true),
      extraItems: const [
        (Icons.insights_outlined, Icons.insights_rounded, 'Reports'),
        (Icons.mark_email_read_outlined, Icons.mark_email_read_rounded, 'Payments to confirm'),
        (Icons.campaign_outlined, Icons.campaign_rounded, 'Announcements'),
      ],
      onOpenSettings: () => Navigator.push(context, pageRoute((_) => const SettingsPage(isAdmin: true))),
      items: const [
        (Icons.space_dashboard_outlined, Icons.space_dashboard_rounded, 'Home'),
        (Icons.people_alt_outlined, Icons.people_alt_rounded, 'Customers'),
        (Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Billing'),
        (Icons.support_agent_outlined, Icons.support_agent_rounded, 'Tickets'),
        (Icons.speed_outlined, Icons.speed_rounded, 'Plans'),
      ],
    );
  }
}

/// Profile menu: who is signed in, business details (admin), sign out, change project.
class AccountMenu extends StatelessWidget {
  final String subtitle;
  final bool onDark;
  const AccountMenu({super.key, required this.subtitle, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    final email = db.auth.currentUser?.email ?? '';
    return IconButton(
      tooltip: 'Settings',
      onPressed: () => Navigator.push(context, pageRoute((_) => SettingsPage(isAdmin: subtitle == 'Admin'))),
      icon: onDark
          ? Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
              child: Text(
                InitialsAvatar(email).initials,
                style: const TextStyle(color: Brand.primary, fontWeight: FontWeight.w700, fontSize: 13),
              ),
            )
          : InitialsAvatar(email, size: 36),
    );
  }
}

/// Large page title used on list tabs.
PreferredSizeWidget pageBar(BuildContext context, String title, {String? subtitle, List<Widget> actions = const []}) => AppBar(
  title: Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.2)),
  actions: [
    ...actions,
    const AccountMenu(subtitle: 'Admin'),
    const SizedBox(width: 8),
  ],
);

// ===================================================================== Dashboard

class DashboardPage extends StatefulWidget {
  final void Function(int tab) onOpenTab;
  const DashboardPage({super.key, required this.onOpenTab});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> with LiveRefresh {
  @override
  Set<String> get liveTables => const {'customers', 'bills', 'payments', 'payment_reports', 'profiles'};

  @override
  void onLiveChange() => setState(() => _data = DashboardData.load());

  late Future<DashboardData> _data = DashboardData.load();

  Future<void> _refresh() async {
    setState(() => _data = DashboardData.load());
    await _data;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _refresh,
        edgeOffset: 40,
        child: Loader<DashboardData>(
          future: _data,
          onRetry: _refresh,
          loading: const SafeArea(child: SkeletonList(count: 8)),
          builder: (d) => DashboardView(
            data: d,
            menu: const AccountMenu(subtitle: 'Admin', onDark: true),
            onOpenTab: widget.onOpenTab,
            onAddCustomer: () async {
              await openCustomerForm(context);
              _refresh();
            },
            onGenerateBills: () async {
              if (await generateBillsDialog(context)) _refresh();
            },
            onNewPlan: () async {
              if (await editPlanDialog(context)) _refresh();
            },
            onOpenReceipt: (id) => Navigator.push(context, pageRoute((_) => ReceiptPage(paymentId: id))),
          ),
        ),
      ),
    );
  }
}

// ===================================================================== Customers

class CustomersPage extends StatefulWidget {
  const CustomersPage({super.key});

  @override
  State<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage> with LiveRefresh {
  @override
  Set<String> get liveTables => const {'customers', 'plans'};

  @override
  void onLiveChange() => _reload();

  int? _selectedId; // PC: customer shown beside the list
  final _search = TextEditingController();
  String _status = 'all';
  late Future<List<Map<String, dynamic>>> _rows = _load();

  Future<List<Map<String, dynamic>>> _load() {
    var q = db.from('customers').select('*, plans(name, speed_mbps)');
    // Remove characters that have a special meaning in Supabase filters.
    final term = _search.text.trim().replaceAll(RegExp(r'[,()%*\\]'), ' ');
    if (term.isNotEmpty) {
      q = q.or(
        'full_name.ilike.%$term%,account_no.ilike.%$term%,phone.ilike.%$term%,'
        'email.ilike.%$term%,address.ilike.%$term%',
      );
    }
    if (_status != 'all') q = q.eq('status', _status);
    return q.order('full_name').limit(300);
  }

  void _reload() => setState(() => _rows = _load());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: pageBar(context, 'Customers', subtitle: 'Search and manage subscribers'),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'addCustomer',
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Add customer', style: TextStyle(fontWeight: FontWeight.w600)),
        onPressed: () async {
          await openCustomerForm(context);
          _reload();
        },
      ),
      body: LayoutBuilder(
        builder: (context, box) {
          final split = box.maxWidth >= 860;
          final list = _list(split);
          if (!split) return list;
          return Row(
            children: [
              SizedBox(width: 380, child: list),
              VerticalDivider(width: 1, color: Surfaces.border(isDark(context))),
              Expanded(
                child: _selectedId == null
                    ? const EmptyView(
                        Icons.person_search_rounded,
                        'Select a customer',
                        sub: 'Their plan, bills and tickets will show here.',
                      )
                    : CustomerDetailPage(
                        key: ValueKey(_selectedId),
                        customerId: _selectedId!,
                        embedded: true,
                        onChanged: _reload,
                        onDeleted: () {
                          setState(() => _selectedId = null);
                          _reload();
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _list(bool split) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: SearchBar(
            controller: _search,
            hintText: 'Name, account no., phone, address…',
            leading: const Icon(Icons.search_rounded),
            trailing: [
              if (_search.text.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () {
                    _search.clear();
                    _reload();
                  },
                ),
            ],
            onSubmitted: (_) => _reload(),
            onChanged: (_) => _reload(),
          ),
        ),
        FilterPills(
          values: const ['all', 'active', 'suspended', 'disconnected'],
          selected: _status,
          label: titleCase,
          onSelected: (s) {
            _status = s;
            _reload();
          },
        ),
        const SizedBox(height: 8),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async => _reload(),
            child: Loader<List<Map<String, dynamic>>>(
              future: _rows,
              onRetry: _reload,
              builder: (rows) => rows.isEmpty
                  ? const EmptyView(
                      Icons.person_search_rounded,
                      'No customers found',
                      sub: 'Try a different search, or add your first customer.',
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                      itemCount: rows.length,
                      itemBuilder: (_, i) => FadeIn(
                        index: i,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: CustomerCard(
                            customer: rows[i],
                            selected: split && rows[i]['id'] == _selectedId,
                            onTap: () async {
                              if (split) {
                                setState(() => _selectedId = rows[i]['id'] as int);
                                return;
                              }
                              await Navigator.push(context, pageRoute((_) => CustomerDetailPage(customerId: rows[i]['id'])));
                              _reload();
                            },
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class CustomerCard extends StatelessWidget {
  final Map<String, dynamic> customer;
  final VoidCallback onTap;
  final bool selected;
  const CustomerCard({super.key, required this.customer, required this.onTap, this.selected = false});

  @override
  Widget build(BuildContext context) {
    final c = customer;
    final plan = c['plans'];
    final cs = Theme.of(context).colorScheme;
    return AppCard(
      onTap: onTap,
      color: selected ? Brand.primary.withValues(alpha: isDark(context) ? 0.22 : 0.07) : null,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Hero(tag: 'avatar-${c['id']}', child: InitialsAvatar(c['full_name'] ?? '')),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c['full_name'] ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                ),
                const SizedBox(height: 2),
                Text(c['account_no'] ?? '', style: TextStyle(color: cs.outline, fontSize: 12.5)),
                const SizedBox(height: 2),
                Text(
                  plan == null ? 'No plan' : '${plan['name']} · ${plan['speed_mbps']} Mbps',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [StatusChip(c['status'])]),
        ],
      ),
    );
  }
}

class CustomerDetailPage extends StatefulWidget {
  final int customerId;
  final bool embedded; // shown beside the list on PC
  final VoidCallback? onChanged;
  final VoidCallback? onDeleted;
  const CustomerDetailPage({super.key, required this.customerId, this.embedded = false, this.onChanged, this.onDeleted});

  @override
  State<CustomerDetailPage> createState() => _CustomerDetailPageState();
}

class _CustomerDetailPageState extends State<CustomerDetailPage> with LiveRefresh {
  @override
  Set<String> get liveTables => const {'customers', 'plans', 'bills', 'payments', 'tickets'};

  @override
  void onLiveChange() => _reload();

  late Future<List<dynamic>> _data = _load();

  Future<List<dynamic>> _load() => Future.wait([
    db.from('customers').select('*, plans(*)').eq('id', widget.customerId).single(),
    db.from('bills').select('*, payments(*)').eq('customer_id', widget.customerId).order('period_month', ascending: false),
    db.from('tickets').select().eq('customer_id', widget.customerId).order('created_at', ascending: false),
  ]);

  void _reload() => setState(() => _data = _load());

  Future<void> _launch(String scheme, String phone) async {
    final ok = await launchUrl(Uri(scheme: scheme, path: phone.replaceAll(' ', '')));
    if (!ok && mounted) showMsg(context, 'Could not open the $scheme app', error: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Loader<List<dynamic>>(
        future: _data,
        onRetry: _reload,
        builder: (d) {
          final c = d[0] as Map<String, dynamic>;
          final bills = (d[1] as List).cast<Map<String, dynamic>>();
          final tickets = (d[2] as List).cast<Map<String, dynamic>>();
          return CustomerDetailView(
            customer: c,
            bills: bills,
            tickets: tickets,
            onRefresh: _reload,
            showBack: !widget.embedded,
            onEdit: () async {
              final r = await openCustomerForm(context, customer: c);
              if (r == 'deleted') {
                widget.onDeleted?.call();
                if (!widget.embedded && context.mounted) Navigator.pop(context);
                return;
              }
              _reload();
            },
            onCall: (c['phone'] ?? '').isEmpty ? null : () => _launch('tel', c['phone']),
            onText: (c['phone'] ?? '').isEmpty ? null : () => _launch('sms', c['phone']),
            onNewTicket: () async {
              await Navigator.push(context, pageRoute((_) => NewTicketPage(customerId: c['id'], isAdmin: true)));
              _reload();
            },
          );
        },
      ),
    );
  }
}

/// Customer profile look (pure UI).
class CustomerDetailView extends StatelessWidget {
  final Map<String, dynamic> customer;
  final List<Map<String, dynamic>> bills;
  final List<Map<String, dynamic>> tickets;
  final VoidCallback onRefresh;
  final VoidCallback onEdit;
  final VoidCallback? onCall;
  final VoidCallback? onText;
  final VoidCallback onNewTicket;
  final bool showBack;
  const CustomerDetailView({
    super.key,
    required this.customer,
    required this.bills,
    required this.tickets,
    required this.onRefresh,
    required this.onEdit,
    required this.onNewTicket,
    this.showBack = true,
    this.onCall,
    this.onText,
  });

  @override
  Widget build(BuildContext context) {
    final c = customer;
    final plan = c['plans'];
    final cs = Theme.of(context).colorScheme;
    final balance = bills.where((b) => b['status'] == 'unpaid').fold<num>(0, (s, b) {
      final paid = ((b['payments'] as List?) ?? []).fold<num>(0, (x, p) => x + (num.tryParse('${p['amount']}') ?? 0));
      return s + (num.tryParse('${b['amount']}') ?? 0) - paid;
    });
    final hasOverdue = bills.any((b) => billStatus(b) == 'overdue');

    Widget action(IconData i, String label, VoidCallback? onTap) => Expanded(
      child: OutlinedButton.icon(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 10), visualDensity: VisualDensity.compact),
        icon: Icon(i, size: 18),
        label: Text(label, style: const TextStyle(fontSize: 13)),
      ),
    );

    Widget summary(String label, String value, String sub, {Color? subColor}) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          ),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: subColor ?? cs.outline,
              fontSize: 12.5,
              fontWeight: subColor == null ? FontWeight.w400 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );

    return RefreshIndicator(
      onRefresh: () async => onRefresh(),
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(4, MediaQuery.paddingOf(context).top + 4, 4, 0),
            child: Row(
              children: [
                if (showBack) const BackButton() else const SizedBox(width: 12),
                const Expanded(
                  child: Text('Customer details', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
                ),
                IconButton(onPressed: onEdit, icon: const Icon(Icons.edit_outlined), tooltip: 'Edit customer'),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: AppCard(
              child: Column(
                children: [
                  Row(
                    children: [
                      showBack
                          ? Hero(tag: 'avatar-${c['id']}', child: InitialsAvatar(c['full_name'] ?? '', size: 52))
                          : InitialsAvatar(c['full_name'] ?? '', size: 52),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c['full_name'] ?? '',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 2),
                            Text('Account no. ${c['account_no'] ?? ''}', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
                          ],
                        ),
                      ),
                      StatusChip(c['status']),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      action(Icons.call_outlined, 'Call', onCall),
                      const SizedBox(width: 8),
                      action(Icons.sms_outlined, 'Text', onText),
                      const SizedBox(width: 8),
                      action(Icons.add_comment_outlined, 'Ticket', onNewTicket),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: AppCard(
              child: IntrinsicHeight(
                child: Row(
                  children: [
                    summary(
                      'Plan',
                      plan == null ? 'No plan' : '${plan['speed_mbps']} Mbps',
                      plan == null ? 'Assign a plan' : '${plan['name']} plan',
                    ),
                    const VerticalDivider(width: 28),
                    summary(
                      'Balance',
                      money(balance),
                      balance <= 0 ? 'Fully paid' : (hasOverdue ? 'Overdue' : 'Due soon'),
                      subColor: balance <= 0 ? Brand.green : (hasOverdue ? Brand.rose : Brand.amber),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: SectionHeader('Details')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: AppCard(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  InfoRow(Icons.phone_outlined, 'Mobile number', c['phone'] ?? ''),
                  InfoRow(Icons.alternate_email_rounded, 'Email', c['email'] ?? ''),
                  InfoRow(Icons.location_on_outlined, 'Service address', c['address'] ?? ''),
                  InfoRow(Icons.event_outlined, 'Installed', fmtDate(c['install_date'])),
                  InfoRow(
                    c['user_id'] != null ? Icons.verified_user_outlined : Icons.person_off_outlined,
                    'App login',
                    c['user_id'] != null ? 'Linked: customer can sign in' : 'Not signed up yet',
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SectionHeader('Bills', action: '${bills.length} total'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: AppCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: bills.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(18),
                      child: Text(
                        'No bills yet',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: cs.outline),
                      ),
                    )
                  : Column(
                      children: [for (final b in bills) BillTile(bill: b, onChanged: onRefresh)],
                    ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SectionHeader('Tickets', action: '+ New ticket', onAction: onNewTicket),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            child: AppCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: tickets.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(18),
                      child: Text(
                        'No tickets',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: cs.outline),
                      ),
                    )
                  : Column(
                      children: [for (final t in tickets) TicketTile(ticket: t, isAdmin: true, onChanged: onRefresh)],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens the customer form as a floating window: a centered dialog on PC,
/// a rounded pop-up sheet on phones. Returns 'deleted' if the customer was deleted.
Future<String?> openCustomerForm(BuildContext context, {Map<String, dynamic>? customer}) {
  final form = CustomerFormPage(customer: customer);
  if (isWide(context)) {
    return showDialog<String>(
      context: context,
      builder: (_) => Dialog(
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.all(32),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560, maxHeight: 780), child: form),
      ),
    );
  }
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (_) => FractionallySizedBox(heightFactor: 0.94, child: form),
  );
}

class CustomerFormPage extends StatefulWidget {
  final Map<String, dynamic>? customer;
  const CustomerFormPage({super.key, this.customer});

  @override
  State<CustomerFormPage> createState() => _CustomerFormPageState();
}

class _CustomerFormPageState extends State<CustomerFormPage> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.customer?['full_name']);
  late final _phone = TextEditingController(text: widget.customer?['phone']);
  late final _email = TextEditingController(text: widget.customer?['email']);
  late final _address = TextEditingController(text: widget.customer?['address']);
  late int? _planId = widget.customer?['plan_id'];
  late String _status = widget.customer?['status'] ?? 'active';
  late DateTime _installed = widget.customer?['install_date'] != null ? DateTime.parse(widget.customer!['install_date']) : DateTime.now();
  final _plans = db.from('plans').select().order('price');
  bool _busy = false;

  bool get _editing => widget.customer != null;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final email = _email.text.trim();
    final row = {
      'full_name': _name.text.trim(),
      'phone': _phone.text.trim(),
      'email': email.isEmpty ? null : email,
      'address': _address.text.trim(),
      'plan_id': _planId,
      'status': _status,
      'install_date': isoDate(_installed),
    };
    try {
      if (_editing) {
        await db.from('customers').update(row).eq('id', widget.customer!['id']);
      } else {
        await db.from('customers').insert(row);
      }
      if (mounted) {
        showMsg(context, _editing ? 'Customer updated' : 'Customer added');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showMsg(context, errorText(e), error: true);
      setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await confirm(context, 'Delete customer?', 'This also deletes their bills, payments and tickets. This cannot be undone.');
    if (!ok) return;
    try {
      await db.from('customers').delete().eq('id', widget.customer!['id']);
      if (mounted) {
        showMsg(context, 'Customer deleted');
        Navigator.pop(context, 'deleted');
      }
    } catch (e) {
      if (mounted) showMsg(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(tooltip: 'Close', icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(context)),
        title: Text(_editing ? 'Edit customer' : 'New customer'),
        actions: [
          if (_editing)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded, color: Brand.rose),
              onPressed: _delete,
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _busy ? null : _save,
            icon: const Icon(Icons.check_rounded),
            label: Text(_editing ? 'Save changes' : 'Add customer'),
          ),
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            _FormSection(
              title: 'Personal info',
              icon: Icons.person_rounded,
              color: Brand.primary,
              children: [
                TextFormField(
                  controller: _name,
                  maxLength: 120,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Full name *', prefixIcon: Icon(Icons.badge_outlined)),
                  validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null,
                ),
                TextFormField(
                  controller: _phone,
                  maxLength: 30,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone', prefixIcon: Icon(Icons.phone_outlined)),
                ),
                TextFormField(
                  controller: _email,
                  maxLength: 254,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    prefixIcon: Icon(Icons.alternate_email_rounded),
                    helperText: 'The customer signs up with this email to see their bills',
                    helperMaxLines: 2,
                  ),
                  validator: (v) => (v ?? '').trim().isEmpty || v!.contains('@') ? null : 'Invalid email',
                ),
              ],
            ),
            _FormSection(
              title: 'Service',
              icon: Icons.wifi_rounded,
              color: Brand.teal,
              children: [
                TextFormField(
                  controller: _address,
                  maxLines: 2,
                  maxLength: 300,
                  decoration: const InputDecoration(labelText: 'Installation address', prefixIcon: Icon(Icons.location_on_outlined)),
                ),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _plans,
                  builder: (_, snap) {
                    final plans = snap.data ?? [];
                    return DropdownButtonFormField<int?>(
                      initialValue: plans.any((p) => p['id'] == _planId) ? _planId : null,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Internet plan', prefixIcon: Icon(Icons.speed_rounded)),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('No plan')),
                        ...plans.map(
                          (p) => DropdownMenuItem(
                            value: p['id'] as int,
                            child: Text('${p['name']} · ${p['speed_mbps']} Mbps · ${money(p['price'])}', overflow: TextOverflow.ellipsis),
                          ),
                        ),
                      ],
                      onChanged: (v) => _planId = v,
                    );
                  },
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _installed,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (d != null) setState(() => _installed = d);
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(labelText: 'Installation date', prefixIcon: Icon(Icons.event_outlined)),
                    child: Text(fmtDate(isoDate(_installed))),
                  ),
                ),
              ],
            ),
            _FormSection(
              title: 'Status',
              icon: Icons.toggle_on_rounded,
              color: Brand.amber,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ['active', 'suspended', 'disconnected'].map((s) {
                    final on = _status == s;
                    return ChoiceChip(
                      label: Text(titleCase(s)),
                      selected: on,
                      avatar: on
                          ? null
                          : Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(color: statusColor(s), shape: BoxShape.circle),
                            ),
                      selectedColor: statusColor(s).withValues(alpha: 0.18),
                      labelStyle: TextStyle(color: on ? statusColor(s) : cs.onSurfaceVariant, fontWeight: FontWeight.w600),
                      onSelected: (_) => setState(() => _status = s),
                    );
                  }).toList(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FormSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  final List<Widget> children;
  const _FormSection({required this.title, required this.icon, required this.color, required this.children});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconTile(icon, color, size: 34),
              const SizedBox(width: 10),
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            ],
          ),
          for (final c in children) ...[const SizedBox(height: 14), c],
        ],
      ),
    ),
  );
}

// ===================================================================== Billing

Future<bool> generateBillsDialog(BuildContext context) async {
  var month = DateTime(DateTime.now().year, DateTime.now().month);
  var dueDay = await loadDefaultDueDay();
  if (!context.mounted) return false;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => StatefulBuilder(
      builder: (c, setS) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  IconTile(Icons.receipt_long_rounded, Brand.teal),
                  SizedBox(width: 12),
                  Text('Generate bills', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Creates one bill for every active customer with a plan, using the plan price. '
                'Customers already billed for that month are skipped.',
                style: TextStyle(color: Theme.of(c).colorScheme.outline),
              ),
              const SizedBox(height: 18),
              AppCard(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left_rounded),
                      onPressed: () => setS(() => month = DateTime(month.year, month.month - 1)),
                    ),
                    Expanded(
                      child: Text(
                        fmtMonth(isoDate(month)),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right_rounded),
                      onPressed: () => setS(() => month = DateTime(month.year, month.month + 1)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<int>(
                initialValue: dueDay,
                decoration: const InputDecoration(labelText: 'Due on day', prefixIcon: Icon(Icons.event_outlined)),
                items: List.generate(28, (i) => DropdownMenuItem(value: i + 1, child: Text('${i + 1}'))),
                onChanged: (v) => dueDay = v!,
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () => Navigator.pop(c, true),
                icon: const Icon(Icons.bolt_rounded),
                label: const Text('Generate bills'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (ok != true) return false;
  try {
    final n = await db.rpc('generate_bills', params: {'p_month': isoDate(month), 'p_due_day': dueDay});
    if (context.mounted) showMsg(context, n == 0 ? 'No new bills: everyone is already billed' : 'Created $n bills');
    return true;
  } catch (e) {
    if (context.mounted) showMsg(context, errorText(e), error: true);
    return false;
  }
}

class BillsPage extends StatefulWidget {
  const BillsPage({super.key});

  @override
  State<BillsPage> createState() => _BillsPageState();
}

class _BillsPageState extends State<BillsPage> with LiveRefresh {
  @override
  Set<String> get liveTables => const {'bills', 'payments', 'customers'};

  @override
  void onLiveChange() => _reload();

  String _filter = 'unpaid';
  final _search = TextEditingController();
  late Future<List<Map<String, dynamic>>> _rows = _load();

  Future<List<Map<String, dynamic>>> _load() {
    var q = db.from('bills').select('*, customers(full_name, account_no), payments(*)');
    final today = isoDate(DateTime.now());
    switch (_filter) {
      case 'unpaid':
        q = q.eq('status', 'unpaid');
      case 'overdue':
        q = q.eq('status', 'unpaid').lt('due_date', today);
      case 'paid':
        q = q.eq('status', 'paid');
    }
    return q.order('due_date', ascending: _filter != 'paid').limit(500);
  }

  void _reload() => setState(() => _rows = _load());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: pageBar(context, 'Billing', subtitle: 'Bills, payments and receipts'),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'genBills',
        icon: const Icon(Icons.bolt_rounded),
        label: const Text('Generate', style: TextStyle(fontWeight: FontWeight.w600)),
        onPressed: () async {
          if (await generateBillsDialog(context)) _reload();
        },
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: SearchBar(
              controller: _search,
              hintText: 'Filter by customer or account no.',
              leading: const Icon(Icons.search_rounded),
              onChanged: (_) => setState(() {}),
            ),
          ),
          FilterPills(
            values: const ['unpaid', 'overdue', 'paid', 'all'],
            selected: _filter,
            label: titleCase,
            onSelected: (s) {
              _filter = s;
              _reload();
            },
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async => _reload(),
              child: Loader<List<Map<String, dynamic>>>(
                future: _rows,
                onRetry: _reload,
                builder: (all) {
                  final term = _search.text.trim().toLowerCase();
                  final rows = term.isEmpty
                      ? all
                      : all.where((b) {
                          final c = b['customers'] ?? {};
                          return '${c['full_name']} ${c['account_no']}'.toLowerCase().contains(term);
                        }).toList();
                  if (rows.isEmpty) {
                    return EmptyView(
                      Icons.receipt_long_rounded,
                      'No ${_filter == 'all' ? '' : '$_filter '}bills',
                      sub: _filter == 'overdue' ? 'Nice, nobody is late.' : 'Tap Generate to create this month\'s bills.',
                    );
                  }
                  final total = rows.fold<num>(0, (s, b) => s + (num.tryParse('${b['amount']}') ?? 0));
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                    children: [
                      AppCard(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${rows.length} ${_filter == 'all' ? '' : '$_filter '}${rows.length == 1 ? 'bill' : 'bills'}',
                                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13.5),
                              ),
                            ),
                            Text('Total  ', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13.5)),
                            Text(money(total), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      AppCard(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          children: [
                            for (var i = 0; i < rows.length; i++)
                              FadeIn(
                                index: i,
                                child: BillTile(bill: rows[i], showCustomer: true, onChanged: _reload),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One bill row. Tap opens a sheet with payments and, for admins, actions.
class BillTile extends StatelessWidget {
  final Map<String, dynamic> bill;
  final bool showCustomer;
  final bool isAdmin;
  final VoidCallback onChanged;
  const BillTile({super.key, required this.bill, required this.onChanged, this.showCustomer = false, this.isAdmin = true});

  @override
  Widget build(BuildContext context) {
    final status = billStatus(bill);
    final payments = (bill['payments'] as List?) ?? [];
    final paid = payments.fold<num>(0, (s, p) => s + (num.tryParse('${p['amount']}') ?? 0));
    final c = bill['customers'];
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => _showBill(context, paid),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            showCustomer && c != null
                ? InitialsAvatar('${c['full_name']}', size: 42)
                : IconTile(status == 'paid' ? Icons.check_circle_rounded : Icons.receipt_rounded, statusColor(status), size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    showCustomer && c != null ? '${c['full_name']}' : fmtMonth(bill['period_month']),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    [
                      if (showCustomer && c != null) fmtMonth(bill['period_month']),
                      status == 'paid' ? 'Paid' : 'Due ${fmtDate(bill['due_date'])}',
                      if (paid > 0 && status != 'paid') 'paid ${money(paid)}',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: status == 'overdue' ? Brand.rose : cs.outline, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(money(bill['amount']), style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                StatusChip(status),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showBill(BuildContext context, num paid) {
    final payments = ((bill['payments'] as List?) ?? []).cast<Map>();
    final status = billStatus(bill);
    final amount = num.tryParse('${bill['amount']}') ?? 0;
    final progress = amount == 0 ? 1.0 : (paid / amount).clamp(0, 1).toDouble();
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(fmtMonth(bill['period_month']), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                        Text('Due ${fmtDate(bill['due_date'])}', style: TextStyle(color: Theme.of(context).colorScheme.outline)),
                      ],
                    ),
                  ),
                  StatusChip(status),
                ],
              ),
              const SizedBox(height: 16),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text('Paid ${money(paid)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                        Text('of ${money(amount)}', style: TextStyle(color: Theme.of(context).colorScheme.outline)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 10,
                        color: progress >= 1 ? Brand.green : Brand.primary,
                        backgroundColor: Brand.primary.withValues(alpha: 0.12),
                      ),
                    ),
                  ],
                ),
              ),
              if (payments.isNotEmpty) ...[
                const SectionHeader('Payments · tap for receipt', padding: EdgeInsets.fromLTRB(2, 18, 2, 6)),
                ...payments.map(
                  (p) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const IconTile(Icons.payments_rounded, Brand.green, size: 40),
                    title: Text(
                      '${money(p['amount'])} · ${titleCase('${p['method']}')}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      [
                        if (p['receipt_no'] != null) '${p['receipt_no']}',
                        fmtDateTime(p['paid_at']),
                        if ('${p['reference']}'.isNotEmpty) 'Ref ${p['reference']}',
                      ].join(' · '),
                      style: const TextStyle(fontSize: 12),
                    ),
                    onTap: () => Navigator.push(context, pageRoute((_) => ReceiptPage(paymentId: p['id'] as int))),
                    trailing: isAdmin
                        ? IconButton(
                            icon: const Icon(Icons.delete_outline_rounded),
                            tooltip: 'Remove payment',
                            onPressed: () async {
                              if (!await confirm(sheet, 'Remove payment?', 'The bill will go back to unpaid if needed.')) return;
                              try {
                                await db.from('payments').delete().eq('id', p['id']);
                                if (sheet.mounted) Navigator.pop(sheet);
                                onChanged();
                              } catch (e) {
                                if (sheet.mounted) showMsg(sheet, errorText(e), error: true);
                              }
                            },
                          )
                        : const Icon(Icons.receipt_rounded),
                  ),
                ),
              ],
              if (isAdmin) ...[
                const SizedBox(height: 14),
                if (bill['status'] == 'unpaid')
                  FilledButton.icon(
                    icon: const Icon(Icons.add_card_rounded),
                    label: const Text('Record payment'),
                    onPressed: () async {
                      Navigator.pop(sheet);
                      if (await recordPaymentDialog(context, bill)) onChanged();
                    },
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: Icon(bill['status'] == 'void' ? Icons.undo_rounded : Icons.block_rounded),
                        label: Text(bill['status'] == 'void' ? 'Restore' : 'Void'),
                        onPressed: () async {
                          Navigator.pop(sheet);
                          await _update(context, {'status': bill['status'] == 'void' ? (paid >= amount ? 'paid' : 'unpaid') : 'void'});
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(foregroundColor: Brand.rose),
                        icon: const Icon(Icons.delete_outline_rounded),
                        label: const Text('Delete'),
                        onPressed: () async {
                          Navigator.pop(sheet);
                          if (!await confirm(context, 'Delete bill?', 'Its payments are deleted too.')) return;
                          try {
                            await db.from('bills').delete().eq('id', bill['id']);
                            onChanged();
                          } catch (e) {
                            if (context.mounted) showMsg(context, errorText(e), error: true);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _update(BuildContext context, Map<String, dynamic> values) async {
    try {
      await db.from('bills').update(values).eq('id', bill['id']);
      onChanged();
    } catch (e) {
      if (context.mounted) showMsg(context, errorText(e), error: true);
    }
  }
}

// ===================================================================== Plans

/// Add or edit a plan. Returns true when saved.
Future<bool> editPlanDialog(BuildContext context, [Map<String, dynamic>? plan]) async {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(text: plan?['name']);
  final speed = TextEditingController(text: plan?['speed_mbps']?.toString());
  final price = TextEditingController(text: plan?['price']?.toString());
  final desc = TextEditingController(text: plan?['description']);
  var active = plan?['is_active'] ?? true;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => StatefulBuilder(
      builder: (c, setS) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(c).bottom),
        child: Form(
          key: form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const IconTile(Icons.speed_rounded, Brand.violet),
                    const SizedBox(width: 12),
                    Text(plan == null ? 'New plan' : 'Edit plan', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: name,
                  maxLength: 60,
                  decoration: const InputDecoration(labelText: 'Plan name', prefixIcon: Icon(Icons.label_outline_rounded)),
                  validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: speed,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Speed', suffixText: 'Mbps'),
                        validator: (v) => (int.tryParse(v ?? '') ?? 0) > 0 ? null : 'Number',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: price,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Price', prefixText: '₱ ', suffixText: '/mo'),
                        validator: (v) => num.tryParse(v ?? '') != null ? null : 'Price',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: desc,
                  maxLength: 300,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Available for new customers'),
                  value: active,
                  onChanged: (v) => setS(() => active = v),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () {
                    if (form.currentState!.validate()) Navigator.pop(c, true);
                  },
                  child: const Text('Save plan'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  if (ok != true) return false;
  final row = {
    'name': name.text.trim(),
    'speed_mbps': int.parse(speed.text),
    'price': num.parse(price.text),
    'description': desc.text.trim(),
    'is_active': active,
  };
  try {
    if (plan == null) {
      await db.from('plans').insert(row);
    } else {
      await db.from('plans').update(row).eq('id', plan['id']);
    }
    return true;
  } catch (e) {
    if (context.mounted) showMsg(context, errorText(e), error: true);
    return false;
  }
}

class PlansPage extends StatefulWidget {
  const PlansPage({super.key});

  @override
  State<PlansPage> createState() => _PlansPageState();
}

class _PlansPageState extends State<PlansPage> with LiveRefresh {
  @override
  Set<String> get liveTables => const {'plans', 'customers'};

  @override
  void onLiveChange() => _reload();

  late Future<List<Map<String, dynamic>>> _rows = _load();

  Future<List<Map<String, dynamic>>> _load() => db.from('plans').select('*, customers(count)').order('price');

  void _reload() => setState(() => _rows = _load());

  int _countOf(Map p) => ((p['customers'] as List?)?.firstOrNull?['count'] as int?) ?? 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: pageBar(context, 'Plans', subtitle: 'Internet packages and pricing'),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'addPlan',
        icon: const Icon(Icons.add_rounded),
        label: const Text('New plan', style: TextStyle(fontWeight: FontWeight.w600)),
        onPressed: () async {
          if (await editPlanDialog(context)) _reload();
        },
      ),
      body: RefreshIndicator(
        onRefresh: () async => _reload(),
        child: Loader<List<Map<String, dynamic>>>(
          future: _rows,
          onRetry: _reload,
          builder: (rows) => rows.isEmpty
              ? const EmptyView(Icons.speed_rounded, 'No plans yet', sub: 'Tap New plan to add one.')
              : ResponsiveGrid(
                  itemCount: rows.length,
                  itemBuilder: (_, i) => FadeIn(
                    index: i,
                    child: PlanCard(
                      plan: rows[i],
                      index: i,
                      popular: _countOf(rows[i]) > 0 && _countOf(rows[i]) == rows.map(_countOf).reduce((a, b) => a > b ? a : b),
                      onTap: () async {
                        if (await editPlanDialog(context, rows[i])) _reload();
                      },
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class PlanCard extends StatelessWidget {
  final Map<String, dynamic> plan;
  final int index;
  final VoidCallback? onTap;
  final bool popular;
  const PlanCard({super.key, required this.plan, required this.index, this.onTap, this.popular = false});

  @override
  Widget build(BuildContext context) {
    final p = plan;
    final cs = Theme.of(context).colorScheme;
    final count = (p['customers'] as List?)?.firstOrNull?['count'] ?? 0;
    final active = p['is_active'] == true;
    Widget tag(String text, Color color) => Container(
      margin: const EdgeInsets.only(left: 8),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(5)),
      child: Text(
        text,
        style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w600),
      ),
    );
    return AppCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 58,
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    gradient: active ? (isDark(context) ? Brand.darkGradient : Brand.gradient) : null,
                    color: active ? null : cs.outline.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${p['speed_mbps']}',
                        style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: active ? Colors.white : cs.outline, height: 1.1),
                      ),
                      Text('Mbps', style: TextStyle(fontSize: 11, color: active ? Colors.white70 : cs.outline)),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              p['name'] ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: active ? null : cs.outline),
                            ),
                          ),
                          if (!active) tag('Hidden', Brand.slate),
                          if (popular && active) tag('Most subscribed', Brand.green),
                        ],
                      ),
                      if ((p['description'] ?? '').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(p['description'], style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Row(
              children: [
                Icon(Icons.people_outline_rounded, size: 17, color: cs.outline),
                const SizedBox(width: 6),
                Text('$count ${count == 1 ? 'subscriber' : 'subscribers'}', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
                const Spacer(),
                Text(money(p['price']), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                Text(' /month', style: TextStyle(color: cs.outline, fontSize: 12.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
