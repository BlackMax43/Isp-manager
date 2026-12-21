import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'common.dart';

/// Everything the admin dashboard shows.
class DashboardData {
  final String adminName;
  final Map<String, dynamic> stats;
  final List<(DateTime month, num total)> monthly; // last 6 months, oldest first
  final List<(String plan, int count)> planCounts;
  final List<Map<String, dynamic>> recentPayments;
  final int pendingPayments;
  DashboardData({
    this.pendingPayments = 0,
    required this.adminName,
    required this.stats,
    required this.monthly,
    required this.planCounts,
    required this.recentPayments,
  });

  num get thisMonth => monthly.isEmpty ? 0 : monthly.last.$2;
  num get lastMonth => monthly.length < 2 ? 0 : monthly[monthly.length - 2].$2;

  static Future<DashboardData> load() async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month - 5);
    final r = await Future.wait<dynamic>([
      db.rpc('dashboard_stats'),
      db.from('payments').select('amount, paid_at').gte('paid_at', start.toUtc().toIso8601String()),
      db.from('customers').select('status, plans(name)').neq('status', 'disconnected'),
      db
          .from('payments')
          .select('id, amount, method, paid_at, receipt_no, customers(full_name)')
          .order('paid_at', ascending: false)
          .limit(5),
      db.from('profiles').select('full_name').eq('id', db.auth.currentUser!.id).maybeSingle(),
      db.from('payment_reports').select('id').eq('status', 'pending').limit(100).then<List>((v) => v, onError: (_) => []),
    ]);
    final totals = <String, num>{};
    for (final p in (r[1] as List)) {
      final d = DateTime.parse(p['paid_at']).toLocal();
      final k = '${d.year}-${d.month}';
      totals[k] = (totals[k] ?? 0) + (num.tryParse('${p['amount']}') ?? 0);
    }
    final monthly = [
      for (var i = 0; i < 6; i++)
        (
          DateTime(start.year, start.month + i),
          totals['${DateTime(start.year, start.month + i).year}-${DateTime(start.year, start.month + i).month}'] ?? 0,
        ),
    ];
    final counts = <String, int>{};
    for (final c in (r[2] as List)) {
      final name = c['plans']?['name'] ?? 'No plan';
      counts[name] = (counts[name] ?? 0) + 1;
    }
    final planCounts = counts.entries.map((e) => (e.key, e.value)).toList()..sort((a, b) => b.$2.compareTo(a.$2));
    return DashboardData(
      adminName: '${(r[4] as Map?)?['full_name'] ?? ''}',
      stats: Map<String, dynamic>.from(r[0] as Map),
      monthly: monthly,
      planCounts: planCounts,
      recentPayments: (r[3] as List).cast<Map<String, dynamic>>(),
      pendingPayments: (r[5] as List).length,
    );
  }
}

String greeting() {
  final h = DateTime.now().hour;
  if (h < 12) return 'Good morning';
  if (h < 18) return 'Good afternoon';
  return 'Good evening';
}

final _compact = NumberFormat.compactCurrency(symbol: '₱', decimalDigits: 0);

/// Rounds the chart top up so 4 grid lines land on round numbers (e.g. 50K steps).
double _niceTop(double max) {
  if (max <= 0) return 1000;
  final rough = max * 1.02 / 4;
  final mag = math.pow(10, (math.log(rough) / math.ln10).floor()).toDouble();
  final step = [1, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10].map((m) => m * mag).firstWhere((s) => s >= rough);
  return step * 4;
}

/// The dashboard's look. Pure UI: gets its data and actions from outside.
class DashboardView extends StatelessWidget {
  final DashboardData data;
  final Widget? menu;
  final void Function(int tab) onOpenTab;
  final VoidCallback onAddCustomer;
  final VoidCallback onGenerateBills;
  final VoidCallback onNewPlan;
  final void Function(int paymentId) onOpenReceipt;
  const DashboardView({
    super.key,
    required this.data,
    required this.onOpenTab,
    required this.onAddCustomer,
    required this.onGenerateBills,
    required this.onNewPlan,
    required this.onOpenReceipt,
    this.menu,
  });

  @override
  Widget build(BuildContext context) {
    final s = data.stats;
    final cs = Theme.of(context).colorScheme;
    final change = data.lastMonth == 0 ? null : (data.thisMonth - data.lastMonth) / data.lastMonth * 100;
    final firstName = data.adminName.trim().split(' ').first;
    num n(String k) => num.tryParse('${s[k]}') ?? 0;
    final overdue = n('overdue_bills');
    final openTickets = n('open_tickets');
    final pending = data.pendingPayments;
    final showAlerts = overdue > 0 || openTickets > 0 || pending > 0;
    final title = Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(DateFormat('EEEE, d MMMM y').format(DateTime.now()), style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
              const SizedBox(height: 2),
              Text(
                firstName.isEmpty ? 'Overview' : '${greeting()}, $firstName',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -0.3),
              ),
            ],
          ),
        ),
        ?menu,
      ],
    );
    final hero = FadeIn(
      child: AppCard(
        gradient: Brand.gradient,
        onTap: () => onOpenTab(2),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Collected in ${DateFormat('MMMM').format(DateTime.now())}',
                        style: const TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                    ),
                    if (change != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(20)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(change >= 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded, color: Colors.white, size: 15),
                            const SizedBox(width: 4),
                            Text(
                              '${change >= 0 ? '+' : '−'}${change.abs().toStringAsFixed(0)}%',
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    money(n('collected_this_month')),
                    style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w700, letterSpacing: -0.8),
                  ),
                ),
              ],
            ),
            Column(
              children: [
                const SizedBox(height: 14),
                Container(height: 1, color: Colors.white.withValues(alpha: 0.18)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _HeroStat('Outstanding', money(n('unpaid_amount'))),
                    _HeroStat('Unpaid bills', '${s['unpaid_bills']}'),
                    _HeroStat('Overdue', '$overdue'),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
    final alerts = FadeIn(
      index: 1,
      child: AppCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            if (pending > 0) ...[
              _AlertRow(
                Icons.mark_email_read_outlined,
                Brand.green,
                '$pending ${pending == 1 ? 'payment' : 'payments'} to confirm',
                'Customers sent GCash / Maya reference numbers',
                () => onOpenTab(6),
              ),
              if (overdue > 0 || openTickets > 0) const Divider(indent: 52),
            ],
            if (overdue > 0)
              _AlertRow(
                Icons.warning_amber_rounded,
                Brand.rose,
                '$overdue overdue ${overdue == 1 ? 'bill' : 'bills'}',
                'Follow up to avoid losing revenue',
                () => onOpenTab(2),
              ),
            if (overdue > 0 && openTickets > 0) const Divider(indent: 52),
            if (openTickets > 0)
              _AlertRow(
                Icons.support_agent_rounded,
                Brand.amber,
                '$openTickets open support ${openTickets == 1 ? 'ticket' : 'tickets'}',
                'Customers waiting for a response',
                () => onOpenTab(3),
              ),
          ],
        ),
      ),
    );
    final kpis = FadeIn(
      index: 2,
      child: Row(
        children: [
          Expanded(
            child: _Kpi(
              'Active subscribers',
              '${n('active_customers')}',
              'of ${s['total_customers']} accounts',
              icon: Icons.people_alt_outlined,
              color: Brand.teal,
              onTap: () => onOpenTab(1),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _Kpi(
              'Open tickets',
              '$openTickets',
              openTickets == 0 ? 'No pending reports' : 'Pending response',
              icon: Icons.support_agent_outlined,
              color: Brand.amber,
              onTap: () => onOpenTab(3),
            ),
          ),
        ],
      ),
    );
    final quick = _QuickActions(
      onAddCustomer: onAddCustomer,
      onGenerateBills: onGenerateBills,
      onNewPlan: onNewPlan,
      onTickets: () => onOpenTab(3),
    );
    final chart = _RevenueChart(monthly: data.monthly);
    final plans = _PlanBreakdown(counts: data.planCounts);
    final payments = AppCard(
      padding: EdgeInsets.zero,
      child: data.recentPayments.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'No payments recorded yet',
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.outline),
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < data.recentPayments.length; i++) ...[
                  if (i > 0) const Divider(indent: 16, endIndent: 16),
                  _PaymentRow(p: data.recentPayments[i], onTap: () => onOpenReceipt(data.recentPayments[i]['id'] as int)),
                ],
              ],
            ),
    );
    final paymentsHeader = SectionHeader('Recent payments', action: 'View all', onAction: () => onOpenTab(2));
    final plansHeader = SectionHeader('Subscribers by plan', action: 'Plans', onAction: () => onOpenTab(4));

    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 860;
        final pad = EdgeInsets.fromLTRB(wide ? 28 : 16, MediaQuery.paddingOf(context).top + (wide ? 22 : 8), wide ? 28 : 16, 24);
        if (!wide) {
          return ListView(
            padding: pad,
            children: [
              title,
              const SizedBox(height: 16),
              hero,
              const SizedBox(height: 12),
              if (showAlerts) ...[alerts, const SizedBox(height: 12)],
              kpis,
              const SectionHeader('Quick actions'),
              quick,
              SectionHeader('Collections', action: 'Reports', onAction: () => onOpenTab(5)),
              chart,
              plansHeader,
              plans,
              paymentsHeader,
              payments,
            ],
          );
        }
        // PC: two-column grid
        return ListView(
          padding: pad,
          children: [
            title,
            const SizedBox(height: 20),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 3, child: hero),
                  const SizedBox(width: 16),
                  Expanded(
                    flex: 2,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        kpis,
                        if (showAlerts) ...[const SizedBox(height: 12), alerts],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SectionHeader('Quick actions'),
            quick,
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SectionHeader('Collections', action: 'Reports', onAction: () => onOpenTab(5)),
                      chart,
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  flex: 2,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [plansHeader, plans]),
                ),
              ],
            ),
            paymentsHeader,
            payments,
          ],
        );
      },
    );
  }
}

class _AlertRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title, sub;
  final VoidCallback onTap;
  const _AlertRow(this.icon, this.color, this.title, this.sub, this.onTap);

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      child: Row(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                Text(sub, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12.5)),
              ],
            ),
          ),
          Text(
            'Review',
            style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600, fontSize: 13),
          ),
          Icon(Icons.chevron_right_rounded, size: 20, color: Theme.of(context).colorScheme.primary),
        ],
      ),
    ),
  );
}

class _Kpi extends StatelessWidget {
  final String label, value, sub;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _Kpi(this.label, this.value, this.sub, {required this.icon, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconTile(icon, color, size: 34),
              const Spacer(),
              Icon(Icons.chevron_right_rounded, size: 20, color: cs.outline),
            ],
          ),
          const SizedBox(height: 12),
          Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.5, height: 1.1)),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: cs.outline, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  final String label, value;
  const _HeroStat(this.label, this.value);

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15),
          ),
        ),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
      ],
    ),
  );
}

class _PaymentRow extends StatelessWidget {
  final Map<String, dynamic> p;
  final VoidCallback onTap;
  const _PaymentRow({required this.p, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${p['customers']?['full_name'] ?? 'Customer'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [if (p['receipt_no'] != null) '${p['receipt_no']}', titleCase('${p['method']}'), fmtDate(p['paid_at'])].join(' · '),
                    style: TextStyle(color: cs.outline, fontSize: 12),
                  ),
                ],
              ),
            ),
            Text(money(p['amount']), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          ],
        ),
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  final VoidCallback onAddCustomer, onGenerateBills, onNewPlan, onTickets;
  const _QuickActions({required this.onAddCustomer, required this.onGenerateBills, required this.onNewPlan, required this.onTickets});

  @override
  Widget build(BuildContext context) {
    Widget action(IconData i, String label, VoidCallback onTap, [Color color = Brand.primary]) => Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            children: [
              IconTile(i, color, size: 46),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, height: 1.25),
              ),
            ],
          ),
        ),
      ),
    );
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        children: [
          action(Icons.person_add_alt_outlined, 'Add\ncustomer', onAddCustomer),
          action(Icons.request_quote_outlined, 'Generate\nbills', onGenerateBills, Brand.green),
          action(Icons.wifi_tethering_rounded, 'New\nplan', onNewPlan, Brand.violet),
          action(Icons.support_agent_outlined, 'Support\ntickets', onTickets, Brand.amber),
        ],
      ),
    );
  }
}

class _RevenueChart extends StatelessWidget {
  final List<(DateTime, num)> monthly;
  const _RevenueChart({required this.monthly});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final maxY = monthly.fold<num>(0, (m, e) => e.$2 > m ? e.$2 : m);
    final top = _niceTop(maxY.toDouble());
    final total = monthly.fold<num>(0, (s, e) => s + e.$2);
    final avg = monthly.isEmpty ? 0 : total / monthly.length;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Total, last 6 months', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5)),
                    Text(money(total), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('Monthly average', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5)),
                  Text(money(avg), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 180,
            child: BarChart(
              BarChartData(
                maxY: top,
                alignment: BarChartAlignment.spaceAround,
                borderData: FlBorderData(
                  show: true,
                  border: Border(bottom: BorderSide(color: cs.outlineVariant)),
                ),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: top / 4,
                  getDrawingHorizontalLine: (_) => FlLine(color: cs.outlineVariant.withValues(alpha: 0.7), strokeWidth: 1),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 40,
                      interval: top / 4,
                      getTitlesWidget: (v, meta) => v == meta.max
                          ? const SizedBox.shrink()
                          : Text(_compact.format(v), style: TextStyle(fontSize: 10, color: cs.outline)),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 24,
                      getTitlesWidget: (v, meta) {
                        final i = v.round();
                        if (i < 0 || i >= monthly.length) return const SizedBox.shrink();
                        return SideTitleWidget(
                          meta: meta,
                          child: Text(
                            DateFormat('MMM').format(monthly[i].$1),
                            style: TextStyle(
                              fontSize: 11,
                              color: i == monthly.length - 1 ? cs.onSurface : cs.outline,
                              fontWeight: i == monthly.length - 1 ? FontWeight.w600 : FontWeight.w400,
                            ),
                          ),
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
                  for (var i = 0; i < monthly.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: monthly[i].$2.toDouble(),
                          width: 22,
                          color: i == monthly.length - 1 ? cs.primary : cs.primary.withValues(alpha: 0.35),
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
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

class _PlanBreakdown extends StatelessWidget {
  final List<(String, int)> counts;
  const _PlanBreakdown({required this.counts});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final total = counts.fold<int>(0, (s, e) => s + e.$2);
    if (total == 0) {
      return AppCard(
        child: Text(
          'No subscribers yet',
          textAlign: TextAlign.center,
          style: TextStyle(color: cs.outline),
        ),
      );
    }
    return AppCard(
      child: Column(
        children: [
          for (var i = 0; i < counts.length && i < 6; i++)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 14),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          counts[i].$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
                        ),
                      ),
                      Text('${counts[i].$2}', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                      SizedBox(
                        width: 44,
                        child: Text(
                          '${(counts[i].$2 / total * 100).round()}%',
                          textAlign: TextAlign.right,
                          style: TextStyle(color: cs.outline, fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Meter(counts[i].$2 / total),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
