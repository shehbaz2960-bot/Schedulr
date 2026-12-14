import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../screens/app_shell.dart';
import 'auth_screen.dart';
import 'monitoring.dart';
import 'workspace.dart';
import 'workload_library.dart';

/// The cloud workspace is only opened after authentication. Recovery sessions
/// are routed to password reset instead of the dashboard.
class CloudGate extends StatefulWidget {
  final SupabaseClient client;
  final ThemeMode themeMode;
  final VoidCallback onToggleTheme;

  const CloudGate({
    super.key,
    required this.client,
    required this.themeMode,
    required this.onToggleTheme,
  });

  @override
  State<CloudGate> createState() => _CloudGateState();
}

class _CloudGateState extends State<CloudGate> {
  late Session? _session;
  late final StreamSubscription<AuthState> _subscription;
  bool _recovering = false;

  @override
  void initState() {
    super.initState();
    _session = widget.client.auth.currentSession;
    _subscription = widget.client.auth.onAuthStateChange.listen(
      (event) {
        if (!mounted) return;
        setState(() {
          _session = event.session;
          if (event.event == AuthChangeEvent.passwordRecovery) {
            _recovering = true;
          } else if (event.event == AuthChangeEvent.signedOut) {
            _recovering = false;
          }
        });
      },
      onError: (Object error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Authentication connection interrupted. Try again.',
              ),
            ),
          );
        }
      },
    );
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = _session?.user;
    if (user == null) {
      return AuthScreen(
        client: widget.client,
        onRecoveryVerification: (value) {
          if (mounted) setState(() => _recovering = value);
        },
      );
    }
    if (_recovering) {
      return ResetPasswordScreen(client: widget.client);
    }
    final name = user.userMetadata?['display_name'];
    return AppShell(
      key: ValueKey(user.id),
      themeMode: widget.themeMode,
      onToggleTheme: widget.onToggleTheme,
      workspaceRepository: WorkspaceRepository(widget.client),
      libraryRepository: WorkloadLibraryRepository(widget.client),
      monitoringRepository: MonitoringRepository(widget.client, user.id),
      accountEmail: user.email ?? 'Signed in',
      accountName: name is String && name.trim().isNotEmpty ? name : null,
      onSignOut: () => widget.client.auth.signOut(),
    );
  }
}
