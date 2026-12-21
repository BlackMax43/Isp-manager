import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FactorStatus, FactorType, OtpType, UserAttributes;

import 'common.dart';
import 'security_screens.dart' show needsTwoStepCode;

/// Enter the 6-digit code that was emailed: to confirm a new account,
/// or to reset a forgotten password.
class EmailCodeScreen extends StatefulWidget {
  final String email;
  final bool reset; // true = forgot password, false = confirm sign-up
  const EmailCodeScreen({super.key, required this.email, this.reset = false});

  @override
  State<EmailCodeScreen> createState() => _EmailCodeScreenState();
}

class _EmailCodeScreenState extends State<EmailCodeScreen> {
  final _code = TextEditingController();
  final _pw1 = TextEditingController();
  final _pw2 = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  bool _verified = false;
  int _wait = 60; // seconds before "Resend" works
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _wait = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _wait <= 1) {
        t.cancel();
        if (mounted) setState(() => _wait = 0);
        return;
      }
      setState(() => _wait--);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _friendly(Object e) {
    final m = errorText(e).toLowerCase();
    if (m.contains('expired') || m.contains('invalid') || m.contains('token'))
      return 'Wrong or expired code. Check the latest email, or tap Resend.';
    if (m.contains('rate') || m.contains('too many') || m.contains('security purposes')) return 'Too many tries. Please wait a minute.';
    return errorText(e);
  }

  Future<void> _resend() async {
    if (_wait > 0 || _busy) return;
    try {
      if (widget.reset) {
        await db.auth.resetPasswordForEmail(widget.email);
      } else {
        await db.auth.resend(type: OtpType.signup, email: widget.email);
      }
      if (mounted) showMsg(context, 'New code sent to ${widget.email}');
      _startTimer();
    } catch (e) {
      if (mounted) showMsg(context, _friendly(e), error: true);
    }
  }

  Future<void> _verify() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      if (!_verified) {
        await db.auth.verifyOTP(email: widget.email, token: _code.text.trim(), type: widget.reset ? OtpType.recovery : OtpType.signup);
        _verified = true; // the email code is used up now; don't send it again on retry
      }
      if (widget.reset) {
        // Accounts with two-step verification must also enter the authenticator code.
        if (needsTwoStepCode()) {
          final ok = await _authenticatorStep();
          if (!ok) return;
        }
        await db.auth.updateUser(UserAttributes(password: _pw1.text));
      }
      if (!mounted) return;
      showMsg(context, widget.reset ? 'Password changed. You\'re signed in.' : 'Email confirmed. Welcome!');
      Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) showMsg(context, _friendly(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _authenticatorStep() async {
    final code = TextEditingController();
    final entered = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (d) => AlertDialog(
        title: const Text('Authenticator code'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('This account uses two-step verification. Enter the 6-digit code from your authenticator app.'),
            const SizedBox(height: 14),
            TextField(
              controller: code,
              autofocus: true,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              maxLength: 6,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 8),
              decoration: const InputDecoration(counterText: ''),
              onSubmitted: (v) => Navigator.pop(d, v),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, code.text), child: const Text('Verify')),
        ],
      ),
    );
    if (entered == null || entered.length != 6) return false;
    final factor = db.auth.currentUser!.factors!.firstWhere((f) => f.factorType == FactorType.totp && f.status == FactorStatus.verified);
    await db.auth.mfa.challengeAndVerify(factorId: factor.id, code: entered);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: IconTile(widget.reset ? Icons.lock_reset_rounded : Icons.mark_email_unread_rounded, Brand.primary, size: 56),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      widget.reset ? 'Reset your password' : 'Check your email',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text.rich(
                      TextSpan(
                        text: 'We sent a 6-digit code to ',
                        children: [
                          TextSpan(
                            text: widget.email,
                            style: TextStyle(fontWeight: FontWeight.w600, color: cs.onSurface),
                          ),
                          const TextSpan(text: '. It may take a minute, and check your Spam folder too.'),
                        ],
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 22),
                    TextFormField(
                      controller: _code,
                      autofocus: true,
                      enabled: !_verified,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      maxLength: 6,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: 10),
                      decoration: const InputDecoration(hintText: '000000', counterText: ''),
                      validator: (v) => (v ?? '').length == 6 ? null : 'Enter the 6-digit code',
                      onChanged: (v) {
                        if (v.length == 6 && !widget.reset) _verify();
                      },
                    ),
                    if (widget.reset) ...[
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _pw1,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'New password', prefixIcon: Icon(Icons.lock_outline_rounded)),
                        validator: passwordRule,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _pw2,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'Repeat new password', prefixIcon: Icon(Icons.lock_outline_rounded)),
                        validator: (v) => v == _pw1.text ? null : 'Passwords don\'t match',
                        onFieldSubmitted: (_) => _verify(),
                      ),
                    ],
                    const SizedBox(height: 18),
                    FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                      onPressed: _busy ? null : _verify,
                      child: _busy
                          ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                          : Text(widget.reset ? 'Change password' : 'Confirm'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(onPressed: _wait > 0 ? null : _resend, child: Text(_wait > 0 ? 'Resend code in ${_wait}s' : 'Resend code')),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks for the email, sends a reset code, then opens the code screen.
Future<void> forgotPassword(BuildContext context, String prefill) async {
  final email = TextEditingController(text: prefill);
  final form = GlobalKey<FormState>();
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Forgot password?'),
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Enter your account email. We\'ll send you a code to set a new password.'),
            const SizedBox(height: 14),
            TextFormField(
              controller: email,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.alternate_email_rounded)),
              validator: (v) => (v ?? '').contains('@') ? null : 'Enter your email',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (form.currentState!.validate()) Navigator.pop(d, true);
          },
          child: const Text('Send code'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final addr = email.text.trim();
  try {
    await db.auth.resetPasswordForEmail(addr);
  } catch (e) {
    // Don't reveal whether the email exists; only show rate-limit problems.
    final m = errorText(e).toLowerCase();
    if (m.contains('rate') || m.contains('security purposes')) {
      if (context.mounted) showMsg(context, 'Please wait a minute before asking for another code.', error: true);
      return;
    }
  }
  if (context.mounted) {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => EmailCodeScreen(email: addr, reset: true)));
  }
}
