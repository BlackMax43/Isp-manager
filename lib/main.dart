import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';

import 'auth_screens.dart';
import 'admin_screens.dart';
import 'common.dart';
import 'customer_screens.dart';
import 'security_screens.dart';

// Optional: bake the keys in at build time with
//   flutter build apk --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
// Otherwise the app asks for them on first launch.
const _envUrl = String.fromEnvironment('SUPABASE_URL');
const _envKey = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  // Order: build-time define → built-in project (config.dart) → saved on this phone.
  final url = _envUrl.isNotEmpty ? _envUrl : (builtInSupabaseUrl.isNotEmpty ? builtInSupabaseUrl : prefs.getString('supabase_url'));
  final key = _envKey.isNotEmpty ? _envKey : (builtInSupabaseKey.isNotEmpty ? builtInSupabaseKey : prefs.getString('supabase_key'));
  themeMode.value = switch (prefs.getString('theme_mode')) {
    'light' => ThemeMode.light,
    'system' => ThemeMode.system,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.light,
  };
  themeMode.addListener(() => prefs.setString('theme_mode', themeMode.value.name));
  performanceMode.value = prefs.getBool('performance_mode') ?? false;
  performanceMode.addListener(() => prefs.setBool('performance_mode', performanceMode.value));
  var ready = false;
  if (url != null && key != null) {
    await Supabase.initialize(url: url, publishableKey: key);
    ready = true;
  }
  runApp(IspApp(ready: ready));
}

class IspApp extends StatefulWidget {
  final bool ready;
  const IspApp({super.key, required this.ready});

  @override
  State<IspApp> createState() => _IspAppState();
}

class _IspAppState extends State<IspApp> {
  late bool ready = widget.ready;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeMode,
      builder: (context, mode, _) => MaterialApp(
        title: 'ISP Manager',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: mode,
        builder: (context, child) => PerfScope(child: child!),
        home: ready
            ? const AuthGate()
            : SetupScreen(
                onSaved: (url, key) async {
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setString('supabase_url', url);
                  await prefs.setString('supabase_key', key);
                  await Supabase.initialize(url: url, publishableKey: key);
                  setState(() => ready = true);
                },
              ),
      ),
    );
  }
}

/// Shows the login screen when signed out, then the admin or customer app by role.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: db.auth.onAuthStateChange,
      builder: (context, _) {
        final user = db.auth.currentUser;
        if (user == null) return const LoginScreen();
        // Password is right but the 6-digit code hasn't been entered yet.
        if (needsTwoStepCode()) return const TwoStepChallengeScreen();
        return RoleRouter(key: ValueKey(user.id));
      },
    );
  }
}

class RoleRouter extends StatefulWidget {
  const RoleRouter({super.key});

  @override
  State<RoleRouter> createState() => _RoleRouterState();
}

class _RoleRouterState extends State<RoleRouter> {
  late Future<Map<String, dynamic>?> _profile = _load();

  @override
  void initState() {
    super.initState();
    LiveSync.start(); // live updates from other devices while signed in
  }

  @override
  void dispose() {
    LiveSync.stop();
    super.dispose();
  }

  Future<Map<String, dynamic>?> _load() => db.from('profiles').select().eq('id', db.auth.currentUser!.id).maybeSingle();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Loader<Map<String, dynamic>?>(
        future: _profile,
        onRetry: () => setState(() => _profile = _load()),
        builder: (p) {
          if (p == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('No profile found for this login.\nDid you run schema.sql in Supabase?', textAlign: TextAlign.center),
                  TextButton(onPressed: () => db.auth.signOut(), child: const Text('Sign out')),
                ],
              ),
            );
          }
          if (p['role'] == 'admin') {
            // Admins can't use the app until two-step verification is on.
            if (!hasTwoStep()) return TwoStepSetupPage(required: true, onDone: () => setState(() {}));
            return const AdminHome();
          }
          return const CustomerHome();
        },
      ),
    );
  }
}
