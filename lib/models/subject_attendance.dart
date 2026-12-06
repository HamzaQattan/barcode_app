class SubjectAttendance {
  const SubjectAttendance({
    required this.subjectId,
    required this.subjectName,
    required this.confirmedCount,
  });

  final String subjectId;
  final String subjectName;
  final int confirmedCount;
}
