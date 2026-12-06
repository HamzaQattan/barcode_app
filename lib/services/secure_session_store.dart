import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/auth_result.dart';

abstract interface class SessionVault {
  Future<AuthResult?> read(String namespace);
  Future<void> write(String namespace, AuthResult session);
  Future<void> clear(String namespace);
}

class SecureSessionStore implements SessionVault {
  const SecureSessionStore();

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
  );

  @override
  Future<AuthResult?> read(String namespace) async {
    final raw = await _storage.read(key: _key(namespace));
    if (raw == null) return null;
    final map = jsonDecode(raw) as Map<String, dynamic>;
    if (map['user'] is! Map || map['user']['role'] == null) {
      throw const FormatException('Missing account role');
    }
    final session = AuthResult.fromJson(map);
    if (session.token.trim().isEmpty) {
      throw const FormatException('Empty session');
    }
    return session;
  }

  @override
  Future<void> write(String namespace, AuthResult session) => _storage.write(
    key: _key(namespace),
    value: jsonEncode({'token': session.token, 'user': session.user.toJson()}),
  );

  @override
  Future<void> clear(String namespace) => _storage.delete(key: _key(namespace));

  String _key(String namespace) =>
      'api_session_${base64UrlEncode(utf8.encode(namespace))}';
}
