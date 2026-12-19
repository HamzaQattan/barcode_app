import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/attendance_entry.dart';
import '../models/attendance_record.dart';
import '../models/attendance_visit.dart';
import '../models/auth_result.dart';
import '../models/group_attendance_table.dart';
import '../models/lecture_session.dart';
import '../models/subject_attendance.dart';
import '../models/qr_data.dart';
import '../models/user.dart';
import '../models/semester_schedule.dart';
import '../utils/validators.dart';
import 'api_exception.dart';
import 'attendance_api.dart';
import 'attendance_file_vault.dart';
import 'authenticated_attendance_api.dart';

typedef _PendingLecture = ({String plannedId, LectureSession session});
typedef _ActivationResult = ({
  PlannedLectureStatus status,
  LectureSession? confirmed,
});

class _SemesterState {
  const _SemesterState({
    this.plan,
    this.pending = const [],
    this.endings = const {},
    this.ongoing = const {},
  });

  final SemesterSchedule? plan;
  final List<_PendingLecture> pending;
  final Map<int, LectureSession> endings;
  final Map<int, LectureSession> ongoing;

  _SemesterState copyWith({
    SemesterSchedule? plan,
    List<_PendingLecture>? pending,
    Map<int, LectureSession>? endings,
    Map<int, LectureSession>? ongoing,
  }) => _SemesterState(
    plan: plan ?? this.plan,
    pending: pending ?? this.pending,
    endings: endings ?? this.endings,
    ongoing: ongoing ?? this.ongoing,
  );
}

class HttpAttendanceApi implements AttendanceApi, AuthenticatedAttendanceApi {
  HttpAttendanceApi({
    required Uri baseUrl,
    http.Client? client,
    this._scheduleVault,
    DateTime Function()? clock,
    this._hasNetwork,
    this.timeout = const Duration(seconds: 7),
    this.canRegisterStudents = false,
  }) : _baseUrl = _validateBaseUrl(baseUrl),
       _client = client ?? http.Client(),
       _clock = clock ?? DateTime.now;

  final Uri _baseUrl;
  final http.Client _client;
  final AttendanceFileVault? _scheduleVault;
  final DateTime Function() _clock;
  final Future<bool> Function()? _hasNetwork;
  Future<void> _scheduleOperations = Future.value();
  int _scheduleRevision = 0;
  int _lectureRevision = 0;
  final Duration timeout;
  @override
  final bool canRegisterStudents;
  final _expired = StreamController<String>.broadcast();
  AuthResult? _session;

  @override
  String get sessionNamespace => _baseUrl.toString();

  @override
  Stream<String> get expiredTokens => _expired.stream;

  @override
  void setSession(AuthResult? session) {
    _session = session;
  }

  @override
  Future<void> revokeSession() async {
    final session = _session;
    if (session != null) {
      await _send(
        'POST',
        ['auth', 'logout'],
        actor: session.user,
        revoking: true,
      );
    }
  }

  @override
  Future<void> registerTeacherNotificationDevice({
    required User teacher,
    required String installationId,
  }) async {
    if (installationId.isEmpty || installationId.length > 128) {
      throw _invalidResponse;
    }
    await _send(
      'PUT',
      ['teacher', 'notification-device'],
      actor: teacher,
      requiredRole: UserRole.teacher,
      body: {'fid': installationId, 'platform': 'android'},
    );
  }

  Future<void> close() async {
    _client.close();
    await _expired.close();
  }

  static Uri _validateBaseUrl(Uri uri) {
    if (uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const FormatException('API_BASE_URL must be an HTTPS API base URL');
    }
    final segments = uri.pathSegments.where((part) => part.isNotEmpty).toList();
    if (segments.lastOrNull == 'api') segments.removeLast();
    return uri.replace(pathSegments: segments);
  }

  @override
  Future<AuthResult> loginTeacher({
    required String email,
    required String password,
  }) => _authenticate('teacher', UserRole.teacher, {
    if (email.contains('@'))
      'email': email.trim()
    else
      'username': email.trim(),
    'password': password,
  });

  @override
  Future<AuthResult> registerTeacher({
    required String fullName,
    required String email,
    required String password,
    required String username,
    required String enrollmentCode,
  }) => _authenticate('teacher', UserRole.teacher, {
    'fullName': fullName.trim(),
    'email': email.trim(),
    'username': username.trim(),
    'password': password,
    'enrollmentCode': enrollmentCode.trim(),
  }, register: true);

  @override
  Future<AuthResult> loginStudent({
    required String username,
    required String password,
    required String deviceId,
  }) => _authenticate('student', UserRole.student, {
    'username': Validators.studentLoginIdentifier(username),
    'password': password,
    'deviceId': deviceId,
  });

  @override
  Future<AuthResult> registerStudent({
    required String universityNumber,
    required String password,
    required String deviceId,
  }) async {
    if (!canRegisterStudents) throw _errorFor('registrationClosed');
    if (Validators.universityNumber(universityNumber) != null) {
      throw _errorFor('studentRegistrationRejected');
    }
    return _authenticate('student', UserRole.student, {
      'universityNumber': Validators.normalizeUniversityNumber(
        universityNumber,
      ),
      'password': password,
      'deviceId': deviceId,
    }, register: true);
  }

  Future<AuthResult> _authenticate(
    String rolePath,
    UserRole role,
    Map<String, Object?> body, {
    bool register = false,
  }) async {
    final result = await _send(
      'POST',
      ['auth', rolePath, register ? 'register' : 'login'],
      body: body,
      login: !register,
    );
    return _parse(result, (data) {
      final map = _object(data);
      final user = _readUser(map['user']);
      if (user.role != role) {
        throw const ApiException(
          message: 'هذا الحساب يتبع دوراً مختلفاً.',
          code: 'unexpectedRole',
        );
      }
      if (register) {
        if (role == UserRole.teacher) {
          _string(user.username);
          _string(user.subjectName);
        } else {
          if (user.universityNumber != body['universityNumber']) {
            throw const FormatException('Registered university number differs');
          }
          _string(user.fullName);
          _string(user.studyYear);
          _string(user.groupNumber);
        }
      }
      final token = _string(map['token']);
      if (token.length > 8192 ||
          token.codeUnits.any((unit) => unit < 33 || unit > 126)) {
        throw const FormatException('Invalid session token');
      }
      return AuthResult(token: token, user: user);
    });
  }

  @override
  Future<User> updateProfile({
    required User user,
    required String fullName,
  }) async {
    final result = await _send(
      'PUT',
      ['profile'],
      actor: user,
      requiredRole: UserRole.teacher,
      body: {'fullName': fullName.trim()},
    );
    return _parse(result, (data) {
      final updated = _readUser(data);
      if (updated.id != user.id || updated.role != user.role) {
        throw const FormatException('Updated profile identity differs');
      }
      return updated;
    });
  }

  @override
  Future<void> changePassword({
    required User user,
    required String currentPassword,
    required String newPassword,
  }) async {
    if (user.role == UserRole.teacher) throw _errorFor('invalidEnrollmentCode');
    await _send(
      'PUT',
      ['profile', 'password'],
      actor: user,
      checkingPassword: true,
      body: {'currentPassword': currentPassword, 'newPassword': newPassword},
    );
  }

  @override
  Future<User> updateTeacherCredentials({
    required User teacher,
    required String currentPassword,
    required String enrollmentCode,
    String? newUsername,
    String? newPassword,
  }) async {
    final result = await _send(
      'PUT',
      ['profile', 'teacher-credentials'],
      actor: teacher,
      requiredRole: UserRole.teacher,
      checkingPassword: true,
      body: {
        'currentPassword': currentPassword,
        'enrollmentCode': enrollmentCode.trim(),
        if (newUsername != null) 'username': newUsername.trim(),
        'newPassword': ?newPassword,
      },
    );
    return _parse(result, (data) {
      final updated = _readUser(data);
      if (updated.id != teacher.id || updated.role != UserRole.teacher) {
        throw const FormatException('Updated profile identity differs');
      }
      return updated;
    });
  }

  @override
  Future<SemesterSchedule?> getCachedSemesterSchedule({
    required User teacher,
  }) async {
    final session = _scheduleActor(teacher);
    final saved = await _readSemesterState(teacher);
    if (session.token != _session?.token) throw _sessionRequired;
    return saved.plan;
  }

  @override
  Future<SemesterSchedule> getSemesterSchedule({required User teacher}) async {
    final session = _scheduleActor(teacher);
    final revision = _scheduleRevision;
    final cached = await getCachedSemesterSchedule(teacher: teacher);
    if (cached != null && await _hasNetwork?.call() == false) return cached;
    if (session.token != _session?.token) throw _sessionRequired;
    try {
      // Fetch outside the lock so a cached grant can be activated immediately.
      final data = await _send(
        'GET',
        ['teacher', 'semester'],
        actor: teacher,
        requiredRole: UserRole.teacher,
      );
      var schedule = _parse(data, _readSchedule);
      return await _withScheduleLock(teacher, () async {
        if (session.token != _session?.token) throw _sessionRequired;
        final saved = await _readSemesterState(teacher);
        final latest = saved.plan;
        if (latest != null && revision != _scheduleRevision) return latest;
        for (final item in saved.pending) {
          schedule = schedule.withLectureStatus(
            item.plannedId,
            PlannedLectureStatus.pendingSync,
          );
        }
        await _saveSemesterState(teacher, saved.copyWith(plan: schedule));
        return schedule;
      });
    } on ApiException catch (error) {
      if (_isConnectionFailure(error)) {
        final latest = await getCachedSemesterSchedule(teacher: teacher);
        if (session.token != _session?.token) throw _sessionRequired;
        if (latest != null) return latest;
      }
      rethrow;
    }
  }

  @override
  Future<LectureSession> startPlannedLecture({
    required User teacher,
    required String lectureId,
  }) => _withScheduleLock(teacher, () async {
    final saved = await _readSemesterState(teacher);
    final existing = saved.pending
        .where((item) => item.plannedId == lectureId)
        .firstOrNull;
    if (existing != null) {
      if (saved.endings.containsKey(existing.session.id)) {
        throw _errorFor('sessionEnded');
      }
      return existing.session;
    }
    final plan = saved.plan;
    if (plan != null) {
      final planned = plan.lectures
          .where((item) => item.id == lectureId)
          .firstOrNull;
      if (planned != null) {
        final time = _clock().toUtc();
        final now = DateTime.fromMillisecondsSinceEpoch(
          time.millisecondsSinceEpoch ~/ 1000 * 1000,
          isUtc: true,
        );
        final next = plan.nextLecture(
          now,
          group: planned.group,
          kind: planned.slot.kind,
        );
        final qr = next?.id == lectureId
            ? planned.offlineGrant?.activate(now)
            : null;
        if (qr != null) {
          if (saved.endings.containsKey(qr.sessionId)) {
            throw _errorFor('sessionEnded');
          }
          final session = LectureSession(
            id: qr.sessionId,
            studyYear: plan.studyYear,
            groups: [planned.group],
            weekNumber: planned.slot.weekNumber,
            kind: planned.slot.kind,
            lectureNumber: planned.slot.lectureNumber,
            createdAt: now,
            qr: qr,
          );
          // Commit the activation before displaying the QR.
          await _writeSemesterState(
            teacher,
            saved.copyWith(
              plan: plan.withLectureStatus(
                lectureId,
                PlannedLectureStatus.pendingSync,
              ),
              pending: [
                ...saved.pending,
                (plannedId: lectureId, session: session),
              ],
            ),
          );
          return session;
        }
      }
    }
    final session = _parse(
      await _send(
        'POST',
        _lecturePath(lectureId, 'start'),
        actor: teacher,
        requiredRole: UserRole.teacher,
      ),
      _lecture,
    );
    await _saveWithOngoing(
      teacher,
      saved.copyWith(
        plan: plan?.withLectureStatus(lectureId, PlannedLectureStatus.started),
      ),
      session,
    );
    return session;
  });

  @override
  Future<void> skipPlannedLecture({
    required User teacher,
    required String lectureId,
  }) => _withScheduleLock(teacher, () async {
    final saved = await _readSemesterState(teacher);
    if (saved.pending.any((item) => item.plannedId == lectureId)) {
      throw _errorFor('lectureUnavailable');
    }
    await _send(
      'POST',
      _lecturePath(lectureId, 'skip'),
      actor: teacher,
      requiredRole: UserRole.teacher,
    );
    final plan = saved.plan;
    if (plan != null) {
      await _saveSemesterState(
        teacher,
        saved.copyWith(
          plan: plan.withLectureStatus(lectureId, PlannedLectureStatus.skipped),
        ),
      );
    }
  });

  List<String> _lecturePath(String id, String action) => [
    'teacher',
    'semester',
    'lectures',
    id,
    action,
  ];

  @override
  Future<void> syncPendingLectures({required User teacher}) async {
    final actor = _scheduleActor(teacher);
    final queued = await _withScheduleLock(
      teacher,
      () => _readSemesterState(teacher),
    );
    if ((queued.pending.isEmpty && queued.endings.isEmpty) ||
        await _hasNetwork?.call() == false) {
      return;
    }

    void requireSameSession() {
      if (actor.token != _session?.token) throw _sessionRequired;
    }

    ApiException? failed;
    for (final item in queued.pending) {
      try {
        requireSameSession();
        final activation = await _requestActivation(teacher, item);
        requireSameSession();
        await _withScheduleLock(teacher, () async {
          final latest = await _readSemesterState(teacher);
          await _recordActivation(teacher, latest, item, activation);
        });
      } on ApiException catch (error) {
        if (error.code == 'unauthorized') rethrow;
        failed ??= error;
      }
    }
    for (final id in queued.endings.keys) {
      try {
        requireSameSession();
        final latest = await _withScheduleLock(
          teacher,
          () => _readSemesterState(teacher),
        );
        final ending = latest.endings[id];
        if (ending == null ||
            latest.pending.any((item) => item.session.id == id)) {
          continue;
        }
        requireSameSession();
        await _requestEnd(teacher, ending);
        requireSameSession();
        await _withScheduleLock(teacher, () async {
          final current = await _readSemesterState(teacher);
          if (current.endings.containsKey(id)) {
            await _clearEnding(teacher, current, id);
          }
        });
      } on ApiException catch (error) {
        if (error.code == 'unauthorized') rethrow;
        failed ??= error;
      }
    }
    if (failed != null) throw failed;
  }

  Future<_ActivationResult> _requestActivation(
    User teacher,
    _PendingLecture item,
  ) async {
    final local = item.session;
    try {
      final remote = _parse(
        await _send(
          'POST',
          _lecturePath(item.plannedId, 'start'),
          actor: teacher,
          requiredRole: UserRole.teacher,
          body: {
            'offlineSessionId': local.id,
            'token': local.qr.token,
            'startedAt': local.createdAt.toIso8601String(),
            'expiresAt': local.qr.expiresAt.toIso8601String(),
          },
        ),
        _lecture,
      );
      if (remote.id != local.id || remote.createdAt != local.createdAt) {
        throw _invalidResponse;
      }
      return (status: PlannedLectureStatus.started, confirmed: remote);
    } on ApiException catch (error) {
      if (error.code != 'offlineActivationRejected') rethrow;
      return (status: PlannedLectureStatus.syncRejected, confirmed: null);
    }
  }

  Future<_SemesterState> _recordActivation(
    User teacher,
    _SemesterState saved,
    _PendingLecture item,
    _ActivationResult activation,
  ) async {
    bool matches(_PendingLecture candidate) =>
        candidate.plannedId == item.plannedId &&
        candidate.session.id == item.session.id;
    if (!saved.pending.any(matches)) return saved;
    final endings = Map.of(saved.endings);
    if (activation.status == PlannedLectureStatus.syncRejected) {
      endings.remove(item.session.id);
    }
    final ongoing = Map.of(saved.ongoing);
    final confirmed = activation.confirmed;
    if (confirmed == null || confirmed.isEnded) {
      ongoing.remove(item.session.id);
    } else {
      ongoing[confirmed.id] = confirmed;
    }
    final updated = saved.copyWith(
      plan: saved.plan?.withLectureStatus(item.plannedId, activation.status),
      pending: saved.pending.where((previous) => !matches(previous)).toList(),
      endings: endings,
      ongoing: ongoing,
    );
    _lectureRevision++;
    await _writeSemesterState(teacher, updated);
    return updated;
  }

  AuthResult _scheduleActor(User teacher) {
    final session = _session;
    if (session == null ||
        session.user.id != teacher.id ||
        session.user.role != teacher.role) {
      throw _sessionRequired;
    }
    if (session.user.role != UserRole.teacher) {
      throw const ApiException(
        message: 'هذه العملية غير متاحة لحسابك.',
        code: 'forbidden',
      );
    }
    return session;
  }

  Future<T> _withScheduleLock<T>(User teacher, Future<T> Function() work) {
    final session = _session;
    final next = _scheduleOperations.then((_) async {
      final actor = _scheduleActor(teacher);
      if (session?.token != actor.token) throw _sessionRequired;
      final result = await work();
      if (actor.token != _session?.token) throw _sessionRequired;
      return result;
    });
    _scheduleOperations = next.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return next;
  }

  String _scheduleKey(User teacher) =>
      jsonEncode(['teacher-semester', sessionNamespace, teacher.id]);

  Future<_SemesterState> _readSemesterState(User teacher) async {
    final raw = await _scheduleVault?.read(_scheduleKey(teacher));
    if (raw == null) return const _SemesterState();
    return _parse(raw, (data) {
      final object = _object(jsonDecode(data as String));
      return _SemesterState(
        plan: object['plan'] == null ? null : _readSchedule(object['plan']),
        pending: _list(object['pending']).map((item) {
          final row = _object(item);
          return (
            plannedId: _id(row['plannedId']),
            session: _lecture(row['session']),
          );
        }).toList(),
        endings: {
          for (final item in _list(object['endings'] ?? const []))
            _positiveInt(_object(item)['id']): _readQueuedEnd(item),
        },
        ongoing: {
          for (final item in _list(object['ongoing'] ?? const []).map(_lecture))
            if (!item.isEnded) item.id: item,
        },
      );
    });
  }

  Future<void> _saveSemesterState(User teacher, _SemesterState state) async {
    try {
      if (_scheduleVault != null) await _writeSemesterState(teacher, state);
    } catch (_) {
      // A storage error does not undo a successful server response.
    }
  }

  Future<void> _writeSemesterState(User teacher, _SemesterState state) async {
    await _scheduleVault!.write(
      _scheduleKey(teacher),
      jsonEncode({
        'plan': state.plan?.toJson(),
        'pending': [
          for (final item in state.pending)
            {
              'plannedId': item.plannedId,
              'session': _lectureJson(item.session),
            },
        ],
        'endings': state.endings.values.map(_lectureJson).toList(),
        'ongoing': state.ongoing.values.map(_lectureJson).toList(),
      }),
    );
    _scheduleRevision++;
  }

  static Map<String, Object> _lectureJson(LectureSession session) => {
    'id': session.id,
    'studyYear': session.studyYear,
    'groups': session.groups,
    'weekNumber': session.weekNumber,
    'kind': session.kind.name,
    'lectureNumber': session.lectureNumber,
    'createdAt': session.createdAt.toIso8601String(),
    'expiresAt': session.qr.expiresAt.toIso8601String(),
    'token': session.qr.token,
    if (session.endedAt case final end?) 'endedAt': end.toIso8601String(),
  };

  static LectureSession _readQueuedEnd(Object? data) {
    final session = _lecture(data);
    return session.withEnd(_date(_object(data)['endedAt']), pendingSync: true);
  }

  static SemesterSchedule _readSchedule(Object? data) {
    final map = _object(data);
    final start = _date(map['firstSunday']);
    final offset = map['campusUtcOffsetMinutes'];
    if (start.weekday != DateTime.sunday ||
        start != DateTime.utc(start.year, start.month, start.day) ||
        offset is! int ||
        offset.abs() > 14 * 60) {
      throw const FormatException('Invalid semester calendar');
    }
    final seen = <String>{};
    return SemesterSchedule(
      subjectName: _string(map['subjectName']),
      studyYear: _id(map['studyYear']),
      firstSunday: start,
      campusUtcOffset: Duration(minutes: offset),
      lectures: _list(map['lectures']).map((item) {
        final row = _object(item);
        final id = _id(row['id']);
        if (!seen.add(id)) {
          throw const FormatException('Duplicate planned lecture');
        }
        return PlannedLecture(
          id: id,
          group: _id(row['groupNumber']),
          slot: _slot(row),
          offlineGrant: _readOfflineGrant(row['offlineGrant']),
          status: switch (row['status']) {
            'planned' => PlannedLectureStatus.planned,
            'started' => PlannedLectureStatus.started,
            'skipped' => PlannedLectureStatus.skipped,
            'pendingSync' => PlannedLectureStatus.pendingSync,
            'syncRejected' => PlannedLectureStatus.syncRejected,
            _ => throw const FormatException('Unknown lecture state'),
          },
        );
      }),
    );
  }

  static OfflineLectureGrant? _readOfflineGrant(Object? data) {
    if (data == null) return null;
    final row = _object(data);
    final start = _date(row['validFrom']);
    final end = _date(row['validUntil']);
    final token = _string(row['token']);
    if (!start.isBefore(end) || token.length > 1024) {
      throw const FormatException('Invalid offline grant');
    }
    return OfflineLectureGrant(
      sessionId: _positiveInt(row['sessionId']),
      token: token,
      validFrom: start,
      validUntil: end,
    );
  }

  @override
  Future<LectureSession> renewSession({
    required User teacher,
    required int sessionId,
  }) => _withScheduleLock(teacher, () async {
    var saved = await _readSemesterState(teacher);
    if (saved.endings.containsKey(sessionId)) throw _errorFor('sessionEnded');
    final activation = saved.pending
        .where((item) => item.session.id == sessionId)
        .firstOrNull;
    if (activation != null) {
      if (!activation.session.qr.isExpiredAt(_clock())) {
        throw _errorFor('qrStillActive');
      }
      final result = await _requestActivation(teacher, activation);
      saved = await _recordActivation(teacher, saved, activation, result);
      if (result.status == PlannedLectureStatus.syncRejected) {
        throw _errorFor('lectureUnavailable');
      }
      if (result.confirmed?.isEnded == true) throw _errorFor('sessionEnded');
    }
    final renewed = _parse(
      await _send(
        'POST',
        ['sessions', '$sessionId', 'renew'],
        requiredRole: UserRole.teacher,
        actor: teacher,
      ),
      (data) {
        final updated = _lecture(data);
        if (updated.id != sessionId || updated.isEnded) {
          throw const FormatException('Invalid renewed lecture');
        }
        return updated;
      },
    );
    await _saveWithOngoing(teacher, saved, renewed);
    return renewed;
  });

  Future<void> _saveWithOngoing(
    User teacher,
    _SemesterState state,
    LectureSession session,
  ) async {
    if (_scheduleVault == null) return;
    final ongoing = Map.of(state.ongoing);
    if (session.isEnded) {
      ongoing.remove(session.id);
    } else {
      ongoing[session.id] = session;
    }
    _lectureRevision++;
    await _saveSemesterState(teacher, state.copyWith(ongoing: ongoing));
  }

  @override
  Future<LectureSession> endSession({
    required User teacher,
    required LectureSession session,
  }) => _withScheduleLock(teacher, () async {
    if (session.isEnded && !session.endPendingSync) return session;
    var saved = await _readSemesterState(teacher);
    final now = _clock().toUtc();
    final ending =
        saved.endings[session.id] ??
        session.withEnd(
          session.endedAt ??
              (now.isBefore(session.createdAt) ? session.createdAt : now),
          pendingSync: true,
        );
    if (_scheduleVault == null) return _requestEnd(teacher, ending);
    if (!saved.endings.containsKey(session.id)) {
      saved = saved.copyWith(endings: {...saved.endings, session.id: ending});
      await _writeSemesterState(teacher, saved);
    }
    try {
      if (await _hasNetwork?.call() == false) return ending;
      final activation = saved.pending
          .where((item) => item.session.id == session.id)
          .firstOrNull;
      if (activation != null) {
        final result = await _requestActivation(teacher, activation);
        saved = await _recordActivation(teacher, saved, activation, result);
        if (!saved.endings.containsKey(session.id)) {
          return ending.withEnd(ending.endedAt!);
        }
      }
      final ended = await _requestEnd(teacher, ending);
      try {
        await _clearEnding(teacher, saved, ended.id);
      } catch (_) {
        // A failed local queue write can safely be retried after server success.
      }
      return ended;
    } on ApiException catch (error) {
      if (error.code == 'unauthorized') rethrow;
      return ending;
    }
  });

  Future<LectureSession> _requestEnd(
    User teacher,
    LectureSession ending,
  ) async {
    final data = await _send(
      'POST',
      ['sessions', '${ending.id}', 'end'],
      requiredRole: UserRole.teacher,
      actor: teacher,
      body: {'endedAt': ending.endedAt!.toUtc().toIso8601String()},
    );
    return _parse(data, (data) {
      final result = _object(data);
      final endedAt = _date(result['endedAt']);
      if (_positiveInt(result['id']) != ending.id ||
          endedAt.isBefore(ending.createdAt)) {
        throw const FormatException('Invalid ended lecture');
      }
      return ending.withEnd(endedAt);
    });
  }

  Future<_SemesterState> _clearEnding(
    User teacher,
    _SemesterState saved,
    int id,
  ) async {
    final updated = saved.copyWith(
      endings: Map.of(saved.endings)..remove(id),
      ongoing: Map.of(saved.ongoing)..remove(id),
    );
    _lectureRevision++;
    await _writeSemesterState(teacher, updated);
    return updated;
  }

  static bool _isConnectionFailure(ApiException error) =>
      error.code == 'networkError' || error.code == 'temporaryServerError';

  @override
  Future<List<LectureSession>> getSessions({required User teacher}) async {
    final actor = _scheduleActor(teacher);
    final saved = await _readSemesterState(teacher);
    if ((saved.pending.isNotEmpty ||
            saved.endings.isNotEmpty ||
            saved.ongoing.isNotEmpty) &&
        await _hasNetwork?.call() == false) {
      final latest = await _readSemesterState(teacher);
      if (actor.token != _session?.token) throw _sessionRequired;
      return _mergeSessions(latest, const [], includeCached: true);
    }
    if (actor.token != _session?.token) throw _sessionRequired;
    final revision = _lectureRevision;
    try {
      final remote = _parse(
        await _send(
          'GET',
          ['sessions'],
          actor: teacher,
          requiredRole: UserRole.teacher,
        ),
        (data) => _list(data).map(_lecture).toList(),
      );
      return await _withScheduleLock(teacher, () async {
        final latest = await _readSemesterState(teacher);
        if (actor.token != _session?.token) throw _sessionRequired;
        if (revision != _lectureRevision) {
          // A newer change may have closed a lecture that this list still shows.
          return _mergeSessions(
            latest,
            remote.where((session) => session.isEnded),
            includeCached: true,
          );
        }
        if (_scheduleVault != null) {
          _lectureRevision++;
          await _saveSemesterState(
            teacher,
            latest.copyWith(
              ongoing: {
                for (final session in remote)
                  if (!session.isEnded) session.id: session,
              },
            ),
          );
        }
        return _mergeSessions(latest, remote);
      });
    } on ApiException catch (error) {
      if (_isConnectionFailure(error)) {
        final latest = await _readSemesterState(teacher);
        if (actor.token != _session?.token) throw _sessionRequired;
        final local = _mergeSessions(latest, const [], includeCached: true);
        if (local.isNotEmpty) return local;
      }
      rethrow;
    }
  }

  @override
  Future<LectureSession?> getActiveSession({required User teacher}) async {
    final actor = _scheduleActor(teacher);
    final saved = await _readSemesterState(teacher);
    if ((saved.pending.isNotEmpty ||
            saved.endings.isNotEmpty ||
            saved.ongoing.isNotEmpty) &&
        await _hasNetwork?.call() == false) {
      final latest = await _readSemesterState(teacher);
      if (actor.token != _session?.token) throw _sessionRequired;
      return _firstActive(
        _mergeSessions(latest, const [], includeCached: true),
      );
    }
    if (actor.token != _session?.token) throw _sessionRequired;
    final revision = _lectureRevision;
    try {
      final raw = await _send(
        'GET',
        ['sessions', 'active'],
        actor: teacher,
        requiredRole: UserRole.teacher,
      );
      final remote = raw == null ? null : _parse(raw, _lecture);
      return await _withScheduleLock(teacher, () async {
        final latest = await _readSemesterState(teacher);
        if (actor.token != _session?.token) throw _sessionRequired;
        if (revision != _lectureRevision) {
          return _firstActive(
            _mergeSessions(latest, const [], includeCached: true),
          );
        }
        if (_scheduleVault != null && remote != null && !remote.isEnded) {
          _lectureRevision++;
          await _saveSemesterState(
            teacher,
            latest.copyWith(ongoing: {...latest.ongoing, remote.id: remote}),
          );
        }
        return _firstActive(
          _mergeSessions(latest, remote == null ? const [] : [remote]),
        );
      });
    } on ApiException catch (error) {
      if (error.code == 'notFound' || error.code == 'httpError') {
        final sessions = await getSessions(teacher: teacher);
        return _firstActive(sessions);
      }
      if (_isConnectionFailure(error)) {
        final latest = await _readSemesterState(teacher);
        if (actor.token != _session?.token) throw _sessionRequired;
        return _firstActive(
          _mergeSessions(latest, const [], includeCached: true),
        );
      }
      rethrow;
    }
  }

  static LectureSession? _firstActive(List<LectureSession> sessions) {
    for (final session in sessions) {
      if (!session.isEnded) return session;
    }
    return null;
  }

  static List<LectureSession> _mergeSessions(
    _SemesterState saved,
    Iterable<LectureSession> remote, {
    bool includeCached = false,
  }) {
    final byId = {
      if (includeCached)
        for (final session in saved.ongoing.values)
          session.id: session.asOfflineCache(),
      for (final item in saved.pending) item.session.id: item.session,
      for (final session in remote) session.id: session,
    };
    for (final ending in saved.endings.values) {
      final session = byId[ending.id];
      if (session?.isEnded != true) {
        byId[ending.id] = (session ?? ending).withEnd(
          ending.endedAt!,
          pendingSync: true,
        );
      }
    }
    return byId.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<List<AttendanceRecord>> getAttendance({
    required User teacher,
    required int sessionId,
  }) async => _parse(
    await _send(
      'GET',
      [
        'sessions',
        '$sessionId',
        'attendance',
      ],
      requiredRole: UserRole.teacher,
      actor: teacher,
    ),
    (data) => _list(data).map((item) {
      final row = _object(item);
      return AttendanceRecord(
        studentId: _id(row['studentId']),
        fullName: _string(row['fullName']),
        studyYear: row['studyYear'] == null ? null : _id(row['studyYear']),
        groupNumber: row['groupNumber'] == null
            ? null
            : _id(row['groupNumber']),
        scannedAt: row['scannedAt'] == null ? null : _date(row['scannedAt']),
      );
    }).toList(),
  );

  @override
  Future<GroupAttendanceTable> getGroupAttendance({
    required User teacher,
    required String studyYear,
    required String groupNumber,
  }) async => _parse(
    await _send(
      'GET',
      [
        'attendance',
        'groups',
        studyYear,
        groupNumber,
      ],
      requiredRole: UserRole.teacher,
      actor: teacher,
    ),
    (data) {
      final map = _object(data);
      if (_id(map['studyYear']) != studyYear ||
          _id(map['groupNumber']) != groupNumber) {
        throw const FormatException('Group table identity differs');
      }
      return GroupAttendanceTable(
        studyYear: studyYear,
        groupNumber: groupNumber,
        students: _list(map['students']).map(_rosterStudent),
        columns: _list(map['columns']).map((item) {
          final column = _object(item);
          return GroupAttendanceColumn(
            slot: _slot(column),
            scheduledForGroup: _bool(column['scheduledForGroup']),
            presentStudentIds: _list(column['presentStudentIds']).map(_id),
          );
        }),
      );
    },
  );

  @override
  Future<List<AttendanceVisit>> getAttendanceVisits({
    required User teacher,
  }) async => _parse(
    await _send(
      'GET',
      ['teacher', 'attendance-visits'],
      actor: teacher,
      requiredRole: UserRole.teacher,
    ),
    (data) => _list(data).map((item) {
      final row = _object(item);
      return AttendanceVisit(
        sessionId: _positiveInt(row['sessionId']),
        lectureTitle: _string(row['lectureTitle']),
        originalGroupNumber: row['originalGroupNumber'] == null
            ? null
            : _id(row['originalGroupNumber']),
        attendedGroupNumber: row['attendedGroupNumber'] == null
            ? null
            : _id(row['attendedGroupNumber']),
        weekNumber: row['weekNumber'] == null
            ? null
            : _positiveInt(row['weekNumber']),
        lectureDate: row['lectureDate'] != null
            ? _date(row['lectureDate'])
            : row['createdAt'] != null
            ? _date(row['createdAt'])
            : _date(row['scannedAt']),
        student: AttendanceRecord(
          studentId: _id(row['studentId']),
          fullName: _string(row['fullName']),
          studyYear: _id(row['studyYear']),
          groupNumber: row['groupNumber'] == null
              ? null
              : _id(row['groupNumber']),
          scannedAt: _date(row['scannedAt']),
        ),
      );
    }).toList(),
  );

  @override
  Future<void> reviewAttendanceVisit({
    required User teacher,
    required int sessionId,
    required String studentId,
    required bool accept,
  }) async {
    await _send(
      'PUT',
      ['sessions', '$sessionId', 'attendance-visits', studentId],
      actor: teacher,
      requiredRole: UserRole.teacher,
      body: {'accept': accept},
    );
  }

  @override
  Future<void> markAttendance({
    required User student,
    required AttendanceRequest request,
  }) async {
    await _send(
      'POST',
      ['attendance', 'mark'],
      requireAttendanceConfirmation: true,
      requiredRole: UserRole.student,
      actor: student,
      body: request.toJson(),
    );
  }

  @override
  Future<List<SubjectAttendance>> getStudentAttendanceSummary({
    required User student,
  }) async => _parse(
    await _send(
      'GET',
      ['student', 'attendance-summary'],
      actor: student,
      requiredRole: UserRole.student,
    ),
    (data) {
      final subjects = <SubjectAttendance>[];
      for (final item in _list(data)) {
        final subject = _object(item);
        final count = subject['confirmedCount'];
        if (count == 0) continue;
        subjects.add(
          SubjectAttendance(
            subjectId: _id(subject['subjectId']),
            subjectName: _string(subject['subjectName']),
            confirmedCount: _positiveInt(count),
          ),
        );
      }
      return subjects..sort((a, b) => a.subjectName.compareTo(b.subjectName));
    },
  );

  Future<Object?> _send(
    String method,
    List<String> path, {
    User? actor,
    UserRole? requiredRole,
    bool requireAttendanceConfirmation = false,
    Map<String, Object?>? body,
    bool revoking = false,
    bool login = false,
    bool checkingPassword = false,
  }) async {
    final session = _session;
    if (actor != null &&
        (session == null ||
            actor.id != session.user.id ||
            actor.role != session.user.role)) {
      throw _sessionRequired;
    }
    if (requiredRole != null && session?.user.role != requiredRole) {
      throw const ApiException(
        message: 'هذه العملية غير متاحة لحسابك.',
        code: 'forbidden',
      );
    }
    if (path.any(
      (part) =>
          part.isEmpty ||
          part == '.' ||
          part == '..' ||
          part.contains('/') ||
          part.contains('\\'),
    )) {
      throw _invalidResponse;
    }
    final token = actor == null ? null : session!.token;
    final uri = _baseUrl.replace(
      pathSegments: [
        ..._baseUrl.pathSegments.where((part) => part.isNotEmpty),
        'api',
        ...path,
      ],
    );
    final abort = Completer<void>();
    final request =
        http.AbortableRequest(method, uri, abortTrigger: abort.future)
          ..followRedirects = false
          ..headers['Accept'] = 'application/json';
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.bodyBytes = utf8.encode(jsonEncode(body));
    }

    late final http.Response response;
    try {
      response = await _client
          .send(request)
          .then((stream) => _boundedResponse(stream, abort))
          .timeout(
            timeout,
            onTimeout: () {
              if (!abort.isCompleted) abort.complete();
              throw _networkError;
            },
          );
    } on http.ClientException {
      throw _networkError;
    }

    if (!revoking && token != null && _session?.token != token) {
      throw _sessionRequired;
    }
    final status = response.statusCode;
    if (status >= 300 && status < 400) {
      throw _invalidResponse;
    }
    if (status < 200 || status >= 300) {
      final code = _errorCode(response.bodyBytes);
      if (checkingPassword &&
          (code == 'invalidCredentials' ||
              code == 'incorrectCurrentPassword')) {
        throw _errorFor('incorrectCurrentPassword');
      }
      if (status == 401 && token != null) {
        if (_session?.token == token) {
          _session = null;
          if (!_expired.isClosed) _expired.add(token);
        }
        throw _sessionRequired;
      }
      if (status == 401 && login) throw _errorFor('invalidCredentials');
      if (status == 408 || status == 429 || status >= 500) {
        throw const ApiException(
          message: 'تعذّر الوصول إلى الخدمة الآن. حاول مرة أخرى.',
          code: 'temporaryServerError',
        );
      }
      if (code == 'alreadyMarked' &&
          (!requireAttendanceConfirmation || status != 409)) {
        throw _invalidResponse;
      }
      if (code != null) throw _errorFor(code);
      throw const ApiException(
        message: 'تعذّر تنفيذ الطلب. تحقق من البيانات أو حاول لاحقاً.',
        code: 'httpError',
      );
    }
    if (status == 202) {
      if (requireAttendanceConfirmation &&
          _errorCode(response.bodyBytes) == 'awaitingApproval') {
        throw _errorFor('awaitingApproval');
      }
      throw const ApiException(
        message: 'استلم الخادم الطلب وما زال يعالجه.',
        code: 'awaitingConfirmation',
      );
    }
    if (response.bodyBytes.isEmpty) {
      if (requireAttendanceConfirmation && status != 204) {
        throw _invalidResponse;
      }
      return null;
    }
    final decoded = _parse(
      response.bodyBytes,
      (data) => jsonDecode(utf8.decode(data as List<int>)),
    );
    if (requireAttendanceConfirmation &&
        (decoded is! Map ||
            decoded['status'] != 'confirmed' ||
            decoded['code'] != null)) {
      throw _invalidResponse;
    }
    return decoded;
  }

  // Count streamed (decompressed) bytes as well as the advertised length.
  static Future<http.Response> _boundedResponse(
    http.StreamedResponse stream,
    Completer<void> abort,
  ) async {
    const limit = 4 * 1024 * 1024;
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in stream.stream) {
      if ((stream.contentLength ?? 0) > limit ||
          chunk.length > limit - bytes.length) {
        if (!abort.isCompleted) abort.complete();
        throw _invalidResponse;
      }
      bytes.add(chunk);
    }
    return http.Response.bytes(
      bytes.takeBytes(),
      stream.statusCode,
      headers: stream.headers,
    );
  }

  static const _sessionRequired = ApiException(
    message: 'انتهت صلاحية الجلسة. سجّل الدخول مجدداً.',
    code: 'unauthorized',
  );
  static const _networkError = ApiException(
    message: 'تعذّر الاتصال بالخادم. حاول مرة أخرى.',
    code: 'networkError',
  );
  static const _invalidResponse = ApiException(
    message: 'رد الخادم غير متوافق مع التطبيق.',
    code: 'invalidResponse',
  );

  static String? _errorCode(List<int> bytes) {
    try {
      final body = jsonDecode(utf8.decode(bytes));
      final value = body is Map<String, dynamic> ? body['code'] : null;
      if (value is! String) return null;
      return _knownCodes[value
          .replaceAll(RegExp('[^a-zA-Z0-9]'), '')
          .toLowerCase()];
    } on FormatException {
      return null;
    }
  }

  static const _knownCodes = {
    'networkerror': 'networkError',
    'invalidcredentials': 'invalidCredentials',
    'invalidenrollmentcode': 'invalidEnrollmentCode',
    'qrstillactive': 'qrStillActive',
    'lectureunavailable': 'lectureUnavailable',
    'offlineactivationrejected': 'offlineActivationRejected',
    'awaitingapproval': 'awaitingApproval',
    'visitrejected': 'visitRejected',
    'visitunavailable': 'visitUnavailable',
    'incorrectcurrentpassword': 'incorrectCurrentPassword',
    'invalidnewpassword': 'invalidNewPassword',
    'unchangedpassword': 'unchangedPassword',
    'emailtaken': 'emailTaken',
    'usernametaken': 'usernameTaken',
    'sessionnotfound': 'sessionNotFound',
    'sessionexpired': 'sessionExpired',
    'sessionended': 'sessionEnded',
    'invalidtoken': 'invalidToken',
    'alreadymarked': 'alreadyMarked',
    'devicealreadyused': 'deviceAlreadyUsed',
    'wronggroup': 'wrongGroup',
    'wrongyear': 'wrongYear',
    'outsidecampus': 'outsideCampus',
    'locationrequired': 'locationRequired',
    'inaccuratelocation': 'inaccurateLocation',
    'attendanceadjusted': 'attendanceAdjusted',
    'studentnotfound': 'studentNotFound',
    'registrationclosed': 'registrationClosed',
    'studentregistrationrejected': 'studentRegistrationRejected',
    'studentdevicemismatch': 'studentDeviceMismatch',
  };

  static ApiException _errorFor(String code) {
    final message = switch (code) {
      'invalidCredentials' => 'بيانات الدخول غير صحيحة.',
      'invalidEnrollmentCode' => 'رمز المدرّس غير صالح لهذه العملية.',
      'awaitingApproval' => 'طلب الحضور بانتظار موافقة المدرّس.',
      'visitRejected' => 'رفض المدرّس طلب الحضور مع فئة أخرى.',
      'visitUnavailable' => 'هذا الطلب غير متاح للمراجعة.',
      'qrStillActive' => 'انتظر انتهاء الرمز الحالي.',
      'lectureUnavailable' => 'هذه المحاضرة لم تعد متاحة. حدّث جدول الفصل.',
      'incorrectCurrentPassword' => 'كلمة المرور الحالية غير صحيحة.',
      'invalidNewPassword' => 'كلمة المرور الجديدة لا تحقق الشروط.',
      'unchangedPassword' => 'اختر كلمة مرور مختلفة عن الحالية.',
      'emailTaken' => 'هذا البريد مسجّل مسبقاً.',
      'usernameTaken' => 'اسم المستخدم مستخدم مسبقاً.',
      'sessionNotFound' => 'المحاضرة غير موجودة.',
      'sessionExpired' => 'انتهت صلاحية رمز المحاضرة.',
      'sessionEnded' => 'انتهت المحاضرة.',
      'invalidToken' => 'رمز الحضور غير صالح.',
      'alreadyMarked' => 'الحضور مسجل مسبقاً.',
      'deviceAlreadyUsed' => 'هذا الجهاز سجّل حضور حساب آخر لهذه المحاضرة.',
      'wrongGroup' => 'تعذّر تسجيل الحضور لهذه الفئة.',
      'wrongYear' => 'المحاضرة مخصصة لسنة أخرى.',
      'outsideCampus' => 'موقعك خارج نطاق الحضور.',
      'locationRequired' => 'تعذّر تحديد موقعك. فعّل الموقع وأعد المسح.',
      'inaccurateLocation' => 'قراءة الموقع غير كافية. أعد المسح.',
      'attendanceAdjusted' => 'عدّل المدرّس حضورك لهذه المحاضرة.',
      'studentNotFound' => 'الطالب غير موجود في قائمة هذه السنة.',
      'registrationClosed' => 'إنشاء الحسابات متاح عن طريق إدارة القسم.',
      'studentRegistrationRejected' =>
        'تعذّر إنشاء الحساب. تحقّق من الرقم الجامعي أو راجع إدارة القسم.',
      'studentDeviceMismatch' =>
        'الحساب مرتبط بجهاز آخر. راجع إدارة القسم لنقل الحساب.',
      _ => 'تعذّر الاتصال بالخادم. حاول مرة أخرى.',
    };
    return ApiException(message: message, code: code);
  }

  static T _parse<T>(Object? data, T Function(Object?) decode) {
    try {
      return decode(data);
    } on FormatException {
      throw _invalidResponse;
    } on TypeError {
      throw _invalidResponse;
    }
  }

  static Map<String, dynamic> _object(Object? data) {
    if (data is Map<String, dynamic>) return data;
    throw const FormatException('Expected JSON object');
  }

  static List<dynamic> _list(Object? data) {
    if (data is List<dynamic>) return data;
    throw const FormatException('Expected JSON list');
  }

  static String _string(Object? data) {
    if (data is String && data.trim().isNotEmpty) return data;
    throw const FormatException('Expected nonempty string');
  }

  static String _id(Object? data) =>
      data is int && data > 0 ? '$data' : _string(data);

  static int _positiveInt(Object? data) {
    if (data is int && data > 0) return data;
    throw const FormatException('Expected positive integer');
  }

  static bool _bool(Object? data) {
    if (data is bool) return data;
    throw const FormatException('Expected boolean');
  }

  static DateTime _date(Object? data) {
    final date = DateTime.parse(_string(data));
    if (date.isUtc) return date;
    throw const FormatException('Expected a date with a time zone');
  }

  static User _readUser(Object? data) {
    final user = _object(data);
    return User.fromJson({
      ...user,
      'id': _id(user['id']),
      'role': _string(user['role']),
    });
  }

  static LectureSlot _slot(Map<String, dynamic> session) => (
    weekNumber: _positiveInt(session['weekNumber']),
    kind: switch (_string(session['kind']).toLowerCase()) {
      'practical' => LectureKind.practical,
      'theoretical' => LectureKind.theoretical,
      _ => throw const FormatException('Unknown lecture type'),
    },
    lectureNumber: _positiveInt(session['lectureNumber']),
  );

  static LectureSession _lecture(Object? data) {
    final session = _object(data);
    final id = _positiveInt(session['id']);
    final slot = _slot(session);
    final createdAt = _date(session['createdAt']);
    final endedAt = session['endedAt'] == null
        ? null
        : _date(session['endedAt']);
    if (endedAt != null && endedAt.isBefore(createdAt)) {
      throw const FormatException('Lecture ends before it starts');
    }
    return LectureSession(
      id: id,
      studyYear: _id(session['studyYear']),
      groups: _list(session['groups']).map(_id),
      weekNumber: slot.weekNumber,
      kind: slot.kind,
      lectureNumber: slot.lectureNumber,
      createdAt: createdAt,
      endedAt: endedAt,
      qr: QrData(
        sessionId: id,
        token: _string(session['token']),
        expiresAt: _date(session['expiresAt']),
      ),
    );
  }

  static AttendanceRosterStudent _rosterStudent(Object? data) {
    final row = _object(data);
    return AttendanceRosterStudent(
      id: _id(row['id']),
      fullName: _string(row['fullName']),
      groupNumber: _id(row['groupNumber']),
    );
  }
}
