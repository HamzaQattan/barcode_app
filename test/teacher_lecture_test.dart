import 'dart:async';

import 'package:barcode_app_mywork/models/lecture_session.dart';
import 'package:barcode_app_mywork/models/qr_data.dart';
import 'package:barcode_app_mywork/models/semester_schedule.dart';
import 'package:barcode_app_mywork/models/user.dart';
import 'package:barcode_app_mywork/screens/teacher/teacher_home_screen.dart';
import 'package:barcode_app_mywork/screens/teacher/teacher_lecture_screen.dart';
import 'package:barcode_app_mywork/services/api_exception.dart';
import 'package:barcode_app_mywork/services/mock_attendance_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

const teacher = User(id: 'teacher-a');

void main() {
  test(
    'QR round trips, expires after 15 minutes, and renews for the same lecture',
    () async {
      var now = DateTime.utc(2026, 12, 1, 10);
      final api = MockAttendanceApi(clock: () => now);
      final lecture = await api.createSession(
        teacher: teacher,
        studyYear: '2',
        groups: ['2', '1', '2'],
        weekNumber: 3,
        kind: LectureKind.practical,
        lectureNumber: 2,
      );
      final qr = QrData.tryParse(lecture.qr.encode())!;
      expect(lecture.groups, ['1', '2']);
      expect(qr.sessionId, lecture.id);
      expect(qr.token, lecture.qr.token);
      expect(qr.expiresAt, now.add(const Duration(minutes: 15)));
      expect(
        qr.isExpiredAt(qr.expiresAt.subtract(const Duration(seconds: 1))),
        isFalse,
      );
      expect(qr.isExpiredAt(qr.expiresAt), isTrue);
      expect(QrData.tryParse('https://example.com'), isNull);
      expect(QrData.tryParse('{"s":1,"t":"","e":1}'), isNull);

      await expectLater(
        api.renewSession(teacher: teacher, sessionId: lecture.id),
        throwsA(
          isA<ApiException>().having(
            (error) => error.code,
            'code',
            'qrStillActive',
          ),
        ),
      );
      now = now.add(const Duration(minutes: 15));
      final renewed = await api.renewSession(
        teacher: teacher,
        sessionId: lecture.id,
      );
      expect(renewed.id, lecture.id);
      expect(renewed.createdAt, lecture.createdAt);
      expect(renewed.title, lecture.title);
      expect(renewed.qr.token, isNot(qr.token));
      expect(renewed.qr.expiresAt, now.add(const Duration(minutes: 15)));
    },
  );

  test(
    'invalid groups and unknown lectures return actionable errors',
    () async {
      final api = MockAttendanceApi();
      await expectLater(
        api.createSession(
          teacher: teacher,
          studyYear: '2',
          groups: ['5'],
          weekNumber: 3,
          kind: LectureKind.practical,
          lectureNumber: 2,
        ),
        throwsA(
          isA<ApiException>().having(
            (error) => error.code,
            'code',
            'invalidSessionData',
          ),
        ),
      );
      await expectLater(
        api.renewSession(teacher: teacher, sessionId: 99),
        throwsA(
          isA<ApiException>().having(
            (error) => error.code,
            'code',
            'sessionNotFound',
          ),
        ),
      );
    },
  );

  test(
    'semester reserves slots per group and advances on Sunday campus time',
    () async {
      var now = DateTime.utc(2026, 12, 6, 8);
      final api = MockAttendanceApi(
        clock: () => now,
        firstSunday: DateTime.utc(2026, 12, 6),
      );
      var plan = await api.getSemesterSchedule(teacher: teacher);
      expect(plan.teachingWeekAt(DateTime.utc(2026, 12, 12, 20, 59)), isNull);
      expect(plan.teachingWeekAt(DateTime.utc(2026, 12, 12, 21)), 2);
      PlannedLecture? next(String group) =>
          plan.nextLecture(now, group: group, kind: LectureKind.practical);
      final first = next('1')!;
      expect(first.slot.lectureNumber, 1);
      expect(
        plan.lectures.map((item) => item.slot.weekNumber).toSet().length,
        14,
      );
      await api.startPlannedLecture(teacher: teacher, lectureId: first.id);
      plan = await api.getSemesterSchedule(teacher: teacher);
      expect(next('1')!.slot.lectureNumber, 2);
      expect(next('2')!.slot.lectureNumber, 1);
      await api.skipPlannedLecture(teacher: teacher, lectureId: next('1')!.id);
      plan = await api.getSemesterSchedule(teacher: teacher);
      expect(next('1'), isNull);
      now = now.add(const Duration(days: 7));
      expect(next('1')!.slot.weekNumber, 2);
      expect(next('1')!.slot.lectureNumber, 1);
    },
  );

  testWidgets(
    'automatic semester slot displays QR and enables renewal only at expiry',
    (tester) async {
      var now = DateTime.utc(2026, 12, 6, 8);
      final api = MockAttendanceApi(clock: () => now);
      await tester.pumpWidget(
        MaterialApp(
          home: TeacherLectureScreen(
            api: api,
            teacher: teacher,
            clock: () => now,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('الفئة 2').last);
      await tester.pumpAndSettle();
      expect(find.byType(TextFormField), findsNothing);
      final week = find.text('الأسبوع 1');
      expect(week, findsOneWidget);
      expect(find.text('عملي · المحاضرة 1'), findsNothing);
      final weekBeforeKind = tester.getTopLeft(week).dy;
      final kindField = find.byType(DropdownButtonFormField<LectureKind>);
      await tester.tap(kindField);
      await tester.pumpAndSettle();
      await tester.tap(find.text('عملي').last);
      await tester.pumpAndSettle();
      final summary = find.text('عملي · المحاضرة 1');
      expect(tester.getTopLeft(week).dy, lessThan(weekBeforeKind));
      expect(
        tester.getTopLeft(week).dy,
        greaterThan(
          tester
              .getBottomLeft(find.byType(DropdownButtonFormField<LectureKind>))
              .dy,
        ),
      );
      expect(
        tester.getTopLeft(summary).dy,
        greaterThan(tester.getBottomLeft(week).dy),
      );
      await tester.tap(find.text('إظهار رمز الحضور'));
      await tester.pumpAndSettle();
      final first = tester.widget<QrImageView>(find.byType(QrImageView));
      expect(first.size, inInclusiveRange(180, 220));
      final renew = find.widgetWithText(OutlinedButton, 'تجديد الرمز');
      expect(tester.widget<OutlinedButton>(renew).onPressed, isNull);
      now = now.add(const Duration(minutes: 15));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(QrImageView), findsNothing);
      expect(tester.widget<OutlinedButton>(renew).onPressed, isNotNull);
      await tester.tap(renew);
      await tester.pumpAndSettle();
      expect(
        tester.widget<QrImageView>(find.byType(QrImageView)).key,
        isNot(first.key),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('cached lecture stays actionable during timetable refresh', (
    tester,
  ) async {
    final now = DateTime.utc(2026, 12, 6, 8);
    final api = _SlowTimetableApi(() => now);
    final plan = await api.getCachedSemesterSchedule(teacher: teacher);
    final first = plan.nextLecture(
      now,
      group: '2',
      kind: LectureKind.practical,
    )!;
    await api.startPlannedLecture(teacher: teacher, lectureId: first.id);

    await tester.pumpWidget(
      MaterialApp(
        home: TeacherLectureScreen(
          api: api,
          teacher: teacher,
          clock: () => now,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الفئة 2').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<LectureKind>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('نظري').last);
    await tester.pumpAndSettle();
    expect(find.text('نظري · المحاضرة 1'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<LectureKind>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('عملي').last);
    await tester.pumpAndSettle();

    expect(api.refresh.isCompleted, isFalse);
    expect(find.text('عملي · المحاضرة 2'), findsOneWidget);
    await tester.tap(find.text('إظهار رمز الحضور'));
    await tester.pumpAndSettle();
    expect(find.byType(QrImageView), findsOneWidget);
    api.refresh.complete(plan);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the weekend QR preview stays out of the lecture history', (
    tester,
  ) async {
    final saturday = DateTime.utc(2026, 12, 5, 8);
    final api = MockAttendanceApi(clock: () => saturday);
    await tester.pumpWidget(
      MaterialApp(
        home: TeacherLectureScreen(
          api: api,
          teacher: teacher,
          clock: () => saturday,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final start = find.widgetWithText(FilledButton, 'إظهار رمز الحضور');
    expect(tester.widget<FilledButton>(start).onPressed, isNull);
    await tester.tap(find.text('معاينة شاشة الباركود'));
    await tester.pumpAndSettle();
    expect(find.text('معاينة الباركود'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(await api.getSessions(teacher: teacher), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('an offline snapshot offers ending and keeps the QR hidden', (
    tester,
  ) async {
    final now = DateTime.utc(2026, 12, 6, 8);
    final api = MockAttendanceApi(clock: () => now);
    final session = await api.createSession(
      teacher: teacher,
      studyYear: '2',
      groups: ['2'],
      weekNumber: 1,
      kind: LectureKind.practical,
      lectureNumber: 1,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: TeacherLectureScreen(
          api: api,
          teacher: teacher,
          clock: () => now,
          initialSession: session.asOfflineCache(),
        ),
      ),
    );
    expect(find.textContaining('آخر حالة محفوظة'), findsOneWidget);
    expect(find.byType(QrImageView), findsNothing);
    expect(find.text('تجديد الرمز'), findsNothing);
    await tester.tap(find.text('إنهاء المحاضرة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنهاء نهائي'));
    await tester.pumpAndSettle();
    expect(find.text('انتهت المحاضرة'), findsOneWidget);
    expect(find.byType(QrImageView), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('QR fits a narrow screen and ending requires confirmation', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(260, 600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final now = DateTime.utc(2026, 12, 6, 8);
    final api = MockAttendanceApi(clock: () => now);
    final plan = await api.getSemesterSchedule(teacher: teacher);
    final next = plan.nextLecture(
      now,
      group: '2',
      kind: LectureKind.practical,
    )!;
    final session = await api.startPlannedLecture(
      teacher: teacher,
      lectureId: next.id,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TeacherLectureScreen(
          api: api,
          teacher: teacher,
          initialSession: session,
          clock: () => now,
        ),
      ),
    );
    final qr = find.byType(QrImageView);
    expect(tester.getSize(qr), const Size.square(180));
    final end = find.widgetWithText(OutlinedButton, 'إنهاء المحاضرة');
    await tester.ensureVisible(end);
    await tester.pumpAndSettle();
    await tester.tap(end);
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect((await api.getSessions(teacher: teacher)).single.isEnded, isFalse);
    expect(qr, findsOneWidget);

    await tester.tap(end);
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنهاء نهائي'));
    await tester.pumpAndSettle();
    expect(find.text('انتهت المحاضرة'), findsOneWidget);
    expect(qr, findsNothing);
    expect(find.text('تجديد الرمز'), findsNothing);
    expect(find.text('عرض الحاضرين'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'home lecture button offers default immediate start or other lecture with schedule match',
    (tester) async {
      final now = DateTime.now().toUtc();
      final nextSunday = DateTime.utc(now.year, now.month, now.day).add(
        Duration(days: (DateTime.sunday - now.weekday + 7) % 7 + 7),
      );
      final api = MockAttendanceApi(
        clock: () => now,
        firstSunday: nextSunday,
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
      await tester.pumpAndSettle();

      // Open choice sheet and start the default lecture directly without form entry.
      await tester.tap(find.text('إنشاء محاضرة'));
      await tester.pumpAndSettle();
      expect(find.text('المحاضرة الافتراضية'), findsOneWidget);
      expect(find.text('محاضرة أخرى'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('start-default-lecture')));
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);
      final afterDefault = await api.getSemesterSchedule(teacher: teacher);
      expect(
        afterDefault.lectures.where(
          (item) => item.status == PlannedLectureStatus.started,
        ),
        hasLength(1),
      );

      // Return home, pick "other lecture" ahead of time, and verify automatic match.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('إنشاء محاضرة'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('start-other-lecture')));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('الفئة 2').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<LectureKind>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('نظري').last);
      await tester.pumpAndSettle();
      expect(find.text('الأسبوع 1'), findsOneWidget);
      expect(find.text('نظري · المحاضرة 1'), findsOneWidget);

      await tester.tap(find.text('إظهار رمز الحضور'));
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);

      final afterOther = await api.getSemesterSchedule(teacher: teacher);
      expect(
        afterOther.lectures.where(
          (item) => item.status == PlannedLectureStatus.started,
        ),
        hasLength(2),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

class _SlowTimetableApi extends MockAttendanceApi {
  _SlowTimetableApi(DateTime Function() clock) : super(clock: clock);

  final refresh = Completer<SemesterSchedule>();

  @override
  Future<SemesterSchedule> getSemesterSchedule({required User teacher}) =>
      refresh.future;
}
