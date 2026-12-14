import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../cloud/monitoring.dart';

class DevicePairingScreen extends StatefulWidget {
  final MonitoringRepository repository;

  const DevicePairingScreen({super.key, required this.repository});

  @override
  State<DevicePairingScreen> createState() => _DevicePairingScreenState();
}

class _DevicePairingScreenState extends State<DevicePairingScreen> {
  final _nameController = TextEditingController(text: 'My Windows PC');
  Timer? _timer;
  DevicePairingCode? _pairingCode;
  DateTime? _issuedAt;
  bool _busy = false;
  bool _checking = false;
  bool _paired = false;
  int _secondsRemaining = 0;
  String? _error;
  DateTime? _lastStatusCheck;

  @override
  void dispose() {
    _timer?.cancel();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _generateCode() async {
    final name = _nameController.text.trim();
    if (name.isEmpty || name.length > 80) {
      setState(
        () => _error = 'Enter a device name between 1 and 80 characters.',
      );
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _paired = false;
      _pairingCode = null;
    });
    _timer?.cancel();

    try {
      final result = await widget.repository.createPairingCode(
        deviceName: name,
      );
      if (!mounted) return;
      setState(() {
        _pairingCode = result;
        _issuedAt = DateTime.now();
        _secondsRemaining = result.expiresAt
            .difference(DateTime.now())
            .inSeconds
            .clamp(0, 300)
            .toInt();
        _lastStatusCheck = null;
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _paired) return;
        final remaining = result.expiresAt.difference(DateTime.now()).inSeconds;
        setState(() => _secondsRemaining = remaining.clamp(0, 300).toInt());
        if (remaining <= 0) {
          _timer?.cancel();
        } else {
          final lastCheck = _lastStatusCheck;
          if (lastCheck == null ||
              DateTime.now().difference(lastCheck).inSeconds >= 3) {
            _checkForPairing();
          }
        }
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = _friendlyError(error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendlyError(Object error) {
    final message = error.toString();
    if (message.contains('30 seconds')) {
      return 'A code was generated recently. Wait a few seconds before requesting another.';
    }
    if (message.contains('Sign in')) {
      return 'Your session has expired. Sign in again and retry.';
    }
    return 'Could not generate a pairing code. Check your connection and try again.';
  }

  Future<void> _checkForPairing() async {
    if (_checking || _paired || _pairingCode == null || _issuedAt == null) {
      return;
    }
    _checking = true;
    _lastStatusCheck = DateTime.now();
    try {
      final device = await widget.repository.load().timeout(
        const Duration(seconds: 8),
      );
      final issuedAt = _issuedAt;
      final pairingCode = _pairingCode;
      if (!mounted ||
          device == null ||
          !device.connected ||
          device.pairedAt == null ||
          issuedAt == null ||
          pairingCode == null) {
        return;
      }
      final isNewPairing = !device.pairedAt!.isBefore(
        issuedAt.subtract(const Duration(seconds: 2)),
      );
      if (isNewPairing && device.name == pairingCode.deviceName) {
        _timer?.cancel();
        setState(() {
          _paired = true;
          _secondsRemaining = 0;
        });
      }
    } catch (_) {
      // A transient read failure should not invalidate the displayed code.
    } finally {
      _checking = false;
    }
  }

  Future<void> _copy(String value, String label) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$label copied to clipboard.')));
  }

  String get _pairCommand =>
      r'.\monitor_agent\.venv\Scripts\python.exe monitor_agent\cloud_agent.py pair';

  String get _runCommand =>
      r'.\monitor_agent\.venv\Scripts\python.exe monitor_agent\cloud_agent.py run --share-process-list';

  String _formatTime(int seconds) {
    final minutes = seconds ~/ 60;
    final remainder = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${remainder.toString().padLeft(2, '0')}';
  }

  Widget _sectionCard({required Widget child}) => Card(
    margin: EdgeInsets.zero,
    child: Padding(padding: const EdgeInsets.all(18), child: child),
  );

  Widget _commandCard(String title, String command) => _sectionCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        SelectableText(
          command,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => _copy(command, 'Command'),
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Copy command'),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final code = _pairingCode;
    final expired = code != null && _secondsRemaining <= 0 && !_paired;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Connect Windows PC')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Icon(Icons.devices_rounded, size: 48, color: colors.primary),
                const SizedBox(height: 12),
                Text(
                  _paired
                      ? 'Computer paired successfully'
                      : 'Pair your Windows computer',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Generate a one-time code here, then enter it in the Schedulr Windows agent. This same flow works from the web app and Android app.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                if (code == null) ...[
                  _sectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Device details',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          key: const Key('pairingDeviceNameField'),
                          controller: _nameController,
                          enabled: !_busy,
                          maxLength: 80,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Windows device name',
                            hintText: 'e.g. My Windows PC',
                            prefixIcon: Icon(Icons.computer_rounded),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'One Windows computer is supported per account. Pairing a new computer replaces the currently paired computer and invalidates its old credential.',
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            key: const Key('generatePairingCodeButton'),
                            onPressed: _busy ? null : _generateCode,
                            icon: _busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.qr_code_2_rounded),
                            label: Text(
                              _busy
                                  ? 'Generating code…'
                                  : 'Generate pairing code',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (_paired) ...[
                  _sectionCard(
                    child: Column(
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          color: colors.primary,
                          size: 52,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          code.deviceName,
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'The one-time code was accepted and the Windows device is now paired.',
                        ),
                        const SizedBox(height: 12),
                        const Chip(
                          avatar: Icon(Icons.verified_rounded, size: 18),
                          label: Text('Device paired'),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Now start the monitoring agent on the Windows computer. The device will show as online after its first telemetry upload.',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _commandCard('Start monitoring on Windows', _runCommand),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    child: const Text('Done — open System Monitor'),
                  ),
                ] else if (expired) ...[
                  _sectionCard(
                    child: Column(
                      children: [
                        Icon(
                          Icons.timer_off_outlined,
                          color: colors.error,
                          size: 44,
                        ),
                        const SizedBox(height: 8),
                        const Text('This pairing code has expired.'),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: _generateCode,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Generate a new code'),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  _sectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          'Your one-time pairing code',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 14),
                        SelectableText(
                          code.formattedCode,
                          key: const Key('pairingCodeValue'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 2,
                            fontFamily: 'monospace',
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextButton.icon(
                          onPressed: () =>
                              _copy(code.formattedCode, 'Pairing code'),
                          icon: const Icon(Icons.copy),
                          label: const Text('Copy code'),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Expires in ${_formatTime(_secondsRemaining)}',
                          style: TextStyle(
                            color: expired ? colors.error : colors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: (_secondsRemaining / 300)
                              .clamp(0, 1)
                              .toDouble(),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Keep this code private. It can be used once and expires after five minutes.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _sectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'On your Windows computer',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          '1. Open PowerShell in the Schedulr agent folder or project root.',
                        ),
                        const SizedBox(height: 6),
                        const Text('2. Run the pairing command below.'),
                        const SizedBox(height: 6),
                        const Text(
                          '3. Confirm consent, then paste the code when prompted.',
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          '4. Leave this screen open. It checks for the pairing automatically.',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _commandCard(
                    'Current developer-build pairing command',
                    _pairCommand,
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: TextButton(
                      onPressed: _busy
                          ? null
                          : () {
                              _timer?.cancel();
                              setState(() => _pairingCode = null);
                            },
                      child: const Text('Cancel pairing'),
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(color: colors.error),
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
