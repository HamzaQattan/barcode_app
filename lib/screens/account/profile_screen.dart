import 'package:flutter/material.dart';

import '../../models/student_options.dart';
import '../../models/user.dart';
import '../../services/auth_controller.dart';
import '../../theme/app_theme.dart';
import '../../theme/theme_controller.dart';
import '../../widgets/app_chrome.dart';
import 'change_password_screen.dart';
import 'edit_profile_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.auth, required this.theme});

  final AuthController auth;
  final ThemeController theme;

  Future<void> _openEdit(BuildContext context, User user) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (context) => EditProfileScreen(auth: auth, user: user),
      ),
    );
    if (context.mounted && saved == true) {
      _showMessage(context, 'تم حفظ الاسم.');
    }
  }

  Future<void> _openPassword(BuildContext context, bool isStudent) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (context) => ChangePasswordScreen(auth: auth),
      ),
    );
    if (context.mounted && changed == true) {
      _showMessage(
        context,
        isStudent ? 'تم حفظ كلمة المرور.' : 'تم حفظ بيانات الدخول.',
      );
    }
  }

  Future<void> _chooseTheme(BuildContext context) async {
    var selection = theme.mode;
    final picked = await showDialog<ThemeMode>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('المظهر'),
          scrollable: true,
          content: RadioGroup<ThemeMode>(
            groupValue: selection,
            onChanged: (mode) {
              if (mode != null) setState(() => selection = mode);
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final mode in ThemeMode.values)
                  RadioListTile(
                    contentPadding: EdgeInsets.zero,
                    value: mode,
                    title: Text(_themeLabel(mode)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(selection),
              child: const Text('حفظ الاختيار'),
            ),
          ],
        ),
      ),
    );
    if (picked == null || !context.mounted) return;
    try {
      await theme.setMode(picked);
    } catch (_) {
      if (context.mounted) {
        _showMessage(context, 'تعذّر حفظ اختيار المظهر. حاول مرة أخرى.');
      }
    }
  }

  String _themeLabel(ThemeMode mode) => switch (mode) {
    ThemeMode.system => 'حسب إعداد الجهاز',
    ThemeMode.light => 'فاتح',
    ThemeMode.dark => 'داكن',
  };

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: auth,
      builder: (context, child) {
        final user = auth.user;
        final isStudent = user?.role == UserRole.student;
        final headerTitle = switch (user?.role) {
          UserRole.student => 'ملف الطالب',
          UserRole.teacher => 'ملف المدرّس',
          null => 'الملف الشخصي',
        };
        return Scaffold(
          appBar: barcodeAppBar(),
          body: SafeArea(
            top: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppScreenHeader(title: headerTitle),
                Expanded(
                  child: user == null
                      ? const AppStatePlaceholder(
                          icon: Icons.person_outline_rounded,
                          message: 'سجّل الدخول لعرض ملفك.',
                        )
                      : Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 520),
                            child: ListView(
                              padding: AppTheme.contentPadding,
                              children: [
                                if (isStudent)
                                  _StudentIdentityCard(user: user)
                                else ...[
                                  _TeacherIdentityCard(user: user),
                                  if (user.email != null ||
                                      user.username != null) ...[
                                    const SizedBox(height: 16),
                                    _SettingsCard(
                                      children: [
                                        if (user.email != null)
                                          ListTile(
                                            leading: AppIconTile(
                                              size: 38,
                                              radius: 10,
                                              backgroundColor:
                                                  colors.primaryContainer,
                                              foregroundColor:
                                                  colors.onPrimaryContainer,
                                              icon: const Icon(
                                                Icons.email_outlined,
                                                size: 20,
                                              ),
                                            ),
                                            title: const Text(
                                              'البريد الإلكتروني',
                                            ),
                                            subtitle: Text(
                                              user.email!,
                                              textDirection: TextDirection.ltr,
                                            ),
                                          ),
                                        if (user.username != null)
                                          ListTile(
                                            leading: AppIconTile(
                                              size: 38,
                                              radius: 10,
                                              backgroundColor:
                                                  colors.primaryContainer,
                                              foregroundColor:
                                                  colors.onPrimaryContainer,
                                              icon: const Icon(
                                                Icons.alternate_email_rounded,
                                                size: 20,
                                              ),
                                            ),
                                            title: const Text('اسم المستخدم'),
                                            subtitle: Text(
                                              user.username!,
                                              textDirection: TextDirection.ltr,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ],
                                const SizedBox(height: 16),
                                _SettingsCard(
                                  children: [
                                    if (auth.canEditFullName)
                                      ListTile(
                                        leading: AppIconTile(
                                          size: 38,
                                          radius: 10,
                                          backgroundColor:
                                              colors.primaryContainer,
                                          foregroundColor:
                                              colors.onPrimaryContainer,
                                          icon: const Icon(
                                            Icons.edit_outlined,
                                            size: 20,
                                          ),
                                        ),
                                        trailing: const Icon(
                                          Icons.chevron_left_rounded,
                                        ),
                                        title: const Text('تعديل الملف الشخصي'),
                                        onTap: () => _openEdit(context, user),
                                      ),
                                    ListTile(
                                      leading: AppIconTile(
                                        size: 38,
                                        radius: 10,
                                        backgroundColor:
                                            colors.secondaryContainer,
                                        foregroundColor:
                                            colors.onSecondaryContainer,
                                        icon: const Icon(
                                          Icons.lock_outline_rounded,
                                          size: 20,
                                        ),
                                      ),
                                      trailing: const Icon(
                                        Icons.chevron_left_rounded,
                                      ),
                                      title: Text(
                                        isStudent
                                            ? 'تغيير كلمة المرور'
                                            : 'تغيير بيانات الدخول',
                                      ),
                                      onTap: () =>
                                          _openPassword(context, isStudent),
                                    ),
                                    ListenableBuilder(
                                      listenable: theme,
                                      builder: (context, child) => ListTile(
                                        leading: AppIconTile(
                                          size: 38,
                                          radius: 10,
                                          backgroundColor:
                                              colors.tertiaryContainer,
                                          foregroundColor:
                                              colors.onTertiaryContainer,
                                          icon: const Icon(
                                            Icons.palette_outlined,
                                            size: 20,
                                          ),
                                        ),
                                        trailing: const Icon(
                                          Icons.chevron_left_rounded,
                                        ),
                                        title: const Text('المظهر'),
                                        subtitle: Text(_themeLabel(theme.mode)),
                                        onTap: () => _chooseTheme(context),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (index, child) in children.indexed) ...[
            if (index > 0) const Divider(height: 1, indent: 16, endIndent: 16),
            child,
          ],
        ],
      ),
    );
  }
}

class _TeacherIdentityCard extends StatelessWidget {
  const _TeacherIdentityCard({required this.user});

  final User user;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    return Container(
      decoration: BoxDecoration(
        gradient: petrolHeroGradient(context),
        borderRadius: BorderRadius.circular(22),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: QrArchitecturalPatternPainter(
                color: Colors.white.withValues(alpha: 0.1),
                isRtl: isRtl,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.22),
                    ),
                  ),
                  child: const SizedBox(
                    width: 52,
                    height: 52,
                    child: Icon(
                      Icons.school_outlined,
                      size: 26,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.fullName ?? '—',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      if (user.subjectName != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          user.subjectName!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white.withValues(alpha: 0.86),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StudentIdentityCard extends StatelessWidget {
  const _StudentIdentityCard({required this.user});

  final User user;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final year = StudentOptions.years[user.studyYear] ?? user.studyYear;
    final group = user.groupNumber;
    final placement = [
      ?year,
      if (group != null) 'الفئة $group',
    ];

    return Container(
      decoration: BoxDecoration(
        gradient: petrolHeroGradient(context),
        borderRadius: BorderRadius.circular(22),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: QrArchitecturalPatternPainter(
                color: Colors.white.withValues(alpha: 0.1),
                isRtl: isRtl,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.22),
                    ),
                  ),
                  child: const SizedBox(
                    width: 52,
                    height: 52,
                    child: Icon(
                      Icons.badge_outlined,
                      size: 26,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.fullName ?? '—',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      if (placement.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          placement.join(' · '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white.withValues(alpha: 0.86),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
