import '../models/auth_result.dart';
import '../models/user.dart';

abstract interface class AuthenticatedAttendanceApi {
  String get sessionNamespace;
  Stream<String> get expiredTokens;
  Future<void> revokeSession();
  Future<void> registerTeacherNotificationDevice({
    required User teacher,
    required String installationId,
  });
  void setSession(AuthResult? session);
}
