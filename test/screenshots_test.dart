// Renders the main screens with sample data so the design can be reviewed.
// Run: flutter test test/screenshots_test.dart --update-goldens --tags screenshots
@Tags(['screenshots'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isp_manager/admin_screens.dart';
import 'package:isp_manager/auth_screens.dart';
import 'package:isp_manager/common.dart';
import 'package:isp_manager/customer_screens.dart';
import 'package:isp_manager/dashboard_screen.dart';
import 'package:isp_manager/settings_screens.dart';

Future<void> loadFonts() async {
  Future<ByteData> asset(String p) => rootBundle.load(p);
  final poppins = FontLoader('Inter');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    poppins.addFont(asset('assets/fonts/Inter-$w.ttf'));
  }
  await poppins.load();
  final noto = FontLoader('NotoSans')
    ..addFont(asset('assets/fonts/NotoSans-Regular.ttf'))
    ..addFont(asset('assets/fonts/NotoSans-Bold.ttf'));
  await noto.load();
  final sdk = Platform.environment['FLUTTER_ROOT'] ?? '/home/user/sdk/flutter';
  final icons = FontLoader('MaterialIcons')
    ..addFont(
      Future.value(ByteData.sublistView(File('$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf').readAsBytesSync())),
    );
  await icons.load();
}

final _now = DateTime.now();
String _d(int daysAgo) => _now.subtract(Duration(days: daysAgo)).toIso8601String();
String _month(int ago) => isoDate(DateTime(_now.year, _now.month - ago));

final customers = <Map<String, dynamic>>[
  {
    'id': 1,
    'full_name': 'Juan Dela Cruz',
    'account_no': 'ACC-001001',
    'status': 'active',
    'plans': {'name': 'Standard', 'speed_mbps': 50},
  },
  {
    'id': 2,
    'full_name': 'Maria Santos',
    'account_no': 'ACC-001002',
    'status': 'active',
    'plans': {'name': 'Premium', 'speed_mbps': 100},
  },
  {
    'id': 3,
    'full_name': 'Jose Rizal Reyes',
    'account_no': 'ACC-001003',
    'status': 'suspended',
    'plans': {'name': 'Basic', 'speed_mbps': 25},
  },
  {
    'id': 4,
    'full_name': 'Ana Lim',
    'account_no': 'ACC-001004',
    'status': 'active',
    'plans': {'name': 'Ultra', 'speed_mbps': 300},
  },
  {'id': 5, 'full_name': 'Pedro Garcia', 'account_no': 'ACC-001005', 'status': 'disconnected', 'plans': null},
  {
    'id': 6,
    'full_name': 'Liza Mendoza',
    'account_no': 'ACC-001006',
    'status': 'active',
    'plans': {'name': 'Standard', 'speed_mbps': 50},
  },
];

final dashboard = DashboardData(
  adminName: 'Paolo Admin',
  stats: {
    'total_customers': 148,
    'active_customers': 132,
    'unpaid_bills': 37,
    'overdue_bills': 9,
    'unpaid_amount': 58463,
    'collected_this_month': 184250,
    'open_tickets': 6,
  },
  monthly: [
    for (var i = 5; i >= 0; i--) (DateTime(_now.year, _now.month - i), [121000, 138500, 142300, 151900, 167400, 184250][5 - i]),
  ],
  planCounts: [('Standard', 61), ('Premium', 38), ('Basic', 29), ('Ultra', 12)],
  recentPayments: [
    {
      'id': 1,
      'amount': 1499,
      'method': 'gcash',
      'paid_at': _d(0),
      'customers': {'full_name': 'Juan Dela Cruz'},
    },
    {
      'id': 2,
      'amount': 1999,
      'method': 'cash',
      'paid_at': _d(0),
      'customers': {'full_name': 'Maria Santos'},
    },
    {
      'id': 3,
      'amount': 2999,
      'method': 'bank_transfer',
      'paid_at': _d(1),
      'customers': {'full_name': 'Ana Lim'},
    },
  ],
);

final juan = {
  'id': 1,
  'full_name': 'Juan Dela Cruz',
  'account_no': 'ACC-001001',
  'status': 'active',
  'phone': '0917 123 4567',
  'email': 'juan@example.com',
  'address': 'Purok 3, Sample Street, Davao',
  'install_date': '2025-03-14',
  'user_id': 'x',
  'plans': {'name': 'Standard', 'speed_mbps': 50, 'price': 1499},
};

final juanBills = <Map<String, dynamic>>[
  {
    'id': 3,
    'customer_id': 1,
    'period_month': _month(0),
    'amount': 1499,
    'due_date': isoDate(_now.add(const Duration(days: 6))),
    'status': 'unpaid',
    'payments': [
      {'amount': 500},
    ],
  },
  {
    'id': 2,
    'customer_id': 1,
    'period_month': _month(1),
    'amount': 1499,
    'due_date': isoDate(_now.subtract(const Duration(days: 20))),
    'status': 'paid',
    'payments': [
      {'amount': 1499},
    ],
  },
  {
    'id': 1,
    'customer_id': 1,
    'period_month': _month(2),
    'amount': 1499,
    'due_date': isoDate(_now.subtract(const Duration(days: 50))),
    'status': 'paid',
    'payments': [
      {'amount': 1499},
    ],
  },
];

final juanTickets = <Map<String, dynamic>>[
  {
    'id': 12,
    'subject': 'Slow internet at night',
    'category': 'slow_speed',
    'priority': 'high',
    'status': 'in_progress',
    'created_at': _d(2),
  },
];

final plans = <Map<String, dynamic>>[
  {
    'id': 1,
    'name': 'Basic',
    'speed_mbps': 25,
    'price': 999,
    'description': 'Good for browsing and social media',
    'is_active': true,
    'customers': [
      {'count': 29},
    ],
  },
  {
    'id': 2,
    'name': 'Standard',
    'speed_mbps': 50,
    'price': 1499,
    'description': 'HD streaming for a small family',
    'is_active': true,
    'customers': [
      {'count': 61},
    ],
  },
  {
    'id': 3,
    'name': 'Premium',
    'speed_mbps': 100,
    'price': 1999,
    'description': 'Gaming, 4K streaming and work from home',
    'is_active': true,
    'customers': [
      {'count': 38},
    ],
  },
  {
    'id': 4,
    'name': 'Ultra',
    'speed_mbps': 300,
    'price': 2999,
    'description': 'For heavy users and small offices',
    'is_active': true,
    'customers': [
      {'count': 12},
    ],
  },
];

Widget _nav(int selected, {bool customer = false}) => GlassNavBar(
  selected: selected,
  onTap: (_) {},
  items: customer
      ? const [
          (Icons.home_outlined, Icons.home_rounded, 'Home'),
          (Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Bills'),
          (Icons.support_agent_outlined, Icons.support_agent_rounded, 'Support'),
        ]
      : const [
          (Icons.space_dashboard_outlined, Icons.space_dashboard_rounded, 'Home'),
          (Icons.people_alt_outlined, Icons.people_alt_rounded, 'Customers'),
          (Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Billing'),
          (Icons.support_agent_outlined, Icons.support_agent_rounded, 'Tickets'),
          (Icons.speed_outlined, Icons.speed_rounded, 'Plans'),
        ],
);

Widget _avatarMenu() => const Padding(padding: EdgeInsets.only(right: 4), child: InitialsAvatar('Paolo Admin', size: 38));

Widget _listPage(String title, String sub, int tab, Widget body, {Widget? fab}) => Scaffold(
  appBar: AppBar(
    title: Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.2)),
    actions: [_avatarMenu(), const SizedBox(width: 12)],
  ),
  floatingActionButton: fab,
  body: body,
  bottomNavigationBar: _nav(tab),
);

final screens = <String, Widget Function()>{
  'login': () => const LoginScreen(),
  'dashboard': () => Scaffold(
    body: DashboardView(
      data: dashboard,
      menu: _avatarMenu(),
      onOpenTab: (_) {},
      onAddCustomer: () {},
      onGenerateBills: () {},
      onNewPlan: () {},
      onOpenReceipt: (_) {},
    ),
    bottomNavigationBar: _nav(0),
  ),
  'dashboard_full': () => Scaffold(
    body: DashboardView(
      data: dashboard,
      menu: _avatarMenu(),
      onOpenTab: (_) {},
      onAddCustomer: () {},
      onGenerateBills: () {},
      onNewPlan: () {},
      onOpenReceipt: (_) {},
    ),
  ),
  'customers': () => _listPage(
    'Customers',
    'Search and manage subscribers',
    1,
    Column(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: SearchBar(hintText: 'Name, account no., phone, address…', leading: Icon(Icons.search_rounded)),
        ),
        FilterPills(values: const ['all', 'active', 'suspended', 'disconnected'], selected: 'all', label: titleCase, onSelected: (_) {}),
        const SizedBox(height: 8),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
            children: [
              for (final c in customers)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: CustomerCard(customer: c, onTap: () {}),
                ),
            ],
          ),
        ),
      ],
    ),
    fab: FloatingActionButton.extended(
      onPressed: () {},
      icon: const Icon(Icons.person_add_alt_1_rounded),
      label: const Text('Add customer'),
    ),
  ),
  'customer_detail': () => Scaffold(
    body: CustomerDetailView(
      customer: juan,
      bills: juanBills,
      tickets: juanTickets,
      onRefresh: () {},
      onEdit: () {},
      onNewTicket: () {},
      onCall: () {},
      onText: () {},
    ),
  ),
  'plans': () => _listPage(
    'Plans',
    'Internet packages and pricing',
    4,
    ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
      children: [
        for (var i = 0; i < plans.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: PlanCard(plan: plans[i], index: i, popular: i == 1),
          ),
      ],
    ),
    fab: FloatingActionButton.extended(onPressed: () {}, icon: const Icon(Icons.add_rounded), label: const Text('New plan')),
  ),
  'customer_home': () => Scaffold(
    body: CustomerHomeView(
      customer: juan,
      unpaidBills: [juanBills.first],
      menu: Container(
        width: 36,
        height: 36,
        margin: const EdgeInsets.only(right: 6),
        alignment: Alignment.center,
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
        child: const Text(
          'JC',
          style: TextStyle(color: Brand.primary, fontWeight: FontWeight.w700, fontSize: 13),
        ),
      ),
      onOpenBills: () {},
      onOpenSupport: () {},
      onReport: () {},
      onIvePaid: () {},
      announcements: const [
        {
          'title': 'Fiber cut in Brgy. Talomo',
          'body': 'Our team is fixing it. Service should be back by 6 PM.',
          'kind': 'outage',
          'created_at': '2026-12-20T09:00:00Z',
        },
      ],
    ),
    bottomNavigationBar: _nav(0, customer: true),
  ),
  'settings_admin': () => _settings(true),
  'settings_customer': () => _settings(false),
  'users_roles': () => Scaffold(
    appBar: AppBar(title: const Text('Users & roles')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final u in [
          ({'id': '1', 'full_name': 'Paolo Admin', 'email': 'owner@myisp.ph', 'role': 'admin'}, true, null),
          ({'id': '2', 'full_name': 'Juan Dela Cruz', 'email': 'juan@gmail.com', 'role': 'customer'}, false, {'account_no': 'ACC-000001'}),
          ({'id': '3', 'full_name': 'Maria Santos', 'email': 'maria@yahoo.com', 'role': 'admin'}, false, null),
          ({'id': '4', 'full_name': '', 'email': 'newuser@gmail.com', 'role': 'customer'}, false, null),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: UserCard(user: u.$1, isMe: u.$2, customer: u.$3, onMakeAdmin: () {}, onMakeCustomer: () {}),
          ),
      ],
    ),
  ),
};

Widget _settings(bool admin) => Scaffold(
  appBar: AppBar(title: const Text('Settings')),
  body: SettingsView(
    name: admin ? 'Paolo Admin' : 'Juan Dela Cruz',
    email: admin ? 'owner@myisp.ph' : 'juan@gmail.com',
    isAdmin: admin,
    host: 'abcdefgh.supabase.co',
    onEditName: (_) {},
    onChangePassword: () {},
    onChangeProject: () {},
    onSignOut: () {},
  ),
);

void main() {
  setUpAll(loadFonts);

  for (final mode in [(true, false), (false, false), (true, true)]) {
    final dark = mode.$1, lite = mode.$2;
    final suffix = '${dark ? '' : '_light'}${lite ? '_lite' : ''}';
    for (final e in screens.entries) {
      if (lite && !['dashboard', 'settings_customer', 'customer_home'].contains(e.key)) continue;
      if (!dark && !['dashboard', 'customer_home', 'login', 'customers', 'settings_admin', 'settings_customer'].contains(e.key)) continue;
      testWidgets('screenshot ${e.key}$suffix', (tester) async {
        debugDisableShadows = false;
        performanceMode.value = lite;
        addTearDown(() => performanceMode.value = false);
        addTearDown(() => debugDisableShadows = true);
        final h = e.key == 'dashboard_full'
            ? 1900.0
            : e.key == 'settings_admin'
            ? 1200.0
            : 844.0;
        tester.view.physicalSize = Size(390 * 2, h * 2);
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.light),
            darkTheme: buildTheme(Brightness.dark),
            themeMode: dark ? ThemeMode.dark : ThemeMode.light,
            home: MediaQuery(
              data: MediaQueryData(size: Size(390, h), devicePixelRatio: 2, padding: const EdgeInsets.only(top: 28, bottom: 0)),
              child: e.value(),
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(seconds: 1));
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('screenshots/${e.key}$suffix.png'));
      });
    }
  }
}
