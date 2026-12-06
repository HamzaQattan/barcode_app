import 'dart:async';
import 'dart:io';

import 'package:barcode_app_mywork/models/attendance_entry.dart';
import 'package:barcode_app_mywork/models/attendance_submission.dart';
import 'package:barcode_app_mywork/models/lecture_session.dart';
import 'package:barcode_app_mywork/models/user.dart';
import 'package:barcode_app_mywork/services/api_exception.dart';
import 'package:barcode_app_mywork/services/attendance_store.dart';
import 'package:barcode_app_mywork/services/attendance_file_vault.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:barcode_app_mywork/services/attendance_sync.dart';
import 'package:barcode_app_mywork/services/campus_boundary.dart';
import 'package:barcode_app_mywork/services/mock_attendance_api.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_attendance_store.dart';

const teacher = User(id: 'teacher-a');
const student = User(
  id: 'student-a',
  role: UserRole.student,
  studyYear: '2',
  groupNumber: '2',
);
const otherStudent = User(
  id: 'student-b',
  role: UserRole.student,
  studyYear: '2',
  groupNumber: '1',
);
const campus = CampusBoundary(
  latitude: 33.5,
  longitude: 36.3,
  radiusMeters: 300,
);

Future<LectureSession> createLecture(MockAttendanceApi api) =>
    api.createSession(
      teacher: teacher,
      studyYear: '2',
      groups: ['2'],
      weekNumber: 3,
      kind: LectureKind.practical,
      lectureNumber: 2,
    );

AttendanceSubmission scanFor(LectureSession session, DateTime time) =>
    AttendanceSubmission(
      sessionId: session.id,
      token: session.qr.token,
      scannedAt: time,
    );

AttendanceLocation fixAt(DateTime time, {double latitude = 33.5}) =>
    AttendanceLocation(
      latitude: latitude,
      longitude: 36.3,
      accuracyMeters: 10,
      capturedAt: time,
    );

AttendanceSync syncFor(
  MockAttendanceApi api,
  AttendanceStore store, {
  User user = student,
  required bool Function() online,
  AttendanceLocation? Function()? location,
  Stream<bool> changes = const Stream.empty(),
  DateTime Function()? clock,
}) => AttendanceSync(
  student: user,
  api: api,
  store: store,
  hasNetwork: () async => online(),
  networkChanges: changes,
  readLocation: () async => location?.call(),
  clock: clock,
);

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test(
    'offline without GPS survives restart and renewal, isolated by account',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'attendance-store-',
      );
      addTearDown(() => directory.delete(recursive: true));
      Future<Directory> location() async => directory;
      final store = FileAttendanceStore(AttendanceFileVault(location));
      var now = DateTime.utc(2026, 12, 3, 10);
      final api = MockAttendanceApi(clock: () => now, campus: campus);
      final lecture = await createLecture(api);
      final scan = scanFor(lecture, now);

      final before = syncFor(api, store, online: () => false);
      final saved = await before.submit(scan);
      expect(saved.status, AttendanceStatus.pending);
      expect(saved.request!.scannedOffline, isTrue);
      expect(saved.request!.location, isNull);
      expect(await store.load(otherStudent.id), isEmpty);
      before.dispose();

      now = now.add(const Duration(minutes: 15));
      await api.renewSession(teacher: teacher, sessionId: lecture.id);
      now = now.add(const Duration(minutes: 30));

      final reopened = FileAttendanceStore(AttendanceFileVault(location));
      expect(await reopened.deviceId(), saved.request!.deviceId);
      final after = syncFor(api, reopened, online: () => true);
      addTearDown(after.dispose);
      await after.flush();
      expect(after.entryFor(lecture.id)?.status, AttendanceStatus.confirmed);
      expect(after.pendingCount, 0);
      expect((await reopened.load(student.id)).single.request, isNull);
    },
  );

  test('online location is required and a clear outside fix is rejected in both modes', () async {
    final now = DateTime.utc(2026, 12, 3, 10);
    final api = MockAttendanceApi(clock: () => now, campus: campus);
    final lecture = await createLecture(api);
    final scan = scanFor(lecture, now);
    final store = MemoryAttendanceStore();
    var online = true;
    AttendanceLocation? fix;
    final sync = syncFor(api, store, online: () => online, location: () => fix);
    addTearDown(sync.dispose);

    final noLocation = await sync.submit(scan);
    expect(noLocation.status, AttendanceStatus.rejected);
    expect(noLocation.message, contains('تعذّر تحديد موقعك'));

    fix = fixAt(now, latitude: 33.52);
    final outsideOnline = await sync.submit(scan);
    expect(outsideOnline.message, contains('خارج نطاق'));

    online = false;
    final outsideOffline = await sync.submit(scan);
    expect(outsideOffline.status, AttendanceStatus.pending);
    expect(outsideOffline.request!.location?.accuracyMeters, 10);
    online = true;
    await sync.flush();
    expect(sync.entryFor(lecture.id)?.status, AttendanceStatus.rejected);
    expect(sync.entryFor(lecture.id)?.message, contains('خارج نطاق'));
    expect((await store.load(student.id)).single.request, isNull);
  });

  test(
    'temporary send error retries once and duplicate account/device rules hold',
    () async {
      final now = DateTime.utc(2026, 12, 3, 10);
      final api = _InterruptedApi(clock: () => now, campus: campus);
      final lecture = await createLecture(api);
      final store = MemoryAttendanceStore();
      final scan = scanFor(lecture, now);
      final changes = StreamController<bool>();
      addTearDown(changes.close);
      var online = true;
      final sync = syncFor(
        api,
        store,
        online: () => online,
        location: () => fixAt(now),
        changes: changes.stream,
      )..start();
      addTearDown(sync.dispose);

      final first = await sync.submit(scan);
      expect(first.status, AttendanceStatus.pending);
      expect(first.request!.scannedOffline, isFalse);
      expect(first.request!.deliveryDelayed, isTrue);
      expect(api.requests, 1);

      final updated = Completer<void>();
      sync.addListener(() {
        if (sync.entryFor(lecture.id)?.status == AttendanceStatus.confirmed &&
            !updated.isCompleted) {
          updated.complete();
        }
      });
      changes.add(true);
      await updated.future.timeout(const Duration(seconds: 2));
      expect(api.requests, 2);
      expect((await sync.submit(scan)).status, AttendanceStatus.confirmed);
      expect(api.requests, 2);

      final otherSync = syncFor(
        api,
        store,
        user: otherStudent,
        online: () => online,
        location: () => fixAt(now),
      );
      addTearDown(otherSync.dispose);
      final other = await otherSync.submit(scan);
      expect(other.status, AttendanceStatus.rejected);
      expect(other.message, contains('حساب آخر'));
    },
  );

  test(
    'a scan delayed by failed transport keeps its time and location policy',
    () async {
      final captured = DateTime.utc(2026, 12, 3, 10);
      var now = captured;
      final api = _UnavailableApi(clock: () => now, campus: campus);
      final indoor = await createLecture(api);
      final noLocation = await createLecture(api);
      final outside = await createLecture(api);
      final store = MemoryAttendanceStore();
      AttendanceLocation? fix = fixAt(captured);
      final sync = syncFor(api, store, online: () => true, location: () => fix);
      final original = await sync.submit(scanFor(indoor, captured));
      fix = null;
      await sync.submit(scanFor(noLocation, captured));
      fix = fixAt(captured, latitude: 33.52);
      await sync.submit(scanFor(outside, captured));
      expect(original.request?.deliveryDelayed, isTrue);
      expect(original.request?.scannedOffline, isFalse);
      final decoded = AttendanceEntry.fromJson(original.toJson());
      expect(decoded.request?.deliveryDelayed, isTrue);
      expect(decoded.request?.location?.capturedAt, captured);
      sync.dispose();

      now = captured.add(const Duration(minutes: 16));
      api.available = true;
      final reopened = syncFor(api, store, online: () => true);
      addTearDown(reopened.dispose);
      await reopened.flush();
      expect(reopened.entryFor(indoor.id)?.status, AttendanceStatus.confirmed);
      expect(
        reopened.entryFor(noLocation.id)?.status,
        AttendanceStatus.rejected,
      );
      expect(
        reopened.entryFor(noLocation.id)?.message,
        contains('تعذّر تحديد موقعك'),
      );
      expect(reopened.entryFor(outside.id)?.status, AttendanceStatus.rejected);
      expect(reopened.entryFor(outside.id)?.message, contains('خارج نطاق'));
      final attendees = await api.getAttendance(
        teacher: teacher,
        sessionId: indoor.id,
      );
      expect(attendees.single.scannedAt, captured);
    },
  );

  test(
    'a delayed duplicate preserves an earlier refusal if its reply was lost',
    () async {
      final captured = DateTime.utc(2026, 12, 3, 10);
      var now = captured;
      final api = MockAttendanceApi(clock: () => now, campus: campus);
      final lecture = await createLecture(api);
      final request = AttendanceRequest(
        scan: scanFor(lecture, captured),
        deviceId: 'test-device',
        scannedOffline: false,
        location: fixAt(captured),
      );
      now = captured.add(const Duration(minutes: 16));
      final rejection = throwsA(
        isA<ApiException>().having(
          (error) => error.code,
          'code',
          'sessionExpired',
        ),
      );
      await expectLater(
        api.markAttendance(student: student, request: request),
        rejection,
      );
      await expectLater(
        api.markAttendance(
          student: student,
          request: request.withDelayedDelivery(),
        ),
        rejection,
      );

      final trulyExpired = await createLecture(api);
      now = now.add(const Duration(minutes: 16));
      await expectLater(
        api.markAttendance(
          student: student,
          request: AttendanceRequest(
            scan: scanFor(trulyExpired, now),
            deviceId: 'test-device',
            scannedOffline: false,
            deliveryDelayed: true,
            location: fixAt(now),
          ),
        ),
        rejection,
      );
    },
  );

  test(
    'server deferral survives restart without delaying another lecture',
    () async {
      var now = DateTime.utc(2026, 12, 3, 10);
      final api = _DeferredApi();
      final store = MemoryAttendanceStore();
      var online = false;
      var sync = syncFor(api, store, online: () => online, clock: () => now);
      for (final id in [1, 2]) {
        await sync.submit(
          AttendanceSubmission(sessionId: id, token: 'test', scannedAt: now),
        );
      }
      online = true;
      await sync.flush();
      expect(api.requests, [1, 2]);
      expect(sync.entryFor(2)?.status, AttendanceStatus.confirmed);
      final deferred = sync.entryFor(1)!;
      expect(deferred.status, AttendanceStatus.pending);
      expect(deferred.request?.deliveryDelayed, isFalse);
      expect(
        AttendanceEntry.fromJson(deferred.toJson()).retryConfirmationAt,
        now.add(const Duration(minutes: 1)),
      );
      sync.dispose();

      sync = syncFor(api, store, online: () => online, clock: () => now);
      addTearDown(sync.dispose);
      await sync.flush(retryNow: true);
      expect(api.requests, [1, 2]);
      now = now.add(const Duration(minutes: 1));
      api.ready = true;
      await sync.flush();
      expect(api.requests, [1, 2, 1]);
      expect(sync.pendingCount, 0);
    },
  );
}

class _UnavailableApi extends MockAttendanceApi {
  _UnavailableApi({super.clock, super.campus});

  bool available = false;

  @override
  Future<void> markAttendance({
    required User student,
    required AttendanceRequest request,
  }) async {
    if (!available) {
      throw const ApiException(
        message: 'Transport unavailable',
        code: 'networkError',
      );
    }
    await super.markAttendance(student: student, request: request);
  }
}

class _DeferredApi extends MockAttendanceApi {
  final requests = <int>[];
  bool ready = false;

  @override
  Future<void> markAttendance({
    required User student,
    required AttendanceRequest request,
  }) async {
    requests.add(request.scan.sessionId);
    if (!ready && request.scan.sessionId == 1) {
      throw const ApiException(
        message: 'Activation pending',
        code: 'awaitingConfirmation',
      );
    }
  }
}

class _InterruptedApi extends MockAttendanceApi {
  _InterruptedApi({super.clock, super.campus});

  int requests = 0;

  @override
  Future<void> markAttendance({
    required User student,
    required AttendanceRequest request,
  }) async {
    requests++;
    await super.markAttendance(student: student, request: request);
    if (requests == 1) {
      throw const ApiException(message: 'Lost response', code: 'networkError');
    }
  }
}
