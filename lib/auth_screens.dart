import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show OAuthProvider, LaunchMode, OtpType;
import 'package:url_launcher/url_launcher.dart';

import 'common.dart';
import 'email_code_screen.dart';

/// Must match the redirect URL added in Supabase (Authentication → URL Configuration).
const _oauthRedirect = 'com.ispmanager.isp_manager://login-callback/';

/// Plain sign-in layout: logo, title and a bordered form card.
class AuthScaffold extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Widget child;
  const AuthScaffold({super.key, required this.title, required this.subtitle, required this.icon, required this.child});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(color: Brand.primary, borderRadius: BorderRadius.circular(11)),
                      child: Icon(icon, color: Colors.white, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.2)),
                        Text(subtitle, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                AppCard(padding: const EdgeInsets.fromLTRB(20, 22, 20, 20), child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SetupScreen extends StatefulWidget {
  final Future<void> Function(String url, String key) onSaved;
  const SetupScreen({super.key, required this.onSaved});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _url = TextEditingController();
  final _key = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'ISP Manager',
      subtitle: 'Connect your Supabase project',
      icon: Icons.hub_rounded,
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('One-time setup', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text('Find these in Supabase under Project Settings → API.', style: TextStyle(color: Theme.of(context).colorScheme.outline)),
            const SizedBox(height: 22),
            TextFormField(
              controller: _url,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Project URL',
                hintText: 'https://xxxx.supabase.co',
                prefixIcon: Icon(Icons.link_rounded),
              ),
              validator: (v) => (v ?? '').trim().startsWith('https://') ? null : 'Must start with https://',
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _key,
              maxLines: 3,
              minLines: 1,
              decoration: const InputDecoration(labelText: 'anon / publishable key', prefixIcon: Icon(Icons.key_rounded)),
              validator: (v) => (v ?? '').trim().length > 20 ? null : 'Paste the full key',
            ),
            const SizedBox(height: 26),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () async {
                      if (!_form.currentState!.validate()) return;
                      setState(() => _busy = true);
                      try {
                        await widget.onSaved(_url.text.trim(), _key.text.trim());
                      } catch (e) {
                        if (context.mounted) showMsg(context, errorText(e), error: true);
                        setState(() => _busy = false);
                      }
                    },
              child: const Text('Save and continue'),
            ),
          ],
        ),
      ),
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _signUp = false;
  bool _busy = false;
  bool _hide = true;

  Future<void> _google() async {
    setState(() => _busy = true);
    try {
      final res = await db.auth.getOAuthSignInUrl(provider: OAuthProvider.google, redirectTo: _oauthRedirect);
      await launchUrl(Uri.parse(res.url), mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) showMsg(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      if (_signUp) {
        final r = await db.auth.signUp(email: _email.text.trim(), password: _password.text, data: {'full_name': _name.text.trim()});
        if (r.session == null && mounted) {
          setState(() => _signUp = false);
          await Navigator.push(context, MaterialPageRoute(builder: (_) => EmailCodeScreen(email: _email.text.trim())));
        }
      } else {
        await db.auth.signInWithPassword(email: _email.text.trim(), password: _password.text);
      }
    } catch (e) {
      final m = errorText(e);
      if (m.toLowerCase().contains('not confirmed') && mounted) {
        // Signed up earlier but never entered the code: send a fresh one.
        try {
          await db.auth.resend(type: OtpType.signup, email: _email.text.trim());
        } catch (_) {}
        if (mounted) {
          showMsg(context, 'Please confirm your email first. We sent you a new code.');
          await Navigator.push(context, MaterialPageRoute(builder: (_) => EmailCodeScreen(email: _email.text.trim())));
        }
        return;
      }
      if (mounted) showMsg(context, m.toLowerCase().contains('invalid login') ? 'Wrong email or password' : m, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AuthScaffold(
      title: 'ISP Manager',
      subtitle: 'Billing · Subscribers · Support',
      icon: Icons.wifi_rounded,
      child: Form(
        key: _form,
        child: AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _signUp ? 'Create account' : 'Welcome back',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.3),
              ),
              const SizedBox(height: 4),
              Text(_signUp ? 'Sign up to view your bills and get support' : 'Sign in to continue', style: TextStyle(color: cs.outline)),
              const SizedBox(height: 24),
              if (_signUp) ...[
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Full name', prefixIcon: Icon(Icons.person_outline_rounded)),
                  validator: (v) => (v ?? '').trim().isEmpty ? 'Enter your name' : null,
                ),
                const SizedBox(height: 14),
              ],
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.alternate_email_rounded)),
                validator: (v) => (v ?? '').contains('@') ? null : 'Enter a valid email',
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _password,
                obscureText: _hide,
                decoration: InputDecoration(
                  labelText: 'Password',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _hide = !_hide),
                  ),
                ),
                validator: (v) => _signUp ? passwordRule(v) : ((v ?? '').isEmpty ? 'Enter your password' : null),
                onFieldSubmitted: (_) => _submit(),
              ),
              if (!_signUp)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _busy ? null : () => forgotPassword(context, _email.text.trim()),
                    child: const Text('Forgot password?'),
                  ),
                )
              else
                const SizedBox(height: 14),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                    : Text(_signUp ? 'Create account' : 'Sign in'),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(child: Divider(color: cs.outlineVariant)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text('or', style: TextStyle(color: cs.outline, fontSize: 12.5)),
                  ),
                  Expanded(child: Divider(color: cs.outlineVariant)),
                ],
              ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  foregroundColor: cs.onSurface,
                  side: BorderSide(color: cs.outlineVariant),
                ),
                onPressed: _busy ? null : _google,
                icon: const _GoogleG(),
                label: const Text('Continue with Google', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(_signUp ? 'Already have an account?' : 'New customer?', style: TextStyle(color: cs.outline)),
                  TextButton(
                    onPressed: () => setState(() => _signUp = !_signUp),
                    child: Text(_signUp ? 'Sign in' : 'Create an account', style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              if (_signUp)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: Brand.sky.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline_rounded, color: Brand.sky, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Use the same email your internet provider has on file so your account links automatically.',
                          style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Simple multi-colour "G" mark for the Google button.
class _GoogleG extends StatelessWidget {
  const _GoogleG({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox(width: 22, height: 22, child: CustomPaint(painter: _GoogleGPainter()));
}

class _GoogleGPainter extends CustomPainter {
  const _GoogleGPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r);
    final stroke = size.width * 0.22;
    final rect = Rect.fromCircle(center: c, radius: r - stroke / 2);
    Paint p(Color col) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = col;
    // arcs: red (top-left), yellow (left-bottom), green (bottom), blue (right)
    canvas.drawArc(rect, -2.4, 1.3, false, p(const Color(0xFFEA4335)));
    canvas.drawArc(rect, -1.1, 1.0, false, p(const Color(0xFFFBBC05)));
    canvas.drawArc(rect, -0.1, 1.2, false, p(const Color(0xFF34A853)));
    canvas.drawArc(rect, 1.1, 1.3, false, p(const Color(0xFF4285F4)));
    canvas.drawLine(Offset(c.dx, c.dy), Offset(size.width - stroke / 2, c.dy), p(const Color(0xFF4285F4)));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
