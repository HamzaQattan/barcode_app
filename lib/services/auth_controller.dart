import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/auth_result.dart';
import '../models/user.dart';
import 'api_exception.dart';
import 'attendance_api.dart';
import 'attendance_device.dart';
import 'authenticated_attendance_api.dart';
import 'demo_student_roster.dart';
import 'secure_session_store.dart';

class AuthController extends ChangeNotifier {
  AuthController(
    this._api, {
    this._vault = const SecureSessionStore(),
    Future<String> Function()? readDeviceId,
  }) : _remote = _api is AuthenticatedAttendanceApi
           ? _api as AuthenticatedAttendanceApi
           : null {
    _readDeviceId =
        readDeviceId ?? () => studentInstallationId(_remote?.sessionNamespace);
    _expiry = _remote?.expiredTokens.listen(_handleExpiredToken);
  }

  static const _demoSessionKey = 'demo_teacher_session';
  final AttendanceApi _api;
  final AuthenticatedAttendanceApi? _remote;
  final SessionVault _vault;
  late final Future<String> Function() _readDeviceId;
  StreamSubscription<String>? _expiry;
  Future<void> _operations = Future.value();
  AuthResult? _remoteSession;

  User? _user;
  User? get user => _user;

  bool get isDemo => _remote == null;
  bool get canEditFullName => _user?.role == UserRole.teacher;
  bool get canRegisterStudents => _api.canRegisterStudents;

  bool _isRestoring = true;
  bool get isRestoring => _isRestoring;

  bool _sessionExpired = false;
  bool get sessionExpired => _sessionExpired;

  bool _disposed = false;

  Future<void> restore() => _run(() async {
    try {
      final remote = _remote;
      if (remote == null) {
        await _migrateDemoProfile();
        _user = await _readDemoProfile();
      } else {
        try {
          await _migrateDemoProfile();
        } catch (error) {
          debugPrint('Demo migration unavailable: ${error.runtimeType}');
        }
        final saved = await _vault.read(remote.sessionNamespace);
        _remoteSession = saved;
        remote.setSession(saved);
        _user = saved?.user;
      }
    } catch (error) {
      _user = null;
      _remoteSession = null;
      _remote?.setSession(null);
      debugPrint('Could not restore session: ${error.runtimeType}');
    } finally {
      _isRestoring = false;
      _notify();
    }
  });

  Future<User?> _readDemoProfile() async {
    final user = (await _vault.read('demo'))?.user;
    if (user == null || user.role != UserRole.student) return user;
    final official = demoStudentRoster[user.universityNumber];
    return official == null ? user : user.withFullName(official.fullName);
  }

  Future<void> _migrateDemoProfile() async {
    final preferences = await SharedPreferences.getInstance();
    final saved = preferences.getString(_demoSessionKey);
    if (saved == null) return;
    if (await _vault.read('demo') == null) {
      final user = User.fromJson(jsonDecode(saved) as Map<String, dynamic>);
      await _vault.write(
        'demo',
        AuthResult(token: 'demo-${user.id}', user: user),
      );
    }
    if (!await preferences.remove(_demoSessionKey)) {
      throw StateError('Could not clear the old demo profile');
    }
  }

  Future<void> signIn({required String email, required String password}) =>
      _run(() async {
        final result = await _api.loginTeacher(
          email: email,
          password: password,
        );
        await _saveSession(result);
      });

  Future<void> signInStudent({
    required String username,
    required String password,
  }) => _run(() async {
    final result = await _api.loginStudent(
      username: username,
      password: password,
      deviceId: await _readDeviceId(),
    );
    await _saveSession(result);
  });

  Future<void> registerTeacher({
    required String fullName,
    required String email,
    required String password,
    required String username,
    required String enrollmentCode,
  }) => _register(
    () => _api.registerTeacher(
      fullName: fullName,
      email: email,
      password: password,
      username: username,
      enrollmentCode: enrollmentCode,
    ),
  );

  Future<void> registerStudent({
    required String universityNumber,
    required String password,
  }) => _register(() async {
    if (!canRegisterStudents) {
      throw const ApiException(
        message: 'إنشاء الحسابات متاح عن طريق إدارة القسم.',
        code: 'registrationClosed',
      );
    }
    return _api.registerStudent(
      universityNumber: universityNumber,
      password: password,
      deviceId: await _readDeviceId(),
    );
  });

  Future<void> _register(Future<AuthResult> Function() create) =>
      _run(() async {
        final result = await create();
        try {
          await _saveSession(result);
        } catch (_) {
          throw const ApiException(
            message: 'أُنشئ الحساب، لكن تعذّر حفظ الجلسة. ارجع إلى شاشة الدخول وحاول تسجيل الدخول.',
            code: 'registrationSessionNotSaved',
          );
        }
      });

  Future<void> updateFullName(String fullName) => _run(() async {
    final user = _requireUser();
    if (!canEditFullName) {
      throw const ApiException(
        message: 'يحدّث القسم أسماء الطلاب في القائمة الرسمية.',
        code: 'officialNameReadOnly',
      );
    }
    final updated = await _api.updateProfile(user: user, fullName: fullName);
    await _saveSession(
      AuthResult(token: _remoteSession?.token ?? '', user: updated),
    );
  });

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) => _run(
    () => _api.changePassword(
      user: _requireUser(),
      currentPassword: currentPassword,
      newPassword: newPassword,
    ),
  );

  Future<void> updateTeacherCredentials({
    required String currentPassword,
    required String enrollmentCode,
    String? newUsername,
    String? newPassword,
  }) => _run(() async {
    final updated = await _api.updateTeacherCredentials(
      teacher: _requireUser(),
      currentPassword: currentPassword,
      enrollmentCode: enrollmentCode,
      newUsername: newUsername,
      newPassword: newPassword,
    );
    await _saveSession(
      AuthResult(token: _remoteSession?.token ?? '', user: updated),
    );
  });

  User _requireUser() {
    final user = _user;
    if (user == null) {
      throw const ApiException(
        message: 'سجّل الدخول للمتابعة.',
        code: 'unauthorized',
      );
    }
    return user;
  }

  Future<void> _saveSession(AuthResult session) async {
    if (_disposed) return;
    final remote = _remote;
    if (remote == null) {
      await _vault.write(
        'demo',
        AuthResult(token: 'demo-${session.user.id}', user: session.user),
      );
    } else {
      await _vault.write(remote.sessionNamespace, session);
      _remoteSession = session;
      if (!_disposed) remote.setSession(session);
    }
    _user = session.user;
    _sessionExpired = false;
    _notify();
  }

  Future<void> signOut() => _run(() async {
    final remote = _remote;
    if (remote == null) {
      await _vault.clear('demo');
    } else {
      await _vault.clear(remote.sessionNamespace);
      // The request captures the current token before local access ends.
      _revoke(remote);
    }
    _resetSession(expired: false);
  });

  void _revoke(AuthenticatedAttendanceApi remote) {
    unawaited(
      remote.revokeSession().catchError((Object error) {
        debugPrint('Remote sign-out unavailable: ${error.runtimeType}');
      }),
    );
  }

  void _handleExpiredToken(String token) {
    unawaited(
      _run(() async {
        if (_remoteSession?.token != token) return;
        _resetSession(expired: true);
        try {
          await _vault.clear(_remote!.sessionNamespace);
        } catch (error) {
          debugPrint('Could not clear expired session: ${error.runtimeType}');
        }
      }),
    );
  }

  void _resetSession({required bool expired}) {
    _remoteSession = null;
    _remote?.setSession(null);
    _user = null;
    _sessionExpired = expired;
    _notify();
  }

  Future<T> _run<T>(Future<T> Function() operation) {
    final next = _operations.then((_) => operation());
    _operations = next.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );
    return next;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_expiry?.cancel());
    super.dispose();
  }
}
