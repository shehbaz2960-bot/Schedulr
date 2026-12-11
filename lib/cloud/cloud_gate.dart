import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../screens/app_shell.dart';
import 'workspace.dart';

/// Kept separate from the offline app so existing simulator tests need no network.
class CloudGate extends StatefulWidget {
  final SupabaseClient client;
  final ThemeMode themeMode;
  final VoidCallback onToggleTheme;

  const CloudGate({super.key, required this.client, required this.themeMode,
    required this.onToggleTheme});

  @override
  State<CloudGate> createState() => _CloudGateState();
}

class _CloudGateState extends State<CloudGate> {
  late Session? _session;
  late final StreamSubscription<AuthState> _subscription;

  @override
  void initState() {
    super.initState();
    _session = widget.client.auth.currentSession;
    _subscription = widget.client.auth.onAuthStateChange.listen((event) {
      if (mounted) setState(() => _session = event.session);
    }, onError: (Object error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Authentication connection interrupted. Try again.')),
      );
      }
    });
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = _session?.user;
    if (user == null) return _AuthScreen(client: widget.client);
    return AppShell(
      key: ValueKey(user.id),
      themeMode: widget.themeMode,
      onToggleTheme: widget.onToggleTheme,
      workspaceRepository: WorkspaceRepository(widget.client),
      accountEmail: user.email ?? 'Signed in',
      onSignOut: () => widget.client.auth.signOut(),
    );
  }
}

enum _AuthMode { login, signup, verify }

class _AuthScreen extends StatefulWidget {
  final SupabaseClient client;
  const _AuthScreen({required this.client});

  @override
  State<_AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<_AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _name = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  _AuthMode _mode = _AuthMode.login;
  bool _busy = false;
  bool _hidePassword = true;
  String? _message;
  bool _error = false;

  @override
  void dispose() {
    for (final c in [_email, _name, _password, _code]) { c.dispose(); }
    super.dispose();
  }

  void _changeMode(_AuthMode mode) {
    setState(() { _mode = mode; _message = null; _code.clear(); });
  }

  Future<void> _perform(Future<void> Function() action) async {
    setState(() { _busy = true; _message = null; _error = false; });
    try {
      await action();
    } on AuthException catch (e) {
      if (mounted) setState(() { _message = e.message; _error = true; });
    } catch (_) {
      if (mounted) setState(() { _message = 'Unable to connect. Check your internet connection and Supabase settings.'; _error = true; });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final email = _email.text.trim();
    await _perform(() async {
      switch (_mode) {
        case _AuthMode.login:
          await widget.client.auth.signInWithPassword(email: email, password: _password.text);
          break;
        case _AuthMode.signup:
          final result = await widget.client.auth.signUp(email: email,
            password: _password.text, data: {'display_name': _name.text.trim()});
          if (mounted && result.session == null) {
            _password.clear();
            setState(() { _mode = _AuthMode.verify; _message = 'Check your inbox for the confirmation code or link.'; });
          }
          break;
        case _AuthMode.verify:
          await widget.client.auth.verifyOTP(email: email, token: _code.text.trim(), type: OtpType.email);
          break;
      }
    });
  }

  Future<void> _resend() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() { _message = 'Enter your email address first.'; _error = true; });
      return;
    }
    await _perform(() async {
      // Supabase resend uses the signup type even though verification uses email.
      // ignore: deprecated_member_use
      await widget.client.auth.resend(type: OtpType.signup, email: email);
      if (mounted) setState(() => _message = 'Confirmation email requested. Check your inbox.');
    });
  }

  @override
  Widget build(BuildContext context) {
    final signup = _mode == _AuthMode.signup;
    final verify = _mode == _AuthMode.verify;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(child: Center(child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440),
          child: Card(child: Padding(padding: const EdgeInsets.all(24),
            child: Form(key: _form, child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Icon(Icons.memory_rounded, size: 44, color: colors.primary),
                const SizedBox(height: 8),
                Text('Schedulr', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
                Text(verify ? 'Verify your email' : signup ? 'Create your account' : 'Sign in to your workspace', textAlign: TextAlign.center),
                const SizedBox(height: 24),
                if (signup) ...[
                  TextFormField(controller: _name, enabled: !_busy, maxLength: 120,
                    decoration: const InputDecoration(labelText: 'Display name'),
                    validator: (value) => (value ?? '').trim().isEmpty ? 'Enter your name' : null),
                  const SizedBox(height: 12),
                ],
                TextFormField(controller: _email, enabled: !_busy, keyboardType: TextInputType.emailAddress,
                  autocorrect: false, decoration: const InputDecoration(labelText: 'Email'),
                  validator: (value) => !(value ?? '').trim().contains('@') ? 'Enter a valid email' : null),
                const SizedBox(height: 12),
                if (verify)
                  TextFormField(controller: _code, enabled: !_busy, keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Verification code'),
                    validator: (value) => !RegExp(r'^\d{6}$').hasMatch((value ?? '').trim()) ? 'Enter the six-digit code' : null)
                else
                  TextFormField(controller: _password, enabled: !_busy, obscureText: _hidePassword,
                    decoration: InputDecoration(labelText: 'Password', suffixIcon: IconButton(
                      onPressed: () => setState(() => _hidePassword = !_hidePassword),
                      icon: Icon(_hidePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined))),
                    validator: (value) => (value ?? '').length < (signup ? 8 : 1) ? (signup ? 'Use at least eight characters' : 'Enter your password') : null),
                const SizedBox(height: 16),
                if (_message != null) ...[
                  Text(_message!, style: TextStyle(color: _error ? colors.error : colors.primary)),
                  const SizedBox(height: 12),
                ],
                FilledButton(onPressed: _busy ? null : _submit,
                  child: Text(_busy ? 'Please wait…' : verify ? 'Verify email' : signup ? 'Create account' : 'Sign in')),
                if (verify) TextButton(onPressed: _busy ? null : _resend, child: const Text('Resend confirmation')),
                TextButton(onPressed: _busy ? null : () => _changeMode(_mode == _AuthMode.login ? _AuthMode.signup : _AuthMode.login),
                  child: Text(_mode == _AuthMode.login ? 'Create an account' : 'Back to sign in')),
                if (_mode == _AuthMode.login)
                  TextButton(onPressed: _busy ? null : () => _changeMode(_AuthMode.verify), child: const Text('I have a verification code')),
              ])),
          )),
        ),
      ))),
    );
  }
}
