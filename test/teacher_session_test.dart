import 'package:barcode_app_mywork/main.dart';
import 'package:barcode_app_mywork/services/api_exception.dart';
import 'package:barcode_app_mywork/services/auth_controller.dart';
import 'package:barcode_app_mywork/services/mock_attendance_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('registration, failed login, session restore and sign-out', () async {
    final api = MockAttendanceApi();
    final controller = AuthController(api);
    final registered = await api.registerTeacher(
      fullName: 'Test Teacher',
      email: 'Teacher@example.com',
      username: 'test_teacher',
      enrollmentCode: 'DEMO-COURSE-01',
      password: 'example123',
    );
    await expectLater(
      api.registerTeacher(
        fullName: 'Another Teacher',
        email: 'teacher@example.com',
        username: 'other_teacher',
        enrollmentCode: 'DEMO-COURSE-01',
        password: 'example123',
      ),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'emailTaken')),
    );
    await expectLater(
      controller.signIn(email: 'teacher@example.com', password: 'wrong'),
      throwsA(
        isA<ApiException>().having(
          (e) => e.code,
          'code',
          'invalidCredentials',
        ),
      ),
    );
    expect(controller.user, isNull);

    await controller.signIn(
      email: 'teacher@example.com',
      password: 'example123',
    );
    final restarted = AuthController(MockAttendanceApi());
    await restarted.restore();
    expect(restarted.user?.id, registered.user.id);

    await restarted.signOut();
    await controller.restore();
    expect(controller.user, isNull);
    controller.dispose();
    restarted.dispose();
  });

  testWidgets(
    'teacher enters immediately after registration and can sign out',
    (tester) async {
      await tester.pumpWidget(MyApp(api: MockAttendanceApi()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('أنا مدرس'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إنشاء حساب مدرس'));
      await tester.pumpAndSettle();

      final fields = find.byType(EditableText);
      await tester.enterText(fields.at(0), 'مدرّس تجريبي');
      await tester.enterText(fields.at(1), 'screen@example.com');
      await tester.enterText(fields.at(2), 'screen_teacher');
      await tester.enterText(fields.at(3), 'example123');
      expect(find.text('رمز التجربة 1215225'), findsOneWidget);
      await tester.enterText(fields.at(4), '1215225');
      await tester.ensureVisible(find.text('إنشاء الحساب'));
      await tester.tap(find.text('إنشاء الحساب'));
      await tester.pumpAndSettle();

      expect(find.text('تسجيل الدخول'), findsNothing);
      expect(find.text('تقانات انترنت'), findsOneWidget);
      expect(find.text('تسجيل الخروج'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(MyApp(api: MockAttendanceApi()));
      await tester.pumpAndSettle();
      expect(find.text('تسجيل الخروج'), findsOneWidget);

      await tester.tap(find.text('تسجيل الخروج'));
      await tester.pumpAndSettle();
      expect(find.text('أنا مدرس'), findsOneWidget);
      expect(find.text('تسجيل الخروج'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
