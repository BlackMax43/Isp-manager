import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'common.dart';

/// True when this account has a verified authenticator app.
bool hasTwoStep() =>
    db.auth.currentUser?.factors?.any((f) => f.factorType == FactorType.totp && f.status == FactorStatus.verified) ?? false;

/// True when the user has two-step on but this session hasn't entered the code yet.
bool needsTwoStepCode() {
  final aal = db.auth.mfa.getAuthenticatorAssuranceLevel();
  return aal.nextLevel == AuthenticatorAssuranceLevels.aal2 && aal.currentLevel != AuthenticatorAssuranceLevels.aal2;
}

String _mfaError(Object e) {
  final m = errorText(e).toLowerCase();
  if (m.contains('invalid') || m.contains('code')) return 'Wrong or expired code. Check your authenticator app and try again.';
  if (m.contains('rate') || m.contains('too many')) return 'Too many tries. Wait a minute and try again.';
  return errorText(e);
}

class _CodeField extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onDone;
  const _CodeField({required this.controller, required this.onDone});

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      autofocus: true,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      maxLength: 6,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: 10),
      decoration: const InputDecoration(hintText: '000000', counterText: ''),
      onChanged: (v) {
        if (v.length == 6) onDone();
      },
    );
  }
}

/// Asked after the password when the account has two-step verification on.
class TwoStepChallengeScreen extends StatefulWidget {
  const TwoStepChallengeScreen({super.key});

  @override
  State<TwoStepChallengeScreen> createState() => _TwoStepChallengeScreenState();
}

class _TwoStepChallengeScreenState extends State<TwoStepChallengeScreen> {
  final _code = TextEditingController();
  bool _busy = false;

  Future<void> _verify() async {
    if (_busy || _code.text.length != 6) return;
    setState(() => _busy = true);
    try {
      final factor = db.auth.currentUser!.factors!.firstWhere((f) => f.factorType == FactorType.totp && f.status == FactorStatus.verified);
      await db.auth.mfa.challengeAndVerify(factorId: factor.id, code: _code.text);
      // The auth listener in AuthGate rebuilds into the app.
    } catch (e) {
      _code.clear();
      if (mounted) showMsg(context, _mfaError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: IconTile(Icons.verified_user_rounded, Brand.primary, size: 56)),
                  const SizedBox(height: 18),
                  const Text(
                    'Two-step verification',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Open your authenticator app and enter the 6-digit code for ISP Manager.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 24),
                  _CodeField(controller: _code, onDone: _verify),
                  const SizedBox(height: 18),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                    onPressed: _busy ? null : _verify,
                    child: _busy
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('Verify'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(onPressed: () => db.auth.signOut(), child: const Text('Use a different account')),
                  const SizedBox(height: 8),
                  Text(
                    'Lost your phone? Contact your administrator to reset it.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Turns on two-step verification: scan a QR code, then confirm with a code.
/// With [required] it is shown as a full screen admins must finish first.
class TwoStepSetupPage extends StatefulWidget {
  final bool required;
  final VoidCallback? onDone;
  const TwoStepSetupPage({super.key, this.required = false, this.onDone});

  @override
  State<TwoStepSetupPage> createState() => _TwoStepSetupPageState();
}

class _TwoStepSetupPageState extends State<TwoStepSetupPage> {
  late Future<AuthMFAEnrollResponse> _enroll = _start();
  final _code = TextEditingController();
  bool _busy = false;

  Future<AuthMFAEnrollResponse> _start() async {
    // Clear half-finished setups from earlier attempts.
    final factors = await db.auth.mfa.listFactors();
    for (final f in factors.all.where((f) => f.status == FactorStatus.unverified)) {
      await db.auth.mfa.unenroll(f.id);
    }
    return db.auth.mfa.enroll(issuer: 'ISP Manager', friendlyName: 'Authenticator ${DateTime.now().millisecondsSinceEpoch}');
  }

  Future<void> _verify(String factorId) async {
    if (_busy || _code.text.length != 6) return;
    setState(() => _busy = true);
    try {
      await db.auth.mfa.challengeAndVerify(factorId: factorId, code: _code.text);
      if (!mounted) return;
      showMsg(context, 'Two-step verification is on');
      if (widget.onDone != null) {
        widget.onDone!();
      } else {
        Navigator.pop(context, true);
      }
    } catch (e) {
      _code.clear();
      if (mounted) showMsg(context, _mfaError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Two-step verification'),
        automaticallyImplyLeading: !widget.required,
        actions: [if (widget.required) TextButton(onPressed: () => db.auth.signOut(), child: const Text('Sign out'))],
      ),
      body: Loader<AuthMFAEnrollResponse>(
        future: _enroll,
        onRetry: () => setState(() => _enroll = _start()),
        builder: (r) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            if (widget.required)
              AppCard(
                color: Brand.amber.withValues(alpha: 0.10),
                child: const Row(
                  children: [
                    Icon(Icons.shield_outlined, color: Brand.amber),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Admin accounts must use two-step verification. Even if someone steals your password, they can\'t get in without your phone.',
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            const Text('1. Install an authenticator app', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 4),
            Text('Google Authenticator or Microsoft Authenticator (free).', style: TextStyle(color: cs.onSurfaceVariant)),
            const SizedBox(height: 16),
            const Text('2. Add ISP Manager to it', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 4),
            Text(
              'Scan this QR code from another phone, or tap "+ → Enter a setup key" and paste the key below.',
              style: TextStyle(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            Center(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                child: QrImageView(data: r.totp!.uri, size: 190),
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
              child: Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      r.totp!.secret,
                      style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600, letterSpacing: 1),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy key',
                    icon: const Icon(Icons.copy_rounded),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: r.totp!.secret));
                      showMsg(context, 'Setup key copied');
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const Text('3. Enter the 6-digit code it shows', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 10),
            _CodeField(controller: _code, onDone: () => _verify(r.id)),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: _busy ? null : () => _verify(r.id),
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Turn on'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens setup, or offers to turn two-step off (not allowed for admins).
Future<void> manageTwoStep(BuildContext context, {required bool isAdmin, required VoidCallback onChanged}) async {
  if (!hasTwoStep()) {
    final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const TwoStepSetupPage()));
    if (ok == true) onChanged();
    return;
  }
  if (isAdmin) {
    showMsg(context, 'Two-step verification is on. It is required for admin accounts.');
    return;
  }
  if (!await confirm(context, 'Turn off two-step verification?', 'Your account will be protected by your password only.')) return;
  try {
    for (final f in db.auth.currentUser!.factors!.where((f) => f.factorType == FactorType.totp)) {
      await db.auth.mfa.unenroll(f.id);
    }
    await db.auth.refreshSession();
    if (context.mounted) showMsg(context, 'Two-step verification is off');
    onChanged();
  } catch (e) {
    if (context.mounted) showMsg(context, errorText(e), error: true);
  }
}
