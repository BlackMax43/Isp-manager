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

import 'screenshots_test.dart' as phone;

const _adminItems = <NavItem>[
  (Icons.space_dashboard_outlined, Icons.space_dashboard_rounded, 'Home'),
  (Icons.people_alt_outlined, Icons.people_alt_rounded, 'Customers'),
  (Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Billing'),
  (Icons.support_agent_outlined, Icons.support_agent_rounded, 'Tickets'),
  (Icons.speed_outlined, Icons.speed_rounded, 'Plans'),
];

Widget _admin(int tab, Widget page) => AppShell(
  items: _adminItems,
  pages: [for (var i = 0; i < 5; i++) i == tab ? page : const SizedBox()],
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
