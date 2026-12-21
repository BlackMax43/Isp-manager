import 'package:flutter/material.dart';

import 'admin_screens.dart' show AccountMenu, BillTile;
import 'common.dart';
import 'dashboard_screen.dart' show greeting;
import 'ticket_screens.dart';
import 'settings_screens.dart' show SettingsPage;
import 'announcements.dart';
import 'payment_reports.dart';

/// Home for customers: their account, bills and support tickets.
class CustomerHome extends StatefulWidget {
  const CustomerHome({super.key});

  @override
  State<CustomerHome> createState() => _CustomerHomeState();
}

class _CustomerHomeState extends State<CustomerHome> with LiveRefresh {
  @override
  Set<String> get liveTables => const {'customers', 'plans'};

  @override
  void onLiveChange() => _reload();

  int _tab = 0;
  late Future<Map<String, dynamic>?> _customer = _load();

  Future<Map<String, dynamic>?> _load() => db.from('customers').select('*, plans(*)').eq('user_id', db.auth.currentUser!.id).maybeSingle();

  void _reload() => setState(() => _customer = _load());

  @override
  Widget build(BuildContext context) {
    return Loader<Map<String, dynamic>?>(
      future: _customer,
      onRetry: _reload,
      loading: const Scaffold(body: SafeArea(child: SkeletonList())),
      builder: (c) {
        if (c == null) {
          return Scaffold(
            appBar: AppBar(
              actions: const [
                AccountMenu(subtitle: 'Customer'),
                SizedBox(width: 8),
              ],
            ),
            body: RefreshIndicator(
              onRefresh: () async => _reload(),
              child: EmptyView(
                Icons.link_off_rounded,
                'Account not linked yet',
                sub:
                    'We couldn\'t find a subscriber record for ${db.auth.currentUser?.email}. '
                    'Ask your internet provider to add this email to your account, then pull down to refresh.',
              ),
            ),
          );
        }
        final pages = [
          _HomeTab(customer: c, onRefresh: _reload, onOpenTab: (i) => setState(() => _tab = i)),
          _MyBillsTab(customerId: c['id']),
          Scaffold(
            appBar: AppBar(
              title: const Text('Support'),
              actions: const [
                AccountMenu(subtitle: 'Customer'),
                SizedBox(width: 8),
              ],
            ),
            body: TicketsPage(isAdmin: false, customerId: c['id']),
          ),
        ];
        return AppShell(
          pages: pages,
          selected: _tab,
          onTap: (i) => setState(() => _tab = i),
          roleLabel: 'Subscriber',
          settingsPage: const SettingsPage(isAdmin: false),
          contentMaxWidth: 880,
          onOpenSettings: () => Navigator.push(context, pageRoute((_) => const SettingsPage(isAdmin: false))),
          items: const [
            (Icons.home_outlined, Icons.home, 'Home'),
            (Icons.receipt_long_outlined, Icons.receipt_long, 'Bills'),
            (Icons.support_agent_outlined, Icons.support_agent, 'Support'),
          ],
        );
      },
    );
  }
}

class _HomeTab extends StatefulWidget {
  final Map<String, dynamic> customer;
  final VoidCallback onRefresh;
  final void Function(int) onOpenTab;
  const _HomeTab({required this.customer, required this.onRefresh, required this.onOpenTab});

  @override
  State<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<_HomeTab> with LiveRefresh {
  @override
  Set<String> get liveTables => const {'bills', 'payments', 'announcements'};

  @override
  void onLiveChange() => setState(() => _unpaid = _load());

  late Future<List<Map<String, dynamic>>> _unpaid = _load();
  List<Map<String, dynamic>> _news = const [];

  Future<List<Map<String, dynamic>>> _load() {
    loadActiveAnnouncements().then((a) {
      if (mounted) setState(() => _news = a);
    }, onError: (_) {});
    return db.from('bills').select('*, payments(amount)').eq('customer_id', widget.customer['id']).eq('status', 'unpaid').order('due_date');
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      edgeOffset: 40,
      onRefresh: () async {
        setState(() => _unpaid = _load());
        widget.onRefresh();
      },
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _unpaid,
        builder: (_, snap) => CustomerHomeView(
          customer: widget.customer,
          unpaidBills: snap.data,
          announcements: _news,
          onIvePaid: () async {
            if (await reportPaymentSheet(context, customerId: widget.customer['id'] as int)) widget.onOpenTab(1);
          },
          menu: const AccountMenu(subtitle: 'Customer', onDark: true),
          onOpenBills: () => widget.onOpenTab(1),
          onOpenSupport: () => widget.onOpenTab(2),
          onReport: () async {
            await Navigator.push(context, pageRoute((_) => NewTicketPage(customerId: widget.customer['id'], isAdmin: false)));
            widget.onOpenTab(2);
          },
        ),
      ),
    );
  }
}

/// Customer home look (pure UI). [unpaidBills] is null while loading.
class CustomerHomeView extends StatelessWidget {
  final Map<String, dynamic> customer;
  final List<Map<String, dynamic>>? unpaidBills;
  final Widget? menu;
  final VoidCallback onOpenBills, onOpenSupport, onReport;
  final VoidCallback? onIvePaid;
  final List<Map<String, dynamic>> announcements;
  const CustomerHomeView({
    super.key,
    required this.customer,
    required this.unpaidBills,
    required this.onOpenBills,
    required this.onOpenSupport,
    required this.onReport,
    this.onIvePaid,
    this.announcements = const [],
    this.menu,
  });

  @override
  Widget build(BuildContext context) {
    final c = customer;
    final plan = c['plans'];
    final cs = Theme.of(context).colorScheme;
    final bills = unpaidBills ?? [];
    final due = bills.fold<num>(0, (s, b) {
      final paid = ((b['payments'] as List?) ?? []).fold<num>(0, (x, p) => x + (num.tryParse('${p['amount']}') ?? 0));
      return s + (num.tryParse('${b['amount']}') ?? 0) - paid;
    });
    final overdue = bills.any((b) => billStatus(b) == 'overdue');
    final status = '${c['status'] ?? 'active'}';
    final statusColor = switch (status) {
      'active' => Brand.green,
      'suspended' => Brand.amber,
      _ => Brand.rose,
    };
    final statusText = switch (status) {
      'active' => 'Service active',
      'suspended' => 'Service suspended',
      _ => 'Disconnected',
    };
    const onBlue = TextStyle(color: Colors.white);

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        // ---------- header
        GradientHeader(
          padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 12, 12, 64),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.router_outlined, color: Colors.white, size: 22),
                  const SizedBox(width: 8),
                  Text('My Account', style: onBlue.copyWith(fontWeight: FontWeight.w600, fontSize: 16)),
                  const Spacer(),
                  ?menu,
                ],
              ),
              const SizedBox(height: 18),
              Text('${greeting()},', style: onBlue.copyWith(color: Colors.white70, fontSize: 14)),
              Text(
                '${c['full_name'] ?? ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: onBlue.copyWith(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.3),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Text('Account no. ', style: onBlue.copyWith(color: Colors.white70, fontSize: 13)),
                  Text('${c['account_no']}', style: onBlue.copyWith(fontWeight: FontWeight.w600, fontSize: 13)),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(6)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PulseDot(color: status == 'active' ? const Color(0xFF4ADE80) : statusColor, size: 7),
                        const SizedBox(width: 6),
                        Text(statusText, style: onBlue.copyWith(fontSize: 12, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // ---------- amount due (overlaps the header)
        Transform.translate(
          offset: const Offset(0, -44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: AppCard(
              padding: const EdgeInsets.all(18),
              child: unpaidBills == null
                  ? const SizedBox(height: 112, child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)))
                  : due <= 0
                  ? Row(
                      children: [
                        const IconTile(Icons.check_circle_outline_rounded, Brand.green, size: 44),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('No balance due', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                              Text('Your account is fully paid. Thank you!', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
                            ],
                          ),
                        ),
                        TextButton(onPressed: onOpenBills, child: const Text('History')),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text('Total amount due', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
                            const Spacer(),
                            if (overdue)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Brand.rose.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'Overdue',
                                  style: TextStyle(color: Brand.rose, fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(money(due), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -0.5)),
                        Text(
                          overdue
                              ? 'Past due since ${fmtDate(bills.first['due_date'])}. Please settle to avoid disconnection.'
                              : 'Due on ${fmtDate(bills.first['due_date'])}'
                                    '${bills.length > 1 ? ' · ${bills.length} unpaid bills' : ''}',
                          style: TextStyle(color: overdue ? Brand.rose : cs.onSurfaceVariant, fontSize: 13),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton(onPressed: onOpenBills, child: const Text('View bill')),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton(onPressed: () => _howToPay(context), child: const Text('How to pay')),
                            ),
                          ],
                        ),
                        if (onIvePaid != null) ...[
                          const SizedBox(height: 8),
                          FilledButton.tonalIcon(
                            onPressed: onIvePaid,
                            icon: const Icon(Icons.mark_email_read_outlined, size: 18),
                            label: const Text('I\'ve paid · send GCash/Maya reference'),
                          ),
                        ],
                      ],
                    ),
            ),
          ),
        ),

        Transform.translate(
          offset: const Offset(0, -44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ---------- announcements
                if (announcements.isNotEmpty) ...[const SizedBox(height: 16), for (final a in announcements) AnnouncementBanner(a)],
                // ---------- plan
                const SectionHeader('My plan', padding: EdgeInsets.fromLTRB(2, 20, 2, 10)),
                AppCard(
                  child: plan == null
                      ? Text('No plan assigned yet. Please contact us.', style: TextStyle(color: cs.onSurfaceVariant))
                      : Row(
                          children: [
                            const IconTile(Icons.wifi_rounded, Brand.primary, size: 48),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${plan['name']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                                  Text(
                                    'Up to ${plan['speed_mbps']} Mbps · Unlimited',
                                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(money(plan['price']), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                                Text('per month', style: TextStyle(color: cs.outline, fontSize: 12)),
                              ],
                            ),
                          ],
                        ),
                ),

                // ---------- services
                const SectionHeader('Services'),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _ServiceRow(Icons.receipt_long_outlined, 'Bills & payments', 'View bills, payments and receipts', onOpenBills),
                      const Divider(indent: 64),
                      _ServiceRow(Icons.report_problem_outlined, 'Report a problem', 'No internet, slow connection, etc.', onReport),
                      const Divider(indent: 64),
                      _ServiceRow(Icons.support_agent_outlined, 'My support tickets', 'Track the status of your reports', onOpenSupport),
                    ],
                  ),
                ),

                // ---------- account details
                const SectionHeader('Account details'),
                AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    children: [
                      InfoRow(Icons.person_outline_rounded, 'Account name', c['full_name'] ?? ''),
                      InfoRow(Icons.phone_outlined, 'Mobile number', c['phone'] ?? ''),
                      InfoRow(Icons.location_on_outlined, 'Service address', c['address'] ?? ''),
                      InfoRow(Icons.event_outlined, 'Customer since', fmtDate(c['install_date'])),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _howToPay(BuildContext context) => showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (s) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('How to pay', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            for (final (icon, title, sub) in [
              (Icons.storefront_outlined, 'Pay at our office', 'Cash payments are posted right away.'),
              (
                Icons.phone_android_outlined,
                'GCash / Maya / bank transfer',
                'Send your account number as the reference, then show the receipt to our staff.',
              ),
              (Icons.person_pin_circle_outlined, 'Collector', 'Pay our authorized collector and always ask for an official receipt.'),
            ])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(icon),
                title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(sub),
              ),
            const SizedBox(height: 4),
            Text(
              'Your account number: ${customer['account_no']}',
              style: TextStyle(color: Theme.of(s).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ServiceRow extends StatelessWidget {
  final IconData icon;
  final String title, sub;
  final VoidCallback onTap;
  const _ServiceRow(this.icon, this.title, this.sub, this.onTap);

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
    leading: IconTile(icon, Brand.primary, size: 38),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
    subtitle: Text(sub, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12.5)),
    trailing: Icon(Icons.chevron_right_rounded, color: Theme.of(context).colorScheme.outline),
  );
}

class _MyBillsTab extends StatefulWidget {
  final int customerId;
  const _MyBillsTab({required this.customerId});

  @override
  State<_MyBillsTab> createState() => _MyBillsTabState();
}

class _MyBillsTabState extends State<_MyBillsTab> with LiveRefresh {
  @override
  Set<String> get liveTables => const {'bills', 'payments', 'payment_reports'};

  @override
  void onLiveChange() => _reload();

  late Future<List<Map<String, dynamic>>> _rows = _load();
  List<Map<String, dynamic>> _sent = const [];

  Future<List<Map<String, dynamic>>> _load() {
    db.from('payment_reports').select().eq('customer_id', widget.customerId).order('created_at', ascending: false).limit(10).then((r) {
      if (mounted) setState(() => _sent = r.cast<Map<String, dynamic>>());
    }, onError: (_) {});
    return db
        .from('bills')
        .select('*, payments(*)')
        .eq('customer_id', widget.customerId)
        .neq('status', 'void')
        .order('period_month', ascending: false);
  }

  void _reload() => setState(() => _rows = _load());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bills & payments'),
        actions: [
          TextButton.icon(
            onPressed: () async {
              if (await reportPaymentSheet(context, customerId: widget.customerId)) _reload();
            },
            icon: const Icon(Icons.mark_email_read_outlined, size: 18),
            label: const Text('I\'ve paid'),
          ),
          const AccountMenu(subtitle: 'Customer'),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => _reload(),
        child: Loader<List<Map<String, dynamic>>>(
          future: _rows,
          onRetry: _reload,
          builder: (rows) => rows.isEmpty
              ? const EmptyView(Icons.receipt_long_rounded, 'No bills yet')
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    if (_sent.isNotEmpty) ...[MyPaymentReports(reports: _sent), const SectionHeader('Bills')],
                    AppCard(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        children: [
                          for (var i = 0; i < rows.length; i++)
                            FadeIn(
                              index: i,
                              child: BillTile(bill: rows[i], isAdmin: false, onChanged: _reload),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
