enum UserRole { teacher, student }

class User {
  const User({
    required this.id,
    this.role = UserRole.teacher,
    this.email,
    this.fullName,
    this.username,
    this.universityNumber,
    this.subjectName,
    this.studyYear,
    this.groupNumber,
    this.studentStatus,
  });

  final String id;
  final UserRole role;
  final String? email;
  final String? fullName;
  final String? username;
  final String? universityNumber;
  final String? subjectName;
  final String? studyYear;
  final String? groupNumber;
  final String? studentStatus;

  User withFullName(String fullName) => _copy(fullName: fullName);

  User withUsername(String username) => _copy(username: username);

  User _copy({String? fullName, String? username}) => User(
    id: id,
    role: role,
    email: email,
    fullName: fullName ?? this.fullName,
    username: username ?? this.username,
    universityNumber: universityNumber,
    subjectName: subjectName,
    studyYear: studyYear,
    groupNumber: groupNumber,
    studentStatus: studentStatus,
  );

  factory User.fromJson(Map<String, dynamic> json) {
    final role = switch (json['role']) {
      null || 'Teacher' || 'teacher' => UserRole.teacher,
      'Student' || 'student' => UserRole.student,
      _ => throw const FormatException('Unknown account role'),
    };
    return User(
      id: json['id'] as String,
      role: role,
      email: json['email'] as String?,
      fullName: json['fullName'] as String?,
      username: json['username'] as String?,
      universityNumber: json['universityNumber'] as String?,
      subjectName: json['subjectName'] as String?,
      studyYear: json['studyYear'] as String?,
      groupNumber: json['groupNumber'] as String?,
      studentStatus: json['studentStatus'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'role': role == UserRole.teacher ? 'Teacher' : 'Student',
      'email': email,
      'fullName': fullName,
      'username': username,
      if (universityNumber != null) 'universityNumber': universityNumber,
      'subjectName': subjectName,
      'studyYear': studyYear,
      'groupNumber': groupNumber,
      'studentStatus': studentStatus,
    };
  }
}
