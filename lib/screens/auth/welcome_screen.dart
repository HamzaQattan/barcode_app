import 'package:flutter/material.dart';

import '../../services/auth_controller.dart';
import '../../theme/app_theme.dart';
import 'student_login_screen.dart';
import 'teacher_login_screen.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.auth});

  final AuthController auth;

  void _open(BuildContext context, Widget screen) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => screen),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('الترحيب')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: AppTheme.contentPadding,
          children: [
            Card(
              margin: EdgeInsets.zero,
              color: colors.primary,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.qr_code_2, size: 36, color: colors.onPrimary),
                    const SizedBox(height: 16),
                    Text(
                      'مكافح الغائبين',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: colors.onPrimary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'تسجيل حضور المحاضرات',
                      style: TextStyle(color: colors.onPrimary),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.school_outlined),
                    title: const Text('أنا مدرس'),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => _open(
                      context,
                      TeacherLoginScreen(
                        onSignIn: auth.signIn,
                        onRegister: auth.registerTeacher,
                        demo: auth.isDemo,
                      ),
                    ),
                  ),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: const Text('أنا طالب'),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => _open(
                      context,
                      StudentLoginScreen(
                        onSignIn: auth.signInStudent,
                        onRegister: auth.canRegisterStudents
                            ? auth.registerStudent
                            : null,
                        demo: auth.isDemo,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
