class AttendanceRecord {
  const AttendanceRecord({
    required this.studentId,
    required this.fullName,
    this.scannedAt,
    this.studyYear,
    this.groupNumber,
  });

  final String studentId;
  final String fullName;
  final DateTime? scannedAt;
  final String? studyYear;
  final String? groupNumber;
}
