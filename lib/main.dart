import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'cloud/cloud_gate.dart';

import 'screens/app_shell.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  // Offline demo mode is explicit; missing configuration must not silently
  // bypass cloud authentication. Widget tests still use ProcessManagerApp().
  const offline = bool.fromEnvironment('SCHEDULR_OFFLINE');
  if (offline && url.isEmpty && key.isEmpty) {
    runApp(const ProcessManagerApp());
    return;
  }
  if (url.isEmpty || key.isEmpty) {
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Schedulr needs Supabase configuration. Launch with --dart-define-from-file=supabase.config.json. For an intentional offline demo, use --dart-define=SCHEDULR_OFFLINE=true.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    );
    return;
  }
  try {
    if (!Uri.parse(url).isScheme('https') ||
        !key.startsWith('sb_publishable_')) {
      throw StateError('Provide a Supabase HTTPS URL and publishable key.');
    }
    await Supabase.initialize(url: url, publishableKey: key);
    runApp(ProcessManagerApp(client: Supabase.instance.client));
  } catch (_) {
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Supabase initialization failed. Check your project URL, publishable key and internet connection.',
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ProcessManagerApp extends StatefulWidget {
  final SupabaseClient? client;
  const ProcessManagerApp({super.key, this.client});

  @override
  State<ProcessManagerApp> createState() => _ProcessManagerAppState();
}

class _ProcessManagerAppState extends State<ProcessManagerApp> {
  ThemeMode _themeMode = ThemeMode.light;

  void _toggleTheme() {
    setState(() {
      _themeMode = _themeMode == ThemeMode.dark
          ? ThemeMode.light
          : ThemeMode.dark;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Schedulr',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: _themeMode,
      home: widget.client != null
          ? CloudGate(
              client: widget.client!,
              themeMode: _themeMode,
              onToggleTheme: _toggleTheme,
            )
          : AppShell(themeMode: _themeMode, onToggleTheme: _toggleTheme),
    );
  }
}
