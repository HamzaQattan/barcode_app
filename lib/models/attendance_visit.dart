import 'attendance_record.dart';

class AttendanceVisit {
  const AttendanceVisit({
    required this.sessionId,
    required this.lectureTitle,
    required this.student,
    this.originalGroupNumber,
    this.attendedGroupNumber,
    this.weekNumber,
    this.lectureDate,
  });

  final int sessionId;
  final String lectureTitle;
  final AttendanceRecord student;
  final String? originalGroupNumber;
  final String? attendedGroupNumber;
  final int? weekNumber;
  final DateTime? lectureDate;
}
