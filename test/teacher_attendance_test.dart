import 'package:barcode_app_mywork/models/attendance_entry.dart';
import 'package:barcode_app_mywork/models/attendance_submission.dart';
import 'package:barcode_app_mywork/models/lecture_session.dart';
import 'package:barcode_app_mywork/models/user.dart';
import 'package:barcode_app_mywork/screens/teacher/teacher_home_screen.dart';
import 'package:barcode_app_mywork/services/api_exception.dart';
import 'package:barcode_app_mywork/services/mock_attendance_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

const teacher = User(id: 'teacher-alpha', email: 'alpha@example.com');
const otherTeacher = User(id: 'teacher-beta');
const visitor = User(
  id: 'student-one',
  role: UserRole.student,
  fullName: 'طالب من الفئة الثانية',
  studyYear: '2',
  groupNumber: '2',
);

Future<LectureSession> createLecture(
  MockAttendanceApi api,
  User owner, {
  int number = 2,
}) => api.createSession(
  teacher: owner,
  studyYear: '2',
  groups: ['1'],
  weekNumber: 3,
  kind: LectureKind.practical,
  lectureNumber: number,
);

AttendanceRequest offlineRequest(LectureSession lecture, DateTime scanTime) =>
    AttendanceRequest(
      scan: AttendanceSubmission(
        sessionId: lecture.id,
        token: lecture.qr.token,
        scannedAt: scanTime,
      ),
      deviceId: 'test-device',
      scannedOffline: true,
    );

void main() {
  test('lecture lists are owner scoped and return the latest QR', () async {
    var now = DateTime.utc(2026, 12, 4, 10);
    final api = MockAttendanceApi(clock: () => now);
    final first = await createLecture(api, teacher, number: 1);
    final other = await createLecture(api, otherTeacher);
    now = now.add(const Duration(minutes: 1));
    final second = await createLecture(api, teacher);
    now = now.add(const Duration(minutes: 15));
    final renewed = await api.renewSession(
      teacher: teacher,
      sessionId: second.id,
    );

    final history = await api.getSessions(teacher: teacher);
    expect(history.map((lecture) => lecture.id), [second.id, first.id]);
    expect(history.first.qr.token, renewed.qr.token);
    expect(
      (await api.getSessions(teacher: otherTeacher))
          .map((lecture) => lecture.id),
      [other.id],
    );

    final hidden = throwsA(
      isA<ApiException>().having(
        (error) => error.code,
        'code',
        'sessionNotFound',
      ),
    );
    await expectLater(
      api.getAttendance(teacher: otherTeacher, sessionId: first.id),
      hidden,
    );
    await expectLater(
      api.renewSession(teacher: otherTeacher, sessionId: first.id),
      hidden,
    );
    await expectLater(
      api.getSessions(teacher: visitor),
      throwsA(
        isA<ApiException>().having(
          (error) => error.code,
          'code',
          'unauthorized',
        ),
      ),
    );
  });

  testWidgets('history cards keep live attendance and offer no QR action', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    var now = DateTime.now().toUtc();
    final api = MockAttendanceApi(clock: () => now);
    await createLecture(api, teacher, number: 1);
    now = now.add(const Duration(minutes: 16));
    final lecture = await createLecture(api, teacher);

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
    expect(find.byType(Card), findsNWidgets(2));
    expect(find.text('الحاضرون'), findsNWidgets(2));
    expect(find.byIcon(Icons.qr_code), findsNothing);
    expect(find.byTooltip('عرض رمز الحضور'), findsNothing);
    await tester.tap(find.text('الحاضرون').first);
    await tester.pumpAndSettle();
    expect(find.text('لم يُسجّل حضور أي طالب بعد.'), findsOneWidget);

    final request = offlineRequest(lecture, now);
    await expectLater(
      api.markAttendance(student: visitor, request: request),
      throwsA(
        isA<ApiException>().having(
          (error) => error.code,
          'code',
          'awaitingApproval',
        ),
      ),
    );
    await tester.tap(find.byTooltip('طلبات الحضور'));
    await tester.pumpAndSettle();
    await tester.drag(find.text(visitor.fullName!), const Offset(-220, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('قبول الطلب'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await api.markAttendance(student: visitor, request: request);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(find.text('عدد الحاضرين: 1'), findsOneWidget);
    expect(find.text(visitor.fullName!), findsOneWidget);
    expect(find.text('الفئة 2 · حضر مع فئة أخرى'), findsOneWidget);
    final records = await api.getAttendance(
      teacher: teacher,
      sessionId: lecture.id,
    );
    expect(records.single.studentId, visitor.id);
    expect(records.single.studyYear, '2');
    expect(records.single.groupNumber, '2');
    expect(records.single.scannedAt, now);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(QrImageView), findsNothing);
    await tester.tap(find.text(lecture.title));
    await tester.pumpAndSettle();
    expect(find.text(visitor.fullName!), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  test(
    'ending is owner scoped and preserves scans made before the cutoff',
    () async {
      var now = DateTime.utc(2026, 12, 6, 10);
      final api = MockAttendanceApi(clock: () => now);
      final plan = await api.getSemesterSchedule(teacher: teacher);
      final next = plan.nextLecture(
        now,
        group: '2',
        kind: LectureKind.practical,
      )!;
      final lecture = await api.startPlannedLecture(
        teacher: teacher,
        lectureId: next.id,
      );
      final beforeEnd = now.add(const Duration(minutes: 1));
      now = now.add(const Duration(minutes: 2));
      final cutoff = now;
      Matcher errorCode(String code) => throwsA(
        isA<ApiException>().having((error) => error.code, 'code', code),
      );
      await expectLater(
        api.endSession(teacher: otherTeacher, session: lecture),
        errorCode('sessionNotFound'),
      );
      expect(
        (await api.endSession(teacher: teacher, session: lecture)).endedAt,
        cutoff,
      );
      await expectLater(
        api.markAttendance(
          student: visitor,
          request: offlineRequest(lecture, cutoff),
        ),
        errorCode('sessionExpired'),
      );
      await api.markAttendance(
        student: visitor,
        request: offlineRequest(lecture, beforeEnd),
      );
      now = now.add(const Duration(minutes: 20));
      expect(
        (await api.endSession(teacher: teacher, session: lecture)).endedAt,
        cutoff,
      );
      expect((await api.getSessions(teacher: teacher)).single.isEnded, isTrue);
      expect(
        (await api.getAttendance(
          teacher: teacher,
          sessionId: lecture.id,
        )).single.scannedAt,
        beforeEnd,
      );
      await expectLater(
        api.renewSession(teacher: teacher, sessionId: lecture.id),
        errorCode('sessionEnded'),
      );
      await expectLater(
        api.startPlannedLecture(teacher: teacher, lectureId: next.id),
        errorCode('lectureUnavailable'),
      );
    },
  );

  testWidgets(
    'teacher can return to the exact active lecture QR after pressing back',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final api = MockAttendanceApi();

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
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('resume-active-lecture')), findsNothing);

      // Start the default scheduled lecture from the home hero card.
      await tester.tap(find.text('إنشاء محاضرة'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('start-default-lecture')));
      await tester.pumpAndSettle();

      final initialQr = tester.widget<QrImageView>(find.byType(QrImageView));
      expect(initialQr.key, isA<ValueKey<String>>());

      // Press Back without ending the lecture.
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('محاضرة جارية الآن'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('resume-active-lecture')),
        findsOneWidget,
      );

      // Return to the exact same lecture QR barcode.
      await tester.tap(find.byKey(const ValueKey('resume-active-lecture')));
      await tester.pumpAndSettle();

      final resumedQr = tester.widget<QrImageView>(find.byType(QrImageView));
      expect(resumedQr.key, initialQr.key);

      // End the lecture and go back: the resume banner must disappear.
      await tester.ensureVisible(find.text('إنهاء المحاضرة'));
      await tester.tap(find.text('إنهاء المحاضرة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إنهاء نهائي'));
      await tester.pumpAndSettle();

      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('محاضرة جارية الآن'), findsNothing);
      expect(find.byKey(const ValueKey('resume-active-lecture')), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'landscape create-lecture bottom sheet scrolls without overflow and reveal drawer hides redundant heading',
    (tester) async {
      tester.view.physicalSize = const Size(800, 360);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final api = MockAttendanceApi();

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
      await tester.pumpAndSettle();

      // Open Reveal side navigation and verify "القائمة الجانبية" heading is removed.
      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      expect(find.text('القائمة الجانبية'), findsNothing);
      final drawerSemester = find.descendant(
        of: find.byKey(const ValueKey('reveal-nav-menu')),
        matching: find.text('جدول الفصل'),
      );
      expect(drawerSemester, findsOneWidget);
      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();

      // Open Create Lecture sheet in landscape (360px height): zero overflow and both options reachable.
      await tester.ensureVisible(find.text('إنشاء محاضرة'));
      await tester.tap(find.text('إنشاء محاضرة'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('start-default-lecture')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('start-other-lecture')));
      expect(find.byKey(const ValueKey('start-other-lecture')), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
