import 'package:barcode_app_mywork/screens/auth/teacher_login_screen.dart';
import 'package:barcode_app_mywork/widgets/glass_auth_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('password strength criteria checks lowercase, uppercase, digit and length >= 8', () {
    expect(countPasswordStrengthCriteria(''), 0);
    expect(countPasswordStrengthCriteria('abc'), 1); // lower
    expect(countPasswordStrengthCriteria('abcD'), 2); // lower + upper
    expect(countPasswordStrengthCriteria('abcD1'), 3); // lower + upper + digit
    expect(countPasswordStrengthCriteria('abcdefgh'), 2); // lower + len>=8
    expect(countPasswordStrengthCriteria('Abcd1234'), 4); // all 4 rules
    expect(countPasswordStrengthCriteria('Teacher#1234'), 4); // all 4 rules
  });

  testWidgets('glass login fills all 4 meter bars and flips to welcome card on sign-in', (
    tester,
  ) async {
    var signedIn = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => TeacherLoginScreen(
                        demo: true,
                        onSignIn: ({required email, required password}) async {
                          signedIn = true;
                        },
                        onRegister: ({
                          required fullName,
                          required email,
                          required password,
                          required username,
                          required enrollmentCode,
                        }) async {},
                      ),
                    ),
                  );
                },
                child: const Text('افتح الدخول'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('افتح الدخول'));
    await tester.pumpAndSettle();

    final fields = find.byType(EditableText);
    await tester.enterText(fields.at(0), 'teacher');
    await tester.enterText(fields.at(1), 'Abc1');
    await tester.pump();
    expect(find.byKey(const ValueKey('glass-pw-bar-2-on')), findsOneWidget);
    expect(find.byKey(const ValueKey('glass-pw-bar-3-off')), findsOneWidget);

    await tester.enterText(fields.at(1), 'Abcd1234');
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      expect(find.byKey(ValueKey('glass-pw-bar-$i-full')), findsOneWidget);
    }

    await tester.tap(find.text('تسجيل الدخول'));
    await tester.pump();
    // Advance mid-way through the 3D flip celebration so the welcome back face is visible.
    await tester.pump(const Duration(milliseconds: 1100));
    expect(signedIn, isTrue);
    expect(find.text('الانتقال الآن'), findsOneWidget);

    // Finish the animation and verify navigation pops cleanly back to root.
    await tester.pumpAndSettle();
    expect(find.text('افتح الدخول'), findsOneWidget);
  });
}
