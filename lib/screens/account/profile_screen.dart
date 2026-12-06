import 'package:flutter/material.dart';

import '../../models/student_options.dart';
import '../../models/user.dart';
import '../../services/auth_controller.dart';
import '../../theme/theme_controller.dart';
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
    return ListenableBuilder(
      listenable: auth,
      builder: (context, child) {
        final user = auth.user;
        final isStudent = user?.role == UserRole.student;
        return Scaffold(
          appBar: AppBar(
            title: Text(switch (user?.role) {
              UserRole.student => 'ملف الطالب',
              UserRole.teacher => 'ملف المدرّس',
              null => 'الملف الشخصي',
            }),
          ),
          body: user == null
              ? const Center(child: Text('سجّل الدخول لعرض ملفك.'))
              : SafeArea(
                  child: ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      if (isStudent)
                        _StudentIdentityCard(user: user)
                      else
                        _SettingsCard(
                          children: [
                            ListTile(
                              leading: const Icon(Icons.person_outline),
                              title: const Text('الاسم الكامل'),
                              subtitle: Text(user.fullName ?? '—'),
                            ),
                            if (user.subjectName != null)
                              ListTile(
                                leading: const Icon(Icons.school_outlined),
                                title: const Text('المادة'),
                                subtitle: Text(user.subjectName!),
                              ),
                            if (user.email != null)
                              ListTile(
                                leading: const Icon(Icons.email_outlined),
                                title: const Text('البريد الإلكتروني'),
                                subtitle: Text(
                                  user.email!,
                                  textDirection: TextDirection.ltr,
                                ),
                              ),
                            if (user.username != null)
                              ListTile(
                                leading: const Icon(Icons.alternate_email),
                                title: const Text('اسم المستخدم'),
                                subtitle: Text(
                                  user.username!,
                                  textDirection: TextDirection.ltr,
                                ),
                              ),
                          ],
                        ),
                      const SizedBox(height: 16),
                      _SettingsCard(
                        children: [
                          if (auth.canEditFullName)
                            ListTile(
                              leading: const Icon(Icons.edit_outlined),
                              trailing: const Icon(Icons.chevron_left),
                              title: const Text('تعديل الملف الشخصي'),
                              onTap: () => _openEdit(context, user),
                            ),
                          ListTile(
                            leading: const Icon(Icons.lock_outline),
                            trailing: const Icon(Icons.chevron_left),
                            title: Text(
                              isStudent
                                  ? 'تغيير كلمة المرور'
                                  : 'تغيير بيانات الدخول',
                            ),
                            onTap: () => _openPassword(context, isStudent),
                          ),
                          ListenableBuilder(
                            listenable: theme,
                            builder: (context, child) => ListTile(
                              leading: const Icon(Icons.palette_outlined),
                              trailing: const Icon(Icons.chevron_left),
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
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      color: Theme.of(context).colorScheme.surfaceContainer,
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

class _StudentIdentityCard extends StatelessWidget {
  const _StudentIdentityCard({required this.user});

  final User user;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final year = StudentOptions.years[user.studyYear] ?? user.studyYear;
    final group = user.groupNumber;
    final placement = [
      ?year,
      if (group != null) 'الفئة $group',
    ];

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colors.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Row(
              children: [
                Icon(
                  Icons.badge_outlined,
                  size: 32,
                  color: colors.onSecondaryContainer,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    user.fullName ?? '—',
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: colors.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ),
            if (placement.isNotEmpty)
              Text(
                placement.join(' · '),
                style: TextStyle(color: colors.onSecondaryContainer),
              ),
          ],
        ),
      ),
    );
  }
}
