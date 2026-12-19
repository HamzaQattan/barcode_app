import 'package:flutter/material.dart';

import '../../models/lecture_session.dart';
import '../../models/student_options.dart';
import '../../models/user.dart';
import '../../services/api_exception.dart';
import '../../services/attendance_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_chrome.dart';
import 'teacher_attendance_screen.dart';
import 'teacher_lecture_screen.dart';

class TeacherLectureHistoryScreen extends StatefulWidget {
  const TeacherLectureHistoryScreen({
    super.key,
    required this.api,
    required this.teacher,
  });

  final AttendanceApi api;
  final User teacher;

  @override
  State<TeacherLectureHistoryScreen> createState() =>
      _TeacherLectureHistoryScreenState();
}

class _TeacherLectureHistoryScreenState
    extends State<TeacherLectureHistoryScreen> {
  late Future<List<LectureSession>> _sessions;

  Future<List<LectureSession>> _requestSessions() => widget.api
      .getSessions(teacher: widget.teacher)
      .timeout(const Duration(seconds: 10));

  @override
  void initState() {
    super.initState();
    _sessions = _requestSessions();
  }

  Future<void> _reload() async {
    final request = _requestSessions();
    setState(() => _sessions = request);
    try {
      await request;
    } catch (_) {}
  }

  Future<void> _manageOngoingLecture(LectureSession session) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => TeacherLectureScreen(
          api: widget.api,
          teacher: widget.teacher,
          initialSession: session,
        ),
      ),
    );
    if (mounted) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: barcodeAppBar(),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AppScreenHeader(title: 'سجل المحاضرات'),
            Expanded(
              child: FutureBuilder<List<LectureSession>>(
                future: _sessions,
                builder: (context, snapshot) {
                  final sessions = snapshot.data;
                  final error = snapshot.error;
                  if (snapshot.hasError) {
                    return AppLiquidRefresh(
                      onRefresh: _reload,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          const SizedBox(height: 64),
                          AppStatePlaceholder(
                            icon: Icons.cloud_off_rounded,
                            message: error is ApiException
                                ? error.message
                                : 'تعذّر تحميل سجل المحاضرات.',
                            isError: true,
                            action: TextButton(
                              onPressed: _reload,
                              child: const Text('إعادة المحاولة'),
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  if (sessions == null) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  return AppLiquidRefresh(
                    onRefresh: _reload,
                    child: ListView.separated(
                      padding: AppTheme.contentPadding,
                      physics: const AlwaysScrollableScrollPhysics(),
                      itemCount: sessions.isEmpty ? 1 : sessions.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        if (sessions.isEmpty) {
                          return const AppStatePlaceholder(
                            icon: Icons.history_rounded,
                            message: 'لا توجد محاضرات بعد.',
                          );
                        }
                        return Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 560),
                            child: _lectureCard(context, sessions[index]),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _lectureCard(BuildContext context, LectureSession session) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isPractical = session.kind == LectureKind.practical;
    final pillBg = isPractical
        ? colors.primaryContainer
        : colors.secondaryContainer;
    final pillFg = isPractical
        ? colors.onPrimaryContainer
        : colors.onSecondaryContainer;
    final date = MaterialLocalizations.of(
      context,
    ).formatMediumDate(session.createdAt.toLocal());
    final year = StudentOptions.years[session.studyYear] ?? session.studyYear;
    final group = session.groups.length == 1
        ? 'الفئة ${session.groups.single}'
        : 'الفئات ${session.groups.join('، ')}';

    void openAttendance() {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (context) => TeacherAttendanceScreen(
            api: widget.api,
            teacher: widget.teacher,
            session: session,
          ),
        ),
      );
    }

    final statusText = session.isEnded
        ? (session.endPendingSync
              ? 'انتهت · بانتظار المزامنة'
              : 'انتهت المحاضرة')
        : (session.fromOfflineCache ? 'آخر حالة محفوظة' : null);

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: openAttendance,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      session.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: colors.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: pillBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      child: Text(
                        session.kind.label,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: pillFg,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '$group · $year · $date',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontFeatures: AppTheme.tabular,
                ),
              ),
              if (statusText != null) ...[
                const SizedBox(height: 4),
                Text(
                  statusText,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              const Divider(),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      foregroundColor: colors.primary,
                      side: BorderSide(color: colors.outlineVariant),
                    ),
                    onPressed: openAttendance,
                    icon: const Icon(Icons.people_outline_rounded, size: 19),
                    label: const Text('الحاضرون'),
                  ),
                  if (!session.isEnded)
                    TextButton(
                      onPressed: () => _manageOngoingLecture(session),
                      child: const Text('متابعة المحاضرة الجارية'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
