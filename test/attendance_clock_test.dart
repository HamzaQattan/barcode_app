import 'package:barcode_app_mywork/models/attendance_entry.dart';
import 'package:barcode_app_mywork/models/attendance_submission.dart';
import 'package:barcode_app_mywork/models/lecture_session.dart';
import 'package:barcode_app_mywork/models/user.dart';
import 'package:barcode_app_mywork/services/attendance_sync.dart';
import 'package:barcode_app_mywork/services/mock_attendance_api.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_attendance_store.dart';

void main() {
  test(
    'server decides at a connected scan; offline expiry avoids GPS and storage',
    () async {
      final serverTime = DateTime.utc(2026, 12, 4, 12);
      final phoneTime = serverTime.add(const Duration(hours: 2));
      final api = MockAttendanceApi(clock: () => serverTime);
      final lecture = await api.createSession(
        teacher: const User(id: 'teacher-clock'),
        studyYear: '2',
        groups: ['1'],
        weekNumber: 1,
        kind: LectureKind.practical,
        lectureNumber: 1,
      );
      final scan = AttendanceSubmission(
        sessionId: lecture.id,
        token: lecture.qr.token,
        scannedAt: phoneTime,
        qrExpiresAt: lecture.qr.expiresAt,
      );
      const student = User(
        id: 'student-clock',
        role: UserRole.student,
        studyYear: '2',
        groupNumber: '1',
      );
      var online = false;
      var locationReads = 0;
      final store = MemoryAttendanceStore();
      final sync = AttendanceSync(
        student: student,
        api: api,
        store: store,
        hasNetwork: () async => online,
        networkChanges: const Stream.empty(),
        readLocation: () async {
          locationReads++;
          return AttendanceLocation(
            latitude: 10,
            longitude: 20,
            accuracyMeters: 5,
            capturedAt: phoneTime,
          );
        },
      );
      addTearDown(sync.dispose);

      expect((await sync.submit(scan)).status, AttendanceStatus.rejected);
      expect(locationReads, 0);
      expect(await store.load(student.id), isEmpty);

      online = true;
      expect((await sync.submit(scan)).status, AttendanceStatus.confirmed);
      expect(locationReads, 1);
    },
  );
}
