import 'dart:convert';

import 'package:barcode_app_mywork/main.dart';
import 'package:barcode_app_mywork/models/user.dart';
import 'package:barcode_app_mywork/services/api_exception.dart';
import 'package:barcode_app_mywork/services/auth_controller.dart';
import 'package:barcode_app_mywork/services/mock_attendance_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

Matcher apiError(String code) => throwsA(
  isA<ApiException>().having((error) => error.code, 'code', code),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'student identity is read-only across profile updates and restoration',
    () async {
      final api = MockAttendanceApi();
      final initial = await api.registerStudent(
        universityNumber: '20260005',
        password: 'example123',
        deviceId: 'installation-demo',
      );
      final auth = AuthController(
        api,
        readDeviceId: () async => 'installation-demo',
      );
      addTearDown(auth.dispose);
      await auth.signInStudent(
        username: '20260005',
        password: 'example123',
      );
      expect(auth.canEditFullName, isFalse);
      await expectLater(
        auth.updateFullName('آية حسين'),
        apiError('officialNameReadOnly'),
      );
      await expectLater(
        api.updateProfile(user: initial.user, fullName: 'آية حسين'),
        apiError('officialNameReadOnly'),
      );

      final restored = AuthController(api);
      addTearDown(restored.dispose);
      await restored.restore();
      final user = restored.user!;
      expect(user.id, initial.user.id);
      expect(user.role, UserRole.student);
      expect(user.fullName, 'آية حسن');
      expect(user.universityNumber, '20260005');
      expect(user.studyYear, '2');
      expect(user.groupNumber, '3');
      expect(user.studentStatus, 'Carryover');

      await expectLater(
        auth.changePassword(
          currentPassword: 'wrong',
          newPassword: 'newExample123',
        ),
        apiError('incorrectCurrentPassword'),
      );
      await auth.changePassword(
        currentPassword: 'example123',
        newPassword: ' newExample123 ',
      );
      await auth.signOut();
      await expectLater(
        auth.signInStudent(username: '20260005', password: 'example123'),
        apiError('invalidCredentials'),
      );
      await auth.signInStudent(
        username: '20260005',
        password: ' newExample123 ',
      );
      expect(auth.user?.id, initial.user.id);
      expect(auth.user?.fullName, 'آية حسن');
    },
  );

  test(
    'password updates require the current password and preserve whitespace',
    () async {
      final api = MockAttendanceApi();
      final result = await api.registerTeacher(
        fullName: 'حسن علي',
        email: 'teacher@example.com',
        username: 'test_teacher',
        enrollmentCode: 'DEMO-COURSE-01',
        password: 'example123',
      );
      expect(result.user.fullName, 'حسن علي');
      expect(result.user.subjectName, 'تقانات انترنت');

      Future<void> change(String current, String next) =>
          api.updateTeacherCredentials(
            teacher: result.user,
            currentPassword: current,
            enrollmentCode: 'DEMO-COURSE-01',
            newPassword: next,
          );
      await expectLater(
        api.updateTeacherCredentials(
          teacher: result.user,
          currentPassword: 'example123',
          enrollmentCode: 'DEMO-COURSE-02',
          newUsername: 'other_teacher',
        ),
        apiError('invalidEnrollmentCode'),
      );
      await expectLater(
        change('wrong', 'newExample123'),
        apiError('incorrectCurrentPassword'),
      );
      await expectLater(
        change('example123', '        '),
        apiError('invalidNewPassword'),
      );
      await expectLater(
        change('example123', 'example123'),
        apiError('unchangedPassword'),
      );
      await change('example123', ' newExample123 ');
      await expectLater(
        api.loginTeacher(email: 'teacher@example.com', password: 'example123'),
        apiError('invalidCredentials'),
      );
      final signedIn = await api.loginTeacher(
        email: 'test_teacher',
        password: ' newExample123 ',
      );
      expect(signedIn.user.id, result.user.id);
    },
  );

  testWidgets(
    'teacher profile edits name and password and retains the dark theme',
    (tester) async {
      final api = MockAttendanceApi();
      final authResult = await api.registerTeacher(
        fullName: 'مريم حسن',
        email: 'profile-test@example.com',
        username: 'profile_teacher',
        enrollmentCode: 'DEMO-COURSE-01',
        password: 'example123',
      );
      SharedPreferences.setMockInitialValues({
        'demo_teacher_session': jsonEncode(authResult.user.toJson()),
      });

      await tester.pumpWidget(MyApp(api: api));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('الملف الشخصي'));
      await tester.pumpAndSettle();

      final fields = find.byType(EditableText);
      expect(fields, findsNothing);
      expect(find.text('مريم حسن'), findsOneWidget);
      await tester.ensureVisible(find.text('تعديل الملف الشخصي'));
      await tester.tap(find.text('تعديل الملف الشخصي'));
      await tester.pumpAndSettle();
      await tester.enterText(fields.first, 'مريم علي');
      await tester.tap(find.text('حفظ الاسم'));
      await tester.pumpAndSettle();
      expect(find.text('تم حفظ الاسم.'), findsOneWidget);

      await tester.ensureVisible(find.text('تغيير بيانات الدخول'));
      await tester.tap(find.text('تغيير بيانات الدخول'));
      await tester.pumpAndSettle();
      await tester.enterText(fields.at(0), 'wrong-current');
      await tester.enterText(fields.at(1), 'DEMO-COURSE-01');
      await tester.enterText(fields.at(2), 'new_teacher');
      await tester.enterText(fields.at(3), 'newExample123');
      await tester.enterText(fields.at(4), 'notMatching');
      await tester.ensureVisible(find.text('حفظ بيانات الدخول'));
      await tester.tap(find.text('حفظ بيانات الدخول'));
      await tester.pumpAndSettle();
      expect(find.text('كلمتا المرور غير متطابقتين.'), findsOneWidget);

      await tester.enterText(fields.at(4), 'newExample123');
      await tester.ensureVisible(find.text('حفظ بيانات الدخول'));
      await tester.tap(find.text('حفظ بيانات الدخول'));
      await tester.pumpAndSettle();
      expect(find.text('كلمة المرور الحالية غير صحيحة.'), findsOneWidget);

      await tester.enterText(fields.at(0), 'example123');
      await tester.ensureVisible(find.text('حفظ بيانات الدخول'));
      await tester.tap(find.text('حفظ بيانات الدخول'));
      await tester.pumpAndSettle();
      expect(find.text('تم حفظ بيانات الدخول.'), findsOneWidget);

      expect(find.text('new_teacher'), findsOneWidget);
      expect(find.text('تقانات انترنت'), findsOneWidget);
      await tester.ensureVisible(find.text('المظهر'));
      await tester.tap(find.text('المظهر'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text('داكن'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.system,
      );
      await tester.tap(find.text('حفظ الاختيار'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(MyApp(api: api));
      await tester.pumpAndSettle();
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );

      await tester.tap(find.byTooltip('الملف الشخصي'));
      await tester.pumpAndSettle();
      expect(fields, findsNothing);
      expect(find.text('مريم علي'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
