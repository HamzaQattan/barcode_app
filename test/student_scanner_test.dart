import 'package:barcode_app_mywork/models/qr_data.dart';
import 'package:barcode_app_mywork/models/user.dart';
import 'package:barcode_app_mywork/services/attendance_sync.dart';
import 'package:barcode_app_mywork/services/mock_attendance_api.dart';
import 'package:barcode_app_mywork/screens/student/student_scanner_screen.dart';
import 'package:barcode_app_mywork/services/read_attendance_qr.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_attendance_store.dart';

void main() {
  final expiry = DateTime.utc(2026, 12, 2, 10, 15);
  final payload = QrData(
    sessionId: 7,
    token: 'test-token',
    expiresAt: expiry,
  ).encode();

  test('reading preserves session, token, and UTC scan time', () {
    final scannedAt = expiry.subtract(const Duration(seconds: 1));
    final result = readAttendanceQr(payload, scannedAt) as ScanRead;
    expect(result.submission.sessionId, 7);
    expect(result.submission.token, 'test-token');
    expect(result.submission.scannedAt, scannedAt);
    expect(result.submission.scannedAt.isUtc, isTrue);
  });

  test('non-attendance and expired codes have different results', () {
    final foreign = readAttendanceQr('https://example.com', expiry);
    expect((foreign as ScanRejected).issue, ScanIssue.invalidCode);
    final expired = readAttendanceQr(payload, expiry);
    expect((expired as ScanRejected).issue, ScanIssue.expiredCode);
  });

  testWidgets('a scan shows one result and hangs up the camera preview', (
    tester,
  ) async {
    late ValueChanged<String> emit;
    final now = expiry.subtract(const Duration(minutes: 2));
    final sync = AttendanceSync(
      student: const User(id: 'test-student', role: UserRole.student),
      api: MockAttendanceApi(),
      store: MemoryAttendanceStore(),
      hasNetwork: () async => false,
      networkChanges: const Stream.empty(),
      readLocation: () async => null,
    );
    addTearDown(sync.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: StudentScannerScreen(
          sync: sync,
          clock: () => now,
          cameraBuilder: (onRead) {
            emit = onRead;
            return const Text('Camera test preview');
          },
        ),
      ),
    );
    expect(find.text('Camera test preview'), findsOneWidget);

    emit('unexpected QR');
    emit(payload);
    await tester.pump();
    expect(find.text('Camera test preview'), findsNothing);
    expect(find.text('الرمز غير صالح'), findsOneWidget);

    await tester.tap(find.text('إعادة المسح'));
    await tester.pump();
    expect(find.text('Camera test preview'), findsOneWidget);

    emit(payload);
    await tester.pump();
    expect(find.text('Camera test preview'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('بانتظار الإرسال'), findsOneWidget);
  });
}
