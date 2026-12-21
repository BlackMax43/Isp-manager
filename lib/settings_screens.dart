import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show UserAttributes;

import 'common.dart';
import 'config.dart';
import 'receipt_screens.dart' show BusinessSettingsPage;
import 'security_screens.dart';
import 'announcements.dart';
import 'payment_reports.dart';
import 'reports_screen.dart';

const appVersion = '2.5.0';

/// Settings for everyone. Admins also get business, billing, users and connection settings.
class SettingsPage extends StatefulWidget {
  final bool isAdmin;
  const SettingsPage({super.key, required this.isAdmin});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> with LiveRefresh {
  @override
  Set<String> get liveTables => const {'profiles'};

  @override
  void onLiveChange() => _reload();

  late Future<Map<String, dynamic>?> _profile = _load();

  Future<Map<String, dynamic>?> _load() => db.from('profiles').select().eq('id', db.auth.currentUser!.id).maybeSingle();

  void _reload() => setState(() => _profile = _load());

  Future<void> _editName(String current) async {
    final c = TextEditingController(text: current);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Display name'),
        content: TextField(
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          maxLength: 80,
          decoration: const InputDecoration(prefixIcon: Icon(Icons.badge_outlined)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true || c.text.trim().isEmpty) return;
    try {
      await db.rpc('update_my_name', params: {'p_name': c.text.trim()});
      if (mounted) showMsg(context, 'Name updated');
      _reload();
    } catch (e) {
      if (mounted) showMsg(context, _friendly(e), error: true);
    }
  }

  Future<void> _changePassword() async {
    final form = GlobalKey<FormState>();
    final cur = TextEditingController();
    final p1 = TextEditingController();
    final p2 = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (s) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(s).bottom),
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  IconTile(Icons.lock_reset_rounded, Brand.pink),
                  SizedBox(width: 12),
                  Text('Change password', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: cur,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Current password', prefixIcon: Icon(Icons.key_rounded)),
                validator: (v) => (v ?? '').isEmpty ? 'Enter your current password' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: p1,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'New password', prefixIcon: Icon(Icons.lock_outline_rounded)),
                validator: passwordRule,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: p2,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Repeat new password', prefixIcon: Icon(Icons.lock_outline_rounded)),
                validator: (v) => v == p1.text ? null : 'Passwords don\'t match',
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () {
                  if (form.currentState!.validate()) Navigator.pop(s, true);
                },
                child: const Text('Update password'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    try {
      await db.auth.updateUser(UserAttributes(password: p1.text, currentPassword: cur.text));
      if (mounted) showMsg(context, 'Password updated');
    } catch (e) {
      final m = errorText(e);
      if (mounted) showMsg(context, m.toLowerCase().contains('current') ? 'Current password is wrong' : m, error: true);
    }
  }

  Future<void> _resetConnection() async {
    final ok = await confirm(
      context,
      'Change Supabase project?',
      'This signs you out and clears the saved project URL and key. Close and reopen the app afterwards to enter new ones.',
    );
    if (!ok) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('supabase_url');
    await prefs.remove('supabase_key');
    await db.auth.signOut();
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  Future<void> _signOut() async {
    if (!await confirm(context, 'Sign out?', 'You can sign back in anytime.')) return;
    await db.auth.signOut();
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Loader<Map<String, dynamic>?>(
        future: _profile,
        onRetry: _reload,
        builder: (p) => SettingsView(
          name: '${p?['full_name'] ?? ''}'.trim(),
          email: db.auth.currentUser?.email ?? '',
          isAdmin: widget.isAdmin,
          host: _host(),
          onEditName: _editName,
          onChangePassword: _changePassword,
          twoStepOn: hasTwoStep(),
          onTwoStep: () => manageTwoStep(context, isAdmin: widget.isAdmin, onChanged: _reload),
          onChangeProject: _resetConnection,
          onSignOut: _signOut,
        ),
      ),
    );
  }

  String _host() {
    try {
      return Uri.parse(db.rest.url).host;
    } catch (_) {
      return 'Connected';
    }
  }
}

/// The settings list itself (no data loading), so it can be previewed.
class SettingsView extends StatelessWidget {
  final String name, email, host;
  final bool isAdmin;
  final void Function(String current) onEditName;
  final VoidCallback onChangePassword, onChangeProject, onSignOut;
  final bool twoStepOn;
  final VoidCallback? onTwoStep;
  const SettingsView({
    super.key,
    required this.name,
    required this.email,
    required this.isAdmin,
    required this.host,
    required this.onEditName,
    required this.onChangePassword,
    required this.onChangeProject,
    required this.onSignOut,
    this.twoStepOn = false,
    this.onTwoStep,
  });

  @override
  Widget build(BuildContext context) {
    final admin = isAdmin;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        // ---------- profile
        AppCard(
          child: Row(
            children: [
              InitialsAvatar(name.isEmpty ? email : name, size: 52),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? 'Add your name' : name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: (admin ? Brand.primary : Brand.slate).withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        admin ? 'Administrator' : 'Subscriber',
                        style: TextStyle(color: admin ? Brand.primary : Brand.slate, fontWeight: FontWeight.w600, fontSize: 11.5),
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(onPressed: () => onEditName(name), child: const Text('Edit')),
            ],
          ),
        ),

        // ---------- appearance
        const SectionHeader('Appearance'),
        FadeIn(index: 1, child: const _ThemePicker()),
        const SizedBox(height: 12),
        FadeIn(index: 1, child: const _PerformanceSwitch()),

        // ---------- admin
        if (admin) ...[
          const SectionHeader('Administration'),
          FadeIn(
            index: 2,
            child: _Group(
              children: [
                SettingsTile(
                  icon: Icons.insights_rounded,
                  color: Brand.green,
                  title: 'Reports',
                  subtitle: 'Profit, expenses and customer balances',
                  onTap: () => Navigator.push(context, pageRoute((_) => const ReportsPage())),
                ),
                SettingsTile(
                  icon: Icons.mark_email_read_rounded,
                  color: Brand.teal,
                  title: 'Payments to confirm',
                  subtitle: 'GCash / Maya payments sent by customers',
                  onTap: () => Navigator.push(context, pageRoute((_) => const PaymentReportsPage())),
                ),
                SettingsTile(
                  icon: Icons.campaign_rounded,
                  color: Brand.rose,
                  title: 'Announcements',
                  subtitle: 'Outage and maintenance notices',
                  onTap: () => Navigator.push(context, pageRoute((_) => const AnnouncementsPage())),
                ),
                SettingsTile(
                  icon: Icons.manage_accounts_rounded,
                  color: Brand.primary,
                  title: 'Users & roles',
                  subtitle: 'See who signed up, make someone admin',
                  onTap: () => Navigator.push(context, pageRoute((_) => const UsersRolesPage())),
                ),
                SettingsTile(
                  icon: Icons.storefront_rounded,
                  color: Brand.cyan,
                  title: 'Business details',
                  subtitle: 'Name, address and TIN on receipts',
                  onTap: () => Navigator.push(context, pageRoute((_) => const BusinessSettingsPage())),
                ),
                SettingsTile(
                  icon: Icons.event_repeat_rounded,
                  color: Brand.amber,
                  title: 'Billing defaults',
                  subtitle: 'Default due day for new bills',
                  onTap: () => showBillingDefaults(context),
                ),
              ],
            ),
          ),
          const SectionHeader('Connection'),
          FadeIn(
            index: 3,
            child: _Group(
              children: [
                SettingsTile(
                  icon: Icons.cloud_sync_rounded,
                  color: Brand.teal,
                  title: 'Supabase project',
                  subtitle: builtInSupabaseUrl.isNotEmpty ? '$host · built into the app' : host,
                  onTap: builtInSupabaseUrl.isNotEmpty ? null : onChangeProject,
                  trailing: builtInSupabaseUrl.isNotEmpty
                      ? const SizedBox.shrink()
                      : Text(
                          'Change',
                          style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600),
                        ),
                ),
              ],
            ),
          ),
        ],

        // ---------- account
        const SectionHeader('Account'),
        FadeIn(
          index: 4,
          child: _Group(
            children: [
              SettingsTile(
                icon: Icons.badge_rounded,
                color: Brand.violet,
                title: 'Display name',
                subtitle: name.isEmpty ? 'Not set' : name,
                onTap: () => onEditName(name),
              ),
              SettingsTile(
                icon: Icons.lock_reset_rounded,
                color: Brand.pink,
                title: 'Change password',
                subtitle: '8+ characters with A–Z, a–z and 0–9',
                onTap: onChangePassword,
              ),
              SettingsTile(
                icon: Icons.verified_user_rounded,
                color: Brand.green,
                title: 'Two-step verification',
                subtitle: twoStepOn ? 'On · authenticator app' : 'Off · tap to turn on',
                onTap: onTwoStep,
              ),
            ],
          ),
        ),

        // ---------- about
        const SectionHeader('About'),
        FadeIn(
          index: 5,
          child: _Group(
            children: [
              SettingsTile(
                icon: Icons.wifi_rounded,
                color: Brand.sky,
                title: 'ISP Manager',
                subtitle: 'Version $appVersion',
                trailing: const SizedBox.shrink(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        FadeIn(
          index: 6,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Brand.rose,
              side: BorderSide(color: Brand.rose.withValues(alpha: 0.5)),
            ),
            onPressed: onSignOut,
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Sign out', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
      ],
    );
  }
}

String _friendly(Object e) {
  final t = errorText(e);
  if (t.contains('update_my_name') || t.contains('set_user_role') || t.contains('default_due_day') || t.contains('schema cache')) {
    return 'Run settings_update.sql in Supabase first, then try again.';
  }
  return t;
}

/// Three big tappable cards: Dark / Light / System.
class _ThemePicker extends StatelessWidget {
  const _ThemePicker();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: themeMode,
    builder: (context, mode, _) => AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Theme', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
              segments: const [
                ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_outlined, size: 18), label: Text('Light')),
                ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_outlined, size: 18), label: Text('Dark')),
                ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.phone_android_outlined, size: 18), label: Text('Auto')),
              ],
              selected: {mode},
              onSelectionChanged: (v) => themeMode.value = v.first,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Performance mode: fewer effects for older or slower phones.
class _PerformanceSwitch extends StatelessWidget {
  const _PerformanceSwitch();

  @override
  Widget build(BuildContext context) {
    final on = isLite(context);
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: SwitchListTile(
        value: on,
        onChanged: (v) => performanceMode.value = v,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        secondary: const IconTile(Icons.speed_rounded, Brand.green, size: 42),
        title: const Text('Performance mode', style: TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          'Turns off animations. Use on older phones.',
          style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 12.5),
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  final List<Widget> children;
  const _Group({required this.children});

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) const Divider(indent: 70, endIndent: 16), children[i]],
      ],
    ),
  );
}

class SettingsTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  const SettingsTile({super.key, required this.icon, required this.color, required this.title, this.subtitle, this.trailing, this.onTap});

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
    leading: IconTile(icon, color, size: 42),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: subtitle == null
        ? null
        : Text(
            subtitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 12.5),
          ),
    trailing: trailing ?? Icon(Icons.chevron_right_rounded, color: Theme.of(context).colorScheme.outline),
  );
}

/// Reads the default due day for new bills (15 if not set up yet).
Future<int> loadDefaultDueDay() async {
  try {
    final r = await db.from('company_settings').select('default_due_day').eq('id', 1).maybeSingle();
    return (r?['default_due_day'] as int?) ?? 15;
  } catch (_) {
    return 15;
  }
}

Future<void> showBillingDefaults(BuildContext context) async {
  var day = await loadDefaultDueDay();
  if (!context.mounted) return;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (s) => StatefulBuilder(
      builder: (s, setS) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  IconTile(Icons.event_repeat_rounded, Brand.amber),
                  SizedBox(width: 12),
                  Text('Billing defaults', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'New bills are due on this day of the month. You can still change it each time you generate bills.',
                style: TextStyle(color: Theme.of(s).colorScheme.outline),
              ),
              const SizedBox(height: 20),
              AppCard(
                child: Row(
                  children: [
                    IconButton.filledTonal(onPressed: day > 1 ? () => setS(() => day--) : null, icon: const Icon(Icons.remove_rounded)),
                    Expanded(
                      child: Column(
                        children: [
                          Text('$day', style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w700, height: 1.1)),
                          Text('day of the month', style: TextStyle(color: Theme.of(s).colorScheme.outline, fontSize: 12)),
                        ],
                      ),
                    ),
                    IconButton.filledTonal(onPressed: day < 28 ? () => setS(() => day++) : null, icon: const Icon(Icons.add_rounded)),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(onPressed: () => Navigator.pop(s, true), child: const Text('Save')),
            ],
          ),
        ),
      ),
    ),
  );
  if (ok != true) return;
  try {
    await db.from('company_settings').update({'default_due_day': day}).eq('id', 1);
    if (context.mounted) showMsg(context, 'Bills will be due on day $day');
  } catch (e) {
    if (context.mounted) showMsg(context, _friendly(e), error: true);
  }
}

/// Admin: everyone who has an app login, with their role.
class UsersRolesPage extends StatefulWidget {
  const UsersRolesPage({super.key});

  @override
  State<UsersRolesPage> createState() => _UsersRolesPageState();
}

class _UsersRolesPageState extends State<UsersRolesPage> with LiveRefresh {
  @override
  Set<String> get liveTables => const {'profiles', 'customers'};

  @override
  void onLiveChange() => _reload();

  final _search = TextEditingController();
  String _filter = 'all';
  late Future<List<dynamic>> _data = _load();

  Future<List<dynamic>> _load() => Future.wait<dynamic>([
    db.from('profiles').select('id, full_name, email, role, created_at').order('created_at'),
    db.from('customers').select('user_id, account_no, full_name').not('user_id', 'is', null),
  ]);

  void _reload() => setState(() => _data = _load());

  Future<void> _setRole(Map u, String role) async {
    final who = '${u['full_name'] ?? ''}'.trim().isEmpty ? '${u['email'] ?? 'this user'}' : u['full_name'];
    final ok = await confirm(
      context,
      role == 'admin' ? 'Make $who an admin?' : 'Remove admin access?',
      role == 'admin'
          ? 'Admins can see and change all customers, bills, payments, tickets and settings.'
          : '$who will only see their own account.',
    );
    if (!ok) return;
    try {
      await db.rpc('set_user_role', params: {'p_user': u['id'], 'p_role': role});
      if (mounted) showMsg(context, role == 'admin' ? '$who is now an admin' : '$who is now a customer');
      _reload();
    } catch (e) {
      if (mounted) showMsg(context, _friendly(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = db.auth.currentUser?.id;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Users & roles')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: SearchBar(
              controller: _search,
              hintText: 'Search name or email',
              leading: const Icon(Icons.search_rounded),
              onChanged: (_) => setState(() {}),
            ),
          ),
          FilterPills(
            values: const ['all', 'admin', 'customer'],
            selected: _filter,
            label: (v) => v == 'all' ? 'Everyone' : '${titleCase(v)}s',
            onSelected: (v) => setState(() => _filter = v),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async => _reload(),
              child: Loader<List<dynamic>>(
                future: _data,
                onRetry: _reload,
                builder: (d) {
                  final linked = {for (final c in (d[1] as List)) c['user_id']: c};
                  final term = _search.text.trim().toLowerCase();
                  final users = (d[0] as List).cast<Map<String, dynamic>>().where((u) {
                    if (_filter != 'all' && u['role'] != _filter) return false;
                    return term.isEmpty || '${u['full_name']} ${u['email']}'.toLowerCase().contains(term);
                  }).toList();
                  final admins = (d[0] as List).where((u) => u['role'] == 'admin').length;
                  if (users.isEmpty) return const EmptyView(Icons.group_off_rounded, 'No users found');
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                        child: Text(
                          '${(d[0] as List).length} accounts · $admins admin${admins == 1 ? '' : 's'}',
                          style: TextStyle(color: cs.outline, fontSize: 12.5),
                        ),
                      ),
                      for (var i = 0; i < users.length; i++)
                        FadeIn(
                          index: i,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: UserCard(
                              user: users[i],
                              isMe: users[i]['id'] == me,
                              customer: linked[users[i]['id']],
                              onMakeAdmin: () => _setRole(users[i], 'admin'),
                              onMakeCustomer: () => _setRole(users[i], 'customer'),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class UserCard extends StatelessWidget {
  final Map<String, dynamic> user;
  final bool isMe;
  final Map? customer;
  final VoidCallback onMakeAdmin, onMakeCustomer;
  const UserCard({
    super.key,
    required this.user,
    required this.isMe,
    required this.customer,
    required this.onMakeAdmin,
    required this.onMakeCustomer,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final admin = user['role'] == 'admin';
    final name = '${user['full_name'] ?? ''}'.trim();
    final email = '${user['email'] ?? ''}';
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      child: Row(
        children: [
          InitialsAvatar(name.isEmpty ? (email.isEmpty ? '?' : email) : name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name.isEmpty ? (email.isEmpty ? 'No name' : email) : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (isMe) ...[const SizedBox(width: 6), Text('(you)', style: TextStyle(color: cs.outline, fontSize: 12))],
                  ],
                ),
                if (email.isNotEmpty && name.isNotEmpty)
                  Text(
                    email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: cs.outline, fontSize: 12),
                  ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _Badge(
                      admin ? 'Admin' : 'Customer',
                      admin ? Brand.primary : Brand.cyan,
                      admin ? Icons.shield_rounded : Icons.person_rounded,
                    ),
                    if (customer != null) _Badge('${customer!['account_no']}', Brand.green, Icons.link_rounded),
                    if (customer == null && !admin) _Badge('Not linked', Brand.amber, Icons.link_off_rounded),
                  ],
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            enabled: !isMe,
            icon: Icon(Icons.more_vert_rounded, color: isMe ? cs.outlineVariant : cs.onSurfaceVariant),
            onSelected: (v) => v == 'admin' ? onMakeAdmin() : onMakeCustomer(),
            itemBuilder: (_) => [
              if (!admin)
                const PopupMenuItem(
                  value: 'admin',
                  child: ListTile(leading: Icon(Icons.shield_rounded), title: Text('Make admin')),
                ),
              if (admin)
                const PopupMenuItem(
                  value: 'customer',
                  child: ListTile(leading: Icon(Icons.person_rounded), title: Text('Remove admin access')),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String text;
  final Color color;
  final IconData icon;
  const _Badge(this.text, this.color, this.icon);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}
