import 'package:barcode_app_mywork/models/attendance_entry.dart';
import 'package:barcode_app_mywork/services/attendance_store.dart';

class MemoryAttendanceStore implements AttendanceStore {
  final _entries = <String, List<AttendanceEntry>>{};

  @override
  Future<String> deviceId() async => 'test-device';

  @override
  Future<List<AttendanceEntry>> load(String studentId) async =>
      List.of(_entries[studentId] ?? []);

  @override
  Future<void> save(String studentId, List<AttendanceEntry> entries) async {
    _entries[studentId] = List.of(entries);
  }
}
