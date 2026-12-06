import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/student_options.dart';
import '../../models/subject_attendance.dart';
import '../../models/user.dart';
import '../../services/attendance_sync.dart';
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
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('الطالب'),
        actions: [
          IconButton(
            onPressed: widget.onOpenProfile,
            tooltip: 'الملف الشخصي',
            icon: const Icon(Icons.person_outline),
          ),
        ],
      ),
      drawer: Drawer(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 12),
            children: [
              const ListTile(title: Text('القائمة الجانبية')),
              ListTile(
                leading: const Icon(Icons.fact_check_outlined),
                title: const Text('حضورك حسب المادة'),
                onTap: () => _openFromDrawer(
                  StudentAttendanceSummaryScreen(
                    load: widget.loadAttendanceSummary,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: ListTile(
                  leading: const Icon(Icons.sports_esports_outlined),
                  title: const Text('ألعاب'),
                  trailing: const Icon(Icons.chevron_left),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  tileColor: colors.secondaryContainer,
                  iconColor: colors.onSecondaryContainer,
                  textColor: colors.onSecondaryContainer,
                  onTap: () => _openFromDrawer(const StudentGamesScreen()),
                ),
              ),
            ],
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        children: [
          Card(
            color: colors.primaryContainer,
            child: ListTile(
              leading: Icon(
                Icons.person_outline,
                color: colors.onPrimaryContainer,
              ),
              title: Text(
                user.fullName ?? user.username ?? user.id,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: colors.onPrimaryContainer,
                ),
              ),
              subtitle: details.isEmpty
                  ? null
                  : Text(
                      details.join(' · '),
                      style: TextStyle(color: colors.onPrimaryContainer),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          _AttendanceSyncStatus(sync: _sync),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (context) => StudentScannerScreen(sync: _sync),
                ),
              ),
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('مسح رمز الحضور'),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: SignOutButton(onSignOut: widget.onSignOut),
            ),
          ],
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
        final colors = Theme.of(context).colorScheme;
        if (!sync.storageProblem && count == 0 && latest == null) {
          return const Card(
            child: ListTile(
              leading: Icon(Icons.event_available_outlined),
              title: Text('الحضور'),
              subtitle: Text('لا توجد نتائج حضور على هذا الجهاز بعد.'),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (latest != null)
              Card(
                color: colors.secondaryContainer,
                child: ListTile(
                  leading: Icon(
                    Icons.schedule,
                    color: colors.onSecondaryContainer,
                  ),
                  title: Text(
                    'آخر نتيجة',
                    style: TextStyle(color: colors.onSecondaryContainer),
                  ),
                  subtitle: Text(
                    latest.message,
                    style: TextStyle(color: colors.onSecondaryContainer),
                  ),
                ),
              ),
            if (count > 0 || sync.storageProblem)
              Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.cloud_upload_outlined),
                      title: Text(
                        sync.storageProblem
                            ? 'تعذّر الوصول إلى الحضور المحفوظ'
                            : 'طلبات الحضور بانتظار الإرسال: $count',
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 12),
                      child: TextButton(
                        onPressed: () => sync.flush(retryNow: true),
                        child: const Text('إعادة محاولة الإرسال'),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
