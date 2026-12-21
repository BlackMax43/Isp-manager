// PC-sized previews of the main screens.
// Run: flutter test test/desktop_screens_test.dart --update-goldens
@Tags(['screenshots'])
library;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isp_manager/admin_screens.dart';
import 'package:isp_manager/common.dart';
import 'package:isp_manager/customer_screens.dart';
import 'package:isp_manager/dashboard_screen.dart';
import 'package:isp_manager/settings_screens.dart';
import 'package:isp_manager/reports_screen.dart';
import 'package:isp_manager/payment_reports.dart';

import 'screenshots_test.dart' as phone;

const _adminItems = <NavItem>[
  (Icons.space_dashboard_outlined, Icons.space_dashboard_rounded, 'Home'),
  (Icons.people_alt_outlined, Icons.people_alt_rounded, 'Customers'),
  (Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Billing'),
  (Icons.support_agent_outlined, Icons.support_agent_rounded, 'Tickets'),
  (Icons.speed_outlined, Icons.speed_rounded, 'Plans'),
];

final _months = [
  for (var i = 0; i < 12; i++)
    MonthRow(
      DateTime(2026, 12 - i),
      [184250, 171800, 160400, 151200, 139900, 135600][i % 6],
      [96500, 88200, 91000, 79500, 84000, 77200][i % 6],
    ),
];
final _expenses = <Map<String, dynamic>>[
  {'id': 1, 'spent_on': '2026-12-05', 'category': 'bandwidth', 'description': 'PLDT 1 Gbps line', 'amount': 45000},
  {'id': 2, 'spent_on': '2026-12-15', 'category': 'salaries', 'description': '2 technicians, 1 cashier', 'amount': 38000},
  {'id': 3, 'spent_on': '2026-12-10', 'category': 'equipment', 'description': '20× ONU modems', 'amount': 9000},
  {'id': 4, 'spent_on': '2026-12-02', 'category': 'utilities', 'description': 'Davao Light', 'amount': 4500},
];

Widget _admin(int tab, Widget page) => AppShell(
  items: _adminItems,
  extraItems: const [
    (Icons.insights_outlined, Icons.insights_rounded, 'Reports'),
    (Icons.mark_email_read_outlined, Icons.mark_email_read_rounded, 'Payments to confirm'),
    (Icons.campaign_outlined, Icons.campaign_rounded, 'Announcements'),
  ],
  settingsPage: const SizedBox(),
  pages: [for (var i = 0; i < 8; i++) i == tab ? page : const SizedBox()],
  selected: tab,
  onTap: (_) {},
  roleLabel: 'Administrator',
  accountEmail: 'owner@myisp.ph',
  onOpenSettings: () {},
);

final desktopScreens = <String, Widget Function()>{
  'desk_dashboard': () => _admin(
    0,
    DashboardView(
      data: phone.dashboard,
      onOpenTab: (_) {},
      onAddCustomer: () {},
      onGenerateBills: () {},
      onNewPlan: () {},
      onOpenReceipt: (_) {},
    ),
  ),
  'desk_customers': () => _admin(
    1,
    Scaffold(
      appBar: AppBar(
        title: const Text('Customers', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {},
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Add customer'),
      ),
      body: Row(
        children: [
          SizedBox(
            width: 380,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: SearchBar(hintText: 'Name, account no., phone, address…', leading: Icon(Icons.search_rounded)),
                ),
                FilterPills(values: const ['all', 'active', 'suspended'], selected: 'all', label: titleCase, onSelected: (_) {}),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                    children: [
                      for (final c in phone.customers)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: CustomerCard(customer: c, selected: c['id'] == 1, onTap: () {}),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: CustomerDetailView(
              customer: phone.juan,
              bills: phone.juanBills,
              tickets: phone.juanTickets,
              showBack: false,
              onRefresh: () {},
              onEdit: () {},
              onNewTicket: () {},
              onCall: () {},
              onText: () {},
            ),
          ),
        ],
      ),
    ),
  ),
  'desk_plans': () => _admin(
    4,
    Scaffold(
      appBar: AppBar(
        title: const Text('Plans', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
      ),
      body: ResponsiveGrid(
        itemCount: phone.plans.length,
        itemBuilder: (_, i) => PlanCard(plan: phone.plans[i], index: i, popular: i == 1),
      ),
    ),
  ),
  'desk_reports': () => _admin(
    5,
    DefaultTabController(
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
        body: ReportsView(
          months: _months,
          expenses: _expenses,
          onRefresh: () {},
          onAddExpense: () {},
          onEditExpense: (_) {},
          onDeleteExpense: (_) {},
          onExport: () {},
        ),
      ),
    ),
  ),
  'desk_customer_report': () => _admin(
    5,
    Scaffold(
      appBar: AppBar(title: const Text('Reports')),
      body: CustomerReportView(
        rows: [
          for (final (i, c) in phone.customers.indexed)
            CustomerBalance({...c, 'phone': '0917 555 01${i}2'}, [999, 0, 2998, 0, 1499, 1999][i], [1, 0, 2, 0, 1, 1][i], i == 2),
        ],
        total: 148,
        search: TextEditingController(),
        filter: 'all',
        onSearch: () {},
        onFilter: (_) {},
        onRefresh: () {},
        onOpen: (_) {},
        onExport: () {},
      ),
    ),
  ),
  'desk_payments_confirm': () => _admin(
    6,
    Scaffold(
      appBar: AppBar(title: const Text('Payments to confirm')),
      body: ResponsiveGrid(
        minItemWidth: 420,
        itemCount: 3,
        itemBuilder: (_, i) => PaymentReportCard(
          report: {
            'customers': {
              'full_name': ['Maria Santos', 'Ana Lim', 'Liza Mendoza'][i],
              'account_no': 'ACC-00100${i + 2}',
            },
            'bills': {'period_month': '2026-12-01'},
            'method': ['gcash', 'maya', 'bank_transfer'][i],
            'reference': ['1029 384 756', 'MY8823410', 'BDO-55210'][i],
            'amount': [1999, 2999, 1499][i],
            'paid_on': '2026-12-19',
            'created_at': '2026-12-19T09:12:00Z',
            'status': 'pending',
            'note': i == 0 ? 'Sent from my sister\'s GCash' : '',
          },
          onApprove: () {},
          onReject: () {},
        ),
      ),
    ),
  ),
  'desk_customer_home': () => AppShell(
    items: const [
      (Icons.home_outlined, Icons.home, 'Home'),
      (Icons.receipt_long_outlined, Icons.receipt_long, 'Bills'),
      (Icons.support_agent_outlined, Icons.support_agent, 'Support'),
    ],
    pages: [
      Scaffold(
        body: CustomerHomeView(
          customer: phone.juan,
          unpaidBills: [phone.juanBills.first],
          onOpenBills: () {},
          onOpenSupport: () {},
          onReport: () {},
        ),
      ),
      const SizedBox(),
      const SizedBox(),
    ],
    selected: 0,
    onTap: (_) {},
    roleLabel: 'Subscriber',
    contentMaxWidth: 880,
    accountEmail: 'juan@gmail.com',
    onOpenSettings: () {},
  ),
  'desk_settings': () => PageFrame(
    child: Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SettingsView(
        name: 'Paolo Admin',
        email: 'owner@myisp.ph',
        isAdmin: true,
        host: 'abcdefgh.supabase.co',
        onEditName: (_) {},
        onChangePassword: () {},
        onChangeProject: () {},
        onSignOut: () {},
      ),
    ),
  ),
};

void main() {
  setUpAll(phone.loadFonts);
  for (final dark in [false, true]) {
    for (final e in desktopScreens.entries) {
      if (dark && e.key != 'desk_dashboard' && e.key != 'desk_customers') continue;
      testWidgets('desktop ${e.key}${dark ? '_dark' : ''}', (tester) async {
        debugDisableShadows = false;
        addTearDown(() => debugDisableShadows = true);
        const size = Size(1366, 800);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.light),
            darkTheme: buildTheme(Brightness.dark),
            themeMode: dark ? ThemeMode.dark : ThemeMode.light,
            home: e.value(),
          ),
        );
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(seconds: 1));
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('screenshots/${e.key}${dark ? '_dark' : ''}.png'));
      });
    }
  }
}
