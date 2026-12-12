import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/attendance_entry.dart';
import '../../models/student_options.dart';
import '../../models/subject_attendance.dart';
import '../../models/user.dart';
import '../../services/attendance_sync.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_chrome.dart';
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
    required this.createAttendanceSync,
    required this.loadAttendanceSummary,
  });

  final User user;
  final Future<void> Function() onSignOut;
  final VoidCallback onOpenProfile;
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
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push<void>(MaterialPageRoute(builder: (_) => screen));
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

    return Scaffold(
      appBar: barcodeAppBar(
        actions: [
          IconButton(
            onPressed: widget.onOpenProfile,
            tooltip: 'الملف الشخصي',
            icon: const Icon(Icons.person_outline_rounded),
          ),
        ],
      ),
      drawer: Drawer(
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
                      child: Text(
                        'القائمة الجانبية',
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    const Divider(),
                    const SizedBox(height: 8),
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
                      tileColor: colors.secondaryContainer.withValues(
                        alpha: 0.72,
                      ),
                      iconColor: colors.onSecondaryContainer,
                      textColor: colors.onSecondaryContainer,
                      leading: AppIconTile(
                        size: 38,
                        radius: 10,
                        backgroundColor: colors.secondaryContainer,
                        foregroundColor: colors.onSecondaryContainer,
                        icon: const Icon(
                          Icons.sports_esports_outlined,
                          size: 20,
                        ),
                      ),
                      title: const Text('ألعاب'),
                      trailing: Icon(
                        Icons.chevron_left_rounded,
                        color: colors.onSecondaryContainer,
                      ),
                      onTap: () => _openFromDrawer(const StudentGamesScreen()),
                    ),
                  ],
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SignOutButton(onSignOut: widget.onSignOut),
                ),
              ),
            ],
          ),
        ),
      ),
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
                                      color: Colors.white.withValues(
                                        alpha: 0.16,
                                      ),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.22,
                                        ),
                                      ),
                                    ),
                                    child: const SizedBox(
                                      width: 52,
                                      height: 52,
                                      child: Icon(
                                        Icons.person_outline_rounded,
                                        color: Colors.white,
                                        size: 26,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          displayName,
                                          style: theme.textTheme.titleLarge
                                              ?.copyWith(color: Colors.white),
                                        ),
                                        if (details.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            details.join(' · '),
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: Colors.white
                                                      .withValues(alpha: 0.85),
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
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          border: Border(top: BorderSide(color: colors.outlineVariant)),
        ),
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Align(
                heightFactor: 1,
                alignment: AlignmentDirectional.centerStart,
                child: SignOutButton(onSignOut: widget.onSignOut),
              ),
            ),
          ),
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
        final theme = Theme.of(context);
        final colors = theme.colorScheme;

        if (!sync.storageProblem && count == 0 && latest == null) {
          return Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppIconTile(
                    backgroundColor: colors.primaryContainer,
                    foregroundColor: colors.onPrimaryContainer,
                    icon: const Icon(Icons.event_available_outlined),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('الحضور', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 4),
                        Text(
                          'لا توجد نتائج حضور على هذا الجهاز بعد.',
                          style: theme.textTheme.bodySmall?.copyWith(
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

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            if (latest != null) _latestCard(context, latest),
            if (count > 0 || sync.storageProblem)
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          AppIconTile(
                            backgroundColor: sync.storageProblem
                                ? colors.errorContainer
                                : colors.tertiaryContainer,
                            foregroundColor: sync.storageProblem
                                ? colors.onErrorContainer
                                : colors.onTertiaryContainer,
                            icon: Icon(
                              sync.storageProblem
                                  ? Icons.error_outline_rounded
                                  : Icons.cloud_upload_outlined,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              sync.storageProblem
                                  ? 'تعذّر الوصول إلى الحضور المحفوظ'
                                  : 'طلبات الحضور بانتظار الإرسال: $count',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontFeatures: AppTheme.tabular,
                              ),
                            ),
                          ),
                        ],
                      ),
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
                  ),
                ),
              ),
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
        padding: const EdgeInsets.all(18),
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
