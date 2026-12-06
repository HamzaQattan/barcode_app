import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/attendance_entry.dart';
import '../models/attendance_submission.dart';
import '../models/user.dart';
import 'api_exception.dart';
import 'attendance_api.dart';
import 'attendance_store.dart';

typedef _SendResult = ({AttendanceEntry entry, bool pauseQueue});

class AttendanceSync extends ChangeNotifier {
  AttendanceSync({
    required this._student,
    required this._api,
    required this._store,
    required this._hasNetwork,
    required this._networkChanges,
    required this._readLocation,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  User _student;
  final AttendanceApi _api;
  final AttendanceStore _store;
  final Future<bool> Function() _hasNetwork;
  final Stream<bool> _networkChanges;
  final Future<AttendanceLocation?> Function() _readLocation;
  final DateTime Function() _clock;

  static const _confirmationDelay = Duration(minutes: 1);
  static const _initialFlushDelay = Duration(seconds: 15);
  static const _maxFlushDelay = Duration(minutes: 2);

  static const _permanentRejections = {
    'sessionNotFound',
    'sessionExpired',
    'invalidToken',
    'wrongYear',
    'wrongGroup',
    'deviceAlreadyUsed',
    'attendanceAdjusted',
    'visitRejected',
    'outsideCampus',
    'locationRequired',
    'inaccurateLocation',
  };

  List<AttendanceEntry>? _entries;
  Future<void> _tail = Future.value();
  StreamSubscription<bool>? _networkSubscription;
  Timer? _timer;
  Future<void>? _flushing;
  DateTime? _nextFlushAt;
  Duration _flushDelay = _initialFlushDelay;
  bool _closed = false;
  bool _storageProblem = false;

  void updateStudentProfile(User user) {
    if (user.id != _student.id) {
      throw ArgumentError(
        'The attendance queue belongs to a different account',
      );
    }
    _student = user;
  }

  bool get storageProblem => _storageProblem;
  Iterable<AttendanceEntry> get entries => (_entries ?? const []).reversed;
  int get pendingCount =>
      entries.where((entry) => entry.status == AttendanceStatus.pending).length;

  AttendanceEntry? entryFor(int sessionId) =>
      entries.where((entry) => entry.sessionId == sessionId).firstOrNull;

  void start() {
    if (_closed || _timer != null) return;
    _networkSubscription = _networkChanges.distinct().listen(
      (available) {
        if (available) unawaited(flush(retryNow: true));
      },
      onError: (Object error, StackTrace stackTrace) {},
    );
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      unawaited(flush());
    });
    unawaited(flush());
  }

  Future<AttendanceEntry> submit(AttendanceSubmission scan) {
    final networkAtScan = _networkAvailable(whenUnknown: true);
    final existing = entryFor(scan.sessionId);
    final locationAtScan =
        existing == null || existing.status == AttendanceStatus.rejected
        ? networkAtScan.then(
            (online) => !online && scan.appearsExpired
                ? null
                : _locationFor(scan.scannedAt),
          )
        : null;
    return _run(() async {
      await _load();
      final current = entryFor(scan.sessionId);
      if (current != null && current.status != AttendanceStatus.rejected) {
        if (current.status == AttendanceStatus.pending &&
            _readyToSend(current) &&
            await _networkAvailable(whenUnknown: true)) {
          return (await _send(current)).entry;
        }
        return current;
      }

      final offline = !await networkAtScan;
      if (offline && scan.appearsExpired) {
        return AttendanceEntry.rejected(
          scan.sessionId,
          'انتهت صلاحية الرمز. اطلب من المدرّس تجديده.',
        );
      }
      final location = await locationAtScan;
      final request = AttendanceRequest(
        scan: scan,
        deviceId: await _store.deviceId(),
        scannedOffline: offline,
        location: location,
      );
      if (_closed) throw StateError('Attendance session closed');
      final entry = AttendanceEntry.pending(request);
      await _save(entry);
      if (offline || _closed) return entry;
      return (await _send(entry)).entry;
    });
  }

  Future<void> flush({bool retryNow = false}) {
    if (_closed) return Future.value();
    return _flushing ??= _run(() async {
      try {
        await _load();
        if (!retryNow && _waitingUntil(_nextFlushAt, _maxFlushDelay)) return;
        if (pendingCount == 0 || !await _networkAvailable(whenUnknown: true)) {
          return;
        }
        for (final entry in _entries!.toList()) {
          if (_closed) return;
          if (entry.status == AttendanceStatus.pending && _readyToSend(entry)) {
            final result = await _send(entry);
            if (result.pauseQueue) break;
          }
        }
      } catch (_) {
        _setStorageProblem(true);
      }
    }).whenComplete(() => _flushing = null);
  }

  bool _readyToSend(AttendanceEntry entry) {
    return !_waitingUntil(entry.retryConfirmationAt, _confirmationDelay);
  }

  bool _waitingUntil(DateTime? deadline, Duration maxWait) {
    if (deadline == null) return false;
    final wait = deadline.difference(_clock());
    return wait > Duration.zero && wait <= maxWait;
  }

  Future<_SendResult> _send(AttendanceEntry entry) async {
    if (_closed) return (entry: entry, pauseQueue: true);
    AttendanceEntry result;
    try {
      await _api
          .markAttendance(student: _student, request: entry.request!)
          .timeout(const Duration(seconds: 8));
      result = AttendanceEntry.confirmed(entry.sessionId);
    } on TimeoutException {
      return _pauseQueue(entry, transportFailed: true);
    } on ApiException catch (error) {
      if (error.code == 'alreadyMarked') {
        result = AttendanceEntry.confirmed(entry.sessionId);
      } else if (error.code == 'awaitingApproval') {
        result = entry.awaitingApproval
            ? entry
            : AttendanceEntry.pending(entry.request!, awaitingApproval: true);
      } else if (error.code == 'awaitingConfirmation') {
        result = AttendanceEntry.pending(
          entry.request!,
          awaitingApproval: entry.awaitingApproval,
          retryConfirmationAt: _clock().add(_confirmationDelay),
        );
      } else if (_permanentRejections.contains(error.code)) {
        result = AttendanceEntry.rejected(entry.sessionId, error.message);
      } else if (error.code == 'unauthorized') {
        _resetFlushDelay();
        return (entry: entry, pauseQueue: true);
      } else if (error.code == 'httpError' && entry.request!.deliveryDelayed) {
        // A server without support for delayed delivery must not stall other scans.
        return (entry: entry, pauseQueue: false);
      } else {
        return _pauseQueue(
          entry,
          transportFailed: error.code == 'networkError',
        );
      }
    } catch (_) {
      return _pauseQueue(entry);
    }

    _resetFlushDelay();
    return (entry: await _storeResult(entry, result), pauseQueue: false);
  }

  void _resetFlushDelay() {
    _nextFlushAt = null;
    _flushDelay = _initialFlushDelay;
  }

  Future<_SendResult> _pauseQueue(
    AttendanceEntry entry, {
    bool transportFailed = false,
  }) async {
    _nextFlushAt = _clock().add(_flushDelay);
    final nextDelay = _flushDelay * 2;
    _flushDelay = nextDelay > _maxFlushDelay ? _maxFlushDelay : nextDelay;

    final request = entry.request!;
    if (!transportFailed ||
        request.scannedOffline ||
        request.deliveryDelayed ||
        entry.awaitingApproval ||
        entry.retryConfirmationAt != null) {
      return (entry: entry, pauseQueue: true);
    }
    // Keep the original scan mode and its location requirements.
    final delayed = AttendanceEntry.pending(request.withDelayedDelivery());
    return (entry: await _storeResult(entry, delayed), pauseQueue: true);
  }

  Future<AttendanceEntry> _storeResult(
    AttendanceEntry entry,
    AttendanceEntry result,
  ) async {
    if (_closed || identical(entry, result)) return entry;
    try {
      await _save(result);
    } catch (_) {
      _setStorageProblem(true);
      return entry;
    }
    return result;
  }

  Future<T> _run<T>(Future<T> Function() work) {
    final next = _tail.then((_) => work());
    _tail = next.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );
    return next;
  }

  Future<AttendanceLocation?> _locationFor(DateTime scannedAt) async {
    try {
      final location = await _readLocation().timeout(
        const Duration(seconds: 25),
      );
      if (location == null) return null;
      final offset = location.capturedAt.difference(scannedAt);
      return offset >= const Duration(seconds: -10) &&
              offset <= const Duration(seconds: 25)
          ? location
          : null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _networkAvailable({required bool whenUnknown}) async {
    try {
      return await _hasNetwork().timeout(const Duration(seconds: 3));
    } catch (_) {
      return whenUnknown;
    }
  }

  Future<void> _load() async {
    if (_entries != null) return;
    _entries = await _store.load(_student.id);
    _storageProblem = false;
    _notify();
  }

  Future<void> _save(AttendanceEntry entry) async {
    final updated =
        _entries!
            .where(
              (previous) => previous.sessionId != entry.sessionId,
            )
            .toList()
          ..add(entry);
    await _store.save(_student.id, updated);
    _entries = updated;
    _storageProblem = false;
    _notify();
  }

  void _setStorageProblem(bool value) {
    if (_storageProblem == value) return;
    _storageProblem = value;
    _notify();
  }

  void _notify() {
    if (!_closed) notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    _timer?.cancel();
    unawaited(_networkSubscription?.cancel());
    super.dispose();
  }
}
