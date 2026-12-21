import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'common.dart';
import 'receipt_screens.dart';

const payMethods = {'gcash': 'GCash', 'maya': 'Maya', 'bank_transfer': 'Bank transfer', 'other': 'Other'};

String methodLabel(String? m) => payMethods[m] ?? titleCase(m ?? '');

num _balance(Map b) {
  final paid = ((b['payments'] as List?) ?? []).fold<num>(0, (s, p) => s + (num.tryParse('${p['amount']}') ?? 0));
  return (num.tryParse('${b['amount']}') ?? 0) - paid;
}

// ============================================================ customer: send proof

/// Customer tells the office they paid by GCash / Maya / bank. Returns true when sent.
Future<bool> reportPaymentSheet(BuildContext context, {required int customerId}) async {
  final bills =
      (await db
              .from('bills')
              .select('id, period_month, amount, due_date, payments(amount)')
              .eq('customer_id', customerId)
              .eq('status', 'unpaid')
              .order('period_month'))
          .cast<Map<String, dynamic>>();
  if (!context.mounted) return false;
  if (bills.isEmpty) {
    showMsg(context, 'You have no unpaid bills right now.');
    return false;
  }
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ReportPaymentForm(customerId: customerId, bills: bills),
  );
  return ok == true;
}

class _ReportPaymentForm extends StatefulWidget {
  final int customerId;
  final List<Map<String, dynamic>> bills;
  const _ReportPaymentForm({required this.customerId, required this.bills});

  @override
  State<_ReportPaymentForm> createState() => _ReportPaymentFormState();
}

class _ReportPaymentFormState extends State<_ReportPaymentForm> {
  final _form = GlobalKey<FormState>();
  late Map<String, dynamic> _bill = widget.bills.first;
  late final _amount = TextEditingController(text: _balance(_bill).toStringAsFixed(2));
  final _ref = TextEditingController();
  final _note = TextEditingController();
  String _method = 'gcash';
  DateTime _paidOn = DateTime.now();
  bool _busy = false;

  Future<void> _send() async {
    if (!_form.currentState!.validate() || _busy) return;
    setState(() => _busy = true);
    try {
      await db.from('payment_reports').insert({
        'customer_id': widget.customerId,
        'bill_id': _bill['id'],
        'amount': num.parse(_amount.text.trim()),
        'method': _method,
        'reference': _ref.text.trim(),
        'paid_on': isoDate(_paidOn),
        'note': _note.text.trim(),
        'submitted_by': db.auth.currentUser!.id,
      });
      if (!mounted) return;
      showMsg(context, 'Sent! We\'ll confirm your payment soon.');
      Navigator.pop(context, true);
    } catch (e) {
      final m = errorText(e);
      if (mounted) {
        showMsg(context, m.contains('payment_reports_ref_uniq') ? 'That reference number was already sent.' : m, error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  IconTile(Icons.mark_email_read_outlined, Brand.green),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text('I\'ve paid', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Paid by GCash, Maya or bank transfer? Send us the reference number and we\'ll confirm it.',
                style: TextStyle(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              if (widget.bills.length > 1) ...[
                DropdownButtonFormField<int>(
                  initialValue: _bill['id'] as int,
                  decoration: const InputDecoration(labelText: 'Bill'),
                  items: [
                    for (final b in widget.bills)
                      DropdownMenuItem(value: b['id'] as int, child: Text('${fmtMonth(b['period_month'])} · ${money(_balance(b))}')),
                  ],
                  onChanged: (id) => setState(() {
                    _bill = widget.bills.firstWhere((b) => b['id'] == id);
                    _amount.text = _balance(_bill).toStringAsFixed(2);
                  }),
                ),
                const SizedBox(height: 12),
              ],
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'gcash', label: Text('GCash')),
                  ButtonSegment(value: 'maya', label: Text('Maya')),
                  ButtonSegment(value: 'bank_transfer', label: Text('Bank')),
                ],
                selected: {_method},
                showSelectedIcon: false,
                onSelectionChanged: (s) => setState(() => _method = s.first),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                decoration: const InputDecoration(labelText: 'Amount paid', prefixText: '₱ '),
                validator: (v) {
                  final n = num.tryParse(v ?? '');
                  if (n == null || n <= 0) return 'Enter the amount you paid';
                  if (n > 1000000) return 'Amount is too large';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _ref,
                maxLength: 60,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Reference no.',
                  helperText: 'From your GCash / Maya / bank receipt',
                  prefixIcon: Icon(Icons.tag_rounded),
                ),
                validator: (v) => (v ?? '').trim().length < 4 ? 'Enter the reference number' : null,
              ),
              const SizedBox(height: 4),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_rounded),
                title: const Text('Date paid'),
                subtitle: Text(fmtDate(_paidOn.toIso8601String())),
                trailing: const Icon(Icons.edit_calendar_rounded),
                onTap: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _paidOn,
                    firstDate: DateTime.now().subtract(const Duration(days: 60)),
                    lastDate: DateTime.now(),
                  );
                  if (d != null) setState(() => _paidOn = d);
                },
              ),
              TextFormField(
                controller: _note,
                maxLength: 300,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                onPressed: _busy ? null : _send,
                icon: const Icon(Icons.send_rounded),
                label: const Text('Send to office'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Customer's own sent payments with their status.
class MyPaymentReports extends StatelessWidget {
  final List<Map<String, dynamic>> reports;
  const MyPaymentReports({super.key, required this.reports});

  @override
  Widget build(BuildContext context) {
    if (reports.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader('Payments you sent'),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < reports.length; i++) ...[
                if (i > 0) const Divider(indent: 16, endIndent: 16),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${money(reports[i]['amount'])} · ${methodLabel(reports[i]['method'])}',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            Text(
                              'Ref ${reports[i]['reference']} · ${fmtDate(reports[i]['created_at'])}',
                              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
                            ),
                            if (reports[i]['status'] == 'rejected' && '${reports[i]['reject_reason']}'.isNotEmpty)
                              Text('Reason: ${reports[i]['reject_reason']}', style: const TextStyle(color: Brand.rose, fontSize: 12.5)),
                          ],
                        ),
                      ),
                      StatusChip(reports[i]['status'] == 'pending' ? 'pending' : reports[i]['status']),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ============================================================ admin: review

class PaymentReportsPage extends StatefulWidget {
  const PaymentReportsPage({super.key});

  @override
  State<PaymentReportsPage> createState() => _PaymentReportsPageState();
}

class _PaymentReportsPageState extends State<PaymentReportsPage> with LiveRefresh {
  @override
  Set<String> get liveTables => const {'payment_reports'};

  @override
  void onLiveChange() => _reload();

  String _filter = 'pending';
  late Future<List<Map<String, dynamic>>> _rows = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    var q = db.from('payment_reports').select('*, customers(full_name, account_no), bills(period_month, amount)');
    if (_filter == 'pending') {
      q = q.eq('status', 'pending');
    } else {
      q = q.neq('status', 'pending');
    }
    return (await q.order('created_at', ascending: _filter == 'pending').limit(200)).cast<Map<String, dynamic>>();
  }

  void _reload() => setState(() => _rows = _load());

  Future<void> _approve(Map<String, dynamic> r) async {
    final amount = TextEditingController(text: (num.tryParse('${r['amount']}') ?? 0).toStringAsFixed(2));
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Approve payment?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Check your ${methodLabel(r['method'])} account for reference ${r['reference']} before approving.'),
            const SizedBox(height: 14),
            TextField(
              controller: amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Amount received', prefixText: '₱ '),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Approve')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final payId = await db.rpc('approve_payment_report', params: {'p_id': r['id'], 'p_amount': num.tryParse(amount.text.trim())});
      if (!mounted) return;
      showMsg(context, 'Payment approved and receipt created');
      _reload();
      await Navigator.push(context, pageRoute((_) => ReceiptPage(paymentId: (payId as num).toInt())));
    } catch (e) {
      if (mounted) showMsg(context, errorText(e), error: true);
    }
  }

  Future<void> _reject(Map<String, dynamic> r) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Reject payment?'),
        content: TextField(
          controller: reason,
          maxLength: 300,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Reason (the customer will see this)', hintText: 'e.g. Reference not found'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Brand.rose),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await db.rpc('reject_payment_report', params: {'p_id': r['id'], 'p_reason': reason.text.trim()});
      if (mounted) showMsg(context, 'Payment rejected');
      _reload();
    } catch (e) {
      if (mounted) showMsg(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Payments to confirm')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilterPills(
            values: const ['pending', 'reviewed'],
            selected: _filter,
            label: (s) => s == 'pending' ? 'Waiting' : 'Reviewed',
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
                builder: (rows) => rows.isEmpty
                    ? EmptyView(
                        Icons.verified_rounded,
                        _filter == 'pending' ? 'All caught up' : 'Nothing reviewed yet',
                        sub: _filter == 'pending' ? 'Payments that customers send from the app will show here.' : null,
                      )
                    : ResponsiveGrid(
                        minItemWidth: 420,
                        itemCount: rows.length,
                        itemBuilder: (_, i) => PaymentReportCard(
                          report: rows[i],
                          onApprove: rows[i]['status'] == 'pending' ? () => _approve(rows[i]) : null,
                          onReject: rows[i]['status'] == 'pending' ? () => _reject(rows[i]) : null,
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PaymentReportCard extends StatelessWidget {
  final Map<String, dynamic> report;
  final VoidCallback? onApprove, onReject;
  const PaymentReportCard({super.key, required this.report, this.onApprove, this.onReject});

  @override
  Widget build(BuildContext context) {
    final r = report;
    final c = r['customers'] ?? {};
    final b = r['bills'] ?? {};
    final cs = Theme.of(context).colorScheme;
    final color = switch (r['method']) {
      'gcash' => const Color(0xFF0070E0),
      'maya' => const Color(0xFF00A86B),
      _ => Brand.slate,
    };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InitialsAvatar('${c['full_name'] ?? ''}', size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${c['full_name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                    Text(
                      '${c['account_no'] ?? ''} · ${fmtMonth(b['period_month'])} bill',
                      style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              StatusChip('${r['status']}'),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
                child: Text(
                  methodLabel(r['method']),
                  style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Ref ${r['reference']}', style: const TextStyle(fontWeight: FontWeight.w600, letterSpacing: 0.3)),
              ),
              Text(money(r['amount']), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 6),
          Text('Paid ${fmtDate(r['paid_on'])} · sent ${fmtDateTime(r['created_at'])}', style: TextStyle(color: cs.outline, fontSize: 12.5)),
          if ('${r['note'] ?? ''}'.isNotEmpty) ...[const SizedBox(height: 6), Text('“${r['note']}”')],
          if (r['status'] == 'rejected' && '${r['reject_reason'] ?? ''}'.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Rejected: ${r['reject_reason']}', style: const TextStyle(color: Brand.rose, fontSize: 12.5)),
          ],
          if (onApprove != null) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onReject,
                    style: OutlinedButton.styleFrom(foregroundColor: Brand.rose),
                    child: const Text('Reject'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onApprove,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Approve'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
