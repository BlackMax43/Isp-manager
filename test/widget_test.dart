import 'package:flutter_test/flutter_test.dart';
import 'package:isp_manager/common.dart';

void main() {
  test('titleCase formats status values', () {
    expect(titleCase('in_progress'), 'In Progress');
    expect(titleCase('no_connection'), 'No Connection');
  });

  test('billStatus marks unpaid past-due bills as overdue', () {
    expect(billStatus({'status': 'unpaid', 'due_date': '2000-01-15'}), 'overdue');
    expect(billStatus({'status': 'unpaid', 'due_date': '2999-01-15'}), 'unpaid');
    expect(billStatus({'status': 'paid', 'due_date': '2000-01-15'}), 'paid');
  });
}
