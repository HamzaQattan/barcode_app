import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:barcode_app_mywork/main.dart';
import 'package:barcode_app_mywork/models/attendance_entry.dart';
import 'package:barcode_app_mywork/models/attendance_submission.dart';
import 'package:barcode_app_mywork/models/auth_result.dart';
import 'package:barcode_app_mywork/models/group_attendance_table.dart';
import 'package:barcode_app_mywork/models/lecture_session.dart';
import 'package:barcode_app_mywork/models/qr_data.dart';
import 'package:barcode_app_mywork/models/user.dart';
import 'package:barcode_app_mywork/services/api_exception.dart';
import 'package:barcode_app_mywork/services/api_service.dart';
import 'package:barcode_app_mywork/services/attendance_store.dart';
import 'package:barcode_app_mywork/services/attendance_file_vault.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:barcode_app_mywork/services/attendance_sync.dart';
import 'package:barcode_app_mywork/services/auth_controller.dart';
import 'package:barcode_app_mywork/services/http_attendance_api.dart';
import 'package:barcode_app_mywork/services/mock_attendance_api.dart';
import 'package:barcode_app_mywork/services/secure_session_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/memory_attendance_store.dart';

const teacher = User(id: '42', email: 'teacher@example.com');
const student = User(
  id: '10',
  role: UserRole.student,
  fullName: 'طالب تجريبي',
  username: 'student_demo',
  studyYear: '2',
  groupNumber: '2',
);
final scannedAt = DateTime.utc(2026, 12, 4, 12);

AttendanceSubmission scan({DateTime? expiry}) => AttendanceSubmission(
  sessionId: 17,
  token: 'attendance-qr',
  scannedAt: scannedAt,
  qrExpiresAt: expiry,
);
AttendanceRequest scanRequest() => AttendanceRequest(
  scan: scan(),
  deviceId: 'installation-demo',
  scannedOffline: true,
  location: AttendanceLocation(
    latitude: 10,
    longitude: 20,
    accuracyMeters: 6,
    capturedAt: scannedAt,
  ),
);
http.Response jsonReply(Object value, [int status = 200]) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(value)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
Matcher failureCode(String code) => throwsA(
  isA<ApiException>().having((error) => error.code, 'code', code),
);
Map<String, Object?> signInResponse(User user, String token) => {
  'token': token,
  'user': {...user.toJson(), 'id': int.parse(user.id)},
};

const lectureJson = {
  'id': 17,
  'token': 'attendance-qr',
  'studyYear': '2',
  'groups': ['2'],
  'weekNumber': 3,
  'kind': 'Practical',
  'lectureNumber': 1,
  'createdAt': '2026-12-04T12:00:00Z',
  'expiresAt': '2026-12-04T12:15:00Z',
};

class MemoryVault implements SessionVault {
  final sessions = <String, AuthResult>{};

  @override
  Future<void> clear(String namespace) async {
    sessions.remove(namespace);
  }

  @override
  Future<AuthResult?> read(String namespace) async => sessions[namespace];

  @override
  Future<void> write(String namespace, AuthResult session) async {
    sessions[namespace] = session;
  }
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('distribution mode requires a server and QR input has a size limit', () {
    expect(
      () => buildAttendanceApi('', allowDemo: false),
      throwsFormatException,
    );
    expect(
      QrData.tryParse(jsonEncode({'s': 1, 'e': 100, 't': 'a' * 4100})),
      isNull,
    );
  });

  test(
    'closed registration and teacher operations stop before sending',
    () async {
      var calls = 0;
      final api = HttpAttendanceApi(
        baseUrl: Uri.parse('https://example.test'),
        client: MockClient((_) async {
          calls++;
          return http.Response('', 204);
        }),
      );
      addTearDown(api.close);
      await expectLater(
        api.registerStudent(
          universityNumber: '00042',
          password: 'test-pass',
          deviceId: 'installation-demo',
        ),
        failureCode('registrationClosed'),
      );
      api.setSession(const AuthResult(token: 's', user: student));
      await expectLater(
        api.getSessions(teacher: student),
        failureCode('forbidden'),
      );
      await expectLater(
        api.updateProfile(user: student, fullName: 'S'),
        failureCode('forbidden'),
      );
      api.setSession(const AuthResult(token: 't', user: teacher));
      await expectLater(
        api.markAttendance(student: teacher, request: scanRequest()),
        failureCode('forbidden'),
      );
      expect(calls, 0);
    },
  );

  test(
    'student registration sends only claim data and reads official identity',
    () async {
      const number = '00042';
      final official = {
        ...student.toJson(),
        'username': null,
        'universityNumber': number,
      };
      var response = jsonReply({
        'token': 'student-token',
        'user': official,
      }, 201);
      var calls = 0;
      final api = HttpAttendanceApi(
        baseUrl: Uri.parse('https://example.test'),
        canRegisterStudents: true,
        client: MockClient((request) async {
          calls++;
          expect(request.method, 'POST');
          expect(request.url.path, '/api/auth/student/register');
          expect(request.headers['authorization'], isNull);
          expect(jsonDecode(request.body), {
            'universityNumber': number,
            'password': ' student-pass ',
            'deviceId': 'installation-demo',
          });
          return response;
        }),
      );
      addTearDown(api.close);
      Future<AuthResult> register({String number = ' ٠٠٠٤٢ '}) =>
          api.registerStudent(
            universityNumber: number,
            password: ' student-pass ',
            deviceId: 'installation-demo',
          );

      await expectLater(
        register(number: 'ليس رقماً جامعياً'),
        failureCode('studentRegistrationRejected'),
      );
      expect(calls, 0);
      final result = await register();
      expect(result.token, 'student-token');
      expect(result.user.universityNumber, number);
      expect(result.user.fullName, student.fullName);
      expect(result.user.studyYear, student.studyYear);
      expect(result.user.groupNumber, student.groupNumber);

      response = jsonReply({
        'token': 'student-token',
        'user': {...official, 'universityNumber': '99999'},
      }, 201);
      await expectLater(register(), failureCode('invalidResponse'));
      response = jsonReply({
        'token': 'student-token',
        'user': {...official, 'fullName': null},
      }, 201);
      await expectLater(register(), failureCode('invalidResponse'));
      response = jsonReply({'code': 'STUDENT_REGISTRATION_REJECTED'}, 403);
      await expectLater(register(), failureCode('studentRegistrationRejected'));
    },
  );

  test(
    'student login preserves legacy usernames and reports device mismatch',
    () async {
      final identifiers = <String>[];
      final api = HttpAttendanceApi(
        baseUrl: Uri.parse('https://example.test'),
        client: MockClient((request) async {
          expect(request.url.path, '/api/auth/student/login');
          final data = jsonDecode(request.body) as Map<String, dynamic>;
          expect(data['deviceId'], 'installation-demo');
          expect(data['password'], 'test-pass');
          identifiers.add(data['username'] as String);
          return identifiers.length == 1
              ? jsonReply(signInResponse(student, 'legacy-token'))
              : jsonReply({'code': 'STUDENT_DEVICE_MISMATCH'}, 409);
        }),
      );
      addTearDown(api.close);

      Future<AuthResult> signIn(String identifier) => api.loginStudent(
        username: identifier,
        password: 'test-pass',
        deviceId: 'installation-demo',
      );
      final legacy = await signIn(' student_demo ');
      expect(legacy.user.username, 'student_demo');
      expect(legacy.user.universityNumber, isNull);
      await expectLater(
        signIn(' ٠٠٠٤٢ '),
        failureCode('studentDeviceMismatch'),
      );
      expect(identifiers, ['student_demo', '00042']);
    },
  );

  test(
    'only explicit attendance confirmation or a matching duplicate is final',
    () async {
      var reply = http.Response('', 200);
      final api = HttpAttendanceApi(
        baseUrl: Uri.parse('https://example.test'),
        client: MockClient((_) async => reply),
      );
      addTearDown(api.close);
      api.setSession(const AuthResult(token: 's', user: student));
      Future<void> mark() =>
          api.markAttendance(student: student, request: scanRequest());
      for (final ambiguous in [
        reply,
        jsonReply({'message': 'queued'}),
        jsonReply({'status': 'pending', 'message': 'queued'}),
        jsonReply({'code': 'ALREADY_MARKED'}, 403),
        jsonReply({'code': 'ALREADY_MARKED'}, 307),
      ]) {
        reply = ambiguous;
        await expectLater(mark(), failureCode('invalidResponse'));
      }
      reply = jsonReply({'code': 'ALREADY_MARKED'}, 409);
      await expectLater(mark(), failureCode('alreadyMarked'));
      reply = http.Response('', 204);
      await mark();
    },
  );

  test(
    'an oversized response is discarded and the session stays usable',
    () async {
      var reply = http.Response.bytes(
        List<int>.filled(4 * 1024 * 1024 + 1, 32),
        200,
      );
      final api = HttpAttendanceApi(
        baseUrl: Uri.parse('https://example.test'),
        client: MockClient((_) async => reply),
      );
      addTearDown(api.close);
      api.setSession(const AuthResult(token: 't', user: teacher));
      await expectLater(
        api.getSessions(teacher: teacher),
        failureCode('invalidResponse'),
      );
      reply = jsonReply([]);
      expect(await api.getSessions(teacher: teacher), isEmpty);
    },
  );

  test(
    'local sign-out completes while remote revocation is still pending',
    () async {
      final logout = Completer<http.Response>();
      final sent = Completer<void>();
      final api = HttpAttendanceApi(
        baseUrl: Uri.parse('https://example.test'),
        client: MockClient((request) async {
          if (request.url.path.endsWith('/login')) {
            return jsonReply(signInResponse(teacher, 'session-a'));
          }
          expect(request.url.path, '/api/auth/logout');
          expect(request.headers['authorization'], 'Bearer session-a');
          sent.complete();
          return logout.future;
        }),
      );
      final vault = MemoryVault();
      final auth = AuthController(api, vault: vault);
      addTearDown(api.close);
      addTearDown(auth.dispose);
      await auth.signIn(email: 'a@example.test', password: 'input');
      await auth.signOut();
      expect(auth.user, isNull);
      expect(vault.sessions, isEmpty);
      await sent.future;
      await expectLater(
        api.getSessions(teacher: teacher),
        failureCode('unauthorized'),
      );
      logout.complete(http.Response('', 204));
    },
  );

  test(
    'teacher invitation is sent once at registration and never at sign-in',
    () async {
      final subjectTeacher = const User(
        id: '42',
        email: 'teacher@example.test',
        username: 'test_teacher',
        subjectName: 'تقانات الويب',
      );
      final api = HttpAttendanceApi(
        baseUrl: Uri.parse('https://example.test'),
        client: MockClient((req) async {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          if (req.url.path.endsWith('/register')) {
            expect(body['username'], 'test_teacher');
            if (body['enrollmentCode'] == 'invalid') {
              return jsonReply({'code': 'INVALID_ENROLLMENT_CODE'}, 403);
            }
            expect(body['enrollmentCode'], 'department-code');
          } else {
            expect(body['username'], 'test_teacher');
            expect(body.containsKey('enrollmentCode'), isFalse);
          }
          return jsonReply(signInResponse(subjectTeacher, 'session-a'));
        }),
      );
      addTearDown(api.close);
      Future<AuthResult> register(String code) => api.registerTeacher(
        fullName: 'مدرس',
        email: 'teacher@example.test',
        username: 'test_teacher',
        password: 'test-pass',
        enrollmentCode: code,
      );
      await expectLater(
        register('invalid'),
        failureCode('invalidEnrollmentCode'),
      );
      expect(
        (await register('department-code')).user.subjectName,
        'تقانات الويب',
      );
      final login = await api.loginTeacher(
        email: 'test_teacher',
        password: 'test-pass',
      );
      expect(login.user.id, '42');
    },
  );

  test(
    'cached grant starts during a slow refresh and syncs before its queued end',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'semester-grants-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final vault = AttendanceFileVault(() async => directory);
      var now = DateTime.utc(2026, 12, 6, 8);
      var online = true;
      var claims = 0;
      var holdRefresh = false;
      final refreshStarted = Completer<void>();
      final releaseRefresh = Completer<void>();
      final operations = <String>[];
      final start = now.toIso8601String();
      final expiry = now.add(const Duration(minutes: 15)).toIso8601String();
      final slot = {
        'id': 'group2-practical1',
        'groupNumber': '2',
        'weekNumber': 1,
        'kind': 'practical',
        'lectureNumber': 1,
        'status': 'planned',
      };
      HttpAttendanceApi client(String id) => HttpAttendanceApi(
        baseUrl: Uri.parse('https://semester.test'),
        scheduleVault: vault,
        clock: () => now,
        hasNetwork: () async => online,
        client: MockClient((req) async {
          expect(online, isTrue);
          expect(req.headers['authorization'], 'Bearer $id');
          if (req.url.path == '/api/teacher/semester') {
            if (holdRefresh) {
              refreshStarted.complete();
              await releaseRefresh.future;
            }
            return jsonReply({
              'subjectName': 'تقانات الويب',
              'studyYear': '2',
              'firstSunday': '2026-12-06T00:00:00Z',
              'campusUtcOffsetMinutes': 180,
              'lectures': [
                {
                  ...slot,
                  'status': claims == 0 ? 'planned' : 'started',
                  if (claims == 0)
                    'offlineGrant': {
                      'sessionId': 17,
                      'token': 'reserved-qr',
                      'validFrom': '2026-12-06T07:00:00Z',
                      'validUntil': '2026-12-06T14:00:00Z',
                    },
                },
              ],
            });
          }
          if (req.url.path == '/api/sessions/17/end') {
            operations.add('end');
            expect(req.method, 'POST');
            final body = jsonDecode(req.body) as Map;
            expect(body, {'endedAt': now.toIso8601String()});
            return jsonReply({'id': 17, ...body});
          }
          expect(
            req.url.path,
            '/api/teacher/semester/lectures/group2-practical1/start',
          );
          expect(jsonDecode(req.body), {
            'offlineSessionId': 17,
            'token': 'reserved-qr',
            'startedAt': start,
            'expiresAt': expiry,
          });
          operations.add('start');
          claims++;
          return jsonReply({
            ...lectureJson,
            'weekNumber': 1,
            'token': 'reserved-qr',
            'createdAt': start,
            'expiresAt': expiry,
          });
        }),
      )..setSession(AuthResult(token: id, user: teacher));

      final first = client('session-a');
      addTearDown(first.close);
      await first.getSemesterSchedule(teacher: teacher);
      holdRefresh = true;
      final refreshed = first.getSemesterSchedule(teacher: teacher);
      await refreshStarted.future;
      online = false;
      final created = await first.startPlannedLecture(
        teacher: teacher,
        lectureId: 'group2-practical1',
      );
      expect(created.qr.token, 'reserved-qr');
      expect(created.createdAt, now);
      expect(created.qr.expiresAt, DateTime.parse(expiry));
      expect(claims, 0);
      holdRefresh = false;
      releaseRefresh.complete();
      expect((await refreshed).lectures.single.status.name, 'pendingSync');

      final reopened = client('session-b');
      addTearDown(reopened.close);
      expect((await reopened.getSessions(teacher: teacher)).single.id, 17);
      final cached = await reopened.getSemesterSchedule(teacher: teacher);
      expect(
        cached.nextLecture(now, group: '2', kind: LectureKind.practical),
        isNull,
      );
      await reopened.syncPendingLectures(teacher: teacher);
      expect(claims, 0);

      now = now.add(const Duration(minutes: 1));
      final ending = await reopened.endSession(
        teacher: teacher,
        session: created,
      );
      expect(ending.endedAt, now);
      expect(ending.endPendingSync, isTrue);
      expect(
        (await reopened.getSessions(teacher: teacher)).single.isEnded,
        isTrue,
      );
      await expectLater(
        reopened.startPlannedLecture(
          teacher: teacher,
          lectureId: 'group2-practical1',
        ),
        failureCode('sessionEnded'),
      );

      online = true;
      await reopened.syncPendingLectures(teacher: teacher);
      await reopened.syncPendingLectures(teacher: teacher);
      expect(claims, 1);
      expect(operations, ['start', 'end']);
      expect(
        (await reopened.getSemesterSchedule(teacher: teacher))
            .lectures
            .single
            .status
            .name,
        'started',
      );
    },
  );

  test(
    'a second cached grant starts while the first is being synced',
    () async {
      final directory = await Directory.systemTemp.createTemp('lecture-sync-');
      addTearDown(() => directory.delete(recursive: true));
      final now = DateTime.utc(2026, 12, 6, 8);
      var online = true;
      final sent = Completer<void>();
      final release = Completer<void>();
      final api = HttpAttendanceApi(
        baseUrl: Uri.parse('https://semester.test'),
        scheduleVault: AttendanceFileVault(() async => directory),
        clock: () => now,
        hasNetwork: () async => online,
        client: MockClient((request) async {
          if (request.method == 'GET') {
            return jsonReply({
              'subjectName': 'تقانات انترنت',
              'studyYear': '2',
              'firstSunday': '2026-12-06T00:00:00Z',
              'campusUtcOffsetMinutes': 180,
              'lectures': [
                for (var number = 1; number <= 2; number++)
                  {
                    'id': 'slot-$number',
                    'groupNumber': '2',
                    'weekNumber': 1,
                    'kind': 'practical',
                    'lectureNumber': number,
                    'status': 'planned',
                    'offlineGrant': {
                      'sessionId': 16 + number,
                      'token': 'reserved-$number',
                      'validFrom': '2026-12-06T07:00:00Z',
                      'validUntil': '2026-12-06T14:00:00Z',
                    },
                  },
              ],
            });
          }
          expect(
            request.url.path,
            '/api/teacher/semester/lectures/slot-1/start',
          );
          sent.complete();
          await release.future;
          return jsonReply({
            ...lectureJson,
            'weekNumber': 1,
            'token': 'reserved-1',
            'createdAt': now.toIso8601String(),
            'expiresAt': now.add(const Duration(minutes: 15)).toIso8601String(),
          });
        }),
      )..setSession(const AuthResult(token: 'teacher-session', user: teacher));
      addTearDown(api.close);
      await api.getSemesterSchedule(teacher: teacher);
      await api.startPlannedLecture(teacher: teacher, lectureId: 'slot-1');
      final sync = api.syncPendingLectures(teacher: teacher);
      await sent.future;
      try {
        final second = await api
            .startPlannedLecture(teacher: teacher, lectureId: 'slot-2')
            .timeout(const Duration(seconds: 4));
        expect(second.qr.token, 'reserved-2');
      } finally {
        release.complete();
        await sync;
      }
      final cached = await api.getCachedSemesterSchedule(teacher: teacher);
      expect(
        cached?.lectures.map((slot) => slot.status.name),
        ['started', 'pendingSync'],
      );
      online = false;
      final sessions = await api.getSessions(teacher: teacher);
      expect(
        sessions.singleWhere((session) => session.id == 17).fromOfflineCache,
        isTrue,
      );
      expect(
        sessions.singleWhere((session) => session.id == 18).fromOfflineCache,
        isFalse,
      );
    },
  );

  test('an ongoing lecture survives offline restart and an old history reply cannot revive it', () async {
    final directory = await Directory.systemTemp.createTemp('ongoing-lecture-');
    addTearDown(() => directory.delete(recursive: true));
    final vault = AttendanceFileVault(() async => directory);
    final endTime = DateTime.utc(2026, 12, 4, 12, 5);
    var online = true;
    DateTime? endedOnServer;
    final requestedHistory = Completer<void>();
    final releaseHistory = Completer<void>();
    var holdHistory = false;
    HttpAttendanceApi client(String token) => HttpAttendanceApi(
      baseUrl: Uri.parse('https://ongoing.test'),
      scheduleVault: vault,
      clock: () => endTime,
      hasNetwork: () async => online,
      client: MockClient((request) async {
        if (!online) throw http.ClientException('Network unavailable');
        if (request.url.path == '/api/teacher/semester/lectures/slot/start') {
          return jsonReply(lectureJson);
        }
        if (request.url.path == '/api/sessions/17/end') {
          endedOnServer ??= DateTime.parse(
            (jsonDecode(request.body) as Map)['endedAt'] as String,
          );
          return jsonReply({
            'id': 17,
            'endedAt': endedOnServer!.toIso8601String(),
          });
        }
        expect(request.url.path, '/api/sessions');
        final snapshot = {
          ...lectureJson,
          if (endedOnServer case final end?) 'endedAt': end.toIso8601String(),
        };
        if (holdHistory) {
          requestedHistory.complete();
          await releaseHistory.future;
        }
        return jsonReply([snapshot]);
      }),
    )..setSession(AuthResult(token: token, user: teacher));

    final first = client('first');
    addTearDown(first.close);
    await first.startPlannedLecture(teacher: teacher, lectureId: 'slot');
    online = false;
    final reopened = client('reopened');
    addTearDown(reopened.close);
    final restored = (await reopened.getSessions(teacher: teacher)).single;
    expect(restored.id, 17);
    expect(restored.fromOfflineCache, isTrue);
    final ending = await reopened.endSession(
      teacher: teacher,
      session: restored,
    );
    expect(ending.endPendingSync, isTrue);
    expect(
      (await reopened.getSessions(teacher: teacher)).single.isEnded,
      isTrue,
    );
    expect(endedOnServer, isNull);

    online = true;
    holdHistory = true;
    final old = reopened.getSessions(teacher: teacher);
    await requestedHistory.future;
    try {
      await reopened.syncPendingLectures(teacher: teacher);
      expect(endedOnServer, endTime);
    } finally {
      releaseHistory.complete();
    }
    expect((await old).where((session) => !session.isEnded), isEmpty);
    holdHistory = false;
    expect(
      (await reopened.getSessions(teacher: teacher)).single.endedAt,
      endTime,
    );
    online = false;
    await expectLater(
      reopened.getSessions(teacher: teacher),
      failureCode('networkError'),
    );
  });

  test('pending end survives restart and retries the same cutoff after a lost reply', () async {
    final directory = await Directory.systemTemp.createTemp('lecture-end-');
    addTearDown(() => directory.delete(recursive: true));
    final vault = AttendanceFileVault(() async => directory);
    var now = scannedAt;
    DateTime? serverEnd;
    var online = true;
    final cutoffs = <String>[];
    var endCalls = 0;
    HttpAttendanceApi client(User user) => HttpAttendanceApi(
      baseUrl: Uri.parse('https://lecture-end.test'),
      scheduleVault: vault,
      clock: () => now,
      hasNetwork: () async => online,
      client: MockClient((req) async {
        expect(req.headers['authorization'], 'Bearer ${user.id}');
        switch ('${req.method} ${req.url.path}') {
          case 'GET /api/sessions':
            return jsonReply([
              if (user.id == teacher.id)
                {...lectureJson, 'endedAt': serverEnd?.toIso8601String()},
            ]);
          case 'POST /api/sessions/17/end':
            final body = jsonDecode(req.body) as Map;
            expect(body.keys, ['endedAt']);
            cutoffs.add(body['endedAt'] as String);
            serverEnd ??= DateTime.parse(cutoffs.last);
            if (++endCalls == 1) throw http.ClientException('Lost reply');
            return jsonReply({
              'id': 17,
              'endedAt': serverEnd!.toIso8601String(),
            });
          case 'POST /api/sessions/17/renew':
            expect(endCalls, 2);
            return jsonReply({'code': 'SESSION_ENDED'}, 409);
          default:
            fail('Unexpected request: ${req.method} ${req.url.path}');
        }
      }),
    )..setSession(AuthResult(token: user.id, user: user));

    final first = client(teacher);
    addTearDown(first.close);
    final session = (await first.getSessions(teacher: teacher)).single;
    expect(session.isEnded, isFalse);
    final endedAt = now = now.add(const Duration(minutes: 2));
    final possiblyEnded = await first.endSession(
      teacher: teacher,
      session: session,
    );
    expect(possiblyEnded.endPendingSync, isTrue);
    expect(possiblyEnded.endedAt, endedAt);

    final reopened = client(teacher);
    addTearDown(reopened.close);
    online = false;
    final queued = (await reopened.getSessions(teacher: teacher)).single;
    expect(queued.endPendingSync, isTrue);
    expect(queued.endedAt, endedAt);
    await expectLater(
      reopened.renewSession(teacher: teacher, sessionId: session.id),
      failureCode('sessionEnded'),
    );
    const other = User(id: 'another-teacher');
    final otherApi = client(other);
    addTearDown(otherApi.close);
    online = true;
    await otherApi.syncPendingLectures(teacher: other);
    expect(await otherApi.getSessions(teacher: other), isEmpty);
    expect(endCalls, 1);

    now = now.add(const Duration(minutes: 20));
    await reopened.syncPendingLectures(teacher: teacher);
    await reopened.syncPendingLectures(teacher: teacher);
    expect(cutoffs, [endedAt.toIso8601String(), endedAt.toIso8601String()]);
    final confirmed = (await reopened.getSessions(teacher: teacher)).single;
    expect(confirmed.endedAt, endedAt);
    expect(confirmed.endPendingSync, isFalse);
    await expectLater(
      reopened.renewSession(teacher: teacher, sessionId: session.id),
      failureCode('sessionEnded'),
    );
  });

  test(
    'notification device registration binds only the authenticated teacher',
    () async {
      var requests = 0;
      final api = HttpAttendanceApi(
        baseUrl: Uri.parse('https://example.test'),
        client: MockClient((req) async {
          requests++;
          expect(req.method, 'PUT');
          expect(req.url.path, '/api/teacher/notification-device');
          expect(req.headers['authorization'], 'Bearer signed-in');
          expect(jsonDecode(req.body), {
            'fid': 'firebase-test-installation',
            'platform': 'android',
          });
          return http.Response('', 204);
        }),
      );
      addTearDown(api.close);
      api.setSession(const AuthResult(token: 'student-session', user: student));
      await expectLater(
        api.registerTeacherNotificationDevice(
          teacher: student,
          installationId: 'firebase-test-installation',
        ),
        failureCode('forbidden'),
      );
      api.setSession(const AuthResult(token: 'signed-in', user: teacher));
      await api.registerTeacherNotificationDevice(
        teacher: teacher,
        installationId: 'firebase-test-installation',
      );
      expect(requests, 1);
    },
  );

  test('API mode is explicit and HTTPS is required', () async {
    expect(buildAttendanceApi(''), isA<MockAttendanceApi>());
    expect(
      () => buildAttendanceApi('http://example.test'),
      throwsFormatException,
    );
    expect(
      () => buildAttendanceApi('https://user:pass@example.test'),
      throwsFormatException,
    );
    final api = buildAttendanceApi('https://example.test/prefix/api/');
    expect(api, isA<HttpAttendanceApi>());
    final transport = api as HttpAttendanceApi;
    expect(transport.sessionNamespace, 'https://example.test/prefix');
    await transport.close();
  });

  test(
    'HTTP authenticates roles and sends correct lecture and table requests',
    () async {
      final requests = <String>[];
      final api = HttpAttendanceApi(
        baseUrl: Uri.parse('https://example.test/dept/api/'),
        client: MockClient((request) async {
          expect(request.followRedirects, isFalse);
          final target = '${request.method} ${request.url.path}';
          requests.add(target);
          if (request.url.path.endsWith('/login')) {
            expect(request.headers['authorization'], isNull);
            expect(jsonDecode(request.body), {
              'email': 'teacher@example.com',
              'password': 'test-pass',
            });
            return jsonReply(signInResponse(teacher, 'teacher-token'));
          }
          expect(request.headers['authorization'], 'Bearer teacher-token');
          return switch (target) {
            'POST /dept/api/teacher/semester/lectures/plan-id/start' => () {
              expect(request.body, isEmpty);
              return jsonReply(lectureJson, 201);
            }(),
            'POST /dept/api/sessions/17/renew' => jsonReply({
              ...lectureJson,
              'token': 'renewed-qr',
            }),
            'GET /dept/api/sessions' => jsonReply([lectureJson]),
            'GET /dept/api/sessions/17/attendance' => jsonReply([
              {
                'studentId': 10,
                'fullName': 'طالب تجريبي',
                'studyYear': 2,
                'groupNumber': 2,
              },
            ]),
            'GET /dept/api/teacher/attendance-visits' => jsonReply([
              {
                'sessionId': 17,
                'lectureTitle': 'الأسبوع 3',
                'studentId': 10,
                'fullName': 'طالب تجريبي',
                'studyYear': 2,
                'groupNumber': 2,
                'scannedAt': '2026-12-04T12:05:00Z',
              },
              {
                'sessionId': 18,
                'lectureTitle': 'الأسبوع 4',
                'studentId': 10,
                'fullName': 'طالب تجريبي',
                'studyYear': 2,
                'originalGroupNumber': 2,
                'attendedGroupNumber': '3',
                'weekNumber': 4,
                'scannedAt': '2026-12-11T12:05:00Z',
              },
            ]),
            'GET /dept/api/attendance/groups/2/2' => jsonReply({
              'studyYear': 2,
              'groupNumber': 2,
              'students': [
                {'id': 10, 'fullName': 'طالب تجريبي', 'groupNumber': 2},
              ],
              'columns': [
                {
                  'weekNumber': 3,
                  'kind': 'practical',
                  'lectureNumber': 1,
                  'scheduledForGroup': true,
                  'presentStudentIds': [10],
                },
              ],
            }),
            'PUT /dept/api/sessions/17/attendance-visits/10' => () {
              expect(jsonDecode(request.body), {'accept': true});
              return http.Response('', 204);
            }(),
            'PUT /dept/api/profile' => () {
              expect(jsonDecode(request.body), {'fullName': 'مدرس تجريبي'});
              return jsonReply({
                ...teacher.toJson(),
                'fullName': 'مدرس تجريبي',
              });
            }(),
            'PUT /dept/api/profile/teacher-credentials' => () {
              expect(jsonDecode(request.body), {
                'currentPassword': 'old-pass',
                'enrollmentCode': 'test-code',
                'newPassword': 'new-pass',
              });
              return jsonReply({'code': 'INVALID_CREDENTIALS'}, 400);
            }(),
            _ => throw StateError('Unexpected mock request: $target'),
          };
        }),
      );
      addTearDown(api.close);
      final authenticated = await api.loginTeacher(
        email: 'teacher@example.com',
        password: 'test-pass',
      );
      expect(authenticated.user.id, '42');
      api.setSession(authenticated);
      final lecture = await api.startPlannedLecture(
        teacher: teacher,
        lectureId: 'plan-id',
      );
      expect(lecture.qr.expiresAt, DateTime.utc(2026, 12, 4, 12, 15));
      expect(
        (await api.renewSession(teacher: teacher, sessionId: 17)).qr.token,
        'renewed-qr',
      );
      expect((await api.getSessions(teacher: teacher)).single.id, 17);
      final records = await api.getAttendance(teacher: teacher, sessionId: 17);
      expect(records.single.fullName, 'طالب تجريبي');
      expect(records.single.scannedAt, isNull);
      final visits = await api.getAttendanceVisits(teacher: teacher);
      final visit = visits.first;
      expect(visit.student.scannedAt, DateTime.utc(2026, 12, 4, 12, 5));
      expect(visit.sessionId, 17);
      expect(visit.student.groupNumber, '2');
      expect(visit.attendedGroupNumber, isNull);
      expect(visit.weekNumber, isNull);
      expect(visits.last.originalGroupNumber, '2');
      expect(visits.last.attendedGroupNumber, '3');
      expect(visits.last.weekNumber, 4);
      final table = await api.getGroupAttendance(
        teacher: teacher,
        studyYear: '2',
        groupNumber: '2',
      );
      expect(
        table.columns.single.statusFor(table.students.single.id),
        GroupAttendanceStatus.present,
      );
      await api.reviewAttendanceVisit(
        teacher: teacher,
        sessionId: 17,
        studentId: '10',
        accept: true,
      );
      expect(
        (await api.updateProfile(
          user: teacher,
          fullName: 'مدرس تجريبي',
        )).fullName,
        'مدرس تجريبي',
      );
      await expectLater(
        api.updateTeacherCredentials(
          teacher: teacher,
          enrollmentCode: 'test-code',
          currentPassword: 'old-pass',
          newPassword: 'new-pass',
        ),
        failureCode('incorrectCurrentPassword'),
      );
      expect(requests, hasLength(10));
    },
  );

  test(
    'attendance never sends user identity and ambiguous responses stay pending',
    () async {
      var reply = http.Response('Missing route', 404);
      var calls = 0;
      var expectDelayed = false;
      final api = HttpAttendanceApi(
        baseUrl: Uri.parse('https://example.test'),
        client: MockClient((request) async {
          calls++;
          expect(request.headers['authorization'], 'Bearer student-token');
          expect(request.url.path, '/api/attendance/mark');
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['sessionId'], 17);
          expect(body['token'], 'attendance-qr');
          expect(body['scannedOffline'], !expectDelayed);
          expect(body['deliveryDelayed'], expectDelayed ? isTrue : isNull);
          expect(body['scannedAt'], scannedAt.toIso8601String());
          expect(body['location']['accuracyMeters'], 6);
          expect(body.containsKey('studentId'), isFalse);
          expect(body.containsKey('role'), isFalse);
          return reply;
        }),
      );
      addTearDown(api.close);
      api.setSession(const AuthResult(token: 'student-token', user: student));
      final request = scanRequest();
      final other = student.withFullName('اسم معدّل');
      expect(other.id, student.id);
      await expectLater(
        api.markAttendance(
          student: const User(id: '99', role: UserRole.student),
          request: request,
        ),
        failureCode('unauthorized'),
      );
      expect(calls, 0);
      await expectLater(
        api.markAttendance(student: student, request: request),
        failureCode('httpError'),
      );
      reply = jsonReply({'message': 'Waiting'}, 202);
      await expectLater(
        api.markAttendance(student: student, request: request),
        failureCode('awaitingConfirmation'),
      );
      reply = http.Response('<html>Proxy</html>', 200);
      await expectLater(
        api.markAttendance(student: student, request: request),
        failureCode('invalidResponse'),
      );
      reply = jsonReply({'code': 'SESSION_EXPIRED'}, 409);
      await expectLater(
        api.markAttendance(student: student, request: request),
        failureCode('sessionExpired'),
      );
      reply = jsonReply({'code': 'SESSION_EXPIRED'}, 503);
      await expectLater(
        api.markAttendance(student: student, request: request),
        failureCode('temporaryServerError'),
      );
      reply = jsonReply({'status': 'confirmed'});
      await api.markAttendance(student: student, request: request);
      expectDelayed = true;
      await api.markAttendance(
        student: student,
        request: AttendanceRequest(
          scan: request.scan,
          deviceId: request.deviceId,
          scannedOffline: false,
          location: request.location,
        ).withDelayedDelivery(),
      );
      expect(calls, 7);
    },
  );

  test('network timeout is recoverable and a login with the wrong role is rejected', () async {
    final held = Completer<http.Response>();
    var count = 0;
    final api = HttpAttendanceApi(
      baseUrl: Uri.parse('https://example.test'),
      timeout: const Duration(milliseconds: 40),
      client: MockClient((request) async {
        if (count++ == 0) return held.future;
        return jsonReply(signInResponse(student, 'wrong-role-token'));
      }),
    );
    addTearDown(api.close);
    await expectLater(
      api.loginTeacher(email: 'teacher@example.com', password: 'test-pass'),
      failureCode('networkError'),
    );
    held.complete(http.Response('', 204));
    await expectLater(
      api.loginTeacher(email: 'teacher@example.com', password: 'test-pass'),
      failureCode('unexpectedRole'),
    );
  });

  test('expired sessions keep the queued scan for a fresh login', () async {
    final vault = MemoryVault();
    var signedInCount = 0;
    var submissions = 0;
    final api = HttpAttendanceApi(
      baseUrl: Uri.parse('https://example.test'),
      client: MockClient((request) async {
        if (request.url.path.endsWith('/login')) {
          return jsonReply(signInResponse(student, 'token-${++signedInCount}'));
        }
        submissions++;
        if (submissions == 1) return http.Response('', 401);
        expect(request.headers['authorization'], 'Bearer token-2');
        return jsonReply({'code': 'ALREADY_MARKED'}, 409);
      }),
    );
    final store = MemoryAttendanceStore();
    final auth = AuthController(
      api,
      vault: vault,
      readDeviceId: store.deviceId,
    );
    addTearDown(api.close);
    addTearDown(auth.dispose);
    final sync = AttendanceSync(
      student: student,
      api: api,
      store: store,
      hasNetwork: () async => true,
      networkChanges: const Stream.empty(),
      readLocation: () async => null,
    );
    addTearDown(sync.dispose);

    await auth.signInStudent(username: 'student_demo', password: 'test-pass');
    expect(vault.sessions.values.single.user.id, student.id);

    final expiryHandled = Completer<void>();
    auth.addListener(() {
      if (auth.sessionExpired && !expiryHandled.isCompleted) {
        expiryHandled.complete();
      }
    });
    final result = await sync.submit(scan());
    expect(result.status, AttendanceStatus.pending);
    expect((await store.load(student.id)).single.request, isNotNull);
    await expiryHandled.future.timeout(const Duration(seconds: 2));
    expect(auth.user, isNull);
    expect(auth.sessionExpired, isTrue);
    expect(vault.sessions, isEmpty);

    await auth.signInStudent(username: 'student_demo', password: 'test-pass');
    await sync.flush();
    expect(sync.entryFor(17)?.status, AttendanceStatus.confirmed);
    expect(submissions, 2);
  });

  test(
    'a late 401 from an old token does not expire a replacement session',
    () async {
      final oldRequestArrived = Completer<void>();
      final oldResponse = Completer<http.Response>();
      final expiredTokens = <String>[];
      final api = HttpAttendanceApi(
        baseUrl: Uri.parse('https://example.test'),
        client: MockClient((request) async {
          if (request.headers['authorization'] == 'Bearer old') {
            oldRequestArrived.complete();
            return oldResponse.future;
          }
          return jsonReply([lectureJson]);
        }),
      );
      final subscription = api.expiredTokens.listen(expiredTokens.add);
      addTearDown(api.close);
      addTearDown(subscription.cancel);
      api.setSession(const AuthResult(token: 'old', user: teacher));
      final first = expectLater(
        api.getSessions(teacher: teacher),
        failureCode('unauthorized'),
      );
      await oldRequestArrived.future;
      api.setSession(const AuthResult(token: 'new', user: teacher));
      oldResponse.complete(http.Response('', 401));
      await first;
      expect(expiredTokens, isEmpty);
      expect((await api.getSessions(teacher: teacher)).single.id, 17);
    },
  );

  test(
    'attendance files are bound to the server, even with the same user id',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'attendance-hosts-',
      );
      addTearDown(() => directory.delete(recursive: true));
      Future<Directory> base() async => directory;
      final vault = AttendanceFileVault(base);
      final demo = FileAttendanceStore(vault);
      final serverA = FileAttendanceStore(
        vault,
        namespace: 'https://a.example.test',
      );
      final serverB = FileAttendanceStore(
        vault,
        namespace: 'https://b.example.test',
      );
      await serverA.save(student.id, [AttendanceEntry.pending(scanRequest())]);
      expect(await demo.load(student.id), isEmpty);
      expect(await serverB.load(student.id), isEmpty);
      expect(
        (await serverA.load(student.id)).single.status,
        AttendanceStatus.pending,
      );
    },
  );

  test(
    'a previously saved teacher session is restored from secure storage',
    () async {
      final api = HttpAttendanceApi(
        baseUrl: Uri.parse('https://example.test'),
        client: MockClient((req) async {
          expect(req.url.path, '/api/sessions');
          expect(req.headers['authorization'], 'Bearer old');
          return jsonReply([]);
        }),
      );
      const vault = SecureSessionStore();
      await vault.write(
        api.sessionNamespace,
        const AuthResult(user: teacher, token: 'old'),
      );
      final auth = AuthController(api, vault: vault);
      addTearDown(api.close);
      addTearDown(auth.dispose);
      await auth.restore();
      expect(auth.user?.id, teacher.id);
      expect(auth.sessionExpired, isFalse);
      expect(await api.getSessions(teacher: auth.user!), isEmpty);
      expect((await vault.read(api.sessionNamespace))?.token, 'old');
    },
  );

  testWidgets(
    'teacher stays signed in after a long pause and an app restart',
    (tester) async {
      var logins = 0;
      Future<http.Response> server(http.Request req) async {
        if (req.url.path.endsWith('/login')) {
          logins++;
          return jsonReply(signInResponse(teacher, 'session-a'));
        }
        expect(
          req.url.path,
          anyOf('/api/sessions', '/api/teacher/attendance-visits'),
        );
        expect(req.headers['authorization'], 'Bearer session-a');
        return jsonReply([]);
      }

      final baseUrl = Uri.parse('https://example.test');
      final api = HttpAttendanceApi(
        baseUrl: baseUrl,
        client: MockClient(server),
      );
      addTearDown(api.close);
      await tester.pumpWidget(MyApp(api: api));
      await tester.pumpAndSettle();
      await tester.tap(find.text('أنا مدرس'));
      await tester.pumpAndSettle();
      final fields = find.byType(EditableText);
      await tester.enterText(fields.at(0), 'teacher@example.test');
      await tester.enterText(fields.at(1), 'password');
      await tester.tap(find.text('تسجيل الدخول'));
      await tester.pumpAndSettle();
      // Inactive still draws frames. Android then suspends drawing on pause.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.text('سجل المحاضرات').hitTestable(), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(minutes: 30));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('سجل المحاضرات').hitTestable(), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      final restarted = HttpAttendanceApi(
        baseUrl: baseUrl,
        client: MockClient(server),
      );
      addTearDown(restarted.close);
      await tester.pumpWidget(MyApp(api: restarted));
      await tester.pumpAndSettle();
      expect(find.text('سجل المحاضرات'), findsOneWidget);
      await tester.tap(find.text('سجل المحاضرات'));
      await tester.pumpAndSettle();
      expect(find.text('أنا مدرس'), findsNothing);
      expect(logins, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('connected mode handles expiry from an open teacher route', (
    tester,
  ) async {
    final api = HttpAttendanceApi(
      baseUrl: Uri.parse('https://example.test'),
      client: MockClient((request) async {
        if (request.url.path.endsWith('/login')) {
          return jsonReply(signInResponse(teacher, 'teacher-token'));
        }
        if (request.url.path.endsWith('/attendance-visits')) {
          return jsonReply([]);
        }
        if (request.url.path.endsWith('/teacher/semester')) {
          return http.Response('', 503);
        }
        if (request.url.path.endsWith('/sessions/active')) {
          return http.Response('', 204);
        }
        return http.Response('', 401);
      }),
    );
    addTearDown(api.close);
    final vault = MemoryVault();
    await tester.pumpWidget(MyApp(api: api, sessionVault: vault));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أنا مدرس'));
    await tester.pumpAndSettle();
    expect(find.text('إنشاء حساب مدرس'), findsOneWidget);
    final fields = find.byType(EditableText);
    await tester.enterText(fields.at(0), 'teacher@example.com');
    await tester.enterText(fields.at(1), 'test-pass');
    await tester.tap(find.text('تسجيل الدخول'));
    await tester.pumpAndSettle();
    expect(vault.sessions.values.single.token, 'teacher-token');

    await tester.tap(find.text('سجل المحاضرات'));
    await tester.pumpAndSettle();
    expect(find.text('سجل المحاضرات'), findsNothing);
    expect(find.text('أنا مدرس'), findsOneWidget);
    expect(vault.sessions, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
