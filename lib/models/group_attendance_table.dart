import 'lecture_session.dart';

typedef LectureSlot = ({
  int weekNumber,
  LectureKind kind,
  int lectureNumber,
});

class AttendanceRosterStudent {
  const AttendanceRosterStudent({
    required this.id,
    required this.fullName,
    required this.groupNumber,
  });

  final String id;
  final String fullName;
  final String groupNumber;
}

enum GroupAttendanceStatus { present, notRecorded, notApplicable }

class GroupAttendanceColumn {
  GroupAttendanceColumn({
    required this.slot,
    required this.scheduledForGroup,
    required Iterable<String> presentStudentIds,
  }) : presentStudentIds = Set.unmodifiable(presentStudentIds);

  final LectureSlot slot;
  final bool scheduledForGroup;
  final Set<String> presentStudentIds;

  GroupAttendanceStatus statusFor(String studentId) {
    if (presentStudentIds.contains(studentId)) {
      return GroupAttendanceStatus.present;
    }
    return scheduledForGroup
        ? GroupAttendanceStatus.notRecorded
        : GroupAttendanceStatus.notApplicable;
  }
}

class GroupAttendanceTable {
  GroupAttendanceTable({
    required this.studyYear,
    required this.groupNumber,
    required Iterable<AttendanceRosterStudent> students,
    required Iterable<GroupAttendanceColumn> columns,
  }) : students = List.unmodifiable(students),
       columns = List.unmodifiable(columns);

  final String studyYear;
  final String groupNumber;
  final List<AttendanceRosterStudent> students;
  final List<GroupAttendanceColumn> columns;
}
