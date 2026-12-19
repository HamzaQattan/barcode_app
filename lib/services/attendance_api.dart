import '../models/attendance_entry.dart';
import '../models/attendance_record.dart';
import '../models/attendance_visit.dart';
import '../models/auth_result.dart';
import '../models/group_attendance_table.dart';
import '../models/lecture_session.dart';
import '../models/subject_attendance.dart';
import '../models/user.dart';
import '../models/semester_schedule.dart';

abstract class AttendanceApi {
  Future<AuthResult> loginTeacher({
    required String email,
    required String password,
  });
  Future<AuthResult> registerTeacher({
    required String fullName,
    required String email,
    required String password,
    required String username,
    required String enrollmentCode,
  });

  Future<AuthResult> loginStudent({
    required String username,
    required String password,
    required String deviceId,
  });

  bool get canRegisterStudents;

  Future<AuthResult> registerStudent({
    required String universityNumber,
    required String password,
    required String deviceId,
  });

  Future<User> updateProfile({
    required User user,
    required String fullName,
  });

  Future<void> changePassword({
    required User user,
    required String currentPassword,
    required String newPassword,
  });

  Future<User> updateTeacherCredentials({
    required User teacher,
    required String currentPassword,
    required String enrollmentCode,
    String? newUsername,
    String? newPassword,
  });

  Future<void> syncPendingLectures({required User teacher});
  Future<SemesterSchedule?> getCachedSemesterSchedule({required User teacher});
  Future<SemesterSchedule> getSemesterSchedule({required User teacher});
  Future<LectureSession> startPlannedLecture({
    required User teacher,
    required String lectureId,
  });
  Future<void> skipPlannedLecture({
    required User teacher,
    required String lectureId,
  });

  Future<LectureSession> renewSession({
    required User teacher,
    required int sessionId,
  });

  Future<LectureSession> endSession({
    required User teacher,
    required LectureSession session,
  });

  Future<List<LectureSession>> getSessions({required User teacher});

  Future<LectureSession?> getActiveSession({required User teacher});

  Future<List<AttendanceRecord>> getAttendance({
    required User teacher,
    required int sessionId,
  });

  Future<GroupAttendanceTable> getGroupAttendance({
    required User teacher,
    required String studyYear,
    required String groupNumber,
  });

  Future<List<AttendanceVisit>> getAttendanceVisits({required User teacher});

  Future<void> reviewAttendanceVisit({
    required User teacher,
    required int sessionId,
    required String studentId,
    required bool accept,
  });

  Future<void> markAttendance({
    required User student,
    required AttendanceRequest request,
  });

  Future<List<SubjectAttendance>> getStudentAttendanceSummary({
    required User student,
  });
}
