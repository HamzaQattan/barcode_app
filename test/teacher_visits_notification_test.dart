import 'dart:async';

import 'package:barcode_app_mywork/models/attendance_record.dart';
import 'package:barcode_app_mywork/models/attendance_visit.dart';
import 'package:barcode_app_mywork/models/user.dart';
import 'package:barcode_app_mywork/screens/teacher/teacher_home_screen.dart';
import 'package:barcode_app_mywork/services/mock_attendance_api.dart';
import 'package:barcode_app_mywork/services/teacher_visit_push.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const teacher = User(id: 'teacher-a');
const notice = 'لديك طلبات حضور من فئات أخرى.';

AttendanceVisit visit(String id, int session) => AttendanceVisit(
  sessionId: session,
  lectureTitle: 'المحاضرة $session',
  student: AttendanceRecord(
    studentId: id,
    fullName: 'طالب $id',
    groupNumber: '2',
  ),
);

class InboxApi extends MockAttendanceApi {
  List<AttendanceVisit> visits = [];

  @override
  Future<List<AttendanceVisit>> getAttendanceVisits({
    required User teacher,
  }) async => List.of(visits);

  @override
  Future<void> reviewAttendanceVisit({
    required User teacher,
    required int sessionId,
    required String studentId,
    required bool accept,
  }) async {
    visits.removeWhere(
      (item) =>
          item.sessionId == sessionId && item.student.studentId == studentId,
    );
  }
}

class FakePush implements TeacherVisitPush {
  final live = StreamController<VisitPushEvent>.broadcast();
  final taps = StreamController<VisitPushEvent>.broadcast();
  VisitPushEvent? initial;

  @override
  Stream<VisitPushEvent> get foreground => live.stream;

  @override
  Stream<VisitPushEvent> get opened => taps.stream;

  @override
  Stream<String> get registrationChanges => const Stream.empty();

  @override
  Future<VisitPushEvent?> initialEvent() async => initial;

  @override
  Future<String?> registrationId({required bool askPermission}) async => null;

  @override
  Future<void> unregister() async {}

  Future<void> close() async {
    await live.close();
    await taps.close();
  }
}

Widget home(InboxApi api, {FakePush? push}) => MaterialApp(
  home: TeacherHomeScreen(
    user: teacher,
    api: api,
    visitPush: push,
    onSignOut: () async {},
    onOpenProfile: () {},
  ),
);

void main() {
  testWidgets(
    'drawer counts unique students and alerts only when an empty inbox fills',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final api = InboxApi();
      await tester.pumpWidget(home(api));
      await tester.pumpAndSettle();

      Future<void> poll() async {
        await tester.pump(const Duration(seconds: 15));
        await tester.pumpAndSettle();
      }

      api.visits = [visit('first', 1)];
      await poll();
      expect(find.text(notice), findsOneWidget);
      api.visits = [visit('first', 1), visit('first', 2), visit('second', 1)];
      await poll();
      expect(find.text(notice), findsNothing);

      tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
      await tester.pumpAndSettle();
      final tile = find.byKey(const ValueKey('teacher-visit-inbox'));
      final badge = tester.widget<Badge>(
        find.descendant(of: tile, matching: find.byType(Badge)),
      );
      expect((badge.label as Text).data, '2');
      expect(badge.isLabelVisible, isTrue);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.text('طالب first'), findsNWidgets(2));
      expect(find.text('طالب second'), findsOneWidget);

      for (var index = 0; index < 3; index++) {
        await tester.drag(find.byType(Card).first, const Offset(-220, 0));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('قبول الطلب').first);
        await tester.pumpAndSettle();
      }
      expect(find.text('لا توجد طلبات حضور معلّقة.'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('barcode'), findsOneWidget);
      expect(find.text('المدرّس'), findsNothing);
      final emptyBadge = tester.widget<Badge>(
        find.descendant(
          of: find.byTooltip('طلبات الحضور'),
          matching: find.byType(Badge),
        ),
      );
      expect(emptyBadge.isLabelVisible, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      api.visits = [visit('third', 3)];
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      final refilledBadge = tester.widget<Badge>(
        find.descendant(of: find.byTooltip('طلبات الحضور'), matching: find.byType(Badge)),
      );
      expect(refilledBadge.isLabelVisible, isTrue);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(notice), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'cold notification opens its own inbox and duplicate events stay quiet',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final api = InboxApi()..visits = [visit('first', 1)];
      final push = FakePush()
        ..initial = const VisitPushEvent(
          teacherId: 'teacher-a',
          cycleId: 'initial',
        );
      addTearDown(push.close);

      await tester.pumpWidget(home(api, push: push));
      await tester.pumpAndSettle();
      expect(find.text('طالب first'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      push.taps.add(
        const VisitPushEvent(teacherId: 'teacher-b', cycleId: 'other'),
      );
      push.live.add(
        const VisitPushEvent(teacherId: 'teacher-a', cycleId: 'initial'),
      );
      await tester.pumpAndSettle();
      expect(find.text('طالب first'), findsNothing);
      expect(find.text(notice), findsNothing);

      push.live.add(
        const VisitPushEvent(teacherId: 'teacher-a', cycleId: 'new'),
      );
      await tester.pumpAndSettle();
      expect(find.text(notice), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      push.live.add(
        const VisitPushEvent(teacherId: 'teacher-a', cycleId: 'new'),
      );
      await tester.pumpAndSettle();
      expect(find.text(notice), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
