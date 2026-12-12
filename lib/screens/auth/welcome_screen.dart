import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/auth_controller.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_chrome.dart';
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
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        appBar: barcodeAppBar(
          automaticallyImplyLeading: false,
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFF154B5D)
              : AppTheme.petrol,
          foregroundColor: Colors.white,
        ),
        body: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Full-bleed architectural petrol hero stage seamlessly joining the AppBar
              Container(
                decoration: BoxDecoration(
                  gradient: petrolHeroGradient(context),
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(32),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: QrArchitecturalPatternPainter(
                          color: Colors.white.withValues(alpha: 0.11),
                          isRtl: isRtl,
                        ),
                      ),
                    ),
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 16, 24, 34),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: Colors.white.withValues(
                                      alpha: 0.2,
                                    ),
                                  ),
                                ),
                                child: const SizedBox(
                                  width: 54,
                                  height: 54,
                                  child: Icon(
                                    Icons.qr_code_2_rounded,
                                    size: 30,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 18),
                              Text(
                                'مكافح الغائبين',
                                style: theme.textTheme.headlineMedium?.copyWith(
                                  fontSize: 30,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  height: 1.15,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'تسجيل حضور المحاضرات',
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.86),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'اختر صفتك للمتابعة',
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 14),
                          _RoleEntryCard(
                            title: 'أنا مدرس',
                            description: 'إنشاء المحاضرات وإدارة جداول الحضور',
                            icon: Icons.school_outlined,
                            iconBackground: colors.primaryContainer,
                            iconForeground: colors.onPrimaryContainer,
                            onTap: () => _open(
                              context,
                              TeacherLoginScreen(
                                onSignIn: auth.signIn,
                                onRegister: auth.registerTeacher,
                                demo: auth.isDemo,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          _RoleEntryCard(
                            title: 'أنا طالب',
                            description: 'مسح رمز المحاضرة ومتابعة سجل حضورك',
                            icon: Icons.person_outline,
                            iconBackground: colors.secondaryContainer,
                            iconForeground: colors.onSecondaryContainer,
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
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleEntryCard extends StatelessWidget {
  const _RoleEntryCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.iconBackground,
    required this.iconForeground,
    required this.onTap,
  });

  final String title;
  final String description;
  final IconData icon;
  final Color iconBackground;
  final Color iconForeground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
          child: Row(
            children: [
              AppIconTile(
                size: 50,
                radius: 14,
                backgroundColor: iconBackground,
                foregroundColor: iconForeground,
                icon: Icon(icon, size: 24),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_left_rounded,
                color: colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
