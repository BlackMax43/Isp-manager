import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import 'admin_screens.dart' show CustomerDetailPage;
import 'common.dart';

const expenseCategories = {
  'bandwidth': 'Bandwidth / upstream',
  'salaries': 'Salaries',
  'equipment': 'Equipment',
  'rent': 'Rent',
  'utilities': 'Electricity & utilities',
  'maintenance': 'Repairs & maintenance',
  'marketing': 'Marketing',
  'other': 'Other',
};

IconData expenseIcon(String? c) => switch (c) {
  'bandwidth' => Icons.cell_tower_rounded,
  'salaries' => Icons.badge_rounded,
  'equipment' => Icons.router_rounded,
  'rent' => Icons.store_rounded,
  'utilities' => Icons.bolt_rounded,
  'maintenance' => Icons.build_rounded,
  'marketing' => Icons.campaign_rounded,
  _ => Icons.receipt_rounded,
};

class MonthRow {
  final DateTime month;
  final num income, expenses;
  const MonthRow(this.month, this.income, this.expenses);
  num get profit => income - expenses;
}

/// Reports: profit & expenses, and a searchable customer list.
class ReportsPage extends StatelessWidget {
  const ReportsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Reports'),
          bottom: const TabBar(
            tabAlignment: TabAlignment.start,
            isScrollable: true,
            tabs: [
              Tab(icon: Icon(Icons.insights_rounded, size: 20), text: 'Profit & expenses'),
              Tab(icon: Icon(Icons.people_alt_rounded, size: 20), text: 'Customers'),
            ],
          ),
        ),
        body: const TabBarView(children: [ProfitTab(), CustomerReportTab()]),
      ),
    );
  }
}

/// Expenses and monthly income vs expenses.
class ProfitTab extends StatefulWidget {
  const ProfitTab({super.key});

  @override
  State<ProfitTab> createState() => _ProfitTabState();
}

class _ProfitTabState extends State<ProfitTab> with AutomaticKeepAliveClientMixin, LiveRefresh {
  @override
  Set<String> get liveTables => const {'expenses', 'payments', 'bills'};

  @override
  void onLiveChange() => _reload();

  @override
  bool get wantKeepAlive => true;

  late Future<(List<MonthRow>, List<Map<String, dynamic>>)> _data = _load();

  Future<(List<MonthRow>, List<Map<String, dynamic>>)> _load() async {
    final r = await Future.wait<dynamic>([
      db.rpc('profit_report', params: {'p_months': 12}),
      db.from('expenses').select().order('spent_on', ascending: false).order('id', ascending: false).limit(200),
    ]);
    final months = [
      for (final m in (r[0] as List))
        MonthRow(DateTime.parse('${m['month']}'), num.tryParse('${m['income']}') ?? 0, num.tryParse('${m['expenses']}') ?? 0),
    ];
    return (months, (r[1] as List).cast<Map<String, dynamic>>());
  }

  void _reload() => setState(() => _data = _load());

  Future<void> _addExpense([Map<String, dynamic>? e]) async {
    if (await expenseDialog(context, e)) _reload();
  }

  Future<void> _deleteExpense(Map e) async {
    if (!await confirm(context, 'Delete expense?', '${expenseCategories[e['category']]} · ${money(e['amount'])}')) return;
    try {
      await db.from('expenses').delete().eq('id', e['id']);
      _reload();
    } catch (err) {
      if (mounted) showMsg(context, errorText(err), error: true);
    }
  }

  Future<void> _export(List<MonthRow> months, List<Map<String, dynamic>> expenses) =>
      shareCsv(context, 'profit-report-${DateFormat('yyyy-MM-dd').format(DateTime.now())}.csv', [
        ['Month', 'Income', 'Expenses', 'Profit'],
        for (final m in months) [DateFormat('MMMM yyyy').format(m.month), m.income, m.expenses, m.profit],
        [],
        ['Date', 'Category', 'Description', 'Amount'],
        for (final e in expenses) [e['spent_on'], expenseCategories[e['category']] ?? e['category'], e['description'], e['amount']],
      ]);

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Loader<(List<MonthRow>, List<Map<String, dynamic>>)>(
      future: _data,
      onRetry: _reload,
      loading: const SkeletonList(),
      builder: (d) => ReportsView(
        months: d.$1,
        expenses: d.$2,
        onRefresh: _reload,
        onAddExpense: () => _addExpense(),
        onEditExpense: _addExpense,
        onDeleteExpense: _deleteExpense,
        onExport: () => _export(d.$1, d.$2),
      ),
    );
  }
}

/// Reports look (pure UI).
class ReportsView extends StatelessWidget {
  final List<MonthRow> months; // newest first
  final List<Map<String, dynamic>> expenses;
  final VoidCallback onRefresh, onAddExpense, onExport;
  final void Function(Map<String, dynamic>) onEditExpense, onDeleteExpense;
  const ReportsView({
    super.key,
    required this.months,
    required this.expenses,
    required this.onRefresh,
    required this.onAddExpense,
    required this.onEditExpense,
    required this.onDeleteExpense,
    required this.onExport,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final thisMonth = months.isEmpty ? MonthRow(DateTime(2000), 0, 0) : months.first;
    final year = months.fold<(num, num)>((0, 0), (s, m) => (s.$1 + m.income, s.$2 + m.expenses));
    final byCat = <String, num>{};
    final start = DateTime(DateTime.now().year, DateTime.now().month);
    for (final e in expenses.where((e) => !DateTime.parse('${e['spent_on']}').isBefore(start))) {
      byCat[e['category']] = (byCat[e['category']] ?? 0) + (num.tryParse('${e['amount']}') ?? 0);
    }
    final catTotal = byCat.values.fold<num>(0, (a, b) => a + b);

    Widget stat(String label, num v, Color color, {String? sub}) => Expanded(
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5)),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                money(v),
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: color),
              ),
            ),
            if (sub != null) Text(sub, style: TextStyle(color: cs.outline, fontSize: 11.5)),
          ],
        ),
      ),
    );

    final chart = _ProfitChart(months: months);
    final summary = [
      Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(onPressed: onExport, icon: const Icon(Icons.ios_share_rounded, size: 18), label: const Text('Export CSV')),
      ),
      Row(
        children: [
          stat('Income', thisMonth.income, Brand.green, sub: DateFormat('MMMM').format(DateTime.now())),
          const SizedBox(width: 10),
          stat('Expenses', thisMonth.expenses, Brand.rose, sub: 'This month'),
          const SizedBox(width: 10),
          stat('Profit', thisMonth.profit, thisMonth.profit >= 0 ? Brand.primary : Brand.rose, sub: 'This month'),
        ],
      ),
      const SectionHeader('Income vs expenses'),
      chart,
      const SizedBox(height: 10),
      AppCard(
        child: Row(
          children: [
            const Icon(Icons.calendar_month_rounded, color: Brand.slate),
            const SizedBox(width: 12),
            Expanded(
              child: Text('Last 12 months', style: TextStyle(color: cs.onSurfaceVariant)),
            ),
            Text(
              'Profit ${money(year.$1 - year.$2)}',
              style: TextStyle(fontWeight: FontWeight.w700, color: year.$1 - year.$2 >= 0 ? Brand.green : Brand.rose),
            ),
          ],
        ),
      ),
      if (byCat.isNotEmpty) ...[
        const SectionHeader('Spending this month'),
        AppCard(
          child: Column(
            children: [
              for (final e in (byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))) ...[
                Row(
                  children: [
                    Icon(expenseIcon(e.key), size: 18, color: cs.onSurfaceVariant),
                    const SizedBox(width: 10),
                    Expanded(child: Text(expenseCategories[e.key] ?? e.key)),
                    Text(money(e.value), style: const TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
                const SizedBox(height: 6),
                Meter(catTotal == 0 ? 0 : (e.value / catTotal).toDouble(), color: Brand.rose),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      ],
    ];

    final expenseList = [
      SectionHeader('Expenses', action: 'Add', onAction: onAddExpense),
      AppCard(
        padding: EdgeInsets.zero,
        child: expenses.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No expenses yet. Add your bandwidth bill, salaries, equipment and other costs to see your real profit.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: cs.outline),
                ),
              )
            : Column(
                children: [
                  for (var i = 0; i < expenses.length; i++) ...[
                    if (i > 0) const Divider(indent: 60, endIndent: 16),
                    ListTile(
                      leading: IconTile(expenseIcon(expenses[i]['category']), Brand.rose, size: 36),
                      title: Text(
                        '${expenses[i]['description']}'.isEmpty
                            ? expenseCategories[expenses[i]['category']] ?? ''
                            : '${expenses[i]['description']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text('${expenseCategories[expenses[i]['category']]} · ${fmtDate(expenses[i]['spent_on'])}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('−${money(expenses[i]['amount'])}', style: const TextStyle(fontWeight: FontWeight.w600)),
                          PopupMenuButton<String>(
                            onSelected: (v) => v == 'edit' ? onEditExpense(expenses[i]) : onDeleteExpense(expenses[i]),
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'edit', child: Text('Edit')),
                              PopupMenuItem(value: 'delete', child: Text('Delete')),
                            ],
                          ),
                        ],
                      ),
                      onTap: () => onEditExpense(expenses[i]),
                    ),
                  ],
                ],
              ),
      ),
    ];

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'addExpense',
        onPressed: onAddExpense,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add expense'),
      ),
      body: RefreshIndicator(
        onRefresh: () async => onRefresh(),
        child: LayoutBuilder(
          builder: (context, box) {
            if (box.maxWidth < 860) {
              return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [...summary, ...expenseList]);
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 100),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: summary),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      flex: 2,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const SizedBox(height: 0), ...expenseList]),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ProfitChart extends StatelessWidget {
  final List<MonthRow> months; // newest first; chart shows oldest→newest
  const _ProfitChart({required this.months});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final data = months.take(6).toList().reversed.toList();
    final top = data.fold<double>(0, (m, r) => [m, r.income.toDouble(), r.expenses.toDouble()].reduce((a, b) => a > b ? a : b));
    final maxY = top <= 0 ? 1000.0 : top * 1.2;
    final compact = NumberFormat.compactCurrency(locale: 'en_PH', symbol: '₱', decimalDigits: 0);
    Widget legend(Color c, String t) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 6),
        Text(t, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
      ],
    );
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [legend(Brand.green, 'Income'), const SizedBox(width: 16), legend(Brand.rose, 'Expenses')]),
          const SizedBox(height: 14),
          SizedBox(
            height: 190,
            child: BarChart(
              BarChartData(
                maxY: maxY,
                alignment: BarChartAlignment.spaceAround,
                borderData: FlBorderData(
                  show: true,
                  border: Border(bottom: BorderSide(color: cs.outlineVariant)),
                ),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: maxY / 4,
                  getDrawingHorizontalLine: (_) => FlLine(color: cs.outlineVariant.withValues(alpha: 0.7), strokeWidth: 1),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 42,
                      interval: maxY / 4,
                      getTitlesWidget: (v, meta) => v == meta.max
                          ? const SizedBox.shrink()
                          : Text(compact.format(v), style: TextStyle(fontSize: 10, color: cs.outline)),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 24,
                      getTitlesWidget: (v, meta) {
                        final i = v.round();
                        if (i < 0 || i >= data.length) return const SizedBox.shrink();
                        return SideTitleWidget(
                          meta: meta,
                          child: Text(DateFormat('MMM').format(data[i].month), style: TextStyle(fontSize: 11, color: cs.outline)),
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => const Color(0xFF1F2937),
                    getTooltipItem: (g, _, r, _) =>
                        BarTooltipItem(money(r.toY), const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12)),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < data.length; i++)
                    BarChartGroupData(
                      x: i,
                      barsSpace: 4,
                      barRods: [
                        BarChartRodData(
                          toY: data[i].income.toDouble(),
                          width: 12,
                          color: Brand.green,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                        ),
                        BarChartRodData(
                          toY: data[i].expenses.toDouble(),
                          width: 12,
                          color: Brand.rose,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Add or edit an expense. Returns true when saved.
Future<bool> expenseDialog(BuildContext context, [Map<String, dynamic>? e]) async {
  final form = GlobalKey<FormState>();
  var category = '${e?['category'] ?? 'bandwidth'}';
  final amount = TextEditingController(text: e == null ? '' : '${e['amount']}');
  final desc = TextEditingController(text: e?['description'] ?? '');
  var date = e == null ? DateTime.now() : DateTime.parse('${e['spent_on']}');
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setS) => AlertDialog(
        title: Text(e == null ? 'Add expense' : 'Edit expense'),
        content: SizedBox(
          width: 420,
          child: Form(
            key: form,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: [
                      for (final c in expenseCategories.entries)
                        DropdownMenuItem(
                          value: c.key,
                          child: Row(children: [Icon(expenseIcon(c.key), size: 18), const SizedBox(width: 10), Text(c.value)]),
                        ),
                    ],
                    onChanged: (v) => setS(() => category = v!),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: amount,
                    autofocus: e == null,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                    decoration: const InputDecoration(labelText: 'Amount', prefixText: '₱ '),
                    validator: (v) {
                      final n = num.tryParse(v ?? '');
                      return n == null || n <= 0 ? 'Enter an amount' : null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: desc,
                    maxLength: 200,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: 'Description (optional)', hintText: 'e.g. PLDT 1 Gbps line, December'),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_rounded),
                    title: const Text('Date'),
                    subtitle: Text(fmtDate(date.toIso8601String())),
                    trailing: const Icon(Icons.edit_calendar_rounded),
                    onTap: () async {
                      final p = await showDatePicker(context: d, initialDate: date, firstDate: DateTime(2020), lastDate: DateTime.now());
                      if (p != null) setS(() => date = p);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(d, true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (ok != true) return false;
  final data = {'category': category, 'amount': num.parse(amount.text), 'description': desc.text.trim(), 'spent_on': isoDate(date)};
  try {
    if (e == null) {
      await db.from('expenses').insert(data);
    } else {
      await db.from('expenses').update(data).eq('id', e['id']);
    }
    if (context.mounted) showMsg(context, 'Expense saved');
    return true;
  } catch (err) {
    if (context.mounted) showMsg(context, errorText(err), error: true);
    return false;
  }
}

/// Builds a CSV file (Excel-friendly) and opens the share / save sheet.
Future<void> shareCsv(BuildContext context, String name, List<List<Object?>> rows) async {
  String cell(Object? v) {
    final s = '${v ?? ''}';
    // Quote, and stop spreadsheet formulas from running (CSV injection).
    final safe = RegExp(r'^[=+\-@\t\r]').hasMatch(s) ? "'$s" : s;
    return '"${safe.replaceAll('"', '""')}"';
  }

  final text = rows.map((r) => r.map(cell).join(',')).join('\r\n');
  final bytes = Uint8List.fromList(utf8.encode('\uFEFF$text'));
  try {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'text/csv', name: name)],
        fileNameOverrides: [name],
        subject: name,
      ),
    );
  } catch (e) {
    if (context.mounted) showMsg(context, errorText(e), error: true);
  }
}

class CustomerBalance {
  final Map<String, dynamic> customer;
  final num balance;
  final int unpaidBills;
  final bool overdue;
  const CustomerBalance(this.customer, this.balance, this.unpaidBills, this.overdue);
}

/// Every customer with plan, status and what they still owe. Searchable and exportable.
class CustomerReportTab extends StatefulWidget {
  const CustomerReportTab({super.key});

  @override
  State<CustomerReportTab> createState() => _CustomerReportTabState();
}

class _CustomerReportTabState extends State<CustomerReportTab> with AutomaticKeepAliveClientMixin, LiveRefresh {
  @override
  Set<String> get liveTables => const {'customers', 'plans', 'bills', 'payments'};

  @override
  void onLiveChange() => _reload();

  @override
  bool get wantKeepAlive => true;

  late Future<List<CustomerBalance>> _data = _load();
  final _search = TextEditingController();
  String _filter = 'all';

  Future<List<CustomerBalance>> _load() async {
    final rows =
        (await db
                .from('customers')
                .select(
                  'id, account_no, full_name, phone, email, address, status, plans(name, speed_mbps, price), '
                  'bills(amount, due_date, status, payments(amount))',
                )
                .order('full_name')
                .limit(2000))
            .cast<Map<String, dynamic>>();
    return [
      for (final c in rows)
        () {
          final unpaid = ((c['bills'] as List?) ?? []).cast<Map<String, dynamic>>().where((b) => b['status'] == 'unpaid').toList();
          final bal = unpaid.fold<num>(0, (s, b) {
            final paid = ((b['payments'] as List?) ?? []).fold<num>(0, (x, p) => x + (num.tryParse('${p['amount']}') ?? 0));
            return s + (num.tryParse('${b['amount']}') ?? 0) - paid;
          });
          return CustomerBalance(c, bal, unpaid.length, unpaid.any((b) => billStatus(b) == 'overdue'));
        }(),
    ];
  }

  void _reload() => setState(() => _data = _load());

  List<CustomerBalance> _visible(List<CustomerBalance> all) {
    final q = _search.text.trim().toLowerCase();
    return all.where((r) {
      final c = r.customer;
      if (_filter == 'owing' && r.balance <= 0) return false;
      if (_filter == 'overdue' && !r.overdue) return false;
      if (_filter == 'suspended' && c['status'] != 'suspended') return false;
      if (q.isEmpty) return true;
      return [
        c['full_name'],
        c['account_no'],
        c['phone'],
        c['email'],
        c['address'],
        c['plans']?['name'],
      ].any((v) => '${v ?? ''}'.toLowerCase().contains(q));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Loader<List<CustomerBalance>>(
      future: _data,
      onRetry: _reload,
      loading: const SkeletonList(),
      builder: (all) {
        final rows = _visible(all);
        return CustomerReportView(
          rows: rows,
          total: all.length,
          search: _search,
          filter: _filter,
          onSearch: () => setState(() {}),
          onFilter: (f) => setState(() => _filter = f),
          onRefresh: _reload,
          onOpen: (c) async {
            await Navigator.push(context, pageRoute((_) => CustomerDetailPage(customerId: c['id'] as int)));
            _reload();
          },
          onExport: () => shareCsv(context, 'customers-${DateFormat('yyyy-MM-dd').format(DateTime.now())}.csv', [
            ['Account no.', 'Name', 'Phone', 'Email', 'Address', 'Plan', 'Monthly fee', 'Status', 'Unpaid bills', 'Balance'],
            for (final r in rows)
              [
                r.customer['account_no'],
                r.customer['full_name'],
                r.customer['phone'],
                r.customer['email'],
                r.customer['address'],
                r.customer['plans']?['name'] ?? '',
                r.customer['plans']?['price'] ?? '',
                r.customer['status'],
                r.unpaidBills,
                r.balance,
              ],
          ]),
        );
      },
    );
  }
}

/// Customer report look (pure UI).
class CustomerReportView extends StatelessWidget {
  final List<CustomerBalance> rows;
  final int total;
  final TextEditingController search;
  final String filter;
  final VoidCallback onSearch, onRefresh, onExport;
  final ValueChanged<String> onFilter;
  final void Function(Map<String, dynamic>) onOpen;
  const CustomerReportView({
    super.key,
    required this.rows,
    required this.total,
    required this.search,
    required this.filter,
    required this.onSearch,
    required this.onFilter,
    required this.onRefresh,
    required this.onOpen,
    required this.onExport,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final owed = rows.fold<num>(0, (s, r) => s + (r.balance > 0 ? r.balance : 0));
    final owing = rows.where((r) => r.balance > 0).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: SearchBar(
                  controller: search,
                  hintText: 'Search name, account no., phone, address, plan…',
                  leading: const Icon(Icons.search_rounded),
                  trailing: [
                    if (search.text.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          search.clear();
                          onSearch();
                        },
                      ),
                  ],
                  onChanged: (_) => onSearch(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(tooltip: 'Export CSV', onPressed: onExport, icon: const Icon(Icons.ios_share_rounded)),
            ],
          ),
        ),
        FilterPills(
          values: const ['all', 'owing', 'overdue', 'suspended'],
          selected: filter,
          label: (s) => switch (s) {
            'owing' => 'With balance',
            'overdue' => 'Overdue',
            'suspended' => 'Suspended',
            _ => 'All',
          },
          onSelected: onFilter,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${rows.length} of $total customers · $owing with balance',
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                ),
              ),
              Text('Owed ', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
              Text(
                money(owed),
                style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.rose),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async => onRefresh(),
            child: rows.isEmpty
                ? const EmptyView(Icons.person_search_rounded, 'No customers match', sub: 'Try a different search or filter.')
                : LayoutBuilder(
                    builder: (context, box) {
                      final wide = box.maxWidth >= 760;
                      return ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        itemCount: rows.length + (wide ? 1 : 0),
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (_, i) {
                          if (wide && i == 0) return _TableHeader();
                          final r = rows[wide ? i - 1 : i];
                          return _CustomerRow(r: r, wide: wide, onTap: () => onOpen(r.customer));
                        },
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

class _TableHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final st = TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.outline, letterSpacing: 0.3);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 2),
      child: Row(
        children: [
          Expanded(flex: 4, child: Text('CUSTOMER', style: st)),
          Expanded(flex: 3, child: Text('PLAN', style: st)),
          Expanded(flex: 2, child: Text('STATUS', style: st)),
          Expanded(
            flex: 2,
            child: Text('BALANCE', style: st, textAlign: TextAlign.right),
          ),
        ],
      ),
    );
  }
}

class _CustomerRow extends StatelessWidget {
  final CustomerBalance r;
  final bool wide;
  final VoidCallback onTap;
  const _CustomerRow({required this.r, required this.wide, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = r.customer;
    final cs = Theme.of(context).colorScheme;
    final plan = c['plans'];
    final balance = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          r.balance > 0 ? money(r.balance) : 'Paid up',
          style: TextStyle(fontWeight: FontWeight.w700, color: r.balance > 0 ? (r.overdue ? Brand.rose : cs.onSurface) : Brand.green),
        ),
        if (r.unpaidBills > 0)
          Text(
            '${r.unpaidBills} unpaid${r.overdue ? ' · overdue' : ''}',
            style: TextStyle(fontSize: 11.5, color: r.overdue ? Brand.rose : cs.outline),
          ),
      ],
    );
    final who = Row(
      children: [
        InitialsAvatar('${c['full_name'] ?? ''}', size: 36),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${c['full_name'] ?? ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(
                wide ? '${c['account_no']} · ${c['phone'] ?? ''}' : '${c['account_no']} · ${plan?['name'] ?? 'No plan'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
              ),
            ],
          ),
        ),
      ],
    );
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: wide
          ? Row(
              children: [
                Expanded(flex: 4, child: who),
                Expanded(
                  flex: 3,
                  child: Text(
                    plan == null ? 'No plan' : '${plan['name']} · ${plan['speed_mbps']} Mbps',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Align(alignment: Alignment.centerLeft, child: StatusChip('${c['status']}')),
                ),
                Expanded(flex: 2, child: balance),
              ],
            )
          : Row(
              children: [
                Expanded(child: who),
                const SizedBox(width: 8),
                balance,
              ],
            ),
    );
  }
}
