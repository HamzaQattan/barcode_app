import 'group_attendance_table.dart';
import 'lecture_session.dart';
import 'qr_data.dart';

enum PlannedLectureStatus {
  planned,
  started,
  skipped,
  pendingSync,
  syncRejected,
}

class OfflineLectureGrant {
  const OfflineLectureGrant({
    required this.sessionId,
    required this.token,
    required this.validFrom,
    required this.validUntil,
  });

  final int sessionId;
  final String token;
  final DateTime validFrom;
  final DateTime validUntil;

  Map<String, Object> toJson() => {
    'sessionId': sessionId,
    'token': token,
    'validFrom': validFrom.toIso8601String(),
    'validUntil': validUntil.toIso8601String(),
  };

  QrData? activate(DateTime now) {
    if (now.isBefore(validFrom) || !now.isBefore(validUntil)) return null;
    final nominalExpiry = now.add(const Duration(minutes: 15));
    return QrData(
      sessionId: sessionId,
      token: token,
      expiresAt: nominalExpiry.isBefore(validUntil)
          ? nominalExpiry
          : validUntil,
    );
  }
}

class PlannedLecture {
  const PlannedLecture({
    required this.id,
    required this.group,
    required this.slot,
    required this.status,
    this.offlineGrant,
  });

  final String id;
  final String group;
  final LectureSlot slot;
  final PlannedLectureStatus status;
  final OfflineLectureGrant? offlineGrant;

  String get title =>
      'الأسبوع ${slot.weekNumber} · ${slot.kind.label} · المحاضرة ${slot.lectureNumber}';
}

class SemesterSchedule {
  SemesterSchedule({
    required this.subjectName,
    required this.studyYear,
    required this.firstSunday,
    required this.campusUtcOffset,
    required Iterable<PlannedLecture> lectures,
  }) : lectures = List.unmodifiable(lectures);

  final String subjectName;
  final String studyYear;

  /// A campus calendar date represented as midnight UTC, without an offset.
  final DateTime firstSunday;
  final Duration campusUtcOffset;
  final List<PlannedLecture> lectures;

  Map<String, Object> toJson() => {
    'subjectName': subjectName,
    'studyYear': studyYear,
    'firstSunday': firstSunday.toIso8601String(),
    'campusUtcOffsetMinutes': campusUtcOffset.inMinutes,
    'lectures': [
      for (final lecture in lectures)
        {
          'id': lecture.id,
          'groupNumber': lecture.group,
          'weekNumber': lecture.slot.weekNumber,
          'kind': lecture.slot.kind.name,
          'lectureNumber': lecture.slot.lectureNumber,
          'status': lecture.status.name,
          if (lecture.offlineGrant case final grant?)
            'offlineGrant': grant.toJson(),
        },
    ],
  };

  SemesterSchedule withLectureStatus(String id, PlannedLectureStatus status) =>
      SemesterSchedule(
        subjectName: subjectName,
        studyYear: studyYear,
        firstSunday: firstSunday,
        campusUtcOffset: campusUtcOffset,
        lectures: [
          for (final lecture in lectures)
            if (lecture.id == id)
              PlannedLecture(
                id: id,
                group: lecture.group,
                slot: lecture.slot,
                status: status,
              )
            else
              lecture,
        ],
      );

  int? teachingWeekAt(DateTime instant) {
    final local = instant.toUtc().add(campusUtcOffset);
    final day = DateTime.utc(local.year, local.month, local.day);
    final elapsedDays = day.difference(firstSunday).inDays;
    if (elapsedDays < 0 || elapsedDays % 7 >= 5) return null;
    return elapsedDays ~/ 7 + 1;
  }

  PlannedLecture? nextLecture(
    DateTime now, {
    required String group,
    required LectureKind kind,
  }) {
    final week = teachingWeekAt(now);
    final candidates = lectures.where(
      (lecture) =>
          lecture.group == group &&
          lecture.slot.kind == kind &&
          lecture.slot.weekNumber == week &&
          lecture.status == PlannedLectureStatus.planned,
    );
    return candidates.fold<PlannedLecture?>(
      null,
      (next, lecture) =>
          next == null || lecture.slot.lectureNumber < next.slot.lectureNumber
          ? lecture
          : next,
    );
  }

  /// Finds the next planned lecture for [group] and [kind] in the current week,
  /// or automatically matches the earliest remaining planned lecture from
  /// upcoming weeks when a teacher gives a lecture ahead of schedule.
  PlannedLecture? nextPlannedLecture(
    DateTime now, {
    required String group,
    required LectureKind kind,
  }) {
    final current = nextLecture(now, group: group, kind: kind);
    if (current != null) return current;
    final candidates = lectures.where(
      (lecture) =>
          lecture.group == group &&
          lecture.slot.kind == kind &&
          lecture.status == PlannedLectureStatus.planned,
    );
    return candidates.fold<PlannedLecture?>(null, (best, lecture) {
      if (best == null) return lecture;
      if (lecture.slot.weekNumber != best.slot.weekNumber) {
        return lecture.slot.weekNumber < best.slot.weekNumber ? lecture : best;
      }
      return lecture.slot.lectureNumber < best.slot.lectureNumber
          ? lecture
          : best;
    });
  }

  /// Picks the default upcoming planned lecture for the teacher's home card.
  PlannedLecture? nextScheduledLecture(DateTime now) {
    final planned = lectures
        .where((lecture) => lecture.status == PlannedLectureStatus.planned)
        .toList();
    if (planned.isEmpty) return null;
    final currentWeek = teachingWeekAt(now);
    if (currentWeek != null) {
      final thisWeek = planned.where(
        (lecture) => lecture.slot.weekNumber == currentWeek,
      );
      if (thisWeek.isNotEmpty) {
        return thisWeek.reduce(
          (a, b) => a.slot.lectureNumber <= b.slot.lectureNumber ? a : b,
        );
      }
    }
    return planned.reduce((a, b) {
      if (a.slot.weekNumber != b.slot.weekNumber) {
        return a.slot.weekNumber < b.slot.weekNumber ? a : b;
      }
      return a.slot.lectureNumber <= b.slot.lectureNumber ? a : b;
    });
  }
}
