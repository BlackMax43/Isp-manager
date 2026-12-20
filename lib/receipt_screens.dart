import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'common.dart';

/// Everything needed to show or print one receipt.
class ReceiptData {
  final Map<String, dynamic> payment;
  final Map<String, dynamic> company;
  ReceiptData(this.payment, this.company);

  Map get bill => payment['bills'] ?? {};
  Map get customer => payment['customers'] ?? {};
  Map? get plan => customer['plans'];
  String get receiptNo => payment['receipt_no'] ?? 'R-${payment['id']}';

  num get billAmount => num.tryParse('${bill['amount']}') ?? 0;
  num get amount => num.tryParse('${payment['amount']}') ?? 0;

  /// Balance on the bill right after this payment.
  num get balanceAfter {
    final mine = DateTime.parse(payment['paid_at']);
    final paidSoFar = ((bill['payments'] as List?) ?? [])
        .where((p) {
          final t = DateTime.parse(p['paid_at']);
          return t.isBefore(mine) || (t.isAtSameMomentAs(mine) && (p['id'] as int) <= (payment['id'] as int));
        })
        .fold<num>(0, (s, p) => s + (num.tryParse('${p['amount']}') ?? 0));
    final b = billAmount - paidSoFar;
    return b < 0 ? 0 : b;
  }

  List<(String, String)> get lines => [
    ('Receipt no.', receiptNo),
    ('Date', fmtDateTime(payment['paid_at'])),
    ('Customer', '${customer['full_name'] ?? ''}'),
    ('Account no.', '${customer['account_no'] ?? ''}'),
    if ('${customer['address'] ?? ''}'.isNotEmpty) ('Address', '${customer['address']}'),
    if (plan != null) ('Plan', '${plan!['name']} · ${plan!['speed_mbps']} Mbps'),
    ('Billing month', fmtMonth(bill['period_month'])),
    ('Bill amount', money(billAmount)),
    ('Payment method', titleCase('${payment['method']}')),
    if ('${payment['reference'] ?? ''}'.isNotEmpty) ('Reference no.', '${payment['reference']}'),
  ];

  static Future<ReceiptData> load(int paymentId) async {
    final results = await Future.wait([
      db
          .from('payments')
          .select(
            '*, bills(id, period_month, amount, due_date, payments(id, amount, paid_at)), '
            'customers(full_name, account_no, address, phone, plans(name, speed_mbps))',
          )
          .eq('id', paymentId)
          .single(),
      db.from('company_settings').select().maybeSingle(),
    ]);
    return ReceiptData(results[0]!, results[1] ?? {'business_name': 'Internet Provider'});
  }
}

Future<Uint8List> buildReceiptPdf(ReceiptData r) async {
  final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'));
  final c = r.company;
  final doc = pw.Document(
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
  );
  const blue = PdfColor.fromInt(0xFF0B6BCB);
  const grey = PdfColors.grey700;

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(28),
      build: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Text(
            '${c['business_name'] ?? ''}',
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          for (final s in [
            c['address'],
            [c['phone'], c['email']].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '),
            '${c['tin'] ?? ''}'.isEmpty ? null : 'TIN: ${c['tin']}',
          ])
            if ('${s ?? ''}'.isNotEmpty)
              pw.Text(
                '$s',
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 9, color: grey),
              ),
          pw.SizedBox(height: 14),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 6),
            color: blue,
            child: pw.Text(
              'PAYMENT RECEIPT',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, letterSpacing: 2),
            ),
          ),
          pw.SizedBox(height: 12),
          for (final (k, v) in r.lines)
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 3),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.SizedBox(
                    width: 105,
                    child: pw.Text(k, style: const pw.TextStyle(fontSize: 10, color: grey)),
                  ),
                  pw.Expanded(child: pw.Text(v, style: const pw.TextStyle(fontSize: 10))),
                ],
              ),
            ),
          pw.SizedBox(height: 10),
          pw.Divider(color: PdfColors.grey400),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('AMOUNT PAID', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              pw.Text(
                money(r.amount),
                style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: blue),
              ),
            ],
          ),
          pw.SizedBox(height: 4),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('Remaining balance', style: const pw.TextStyle(fontSize: 10, color: grey)),
              pw.Text(r.balanceAfter <= 0 ? 'Fully paid' : money(r.balanceAfter), style: const pw.TextStyle(fontSize: 10)),
            ],
          ),
          pw.Divider(color: PdfColors.grey400),
          pw.Spacer(),
          if ('${c['receipt_footer'] ?? ''}'.isNotEmpty)
            pw.Text('${c['receipt_footer']}', textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 10)),
          pw.SizedBox(height: 4),
          pw.Text(
            'This is a payment acknowledgement receipt.',
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 8, color: grey),
          ),
        ],
      ),
    ),
  );
  return doc.save();
}

class ReceiptPage extends StatefulWidget {
  final int paymentId;
  const ReceiptPage({super.key, required this.paymentId});

  @override
  State<ReceiptPage> createState() => _ReceiptPageState();
}

class _ReceiptPageState extends State<ReceiptPage> {
  late Future<ReceiptData> _data = ReceiptData.load(widget.paymentId);
  bool _sharing = false;

  Future<void> _share(ReceiptData r) async {
    setState(() => _sharing = true);
    try {
      final bytes = await buildReceiptPdf(r);
      await Printing.sharePdf(bytes: bytes, filename: 'receipt-${r.receiptNo}.pdf');
    } catch (e) {
      if (mounted) showMsg(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Receipt')),
      body: Loader<ReceiptData>(
        future: _data,
        onRetry: () => setState(() => _data = ReceiptData.load(widget.paymentId)),
        builder: (r) {
          final c = r.company;
          final cs = Theme.of(context).colorScheme;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${c['business_name'] ?? ''}',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      for (final s in [c['address'], c['phone'], '${c['tin'] ?? ''}'.isEmpty ? null : 'TIN: ${c['tin']}'])
                        if ('${s ?? ''}'.isNotEmpty)
                          Text(
                            '$s',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: cs.outline, fontSize: 12),
                          ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        color: cs.primary,
                        child: Text(
                          'PAYMENT RECEIPT',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: cs.onPrimary, fontWeight: FontWeight.bold, letterSpacing: 2),
                        ),
                      ),
                      const SizedBox(height: 10),
                      for (final (k, v) in r.lines)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 120,
                                child: Text(k, style: TextStyle(color: cs.outline)),
                              ),
                              Expanded(child: Text(v)),
                            ],
                          ),
                        ),
                      const Divider(height: 24),
                      Row(
                        children: [
                          const Expanded(
                            child: Text('AMOUNT PAID', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                          Text(
                            money(r.amount),
                            style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: cs.primary, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Text('Remaining balance', style: TextStyle(color: cs.outline)),
                          ),
                          Text(r.balanceAfter <= 0 ? 'Fully paid' : money(r.balanceAfter)),
                        ],
                      ),
                      if ('${c['receipt_footer'] ?? ''}'.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text('${c['receipt_footer']}', textAlign: TextAlign.center),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _sharing ? null : () => _share(r),
                icon: _sharing
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.share),
                label: const Padding(padding: EdgeInsets.all(12), child: Text('Share / save PDF')),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Admin: business name, address, etc. shown on receipts.
class BusinessSettingsPage extends StatefulWidget {
  const BusinessSettingsPage({super.key});

  @override
  State<BusinessSettingsPage> createState() => _BusinessSettingsPageState();
}

class _BusinessSettingsPageState extends State<BusinessSettingsPage> {
  static const _fields = [
    ('business_name', 'Business name', Icons.storefront),
    ('address', 'Address', Icons.place_outlined),
    ('phone', 'Contact number', Icons.phone),
    ('email', 'Email', Icons.email_outlined),
    ('tin', 'TIN (optional)', Icons.badge_outlined),
    ('receipt_footer', 'Message at the bottom of receipts', Icons.notes),
  ];
  final _ctrl = {for (final f in _fields) f.$1: TextEditingController()};
  late Future<void> _load = _fetch();
  bool _busy = false;

  Future<void> _fetch() async {
    final row = await db.from('company_settings').select().maybeSingle();
    if (row == null) {
      throw 'Business settings table not found. Run receipts_update.sql in the Supabase SQL Editor.';
    }
    for (final f in _fields) {
      _ctrl[f.$1]!.text = '${row[f.$1] ?? ''}';
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await db
          .from('company_settings')
          .update({for (final f in _fields) f.$1: _ctrl[f.$1]!.text.trim(), 'updated_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', 1);
      if (mounted) {
        showMsg(context, 'Saved');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showMsg(context, errorText(e), error: true);
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Business details')),
      body: Loader<void>(
        future: _load,
        onRetry: () => setState(() => _load = _fetch()),
        builder: (_) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('These details appear at the top of every receipt.'),
            const SizedBox(height: 16),
            for (final f in _fields) ...[
              TextField(
                controller: _ctrl[f.$1],
                maxLines: f.$1 == 'address' || f.$1 == 'receipt_footer' ? 2 : 1,
                decoration: InputDecoration(labelText: f.$2, prefixIcon: Icon(f.$3)),
              ),
              const SizedBox(height: 14),
            ],
            FilledButton(
              onPressed: _busy ? null : _save,
              child: const Padding(padding: EdgeInsets.all(12), child: Text('Save')),
            ),
          ],
        ),
      ),
    );
  }
}
