import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'receipt_screens.dart';
import 'ui_kit.dart';

export 'ui_kit.dart';
export 'desktop.dart';
export 'live_sync.dart';
import 'desktop.dart';

SupabaseClient get db => Supabase.instance.client;

final _money = NumberFormat.currency(symbol: '₱', decimalDigits: 2);
final _date = DateFormat('MMM d, y');
final _month = DateFormat('MMMM y');
final _dateTime = DateFormat('MMM d, y · h:mm a');

String money(dynamic v) => _money.format(num.tryParse('$v') ?? 0);
String fmtDate(dynamic v) => v == null ? '—' : _date.format(DateTime.parse('$v').toLocal());
String fmtMonth(dynamic v) => v == null ? '—' : _month.format(DateTime.parse('$v'));
String fmtDateTime(dynamic v) => v == null ? '—' : _dateTime.format(DateTime.parse('$v').toLocal());
String isoDate(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

String titleCase(String s) =>
    s == 'gcash' ? 'GCash' : s.split('_').map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}').join(' ');

/// A bill is overdue when it is unpaid and its due date has passed.
String billStatus(Map b) {
  if (b['status'] == 'unpaid') {
    final due = DateTime.parse(b['due_date']);
    final today = DateTime.now();
    if (due.isBefore(DateTime(today.year, today.month, today.day))) return 'overdue';
  }
  return b['status'] as String;
}

Color statusColor(String s) {
  switch (s) {
    case 'active':
    case 'paid':
    case 'resolved':
    case 'approved':
      return Brand.green;
    case 'pending':
    case 'maintenance':
      return Brand.amber;
    case 'rejected':
    case 'outage':
      return Brand.rose;
    case 'info':
      return Brand.sky;
    case 'suspended':
    case 'unpaid':
    case 'in_progress':
    case 'high':
      return Brand.amber;
    case 'disconnected':
    case 'overdue':
    case 'urgent':
      return Brand.rose;
    case 'open':
      return Brand.sky;
    case 'low':
    case 'normal':
      return Brand.primary;
    default:
      return Colors.blueGrey;
  }
}

/// Small tinted pill with a dot, e.g. "● Paid".
class StatusChip extends StatelessWidget {
  final String status;
  final bool onDark;
  const StatusChip(this.status, {super.key, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    final c = onDark ? Colors.white : statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: onDark ? Colors.white.withValues(alpha: 0.2) : c.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            titleCase(status),
            style: TextStyle(color: c, fontSize: 11.5, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

void showMsg(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Row(
        children: [
          Icon(error ? Icons.error_outline : Icons.check_circle_outline, color: Colors.white),
          const SizedBox(width: 10),
          Expanded(child: Text(msg)),
        ],
      ),
      backgroundColor: error ? Brand.rose : const Color(0xFF1F2340),
    ),
  );
}

String errorText(Object e) {
  if (e is PostgrestException) return e.message;
  if (e is AuthException) return e.message;
  return e.toString();
}

/// Loads data with a Future and shows skeleton, error or content states.
class Loader<T> extends StatelessWidget {
  final Future<T> future;
  final Widget Function(T data) builder;
  final VoidCallback onRetry;
  final Widget? loading;
  const Loader({super.key, required this.future, required this.builder, required this.onRetry, this.loading});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          // A reload (pull-to-refresh or a live change) keeps the current data on screen.
          if (snap.hasData) return builder(snap.data as T);
          return loading ?? const SkeletonList();
        }
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const IconTile(Icons.cloud_off_rounded, Brand.rose, size: 72),
                  const SizedBox(height: 16),
                  Text('Something went wrong', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text(
                    errorText(snap.error!),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Theme.of(context).colorScheme.outline),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('Try again')),
                ],
              ),
            ),
          );
        }
        return builder(snap.data as T);
      },
    );
  }
}

class EmptyView extends StatelessWidget {
  final IconData icon;
  final String text;
  final String? sub;
  const EmptyView(this.icon, this.text, {super.key, this.sub});

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(32),
    children: [
      const SizedBox(height: 70),
      Center(
        child: Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(shape: BoxShape.circle, color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.08)),
          child: Icon(icon, size: 38, color: Theme.of(context).colorScheme.primary),
        ),
      ),
      const SizedBox(height: 18),
      Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
      if (sub != null) ...[
        const SizedBox(height: 6),
        Text(
          sub!,
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.outline),
        ),
      ],
    ],
  );
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 22, 12, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        ),
        ?trailing,
      ],
    ),
  );
}

class InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? color;
  const InfoRow(this.icon, this.label, this.value, {super.key, this.color});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Row(
      children: [
        Icon(icon, size: 21, color: Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 12)),
              Text(value.isEmpty ? '—' : value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
            ],
          ),
        ),
      ],
    ),
  );
}

Future<bool> confirm(BuildContext context, String title, String body) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Confirm')),
      ],
    ),
  );
  return r ?? false;
}

/// Opens a dialog asking an admin to record a payment for [bill]. Returns true if saved.
Future<bool> recordPaymentDialog(BuildContext context, Map bill) async {
  final paid = ((bill['payments'] as List?) ?? []).fold<num>(0, (s, p) => s + (num.tryParse('${p['amount']}') ?? 0));
  final balance = (num.tryParse('${bill['amount']}') ?? 0) - paid;
  final amount = TextEditingController(text: balance > 0 ? balance.toStringAsFixed(2) : '');
  final reference = TextEditingController();
  String method = 'cash';
  final formKey = GlobalKey<FormState>();

  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setS) => AlertDialog(
        title: const Text('Record payment'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Balance: ${money(balance)}'),
              const SizedBox(height: 12),
              TextFormField(
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Amount', border: OutlineInputBorder()),
                validator: (v) => (num.tryParse(v ?? '') ?? 0) > 0 ? null : 'Enter an amount above 0',
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: method,
                decoration: const InputDecoration(labelText: 'Method', border: OutlineInputBorder()),
                items: const [
                  'cash',
                  'gcash',
                  'maya',
                  'bank_transfer',
                  'card',
                  'other',
                ].map((m) => DropdownMenuItem(value: m, child: Text(titleCase(m)))).toList(),
                onChanged: (v) => setS(() => method = v!),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: reference,
                decoration: const InputDecoration(labelText: 'Reference no. (optional)', border: OutlineInputBorder()),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(c, true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (ok != true) return false;
  try {
    final saved = await db
        .from('payments')
        .insert({
          'bill_id': bill['id'],
          'customer_id': bill['customer_id'],
          'amount': num.parse(amount.text),
          'method': method,
          'reference': reference.text.trim(),
        })
        .select('id')
        .single();
    if (context.mounted) {
      showMsg(context, 'Payment recorded');
      await Navigator.push(context, pageRoute((_) => ReceiptPage(paymentId: saved['id'] as int)));
    }
    return true;
  } catch (e) {
    if (context.mounted) showMsg(context, errorText(e), error: true);
    return false;
  }
}

/// Matches the Supabase password policy: 8+ characters with upper case, lower case and a number.
String? passwordRule(String? v) {
  final p = v ?? '';
  if (p.length < 8) return 'At least 8 characters';
  if (!RegExp(r'[a-z]').hasMatch(p) || !RegExp(r'[A-Z]').hasMatch(p) || !RegExp(r'[0-9]').hasMatch(p)) {
    return 'Use upper and lower case letters and a number';
  }
  return null;
}
