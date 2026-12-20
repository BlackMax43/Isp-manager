import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isp_manager/receipt_screens.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('builds a receipt PDF with partial payment balance', () async {
    final r = ReceiptData(
      {
        'id': 2,
        'receipt_no': 'R-000002',
        'amount': 500,
        'method': 'gcash',
        'reference': '1234567890',
        'paid_at': '2026-12-20T03:15:00Z',
        'bills': {
          'id': 1,
          'period_month': '2026-12-01',
          'amount': 1499,
          'payments': [
            {'id': 1, 'amount': 300, 'paid_at': '2026-12-10T01:00:00Z'},
            {'id': 2, 'amount': 500, 'paid_at': '2026-12-20T03:15:00Z'},
          ],
        },
        'customers': {
          'full_name': 'Juan Dela Cruz',
          'account_no': 'ACC-001001',
          'address': 'Purok 3, Sample Street',
          'plans': {'name': 'Standard', 'speed_mbps': 50},
        },
      },
      {
        'business_name': 'Sample Fiber Internet',
        'address': '123 Main St.',
        'phone': '0917 000 0000',
        'email': 'billing@example.com',
        'tin': '000-000-000-000',
        'receipt_footer': 'Thank you for your payment!',
      },
    );
    expect(r.balanceAfter, 699);
    final bytes = await buildReceiptPdf(r);
    expect(bytes.length, greaterThan(1000));
    File('/var/tmp/sample-receipt.pdf').writeAsBytesSync(bytes);
  });
}
