import '../models/attendance_submission.dart';
import '../models/qr_data.dart';

sealed class ScanResult {
  const ScanResult();
}

class ScanRead extends ScanResult {
  const ScanRead(this.submission);

  final AttendanceSubmission submission;
}

enum ScanIssue { invalidCode, expiredCode }

class ScanRejected extends ScanResult {
  const ScanRejected(this.issue);

  final ScanIssue issue;
}

ScanResult readAttendanceQr(
  String raw,
  DateTime scannedAt, {
  bool checkExpiry = true,
}) {
  final qr = QrData.tryParse(raw);
  if (qr == null) return const ScanRejected(ScanIssue.invalidCode);
  if (checkExpiry && qr.isExpiredAt(scannedAt)) {
    return const ScanRejected(ScanIssue.expiredCode);
  }

  return ScanRead(
    AttendanceSubmission(
      sessionId: qr.sessionId,
      token: qr.token,
      scannedAt: scannedAt.toUtc(),
      qrExpiresAt: qr.expiresAt,
    ),
  );
}
