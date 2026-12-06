import 'qr_data.dart';

enum LectureKind {
  practical('عملي'),
  theoretical('نظري');

  const LectureKind(this.label);

  final String label;
}

class LectureSession {
  LectureSession({
    required this.id,
    required this.studyYear,
    required Iterable<String> groups,
    required this.weekNumber,
    required this.kind,
    required this.lectureNumber,
    required this.createdAt,
    required this.qr,
    this.endedAt,
    this.endPendingSync = false,
    this.fromOfflineCache = false,
  }) : groups = List.unmodifiable(groups);

  final int id;
  final String studyYear;
  final List<String> groups;
  final int weekNumber;
  final LectureKind kind;
  final int lectureNumber;
  final DateTime createdAt;
  final QrData qr;
  final DateTime? endedAt;
  final bool endPendingSync;
  final bool fromOfflineCache;

  bool get isEnded => endedAt != null;

  bool canRenewAt(DateTime now) =>
      !fromOfflineCache && !isEnded && qr.isExpiredAt(now);

  String get title =>
      'الأسبوع $weekNumber · ${kind.label} · المحاضرة $lectureNumber';

  LectureSession withQr(QrData qr) => isEnded ? this : _copy(qr: qr);

  LectureSession withEnd(DateTime endedAt, {bool pendingSync = false}) =>
      _copy(endedAt: endedAt, endPendingSync: pendingSync);

  LectureSession asOfflineCache() => _copy(fromOfflineCache: true);

  LectureSession _copy({
    QrData? qr,
    DateTime? endedAt,
    bool? endPendingSync,
    bool? fromOfflineCache,
  }) => LectureSession(
    id: id,
    studyYear: studyYear,
    groups: groups,
    weekNumber: weekNumber,
    kind: kind,
    lectureNumber: lectureNumber,
    createdAt: createdAt,
    qr: qr ?? this.qr,
    endedAt: endedAt ?? this.endedAt,
    endPendingSync: endPendingSync ?? this.endPendingSync,
    fromOfflineCache: fromOfflineCache ?? this.fromOfflineCache,
  );
}
