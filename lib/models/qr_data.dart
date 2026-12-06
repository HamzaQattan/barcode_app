import 'dart:convert';

class QrData {
  const QrData({
    required this.sessionId,
    required this.token,
    required this.expiresAt,
  });

  final int sessionId;
  final String token;
  final DateTime expiresAt;

  bool isExpiredAt(DateTime time) => !time.isBefore(expiresAt);

  String encode() => jsonEncode({
    's': sessionId,
    't': token,
    'e': expiresAt.millisecondsSinceEpoch ~/ 1000,
  });

  static QrData? tryParse(String raw) {
    if (raw.length > 4096) return null;
    try {
      final data = jsonDecode(raw);
      if (data is! Map<String, dynamic>) return null;

      final id = data['s'];
      final token = data['t'];
      final expiry = data['e'];
      if (id is! int ||
          id <= 0 ||
          token is! String ||
          token.trim().isEmpty ||
          token.length > 2048 ||
          expiry is! int ||
          expiry <= 0 ||
          expiry > 8640000000000) {
        return null;
      }

      return QrData(
        sessionId: id,
        token: token,
        expiresAt: DateTime.fromMillisecondsSinceEpoch(
          expiry * 1000,
          isUtc: true,
        ),
      );
    } on FormatException {
      return null;
    }
  }
}
