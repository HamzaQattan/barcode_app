class AttendanceSubmission {
  const AttendanceSubmission({
    required this.sessionId,
    required this.token,
    required this.scannedAt,
    this.qrExpiresAt,
  });

  final int sessionId;
  final String token;
  final DateTime scannedAt;
  final DateTime? qrExpiresAt;

  bool get appearsExpired {
    final expiry = qrExpiresAt;
    return expiry != null && !scannedAt.isBefore(expiry);
  }
}
