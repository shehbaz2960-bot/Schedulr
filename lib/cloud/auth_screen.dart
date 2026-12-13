import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum _AuthMode { login, signup, verify, forgot, recovery }

class AuthScreen extends StatefulWidget {
  final SupabaseClient client;
  final ValueChanged<bool> onRecoveryVerification;

  const AuthScreen({
    super.key,
    required this.client,
    required this.onRecoveryVerification,
  });

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _email = TextEditingController();
  final _name = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _code = TextEditingController();
  final _cooldowns = <String, DateTime>{};
  _AuthMode _mode = _AuthMode.login;
  GlobalKey<FormState> _form = GlobalKey<FormState>();
  Timer? _timer;
  bool _busy = false;
  bool _hidePassword = true;
  String? _message;
  bool _error = false;

  String get _address => _email.text.trim();
  bool get _isCode => _mode == _AuthMode.verify || _mode == _AuthMode.recovery;
  String get _cooldownKey =>
      '${_mode == _AuthMode.forgot || _mode == _AuthMode.recovery ? 'recovery' : 'signup'}:${_address.toLowerCase()}';
  int get _remaining {
    final deadline = _cooldowns[_cooldownKey];
    if (deadline == null) return 0;
    final ms = deadline.difference(DateTime.now()).inMilliseconds;
    return ms <= 0 ? 0 : (ms / 1000).ceil();
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final controller in [_email, _name, _password, _confirm, _code]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _startCooldown() {
    _cooldowns[_cooldownKey] = DateTime.now().add(const Duration(seconds: 60));
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_cooldowns.values.every((d) => !d.isAfter(DateTime.now()))) {
        timer.cancel();
      }
      setState(() {});
    });
  }

  void _changeMode(_AuthMode mode, {String? message}) {
    setState(() {
      _mode = mode;
      _form = GlobalKey<FormState>();
      _message = message;
      _error = false;
      _code.clear();
      _password.clear();
      _confirm.clear();
      _hidePassword = true;
    });
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _message = null;
      _error = false;
    });
    try {
      await action();
    } on AuthException catch (e) {
      if (mounted) {
        setState(() {
          _message = e.message;
          _error = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _message = 'Could not complete the request. Check your connection and try again.';
          _error = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    final email = _address;
    await _perform(() async {
      switch (_mode) {
        case _AuthMode.login:
          await widget.client.auth.signInWithPassword(
            email: email,
            password: _password.text,
          );
          break;
        case _AuthMode.signup:
          final result = await widget.client.auth.signUp(
            email: email,
            password: _password.text,
            data: {'display_name': _name.text.trim()},
          );
          if (mounted && result.session == null) {
            _changeMode(
              _AuthMode.verify,
              message: 'If confirmation is required, check your inbox for the code. Already verified? Return to Login.',
            );
            _startCooldown();
          }
          break;
        case _AuthMode.verify:
          await widget.client.auth.verifyOTP(
            email: email,
            token: _code.text.trim(),
            type: OtpType.email,
          );
          break;
        case _AuthMode.forgot:
          await widget.client.auth.resetPasswordForEmail(email);
          if (mounted) {
            _changeMode(
              _AuthMode.recovery,
              message: 'If an account exists, a recovery code has been requested. Check your email.',
            );
            _startCooldown();
          }
          break;
        case _AuthMode.recovery:
          widget.onRecoveryVerification(true);
          try {
            await widget.client.auth.verifyOTP(
              email: email,
              token: _code.text.trim(),
              type: OtpType.recovery,
            );
          } catch (_) {
            if (mounted) widget.onRecoveryVerification(false);
            rethrow;
          }
          break;
      }
    });
  }

  Future<void> _resend() async {
    if (_busy || _remaining > 0) return;
    if (_emailValidator(_address) != null) {
      setState(() {
        _message = 'Enter a valid email address first.';
        _error = true;
      });
      return;
    }
    await _perform(() async {
      if (_mode == _AuthMode.recovery) {
        await widget.client.auth.resetPasswordForEmail(_address);
      } else {
        // Supabase resend expects signup; verification expects email.
        // ignore: deprecated_member_use
        await widget.client.auth.resend(type: OtpType.signup, email: _address);
      }
      if (mounted) {
        setState(() {
          _code.clear();
          _startCooldown();
          _message = _mode == _AuthMode.recovery
              ? 'If an account exists, a recovery code has been requested. Check your inbox.'
              : 'Confirmation requested. Check your inbox and spam folder. If your account is already verified, use Login.';
        });
      }
    });
  }

  String? _emailValidator(String? value) =>
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch((value ?? '').trim())
      ? null
      : 'Enter a valid email address';

  Widget _passwordField({required bool signup}) => TextFormField(
    key: const ValueKey('auth-password'),
    controller: _password,
    enabled: !_busy,
    obscureText: _hidePassword,
    autocorrect: false,
    enableSuggestions: false,
    autofillHints: [
      signup ? AutofillHints.newPassword : AutofillHints.password,
    ],
    decoration: InputDecoration(
      labelText: 'Password',
      prefixIcon: const Icon(Icons.lock_outline),
      suffixIcon: IconButton(
        tooltip: _hidePassword ? 'Show password' : 'Hide password',
        onPressed: _busy
            ? null
            : () => setState(() => _hidePassword = !_hidePassword),
        icon: Icon(
          _hidePassword
              ? Icons.visibility_outlined
              : Icons.visibility_off_outlined,
        ),
      ),
    ),
    validator: (value) => (value ?? '').length < (signup ? 8 : 1)
        ? (signup ? 'Use at least eight characters' : 'Enter your password')
        : null,
  );

  @override
  Widget build(BuildContext context) {
    final signup = _mode == _AuthMode.signup;
    final login = _mode == _AuthMode.login;
    final title = switch (_mode) {
      _AuthMode.login => 'Login',
      _AuthMode.signup => 'Create your account',
      _AuthMode.verify => 'Verify your email',
      _AuthMode.forgot => 'Forgot password?',
      _AuthMode.recovery => 'Enter recovery code',
    };
    final subtitle = switch (_mode) {
      _AuthMode.login =>
        'Welcome back. Open your personal scheduling workspace.',
      _AuthMode.signup =>
        'Create an account to save and access your processes.',
      _AuthMode.verify =>
        'Enter the six-digit confirmation code from your email.',
      _AuthMode.forgot => 'Request a secure recovery code for your account.',
      _AuthMode.recovery => 'Verify your code to choose a new password.',
    };
    final action = switch (_mode) {
      _AuthMode.login => 'Login',
      _AuthMode.signup => 'Sign up',
      _AuthMode.verify => 'Verify email',
      _AuthMode.forgot => 'Send recovery code',
      _AuthMode.recovery => 'Verify recovery code',
    };
    final colors = Theme.of(context).colorScheme;
    return _AuthFrame(
      title: title,
      subtitle: subtitle,
      child: AutofillGroup(
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (signup) ...[
                TextFormField(
                  controller: _name,
                  enabled: !_busy,
                  maxLength: 120,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  decoration: const InputDecoration(
                    labelText: 'Display name',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (value) =>
                      (value ?? '').trim().isEmpty ? 'Enter your name' : null,
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                key: const ValueKey('auth-email'),
                controller: _email,
                enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
                validator: _emailValidator,
                onChanged: (_) {
                  if (_isCode) setState(() {});
                },
              ),
              const SizedBox(height: 12),
              if (login || signup) _passwordField(signup: signup),
              if (signup) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _confirm,
                  enabled: !_busy,
                  obscureText: _hidePassword,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(
                    labelText: 'Confirm password',
                    prefixIcon: Icon(Icons.lock_outline),
                  ),
                  validator: (value) =>
                      value != _password.text ? 'Passwords do not match' : null,
                ),
              ],
              if (_isCode)
                TextFormField(
                  key: const ValueKey('auth-code'),
                  controller: _code,
                  enabled: !_busy,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Six-digit code',
                    prefixIcon: Icon(Icons.pin_outlined),
                  ),
                  validator: (value) =>
                      !RegExp(r'^\d{6}$').hasMatch(value ?? '')
                      ? 'Enter the six-digit code'
                      : null,
                ),
              if (login)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _busy
                        ? null
                        : () => _changeMode(_AuthMode.forgot),
                    child: const Text('Forgot password?'),
                  ),
                ),
              const SizedBox(height: 16),
              if (_message != null) ...[
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _message!,
                    style: TextStyle(
                      color: _error ? colors.error : colors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              FilledButton(
                key: const ValueKey('auth-submit'),
                onPressed: _busy ? null : _submit,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(_busy ? 'Please wait…' : action),
                ),
              ),
              if (_isCode)
                TextButton(
                  onPressed: _busy || _remaining > 0 ? null : _resend,
                  child: Text(
                    _remaining > 0 ? 'Resend in ${_remaining}s' : 'Resend code',
                  ),
                ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _changeMode(
                        login ? _AuthMode.signup : _AuthMode.login,
                      ),
                child: Text(login ? 'Create an account' : 'Back to Login'),
              ),
              if (login)
                TextButton(
                  onPressed: _busy ? null : () => _changeMode(_AuthMode.verify),
                  child: const Text('I have a verification code'),
                ),
              if (_mode == _AuthMode.forgot)
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => _changeMode(_AuthMode.recovery),
                  child: const Text('I have a recovery code'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class ResetPasswordScreen extends StatefulWidget {
  final SupabaseClient client;
  const ResetPasswordScreen({super.key, required this.client});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _updated = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _finish({required bool save}) async {
    if (_busy || (save && !_updated && !_form.currentState!.validate())) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (save && !_updated) {
        await widget.client.auth.updateUser(
          UserAttributes(password: _password.text),
        );
        if (!mounted) return;
        setState(() {
          _updated = true;
          _password.clear();
          _confirm.clear();
        });
      }
      await widget.client.auth.signOut();
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Request failed. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AuthFrame(
    title: _updated ? 'Password updated' : 'Choose a new password',
    subtitle: _updated ? 'Return to Login using your new password.' : 'Use at least eight characters. You will sign in again after the change.',
    child: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!_updated) ...[
            TextFormField(
              controller: _password,
              enabled: !_busy,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'New password'),
              validator: (value) => (value ?? '').length < 8
                  ? 'Use at least eight characters'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _confirm,
              enabled: !_busy,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'Confirm new password',
              ),
              validator: (value) =>
                  value != _password.text ? 'Passwords do not match' : null,
            ),
            const SizedBox(height: 16),
          ],
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          FilledButton(
            onPressed: _busy ? null : () => _finish(save: true),
            child: Text(
              _busy
                  ? 'Please wait…'
                  : _updated
                  ? 'Return to Login'
                  : 'Reset password',
            ),
          ),
          if (!_updated)
            TextButton(
              onPressed: _busy ? null : () => _finish(save: false),
              child: const Text('Cancel and sign out'),
            ),
        ],
      ),
    ),
  );
}

class _AuthFrame extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;
  const _AuthFrame({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Icon(
                            Icons.memory_rounded,
                            size: 36,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'SCHEDULR',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelLarge?.copyWith(
                          letterSpacing: 2,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        subtitle,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 24),
                      child,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
