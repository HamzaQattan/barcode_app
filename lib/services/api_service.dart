import 'package:flutter/foundation.dart';

import 'attendance_api.dart';
import 'attendance_device.dart';
import 'campus_boundary.dart';
import 'http_attendance_api.dart';
import 'mock_attendance_api.dart';

final AttendanceApi attendanceApi = buildAttendanceApi(
  const String.fromEnvironment('API_BASE_URL'),
);

AttendanceApi buildAttendanceApi(
  String configuredUrl, {
  bool allowDemo = kDebugMode || kProfileMode,
}) {
  final url = configuredUrl.trim();
  if (url.isEmpty) {
    if (!allowDemo) {
      throw const FormatException('A production API URL is required');
    }
    return MockAttendanceApi(
      campus: CampusBoundary.fromEnvironment(),
      demoSubjectName: const String.fromEnvironment(
        'DEMO_SUBJECT_NAME',
        defaultValue: 'تقانات انترنت',
      ),
    );
  }
  return HttpAttendanceApi(
    baseUrl: Uri.parse(url),
    scheduleVault: attendanceFileVault,
    hasNetwork: hasNetworkConnection,
    canRegisterStudents: const bool.fromEnvironment(
      'STUDENT_REGISTRATION_ENABLED',
    ),
  );
}
