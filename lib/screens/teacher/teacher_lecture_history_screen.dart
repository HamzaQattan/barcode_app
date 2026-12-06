import 'package:flutter/material.dart';

import '../../models/lecture_session.dart';
import '../../models/student_options.dart';
import '../../models/user.dart';
import '../../services/api_exception.dart';
import '../../services/attendance_api.dart';
import '../../theme/app_theme.dart';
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
      appBar: AppBar(title: const Text('سجل المحاضرات')),
      body: FutureBuilder<List<LectureSession>>(
        future: _sessions,
        builder: (context, snapshot) {
          final sessions = snapshot.data;
          final error = snapshot.error;
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      error is ApiException
                          ? error.message
                          : 'تعذّر تحميل سجل المحاضرات.',
                    ),
                    TextButton(
                      onPressed: _reload,
                      child: const Text('إعادة المحاولة'),
                    ),
                  ],
                ),
              ),
            );
          }
          if (sessions == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView.separated(
              padding: const EdgeInsets.all(24),
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: sessions.isEmpty ? 1 : sessions.length,
              separatorBuilder: (context, index) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                if (sessions.isEmpty) {
                  return const ListTile(title: Text('لا توجد محاضرات بعد.'));
                }
                final session = sessions[index];
                return _lectureCard(context, session);
              },
            ),
          );
        },
      ),
    );
  }

  Widget _lectureCard(BuildContext context, LectureSession session) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final (brand, accent) = session.kind == LectureKind.practical
        ? (AppTheme.petrol, const Color(0xFFA6CDD7))
        : (AppTheme.coral, const Color(0xFFF0BBB8));
    final foreground = dark ? accent : brand;
    final tint = Color.alphaBlend(
      brand.withValues(alpha: dark ? 0.30 : 0.09),
      colors.surface,
    );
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

    const radius = BorderRadius.all(Radius.circular(16));
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: openAttendance,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: const BorderRadius.all(Radius.circular(12)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('$group · $year · $date'),
                    if (session.isEnded)
                      Text(
                        session.endPendingSync
                            ? 'انتهت · بانتظار المزامنة'
                            : 'انتهت المحاضرة',
                      )
                    else if (session.fromOfflineCache)
                      const Text('آخر حالة محفوظة'),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: foreground,
                  side: BorderSide(color: foreground),
                ),
                onPressed: openAttendance,
                icon: const Icon(Icons.people_outline),
                label: const Text('الحاضرون'),
              ),
              if (!session.isEnded)
                TextButton(
                  onPressed: () => _manageOngoingLecture(session),
                  child: const Text('متابعة المحاضرة الجارية'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
