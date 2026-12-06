import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// One vault per installation, shared by every account and server.
class AttendanceFileVault {
  AttendanceFileVault(this._directory);

  final Future<Directory> Function() _directory;
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
  );
  static const _keyName = 'attendance_file_key_v1';
  static const _migration = 'attendance_plaintext_import_v1';
  final _cipher = AesGcm.with256bits();
  Future<SecretKey>? _opening;

  Future<SecretKey> open() async {
    final opening = _opening ??= _initialize();
    try {
      return await opening;
    } catch (_) {
      if (identical(_opening, opening)) _opening = null;
      rethrow;
    }
  }

  Future<SecretKey> _initialize() async {
    final directory = await _directory();
    final sealedDirectory = Directory('${directory.path}/attendance-v2');
    var encoded = await _storage.read(key: _keyName);
    if (encoded == null) {
      if (await sealedDirectory.exists() &&
          !await sealedDirectory.list().isEmpty) {
        throw StateError('Attendance encryption key unavailable');
      }
      final generated = await _cipher.newSecretKey();
      encoded = base64Encode(await generated.extractBytes());
      await _storage.write(key: _keyName, value: encoded);
    }
    final key = SecretKey(base64Decode(encoded));
    if (await _storage.read(key: _migration) != 'done') {
      final legacy = Directory('${directory.path}/attendance');
      if (await legacy.exists()) {
        await _importDirectory(legacy, '', key);
      }
      await _storage.write(key: _migration, value: 'done');
    }
    return key;
  }

  // Old filenames contain only base64url identifiers. Never follow links.
  Future<void> _importDirectory(
    Directory directory,
    String scope,
    SecretKey key,
  ) async {
    final files = <String>{};
    await for (final entity in directory.list(followLinks: false)) {
      final name = entity.uri.pathSegments
          .where((part) => part.isNotEmpty)
          .last;
      if (scope.isEmpty &&
          entity is Directory &&
          RegExp(r'^[A-Za-z0-9_-]+=*$').hasMatch(name)) {
        await _importDirectory(entity, name, key);
      } else if (entity is File) {
        final base = name.endsWith('.tmp')
            ? name.substring(0, name.length - 4)
            : name;
        if (base == 'installation-id' ||
            RegExp(r'^student-[A-Za-z0-9_-]+=*\.json$').hasMatch(base)) {
          files.add(base);
        }
      }
    }

    for (final name in files) {
      final source = File('${directory.path}/$name');
      final temp = File('${source.path}.tmp');
      final context = '$scope/$name';
      final target = await _file(context);
      if (await target.exists()) {
        // A previous import may have stopped between the rename and cleanup.
        await _decrypt(target, context, key);
      } else {
        final committed = await source.exists() ? source : temp;
        await _encrypt(target, context, await committed.readAsBytes(), key);
      }
      if (await source.exists()) await source.delete();
      if (await temp.exists()) await temp.delete();
    }
  }

  Future<File> _file(String context) async {
    final root = await _directory();
    final folder = Directory('${root.path}/attendance-v2');
    await folder.create(recursive: true);
    final hash = await Sha256().hash(utf8.encode(context));
    return File('${folder.path}/${base64UrlEncode(hash.bytes)}.enc');
  }

  Future<List<int>> _decrypt(File file, String context, SecretKey key) async {
    final box = SecretBox.fromConcatenation(
      await file.readAsBytes(),
      nonceLength: _cipher.nonceLength,
      macLength: _cipher.macAlgorithm.macLength,
    );
    return _cipher.decrypt(box, secretKey: key, aad: utf8.encode(context));
  }

  Future<void> _encrypt(
    File file,
    String context,
    List<int> bytes,
    SecretKey key,
  ) async {
    final box = await _cipher.encrypt(
      bytes,
      secretKey: key,
      aad: utf8.encode(context),
    );
    final temp = File('${file.path}.tmp');
    await temp.writeAsBytes(box.concatenation(), flush: true);
    await temp.rename(file.path);
  }

  Future<String?> read(String context) async {
    final key = await open();
    final file = await _file(context);
    return await file.exists()
        ? utf8.decode(await _decrypt(file, context, key))
        : null;
  }

  Future<void> write(String context, String value) async {
    final key = await open();
    await _encrypt(await _file(context), context, utf8.encode(value), key);
  }
}
