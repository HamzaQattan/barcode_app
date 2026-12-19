import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/attendance_entry.dart';
import '../../models/student_options.dart';
import '../../models/subject_attendance.dart';
import '../../models/user.dart';
import '../../services/attendance_sync.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/reveal_drawer_scaffold.dart';
import '../../widgets/sign_out_button.dart';
import 'games/student_games_screen.dart';
import 'student_attendance_summary_screen.dart';
import 'student_scanner_screen.dart';

class StudentHomeScreen extends StatefulWidget {
  const StudentHomeScreen({
    super.key,
    required this.user,
    required this.onSignOut,
    required this.onOpenProfile,
    this.onOpenThemePicker,
    required this.createAttendanceSync,
    required this.loadAttendanceSummary,
  });

  final User user;
  final Future<void> Function() onSignOut;
  final VoidCallback onOpenProfile;
  final VoidCallback? onOpenThemePicker;
  final AttendanceSync Function(User) createAttendanceSync;
  final Future<List<SubjectAttendance>> Function() loadAttendanceSummary;

  @override
  State<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends State<StudentHomeScreen>
    with WidgetsBindingObserver {
  late final AttendanceSync _sync;

  @override
  void initState() {
    super.initState();
    _sync = widget.createAttendanceSync(widget.user)..start();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(covariant StudentHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user != widget.user) {
      _sync.updateStudentProfile(widget.user);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_sync.flush());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sync.dispose();
    super.dispose();
  }

  void _openFromDrawer(Widget screen) {
    RevealDrawerScaffold.close(context);
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final year = StudentOptions.years[user.studyYear];
    final group = user.groupNumber;
    final details = [
      ?year,
      if (group != null) 'الفئة $group',
    ];
    final displayName = user.fullName ?? user.username ?? user.id;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    return RevealDrawerScaffold(
      appBarActions: [
        IconButton(
          onPressed: widget.onOpenProfile,
          tooltip: 'الملف الشخصي',
          icon: const Icon(Icons.person_outline_rounded),
        ),
      ],
      drawerItems: [
        ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          leading: AppIconTile(
            size: 38,
            radius: 10,
            backgroundColor: colors.primaryContainer,
            foregroundColor: colors.onPrimaryContainer,
            icon: const Icon(Icons.fact_check_outlined, size: 20),
          ),
          title: const Text('حضورك حسب المادة'),
          trailing: const Icon(Icons.chevron_left_rounded),
          onTap: () => _openFromDrawer(
            StudentAttendanceSummaryScreen(
              load: widget.loadAttendanceSummary,
            ),
          ),
        ),
        const SizedBox(height: 8),
        ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          tileColor: colors.secondaryContainer.withValues(alpha: 0.72),
          iconColor: colors.onSecondaryContainer,
          textColor: colors.onSecondaryContainer,
          leading: AppIconTile(
            size: 38,
            radius: 10,
            backgroundColor: colors.secondaryContainer,
            foregroundColor: colors.onSecondaryContainer,
            icon: const Icon(Icons.sports_esports_outlined, size: 20),
          ),
          title: const Text('ألعاب'),
          trailing: Icon(
            Icons.chevron_left_rounded,
            color: colors.onSecondaryContainer,
          ),
          onTap: () => _openFromDrawer(const StudentGamesScreen()),
        ),
      ],
      drawerFooter: SignOutButton(onSignOut: widget.onSignOut),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AppDateStrip(),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          gradient: petrolHeroGradient(context),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: themeHeroPattern(context, isRtl: isRtl),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    displayName,
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  if (details.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      details.join(' · '),
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: Colors.white.withValues(
                                          alpha: 0.85,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (context) =>
                                StudentScannerScreen(sync: _sync),
                          ),
                        ),
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        label: const Text('مسح رمز الحضور'),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => StudentAttendanceSummaryScreen(
                              load: widget.loadAttendanceSummary,
                            ),
                          ),
                        ),
                        child: const Text('سجل الحضور'),
                      ),
                      const SizedBox(height: 16),
                      _AttendanceSyncStatus(sync: _sync),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: Center(
          heightFactor: 1,
          child: SignOutButton(onSignOut: widget.onSignOut),
        ),
      ),
    );
  }
}

class _AttendanceSyncStatus extends StatelessWidget {
  const _AttendanceSyncStatus({required this.sync});

  final AttendanceSync sync;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: sync,
      builder: (context, child) {
        final count = sync.pendingCount;
        final latest = sync.entries.firstOrNull;
        final pendingApprovalCount = sync.entries
            .where((entry) => entry.status == AttendanceStatus.pending)
            .length;
        final theme = Theme.of(context);
        final colors = theme.colorScheme;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'الطلبات المعلّقة',
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        Text(
                          '${count + pendingApprovalCount}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: colors.primary,
                            fontFeatures: AppTheme.tabular,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Divider(),
                    const SizedBox(height: 10),
                    _PendingTypeRow(
                      title: 'معلّق دون اتصال',
                      detail: 'بانتظار الإنترنت لإرسال الحضور تلقائياً',
                      count: count,
                      isError: sync.storageProblem,
                      errorText: sync.storageProblem
                          ? 'تعذّر الوصول إلى الحضور المحفوظ'
                          : null,
                    ),
                    const SizedBox(height: 10),
                    _PendingTypeRow(
                      title: 'معلّق بموافقة المدرّس',
                      detail: 'حضور في فئة أخرى بانتظار قبول المدرّس',
                      count: pendingApprovalCount,
                    ),
                    if (count > 0 || sync.storageProblem) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton.icon(
                          onPressed: () => sync.flush(retryNow: true),
                          icon: const Icon(Icons.sync_rounded, size: 18),
                          label: const Text('إعادة محاولة الإرسال'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (latest != null) _latestCard(context, latest),
          ],
        );
      },
    );
  }

  Widget _latestCard(BuildContext context, AttendanceEntry latest) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (icon, bg, fg) = switch (latest.status) {
      AttendanceStatus.confirmed => (
        Icons.check_circle_outline_rounded,
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
      AttendanceStatus.rejected => (
        Icons.error_outline_rounded,
        colors.errorContainer,
        colors.onErrorContainer,
      ),
      AttendanceStatus.pending => (
        Icons.schedule_rounded,
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
    };

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppIconTile(
              backgroundColor: bg,
              foregroundColor: fg,
              icon: Icon(icon),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('آخر نتيجة', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    latest.message,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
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

class _PendingTypeRow extends StatelessWidget {
  const _PendingTypeRow({
    required this.title,
    required this.detail,
    required this.count,
    this.isError = false,
    this.errorText,
  });

  final String title;
  final String detail;
  final int count;
  final bool isError;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: isError ? colors.error : colors.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                errorText ?? detail,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: isError ? colors.error : colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text(
          '$count',
          style: theme.textTheme.titleSmall?.copyWith(
            color: count > 0 ? colors.primary : colors.onSurfaceVariant,
            fontFeatures: AppTheme.tabular,
          ),
        ),
      ],
    );
  }
}
