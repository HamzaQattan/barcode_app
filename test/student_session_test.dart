import 'package:barcode_app_mywork/main.dart';
import 'package:barcode_app_mywork/models/auth_result.dart';
import 'package:barcode_app_mywork/models/user.dart';
import 'package:barcode_app_mywork/services/api_exception.dart';
import 'package:barcode_app_mywork/services/mock_attendance_api.dart';
import 'package:barcode_app_mywork/services/attendance_sync.dart';
import 'package:barcode_app_mywork/services/secure_session_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/memory_attendance_store.dart';

Matcher failureCode(String code) => throwsA(
  isA<ApiException>().having((error) => error.code, 'code', code),
);

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('demo registration takes identity from the roster and binds the installation', () async {
    final api = MockAttendanceApi();
    Future<User> register(
      String number, {
      String device = 'first-install',
    }) async => (await api.registerStudent(
      universityNumber: number,
      password: 'student123',
      deviceId: device,
    )).user;

    await expectLater(
      register('99999999'),
      failureCode('studentRegistrationRejected'),
    );
    final user = await register(' ٢٠٢٦٠٠٠١ ');
    expect(user.role, UserRole.student);
    expect(user.fullName, 'ضوء القمر');
    expect(user.universityNumber, '20260001');
    expect(user.studyYear, '2');
    expect(user.groupNumber, '2');

    await expectLater(
      register('20260001', device: 'second-install'),
      failureCode('studentRegistrationRejected'),
    );
    Future<User> login(String device, {String password = 'student123'}) async =>
        (await api.loginStudent(
          username: '20260001',
          password: password,
          deviceId: device,
        )).user;
    await expectLater(
      login('second-install', password: 'wrong'),
      failureCode('invalidCredentials'),
    );
    await expectLater(
      login('second-install'),
      failureCode('studentDeviceMismatch'),
    );
    expect((await login('first-install')).id, user.id);
  });

  test('a previously saved teacher remains a teacher', () {
    final user = User.fromJson({
      'id': 'teacher-1',
      'email': 'teacher@example.com',
    });
    expect(user.role, UserRole.teacher);
    expect(user.email, 'teacher@example.com');
  });

  testWidgets(
    'student registers from the roster, views identity and changes password',
    (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = MockAttendanceApi();
      final store = MemoryAttendanceStore();
      MyApp app() => MyApp(
        api: api,
        readDeviceId: store.deviceId,
        createAttendanceSync: (user) => AttendanceSync(
          student: user,
          api: api,
          store: store,
          hasNetwork: () async => false,
          networkChanges: const Stream.empty(),
          readLocation: () async => null,
        ),
      );
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.text('أنا طالب'));
      await tester.pumpAndSettle();
      expect(find.text('الرقم الجامعي أو اسم المستخدم'), findsOneWidget);
      await tester.tap(find.text('إنشاء حساب طالب تجريبي'));
      await tester.pumpAndSettle();

      final fields = find.byType(EditableText);
      expect(fields, findsNWidgets(2));
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      await tester.enterText(fields.at(0), '20260001');
      await tester.enterText(fields.at(1), 'student123');
      await tester.ensureVisible(find.text('إنشاء الحساب'));
      await tester.tap(find.text('إنشاء الحساب'));
      await tester.pumpAndSettle();
      expect(find.text('تسجيل الدخول'), findsNothing);
      expect(find.text('ضوء القمر'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      const vault = SecureSessionStore();
      final saved = (await vault.read('demo'))!;
      await vault.write(
        'demo',
        AuthResult(
          token: saved.token,
          user: saved.user.withFullName('رنا علي'),
        ),
      );
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.text('ضوء القمر'), findsOneWidget);

      await tester.tap(find.byTooltip('الملف الشخصي'));
      await tester.pumpAndSettle();
      expect(find.text('الرقم الجامعي'), findsNothing);
      expect(find.text('20260001'), findsNothing);
      expect(find.text('ضوء القمر'), findsOneWidget);
      expect(find.textContaining('الفئة 2'), findsOneWidget);
      expect(find.text('تعديل الملف الشخصي'), findsNothing);
      expect(fields, findsNothing);

      await tester.tap(find.text('تغيير كلمة المرور'));
      await tester.pumpAndSettle();
      expect(fields, findsNWidgets(3));
      final save = find.text('حفظ كلمة المرور');
      expect(tester.getBottomLeft(save).dy, greaterThan(600));
      await tester.enterText(fields.at(1), 'newStudent123');
      await tester.enterText(fields.at(2), 'newStudent123');
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('حقل كلمة المرور مطلوب'), findsOneWidget);
      await tester.enterText(fields.at(0), 'student123');
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('تم حفظ كلمة المرور.'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تسجيل الخروج'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('أنا طالب'));
      await tester.pumpAndSettle();
      await tester.enterText(fields.at(0), '٢٠٢٦٠٠٠١');
      await tester.enterText(fields.at(1), 'newStudent123');
      await tester.tap(find.text('تسجيل الدخول'));
      await tester.pumpAndSettle();
      expect(find.text('ضوء القمر'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
