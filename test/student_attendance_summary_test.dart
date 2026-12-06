import 'package:barcode_app_mywork/models/attendance_entry.dart';
import 'package:barcode_app_mywork/models/attendance_submission.dart';
import 'package:barcode_app_mywork/models/lecture_session.dart';
import 'package:barcode_app_mywork/models/subject_attendance.dart';
import 'package:barcode_app_mywork/models/user.dart';
import 'package:barcode_app_mywork/screens/student/student_home_screen.dart';
import 'package:barcode_app_mywork/services/attendance_sync.dart';
import 'package:barcode_app_mywork/services/api_exception.dart';
import 'package:barcode_app_mywork/services/mock_attendance_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_attendance_store.dart';

void main() {
  test(
    'attendance summary counts confirmed lectures once per subject',
    () async {
      final now = DateTime.utc(2026, 12, 6, 10);
      final api = MockAttendanceApi(clock: () => now);
      const student = User(
        id: 'student-a',
        role: UserRole.student,
        studyYear: '2',
        groupNumber: '1',
      );
      const teacher = User(id: 'teacher-a', subjectName: 'تقانات انترنت');
      const other = User(id: 'teacher-b', subjectName: 'الخوارزميات');

      Future<LectureSession> lecture(User owner, String group, int number) =>
          api.createSession(
            teacher: owner,
            studyYear: '2',
            groups: [group],
            weekNumber: 1,
            kind: LectureKind.practical,
            lectureNumber: number,
          );

      Future<void> scan(LectureSession session) => api.markAttendance(
        student: student,
        request: AttendanceRequest(
          scan: AttendanceSubmission(
            sessionId: session.id,
            token: session.qr.token,
            scannedAt: now,
          ),
          deviceId: 'registered-device',
          scannedOffline: true,
        ),
      );

      final own = await lecture(teacher, '1', 1);
      final visit = await lecture(teacher, '2', 2);
      await lecture(other, '1', 1);
      expect(await api.getStudentAttendanceSummary(student: student), isEmpty);

      await scan(own);
      await scan(own);
      await expectLater(
        scan(visit),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'awaitingApproval'),
        ),
      );
      final before = await api.getStudentAttendanceSummary(student: student);
      expect(before.single.subjectName, 'تقانات انترنت');
      expect(before.single.confirmedCount, 1);

      await api.reviewAttendanceVisit(
        teacher: teacher,
        sessionId: visit.id,
        studentId: student.id,
        accept: true,
      );
      final after = await api.getStudentAttendanceSummary(student: student);
      expect(after.single.confirmedCount, 2);
    },
  );

  testWidgets('student opens the subject counts from the drawer', (
    tester,
  ) async {
    const student = User(id: 'student-a', role: UserRole.student);
    final api = MockAttendanceApi();
    await tester.pumpWidget(
      MaterialApp(
        home: StudentHomeScreen(
          user: student,
          onSignOut: () async {},
          onOpenProfile: () {},
          createAttendanceSync: (user) => AttendanceSync(
            student: user,
            api: api,
            store: MemoryAttendanceStore(),
            hasNetwork: () async => false,
            networkChanges: const Stream.empty(),
            readLocation: () async => null,
          ),
          loadAttendanceSummary: () async => const [
            SubjectAttendance(
              subjectId: '1',
              subjectName: 'تقانات انترنت',
              confirmedCount: 2,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حضورك حسب المادة'));
    await tester.pumpAndSettle();
    expect(find.text('تقانات انترنت'), findsOneWidget);
    expect(find.text('مرات الحضور المؤكّد: 2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
