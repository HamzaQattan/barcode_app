import 'package:barcode_app_mywork/models/attendance_entry.dart';
import 'package:barcode_app_mywork/models/attendance_submission.dart';
import 'package:barcode_app_mywork/models/group_attendance_table.dart';
import 'package:barcode_app_mywork/models/lecture_session.dart';
import 'package:barcode_app_mywork/models/user.dart';
import 'package:barcode_app_mywork/screens/teacher/teacher_home_screen.dart';
import 'package:barcode_app_mywork/widgets/app_chrome.dart';
import 'package:barcode_app_mywork/services/api_exception.dart';
import 'package:barcode_app_mywork/services/mock_attendance_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:flutter_test/flutter_test.dart';

const teacher = User(id: 'teacher-table');
const otherTeacher = User(id: 'teacher-other');
final now = DateTime.utc(2026, 12, 4, 10);

Future<User> register(
  MockAttendanceApi api,
  String universityNumber,
) async => (await api.registerStudent(
  universityNumber: universityNumber,
  password: 'example123',
  deviceId: 'installation-$universityNumber',
)).user;

Future<LectureSession> create(
  MockAttendanceApi api, {
  String group = '1',
  int week = 3,
  LectureKind kind = LectureKind.theoretical,
  User owner = teacher,
}) => api.createSession(
  teacher: owner,
  studyYear: '2',
  groups: [group],
  weekNumber: week,
  kind: kind,
  lectureNumber: 2,
);

AttendanceRequest scan(LectureSession lecture) => AttendanceRequest(
  scan: AttendanceSubmission(
    sessionId: lecture.id,
    token: lecture.qr.token,
    scannedAt: now,
  ),
  deviceId: 'device-table-test',
  scannedOffline: true,
);

Future<GroupAttendanceTable> groupTable(
  MockAttendanceApi api, {
  User owner = teacher,
  String group = '2',
}) =>
    api.getGroupAttendance(teacher: owner, studyYear: '2', groupNumber: group);

void main() {
  test(
    'visits join the home group and identical slots share one column',
    () async {
      final api = MockAttendanceApi(clock: () => now);
      final visitor = await register(api, '20260001');
      final classmate = await register(api, '20260002');
      final otherGroup = await register(api, '20260003');

      final visited = await create(api);
      await expectLater(
        api.markAttendance(student: visitor, request: scan(visited)),
        throwsA(
          isA<ApiException>().having(
            (error) => error.code,
            'code',
            'awaitingApproval',
          ),
        ),
      );
      final request = (await api.getAttendanceVisits(teacher: teacher)).single;
      expect(request.originalGroupNumber, '2');
      expect(request.attendedGroupNumber, '1');
      expect(request.weekNumber, 3);
      await api.reviewAttendanceVisit(
        teacher: teacher,
        sessionId: visited.id,
        studentId: visitor.id,
        accept: true,
      );
      await create(api, group: '2', week: 2, kind: LectureKind.practical);
      await create(api, group: '2', week: 1, owner: otherTeacher);

      final table = await groupTable(api);
      expect(
        table.students.map((student) => student.id),
        unorderedEquals([visitor.id, classmate.id]),
      );
      expect(table.columns.map((column) => column.slot.weekNumber), [2, 3]);
      expect(
        table.columns.first.statusFor(visitor.id),
        GroupAttendanceStatus.notRecorded,
      );
      expect(
        table.columns.last.statusFor(visitor.id),
        GroupAttendanceStatus.present,
      );
      expect(
        table.columns.last.statusFor(classmate.id),
        GroupAttendanceStatus.notApplicable,
      );

      final firstGroup = await groupTable(api, group: '1');
      expect(firstGroup.students.single.id, otherGroup.id);
      expect(firstGroup.columns.single.presentStudentIds, isEmpty);

      await create(api, group: '2');
      final combined = await groupTable(api);
      expect(combined.columns, hasLength(2));
      expect(
        combined.columns.last.statusFor(visitor.id),
        GroupAttendanceStatus.present,
      );
      expect(
        combined.columns.last.statusFor(classmate.id),
        GroupAttendanceStatus.notRecorded,
      );
    },
  );

  test(
    'visit review checks lecture ownership and cannot reverse a rejection',
    () async {
      final api = MockAttendanceApi(clock: () => now);
      final student = await register(api, '20260001');
      final younger = await register(api, '20260004');
      final lecture = await create(api);
      final request = scan(lecture);

      Future<void> change(User owner, User target, bool present) =>
          api.reviewAttendanceVisit(
            teacher: owner,
            sessionId: lecture.id,
            studentId: target.id,
            accept: present,
          );

      Matcher errorCode(String code) => throwsA(
        isA<ApiException>().having((error) => error.code, 'code', code),
      );
      await expectLater(
        api.markAttendance(student: student, request: request),
        errorCode('awaitingApproval'),
      );
      await expectLater(
        change(otherTeacher, student, false),
        errorCode('sessionNotFound'),
      );
      await expectLater(
        change(teacher, younger, true),
        errorCode('visitUnavailable'),
      );
      await change(teacher, student, false);
      await expectLater(
        api.markAttendance(student: student, request: request),
        errorCode('visitRejected'),
      );
      expect(
        await api.getAttendance(teacher: teacher, sessionId: lecture.id),
        isEmpty,
      );

      await expectLater(
        change(teacher, student, true),
        errorCode('visitUnavailable'),
      );
    },
  );

  testWidgets('teacher approves a visit and sees it in the home group table', (
    tester,
  ) async {
    final api = MockAttendanceApi(clock: () => now);
    final student = await register(api, '20260001');
    final lecture = await create(api);
    await create(api, group: '2', week: 2, kind: LectureKind.practical);
    await expectLater(
      api.markAttendance(student: student, request: scan(lecture)),
      throwsA(
        isA<ApiException>().having(
          (error) => error.code,
          'code',
          'awaitingApproval',
        ),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TeacherHomeScreen(
          user: teacher,
          api: api,
          onSignOut: () async {},
          onOpenProfile: () {},
        ),
      ),
    );
    await tester.tap(find.text('سجل المحاضرات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(lecture.title));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('طلبات الحضور').last);
    await tester.pumpAndSettle();
    expect(find.text('طلبات الحضور من غير فئة'), findsOneWidget);
    expect(find.text('فئة الطالب'), findsOneWidget);
    expect(find.text('الفئة التي حضر بها'), findsOneWidget);
    expect(find.text(formatNumericDate(now)), findsOneWidget);

    // First swipe (even a long drag) stops open revealing both accept & reject.
    await tester.timedDrag(
      find.text('ضوء القمر'),
      const Offset(-450, 0),
      const Duration(milliseconds: 250),
    );
    await tester.pumpAndSettle();
    expect(find.text('قبول'), findsOneWidget);
    expect(find.text('رفض'), findsOneWidget);
    expect(find.text('ضوء القمر'), findsOneWidget);

    // Second swipe accepts the visit request.
    await tester.timedDrag(
      find.byType(Slidable),
      const Offset(-450, 0),
      const Duration(milliseconds: 250),
    );
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('ضوء القمر'), findsOneWidget);
    expect(find.text('الفئة 2 · حضر مع فئة أخرى'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('جداول الفئات'));
    await tester.pumpAndSettle();

    final menus = find.byType(DropdownButtonFormField<String>);
    await tester.tap(menus.at(0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('السنة الثانية').last);
    await tester.pumpAndSettle();
    await tester.tap(menus.at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الفئة 2').last);
    await tester.pumpAndSettle();

    expect(find.byType(PaginatedDataTable), findsOneWidget);
    expect(find.text('الطالب'), findsOneWidget);
    expect(find.text('ضوء القمر'), findsOneWidget);
    expect(find.text('حاضر'), findsOneWidget);
    expect(find.text('الأسبوع 2 · عملي\nالمحاضرة 2'), findsOneWidget);
    expect(find.text('الأسبوع 3 · نظري\nالمحاضرة 2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
