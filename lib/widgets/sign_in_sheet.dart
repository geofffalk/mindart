import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../services/ai_enhance_service.dart';
import 'hsl_color_picker.dart' show panelConstraints;

/// Makes sure someone is signed in (and, for email accounts, verified)
/// before AI enhance: asks if needed. True when ready.
Future<bool> ensureSignedIn(BuildContext context, AiEnhanceService ai) async {
  if (ai.account.value?.ready == true) return true;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    constraints: panelConstraints(context),
    builder: (_) => SignInSheet(ai: ai),
  );
  return ok == true && ai.account.value?.ready == true;
}

enum _Mode { choose, signIn, register, verify, reset }

/// Sign in with Apple (Apple devices), Google, or email and password;
/// new email accounts confirm their address before going on.
class SignInSheet extends StatefulWidget {
  final AiEnhanceService ai;
  const SignInSheet({super.key, required this.ai});

  @override
  State<SignInSheet> createState() => _SignInSheetState();
}

class _SignInSheetState extends State<SignInSheet> {
  AiEnhanceService get _ai => widget.ai;
  late _Mode _mode = _ai.account.value != null && _ai.account.value!.ready == false ? _Mode.verify : _Mode.choose;
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _note;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  /// Runs a sign-in step, showing its error; closes the sheet when ready.
  Future<void> _run(Future<void> Function() step, {_Mode? then}) async {
    setState(() {
      _busy = true;
      _error = null;
      _note = null;
    });
    try {
      await step();
      if (!mounted) return;
      final a = _ai.account.value;
      if (a != null && a.ready) {
        Navigator.of(context).pop(true);
        return;
      }
      setState(() => _mode = then ?? (a != null ? _Mode.verify : _mode));
    } on AiException catch (e) {
      if (mounted) setState(() => _error = e.message.isEmpty ? null : e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _emailOk => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_email.text.trim());

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        image: AppTheme.isNeon ? null : AppTheme.paperTextureFor(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: AppTheme.isNeon ? Border(top: BorderSide(color: AppTheme.primary.withValues(alpha: 0.5))) : null,
      ),
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color: AppTheme.inkText.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 16),
              Text(_title,
                  textAlign: TextAlign.center,
                  style: text.headlineSmall?.copyWith(color: AppTheme.inkText, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text(_subtitle, textAlign: TextAlign.center, style: TextStyle(color: AppTheme.inkTextSoft)),
              const SizedBox(height: 20),
              ...switch (_mode) {
                _Mode.choose => _choose(),
                _Mode.signIn || _Mode.register => _emailForm(),
                _Mode.verify => _verify(),
                _Mode.reset => _reset(),
              },
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: AppTheme.accent)),
              ],
              if (_note != null) ...[
                const SizedBox(height: 12),
                Text(_note!, textAlign: TextAlign.center, style: TextStyle(color: AppTheme.inkTextSoft)),
              ],
              if (_busy) ...[
                const SizedBox(height: 12),
                const Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String get _title => switch (_mode) {
        _Mode.choose => 'Sign in to use AI',
        _Mode.signIn => 'Sign in with email',
        _Mode.register => 'Create an account',
        _Mode.verify => 'Check your email',
        _Mode.reset => 'Reset your password',
      };

  String get _subtitle => switch (_mode) {
        _Mode.choose => 'Your free images and credits stay with your account.',
        _Mode.signIn || _Mode.register => 'Your email is only used for your account.',
        _Mode.verify => 'We sent a link to ${_ai.account.value?.email ?? 'your email'}. Tap it, then come back here.',
        _Mode.reset => 'We\'ll email you a link to choose a new password.',
      };

  ButtonStyle _wide(Color bg, Color fg, {Color? border}) => FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        padding: const EdgeInsets.symmetric(vertical: 15),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
        side: border == null ? null : BorderSide(color: border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      );

  List<Widget> _choose() => [
        if (_ai.appleAvailable) ...[
          FilledButton.icon(
            style: _wide(Colors.black, Colors.white),
            icon: const Icon(Icons.apple),
            label: const Text('Continue with Apple'),
            onPressed: _busy ? null : () => _run(_ai.signInWithApple),
          ),
          const SizedBox(height: 10),
        ],
        FilledButton.icon(
          style: _wide(Colors.white, const Color(0xFF1F1F1F), border: const Color(0xFF747775)),
          icon: const Text('G',
              style: TextStyle(color: Color(0xFF4285F4), fontWeight: FontWeight.bold, fontSize: 20)),
          label: const Text('Continue with Google'),
          onPressed: _busy ? null : () => _run(_ai.signInWithGoogle),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppTheme.inkText,
            padding: const EdgeInsets.symmetric(vertical: 15),
            side: BorderSide(color: AppTheme.divider),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: const Icon(Icons.mail_outline),
          label: const Text('Continue with email'),
          onPressed: _busy ? null : () => setState(() => _mode = _Mode.signIn),
        ),
      ];

  InputDecoration _field(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: AppTheme.inkTextSoft),
        labelStyle: TextStyle(color: AppTheme.inkTextSoft),
        filled: true,
        fillColor: AppTheme.isNeon ? Colors.white.withValues(alpha: 0.05) : Colors.white.withValues(alpha: 0.6),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        enabledBorder:
            OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppTheme.divider)),
        focusedBorder:
            OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppTheme.primary)),
      );

  List<Widget> _emailForm() {
    final register = _mode == _Mode.register;
    final valid = _emailOk && _password.text.length >= (register ? 8 : 1);
    return [
      TextField(
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.email],
        autocorrect: false,
        style: TextStyle(color: AppTheme.inkText),
        decoration: _field('Email', Icons.mail_outline),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _password,
        obscureText: true,
        autofillHints: [register ? AutofillHints.newPassword : AutofillHints.password],
        style: TextStyle(color: AppTheme.inkText),
        decoration: _field(register ? 'Password (8 or more characters)' : 'Password', Icons.lock_outline),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 14),
      FilledButton(
        style: _wide(AppTheme.accent, Colors.white),
        onPressed: _busy || !valid
            ? null
            : () => _run(() => register
                ? _ai.registerWithEmail(_email.text, _password.text)
                : _ai.signInWithEmail(_email.text, _password.text)),
        child: Text(register ? 'Create account' : 'Sign in'),
      ),
      const SizedBox(height: 6),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        children: [
          TextButton(
            onPressed: _busy ? null : () => setState(() => _mode = register ? _Mode.signIn : _Mode.register),
            child: Text(register ? 'I have an account' : 'Create an account',
                style: TextStyle(color: AppTheme.inkText)),
          ),
          if (!register)
            TextButton(
              onPressed: _busy ? null : () => setState(() => _mode = _Mode.reset),
              child: Text('Forgot password?', style: TextStyle(color: AppTheme.inkTextSoft)),
            ),
        ],
      ),
      TextButton(
        onPressed: _busy ? null : () => setState(() => _mode = _Mode.choose),
        child: Text('Other ways to sign in', style: TextStyle(color: AppTheme.inkTextSoft)),
      ),
    ];
  }

  List<Widget> _verify() => [
        Icon(Icons.mark_email_unread_outlined, size: 56, color: AppTheme.primary),
        const SizedBox(height: 16),
        FilledButton(
          style: _wide(AppTheme.accent, Colors.white),
          onPressed: _busy
              ? null
              : () => _run(() async {
                    if (!await _ai.refreshVerified() && mounted) {
                      setState(() => _note = 'Not verified yet. Tap the link in the email first.');
                    }
                  }, then: _Mode.verify),
          child: const Text('I\'ve verified'),
        ),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                        await _ai.resendVerification();
                        if (mounted) setState(() => _note = 'Sent again. Check your spam folder too.');
                      }, then: _Mode.verify),
              child: Text('Send the email again', style: TextStyle(color: AppTheme.inkText)),
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                        await _ai.signOut();
                        if (mounted) setState(() => _mode = _Mode.choose);
                      }, then: _Mode.choose),
              child: Text('Use another account', style: TextStyle(color: AppTheme.inkTextSoft)),
            ),
          ],
        ),
      ];

  List<Widget> _reset() => [
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          style: TextStyle(color: AppTheme.inkText),
          decoration: _field('Email', Icons.mail_outline),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),
        FilledButton(
          style: _wide(AppTheme.accent, Colors.white),
          onPressed: _busy || !_emailOk
              ? null
              : () => _run(() async {
                    await _ai.sendPasswordReset(_email.text);
                    if (mounted) setState(() => _note = 'If there\'s an account for that email, a link is on its way.');
                  }, then: _Mode.reset),
          child: const Text('Send reset link'),
        ),
        TextButton(
          onPressed: _busy ? null : () => setState(() => _mode = _Mode.signIn),
          child: Text('Back to sign in', style: TextStyle(color: AppTheme.inkTextSoft)),
        ),
      ];
}
