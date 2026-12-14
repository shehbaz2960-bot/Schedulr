import 'package:supabase_flutter/supabase_flutter.dart';

class MonitorDevice {
  final String name;
  final bool connected;
  final DateTime? lastSeen;
  final DateTime? pairedAt;
  final Map<String, dynamic>? snapshot;

  const MonitorDevice({
    required this.name,
    required this.connected,
    this.lastSeen,
    this.pairedAt,
    this.snapshot,
  });

  factory MonitorDevice.fromJson(Map<String, dynamic> row) {
    final raw = row['snapshot'];
    return MonitorDevice(
      name: row['device_name']?.toString() ?? 'Windows computer',
      connected: row['connected'] == true,
      lastSeen: DateTime.tryParse(row['last_seen_at']?.toString() ?? ''),
      pairedAt: DateTime.tryParse(row['paired_at']?.toString() ?? ''),
      snapshot: raw is Map ? Map<String, dynamic>.from(raw) : null,
    );
  }

  bool isOnline(DateTime now) =>
      connected &&
      snapshot != null &&
      lastSeen != null &&
      now.difference(lastSeen!).inSeconds < 20;
}

class DevicePairingCode {
  final String code;
  final String deviceName;
  final DateTime expiresAt;

  const DevicePairingCode({
    required this.code,
    required this.deviceName,
    required this.expiresAt,
  });

  factory DevicePairingCode.fromJson(Map<String, dynamic> json) {
    final code = json['pairing_code']?.toString() ?? '';
    final name = json['device_name']?.toString() ?? '';
    final expiresAt = DateTime.tryParse(json['expires_at']?.toString() ?? '');
    if (!RegExp(r'^[0-9A-F]{16}$').hasMatch(code) ||
        name.isEmpty ||
        expiresAt == null) {
      throw const FormatException('Supabase returned an invalid pairing code.');
    }
    return DevicePairingCode(
      code: code,
      deviceName: name,
      expiresAt: expiresAt,
    );
  }

  String get formattedCode =>
      '${code.substring(0, 4)}-${code.substring(4, 8)}-'
      '${code.substring(8, 12)}-${code.substring(12, 16)}';
}

class MonitoringRepository {
  final SupabaseClient client;
  final String userId;
  const MonitoringRepository(this.client, this.userId);

  Future<MonitorDevice?> load() async {
    final rows = await client
        .from('monitoring_devices')
        .select('device_name, connected, paired_at, last_seen_at, snapshot')
        .eq('user_id', userId)
        .limit(1);
    return rows.isEmpty ? null : MonitorDevice.fromJson(rows.first);
  }

  Future<DevicePairingCode> createPairingCode({
    required String deviceName,
  }) async {
    final response = await client.rpc(
      'create_monitoring_pairing_code',
      params: {'p_device_name': deviceName.trim()},
    );
    if (response is! Map) {
      throw const FormatException(
        'The pairing service returned an unexpected response.',
      );
    }
    return DevicePairingCode.fromJson(Map<String, dynamic>.from(response));
  }

  Future<void> disconnect() async {
    await client.rpc('disconnect_monitoring_device');
  }
}
