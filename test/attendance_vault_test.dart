import 'dart:convert';
import 'dart:io';

import 'package:barcode_app_mywork/services/attendance_file_vault.dart';
import 'package:barcode_app_mywork/services/attendance_store.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;
  late AttendanceFileVault vault;
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    directory = await Directory.systemTemp.createTemp('attendance-vault-test-');
    vault = AttendanceFileVault(() async => directory);
  });
  tearDown(() => directory.delete(recursive: true));

  test(
    'all old accounts and interrupted old writes migrate before login',
    () async {
      const host = 'https://campus.test';
      final encodedHost = base64UrlEncode(utf8.encode(host));
      final legacy = await Directory(
        '${directory.path}/attendance/$encodedHost',
      ).create(recursive: true);
      final id = File('${legacy.path}/installation-id.tmp');
      await id.writeAsString('old-installation');
      final demoId = File('${legacy.parent.path}/installation-id');
      await demoId.writeAsString('demo-installation');
      final name = 'student-${base64UrlEncode(utf8.encode('student1'))}.json';
      final queue = File('${legacy.path}/$name');
      final leftover = File('${queue.path}.tmp');
      await queue.writeAsString('[{"sessionId":5,"status":"confirmed"}]');
      await leftover.writeAsString('uncommitted');
      await Future.wait([vault.open(), vault.open()]);
      expect(await legacy.list().isEmpty, isTrue);
      expect(await demoId.exists(), isFalse);
      final server = FileAttendanceStore(vault, namespace: host);
      expect(await server.deviceId(), 'old-installation');
      expect((await server.load('student1')).single.sessionId, 5);
      expect(await FileAttendanceStore(vault).deviceId(), 'demo-installation');
      // Later updates use sealed records exclusively.
      await queue.writeAsString('[{"sessionId":6,"status":"confirmed"}]');
      final reopened = AttendanceFileVault(() async => directory);
      expect(
        (await FileAttendanceStore(reopened, namespace: host).load('student1'))
            .single
            .sessionId,
        5,
      );
    },
  );

  test(
    'saved records hide contents and authenticate the account and server',
    () async {
      const first = 'host-one/student';
      const second = 'host-two/student';
      const third = 'host-one/another-student';
      const content = 'private-lecture-record-with-location';
      final folder = Directory('${directory.path}/attendance-v2');
      await vault.write(first, content);
      final original = (await folder.list().toList()).whereType<File>().single;
      final bytes = await original.readAsBytes();
      expect(latin1.decode(bytes), isNot(contains(content)));
      for (final other in [second, third]) {
        final before = (await folder.list().toList())
            .map((f) => f.path)
            .toSet();
        await vault.write(other, content);
        final file = (await folder.list().toList())
            .whereType<File>()
            .singleWhere((f) => !before.contains(f.path));
        await file.writeAsBytes(bytes);
        await expectLater(
          vault.read(other),
          throwsA(isA<SecretBoxAuthenticationError>()),
        );
      }
      await original.writeAsBytes([
        ...bytes.take(bytes.length - 1),
        bytes.last ^ 1,
      ]);
      await expectLater(
        vault.read(first),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );
    },
  );

  test('missing key never replaces existing encrypted attendance', () async {
    await vault.write('account', 'pending');
    FlutterSecureStorage.setMockInitialValues({});
    final reopened = AttendanceFileVault(() async => directory);
    await expectLater(reopened.write('account', 'new'), throwsStateError);
    expect(await vault.read('account'), 'pending');
  });
}
