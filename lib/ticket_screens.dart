import 'package:flutter/material.dart';

import 'admin_screens.dart' show pageBar;
import 'common.dart';

const ticketCategories = ['no_connection', 'slow_speed', 'billing', 'installation', 'general', 'other'];
const ticketPriorities = ['low', 'normal', 'high', 'urgent'];
const ticketStatuses = ['open', 'in_progress', 'resolved', 'closed'];

IconData categoryIcon(String c) => switch (c) {
  'no_connection' => Icons.wifi_off_rounded,
  'slow_speed' => Icons.network_check_rounded,
  'billing' => Icons.receipt_long_rounded,
  'installation' => Icons.construction_rounded,
  _ => Icons.help_outline_rounded,
};

Color categoryColor(String c) => switch (c) {
  'no_connection' => Brand.rose,
  'slow_speed' => Brand.amber,
  'billing' => Brand.primary,
  'installation' => Brand.teal,
  _ => Brand.sky,
};

/// Ticket list. Admins see all tickets; customers see their own (RLS filters them).
class TicketsPage extends StatefulWidget {
  final bool isAdmin;
  final int? customerId; // set for customers so they can open new tickets
  const TicketsPage({super.key, required this.isAdmin, this.customerId});

  @override
  State<TicketsPage> createState() => _TicketsPageState();
}

class _TicketsPageState extends State<TicketsPage> {
  String _filter = 'active';
  final _search = TextEditingController();
  late Future<List<Map<String, dynamic>>> _rows = _load();

  Future<List<Map<String, dynamic>>> _load() {
    var q = db.from('tickets').select('*, customers(full_name, account_no)');
    if (_filter == 'active') {
      q = q.inFilter('status', ['open', 'in_progress']);
    } else if (_filter != 'all') {
      q = q.eq('status', _filter);
    }
    return q.order('created_at', ascending: false).limit(300);
  }

  void _reload() => setState(() => _rows = _load());

  @override
  Widget build(BuildContext context) {
    final canCreate = !widget.isAdmin && widget.customerId != null;
    return Scaffold(
      appBar: widget.isAdmin ? pageBar(context, 'Tickets', subtitle: 'Complaints and service requests') : null,
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              heroTag: 'newTicket',
              icon: const Icon(Icons.add_comment_rounded),
              label: const Text('Report a problem', style: TextStyle(fontWeight: FontWeight.w600)),
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => NewTicketPage(customerId: widget.customerId!, isAdmin: false)),
                );
                _reload();
              },
            )
          : null,
      body: Column(
        children: [
          if (widget.isAdmin)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: SearchBar(
                controller: _search,
                hintText: 'Search subject, customer, account no.',
                leading: const Icon(Icons.search_rounded),
                onChanged: (_) => setState(() {}),
              ),
            )
          else
            const SizedBox(height: 12),
          FilterPills(
            values: ['active', ...ticketStatuses, 'all'],
            selected: _filter,
            label: (s) => s == 'active' ? 'Needs action' : titleCase(s),
            onSelected: (s) {
              _filter = s;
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
                builder: (all) {
                  final term = _search.text.trim().toLowerCase();
                  final rows = term.isEmpty
                      ? all
                      : all.where((t) {
                          final c = t['customers'] ?? {};
                          return '${t['subject']} ${c['full_name']} ${c['account_no']}'.toLowerCase().contains(term);
                        }).toList();
                  if (rows.isEmpty) {
                    return EmptyView(
                      Icons.support_agent_rounded,
                      'No tickets here',
                      sub: widget.isAdmin ? 'All caught up 🎉' : 'Having a problem? Tap Report a problem.',
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                    itemCount: rows.length,
                    itemBuilder: (_, i) => FadeIn(
                      index: i,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: AppCard(
                          padding: EdgeInsets.zero,
                          child: TicketTile(ticket: rows[i], isAdmin: widget.isAdmin, showCustomer: widget.isAdmin, onChanged: _reload),
                        ),
                      ),
                    ),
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

class TicketTile extends StatelessWidget {
  final Map<String, dynamic> ticket;
  final bool isAdmin;
  final bool showCustomer;
  final VoidCallback onChanged;
  const TicketTile({super.key, required this.ticket, required this.isAdmin, required this.onChanged, this.showCustomer = false});

  @override
  Widget build(BuildContext context) {
    final t = ticket;
    final c = t['customers'];
    final cs = Theme.of(context).colorScheme;
    final urgent = t['priority'] == 'high' || t['priority'] == 'urgent';
    return InkWell(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => TicketDetailPage(ticketId: t['id'], isAdmin: isAdmin),
          ),
        );
        onChanged();
      },
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconTile(categoryIcon(t['category']), categoryColor(t['category'])),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t['subject'],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (showCustomer && c != null)
                    Text(
                      '${c['full_name']} · ${c['account_no']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
                    ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StatusChip(t['status']),
                      if (urgent) StatusChip(t['priority']),
                      Text('#${t['id']} · ${fmtDate(t['created_at'])}', style: TextStyle(color: cs.outline, fontSize: 11.5)),
                    ],
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: cs.outline),
          ],
        ),
      ),
    );
  }
}

class TicketDetailPage extends StatefulWidget {
  final int ticketId;
  final bool isAdmin;
  const TicketDetailPage({super.key, required this.ticketId, required this.isAdmin});

  @override
  State<TicketDetailPage> createState() => _TicketDetailPageState();
}

class _TicketDetailPageState extends State<TicketDetailPage> {
  late Future<Map<String, dynamic>> _t = _load();
  final _notes = TextEditingController();
  String? _status, _priority;
  bool _busy = false;

  Future<Map<String, dynamic>> _load() async {
    final t = await db.from('tickets').select('*, customers(full_name, account_no, phone, address)').eq('id', widget.ticketId).single();
    _notes.text = t['admin_notes'] ?? '';
    _status = t['status'];
    _priority = t['priority'];
    return t;
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await db
          .from('tickets')
          .update({'status': _status, 'priority': _priority, 'admin_notes': _notes.text.trim()})
          .eq('id', widget.ticketId);
      if (mounted) {
        showMsg(context, 'Ticket updated');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showMsg(context, errorText(e), error: true);
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text('Ticket #${widget.ticketId}')),
      bottomNavigationBar: widget.isAdmin
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  onPressed: _busy ? null : _save,
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Save changes'),
                ),
              ),
            )
          : null,
      body: Loader<Map<String, dynamic>>(
        future: _t,
        onRetry: () => setState(() => _t = _load()),
        builder: (t) {
          final c = t['customers'];
          final steps = ticketStatuses.indexOf(t['status']);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconTile(categoryIcon(t['category']), categoryColor(t['category']), size: 50),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(t['subject'], style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                              Text(
                                '${titleCase(t['category'])} · ${fmtDateTime(t['created_at'])}',
                                style: TextStyle(color: cs.outline, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, children: [StatusChip(t['status']), StatusChip(t['priority'])]),
                    if ((t['description'] ?? '').isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(t['description'], style: Theme.of(context).textTheme.bodyLarge),
                    ],
                  ],
                ),
              ),
              const SectionHeader('Progress'),
              AppCard(
                child: Row(
                  children: [
                    for (var i = 0; i < 3; i++) ...[
                      Expanded(
                        child: Column(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: i <= (steps >= 2 ? 2 : steps) ? Brand.gradient : null,
                                color: i <= (steps >= 2 ? 2 : steps) ? null : cs.outlineVariant.withValues(alpha: 0.3),
                              ),
                              child: Icon(
                                [Icons.inbox_rounded, Icons.engineering_rounded, Icons.task_alt_rounded][i],
                                size: 18,
                                color: i <= (steps >= 2 ? 2 : steps) ? Colors.white : cs.outline,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              ['Received', 'Working on it', 'Resolved'][i],
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: i <= steps ? cs.onSurface : cs.outline),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (widget.isAdmin && c != null) ...[
                const SectionHeader('Customer'),
                AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    children: [
                      InfoRow(Icons.person_rounded, 'Name', '${c['full_name']} · ${c['account_no']}', color: Brand.primary),
                      InfoRow(Icons.phone_rounded, 'Phone', c['phone'] ?? '', color: Brand.green),
                      InfoRow(Icons.location_on_rounded, 'Address', c['address'] ?? '', color: Brand.rose),
                    ],
                  ),
                ),
              ],
              const SectionHeader('Support response'),
              if (!widget.isAdmin)
                AppCard(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const IconTile(Icons.support_agent_rounded, Brand.teal, size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          (t['admin_notes'] ?? '').isEmpty ? 'No response yet. We\'ll update this ticket soon.' : t['admin_notes'],
                        ),
                      ),
                    ],
                  ),
                )
              else
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Status', style: TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: ticketStatuses
                            .map(
                              (s) => ChoiceChip(
                                label: Text(titleCase(s)),
                                selected: _status == s,
                                selectedColor: statusColor(s).withValues(alpha: 0.18),
                                onSelected: (_) => setState(() => _status = s),
                              ),
                            )
                            .toList(),
                      ),
                      const SizedBox(height: 14),
                      const Text('Priority', style: TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: ticketPriorities
                            .map(
                              (s) => ChoiceChip(
                                label: Text(titleCase(s)),
                                selected: _priority == s,
                                selectedColor: statusColor(s).withValues(alpha: 0.18),
                                onSelected: (_) => setState(() => _priority = s),
                              ),
                            )
                            .toList(),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _notes,
                        maxLines: 4,
                        maxLength: 3000,
                        decoration: const InputDecoration(
                          labelText: 'Response / notes',
                          helperText: 'The customer can see this',
                          alignLabelWithHint: true,
                        ),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Text(
                  'Last updated ${fmtDateTime(t['updated_at'])}',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: cs.outline, fontSize: 12),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class NewTicketPage extends StatefulWidget {
  final int customerId;
  final bool isAdmin;
  const NewTicketPage({super.key, required this.customerId, required this.isAdmin});

  @override
  State<NewTicketPage> createState() => _NewTicketPageState();
}

class _NewTicketPageState extends State<NewTicketPage> {
  final _form = GlobalKey<FormState>();
  final _subject = TextEditingController();
  final _desc = TextEditingController();
  String _category = 'no_connection';
  String _priority = 'normal';
  bool _busy = false;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await db.from('tickets').insert({
        'customer_id': widget.customerId,
        'subject': _subject.text.trim(),
        'description': _desc.text.trim(),
        'category': _category,
        'priority': _priority,
      });
      if (mounted) {
        showMsg(context, widget.isAdmin ? 'Ticket created' : 'Thanks! Your report was sent to support.');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showMsg(context, errorText(e), error: true);
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(widget.isAdmin ? 'New ticket' : 'Report a problem')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(onPressed: _busy ? null : _submit, icon: const Icon(Icons.send_rounded), label: const Text('Submit')),
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            const Text('What kind of problem?', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.05,
              children: ticketCategories.map((c) {
                final on = _category == c;
                final color = categoryColor(c);
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  decoration: BoxDecoration(
                    color: on ? color.withValues(alpha: 0.12) : cs.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: on ? color : cs.outlineVariant.withValues(alpha: 0.5), width: on ? 2 : 1),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => setState(() => _category = c),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(categoryIcon(c), color: color, size: 28),
                        const SizedBox(height: 6),
                        Text(
                          titleCase(c),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: on ? color : cs.onSurface),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _subject,
              maxLength: 150,
              decoration: const InputDecoration(
                labelText: 'Short summary *',
                hintText: 'e.g. No internet since this morning',
                prefixIcon: Icon(Icons.title_rounded),
              ),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _desc,
              maxLines: 5,
              maxLength: 3000,
              decoration: const InputDecoration(
                labelText: 'Details',
                hintText: 'What happened? Which lights are on the modem?',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 18),
            const Text('How urgent is it?', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: ticketPriorities
                  .map(
                    (s) => ChoiceChip(
                      label: Text(titleCase(s)),
                      selected: _priority == s,
                      selectedColor: statusColor(s).withValues(alpha: 0.18),
                      onSelected: (_) => setState(() => _priority = s),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }
}
