import 'package:barcode_app_mywork/models/lecture_session.dart';
import 'package:barcode_app_mywork/models/semester_schedule.dart';
import 'package:barcode_app_mywork/models/user.dart';
import 'package:barcode_app_mywork/screens/teacher/teacher_semester_screen.dart';
import 'package:barcode_app_mywork/services/mock_attendance_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _SemesterApi extends MockAttendanceApi {
  var schedule = SemesterSchedule(
    subjectName: 'تقانات انترنت',
    studyYear: '2',
    firstSunday: DateTime.utc(2000, 1, 2),
    campusUtcOffset: const Duration(hours: 3),
    lectures: const [
      PlannedLecture(
        id: 'first',
        group: '2',
        slot: (weekNumber: 1, kind: LectureKind.practical, lectureNumber: 1),
        status: PlannedLectureStatus.started,
      ),
      PlannedLecture(
        id: 'second',
        group: '3',
        slot: (weekNumber: 2, kind: LectureKind.practical, lectureNumber: 2),
        status: PlannedLectureStatus.planned,
      ),
    ],
  );
  final skippedIds = <String>[];

  @override
  Future<SemesterSchedule> getSemesterSchedule({required User teacher}) async =>
      schedule;

  @override
  Future<void> skipPlannedLecture({
    required User teacher,
    required String lectureId,
  }) async {
    skippedIds.add(lectureId);
    schedule = schedule.withLectureStatus(
      lectureId,
      PlannedLectureStatus.skipped,
    );
  }
}

void main() {
  testWidgets(
    'a collapsed week can be opened and skipped only after confirmation',
    (
      tester,
    ) async {
      final api = _SemesterApi();
      await tester.pumpWidget(
        MaterialApp(
          home: TeacherSemesterScreen(
            api: api,
            teacher: const User(id: 'teacher'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final skip = find.text('تخطي المحاضرة');
      expect(skip, findsNothing);
      await tester.tap(find.text('الأسبوع 2'));
      await tester.pumpAndSettle();

      await tester.tap(skip);
      await tester.pumpAndSettle();
      final dialog = tester.widget<AlertDialog>(find.byType(AlertDialog));
      expect(dialog.alignment, Alignment.center);
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(api.skippedIds, isEmpty);

      await tester.tap(skip);
      await tester.pumpAndSettle();
      await tester.tap(find.text('تخطّي'));
      await tester.pumpAndSettle();
      expect(api.skippedIds, ['second']);
      expect(find.text('الفئة 3 · تم التخطي'), findsOneWidget);
    },
  );
}
