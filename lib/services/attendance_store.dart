import 'dart:convert';
import 'dart:math';

import '../models/attendance_entry.dart';
import 'attendance_file_vault.dart';

abstract class AttendanceStore {
  Future<List<AttendanceEntry>> load(String studentId);
  Future<void> save(String studentId, List<AttendanceEntry> entries);
  Future<String> deviceId();
}

class FileAttendanceStore implements AttendanceStore {
  FileAttendanceStore(this._vault, {this.namespace});

  final String? namespace;

  final AttendanceFileVault _vault;
  Future<String>? _deviceId;

  String _context(String name) {
    final scope = namespace;
    return '${scope == null ? '' : base64UrlEncode(utf8.encode(scope))}/$name';
  }

  String _studentFile(String studentId) =>
      _context('student-${base64UrlEncode(utf8.encode(studentId))}.json');

  @override
  Future<List<AttendanceEntry>> load(String studentId) async {
    final raw = await _vault.read(_studentFile(studentId));
    if (raw == null) return [];
    final data = jsonDecode(raw) as List<dynamic>;
    return [
      for (final item in data)
        AttendanceEntry.fromJson(item as Map<String, dynamic>),
    ];
  }

  @override
  Future<void> save(String studentId, List<AttendanceEntry> entries) async {
    await _vault.write(
      _studentFile(studentId),
      jsonEncode(entries.map((entry) => entry.toJson()).toList()),
    );
  }

  @override
  Future<String> deviceId() async {
    final pending = _deviceId ??= _readOrCreateDeviceId();
    try {
      return await pending;
    } catch (_) {
      if (identical(_deviceId, pending)) _deviceId = null;
      rethrow;
    }
  }

  Future<String> _readOrCreateDeviceId() async {
    final context = _context('installation-id');
    final existing = await _vault.read(context);
    if (existing != null) return existing;
    final random = Random.secure();
    final id = base64UrlEncode(List.generate(16, (_) => random.nextInt(256)));
    await _vault.write(context, id);
    return id;
  }
}
