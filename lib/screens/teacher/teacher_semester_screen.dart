import 'package:flutter/material.dart';

import '../../models/lecture_session.dart';
import '../../models/semester_schedule.dart';
import '../../models/user.dart';
import '../../services/api_exception.dart';
import '../../services/attendance_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_chrome.dart';
import 'teacher_lecture_screen.dart';

class TeacherSemesterScreen extends StatefulWidget {
  const TeacherSemesterScreen({
    super.key,
    required this.api,
    required this.teacher,
  });

  final AttendanceApi api;
  final User teacher;

  @override
  State<TeacherSemesterScreen> createState() => _TeacherSemesterScreenState();
}

class _TeacherSemesterScreenState extends State<TeacherSemesterScreen> {
  late Future<SemesterSchedule> _schedule = _load();
  List<LectureSession> _activeSessions = const [];
  bool _saving = false;

  Future<SemesterSchedule> _load() async {
    final schedule = await widget.api.getSemesterSchedule(
      teacher: widget.teacher,
    );
    try {
      final sessions = await widget.api.getSessions(teacher: widget.teacher);
      if (mounted) {
        setState(() {
          _activeSessions = sessions.where((s) => !s.isEnded).toList();
        });
      }
    } catch (_) {
      // Keep the timetable usable even if session list cannot be fetched.
    }
    return schedule;
  }

  LectureSession? _activeSessionFor(PlannedLecture lecture) {
    for (final s in _activeSessions) {
      if (!s.isEnded &&
          s.weekNumber == lecture.slot.weekNumber &&
          s.kind == lecture.slot.kind &&
          s.lectureNumber == lecture.slot.lectureNumber &&
          s.groups.contains(lecture.group)) {
        return s;
      }
    }
    return null;
  }

  Future<void> _resumeLecture(LectureSession session) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => TeacherLectureScreen(
          api: widget.api,
          teacher: widget.teacher,
          initialSession: session,
        ),
      ),
    );
    if (mounted) await _pullRefresh();
  }

  Future<void> _pullRefresh() async {
    if (_saving) return;
    final next = _load();
    setState(() => _schedule = next);
    try {
      await next;
    } catch (_) {}
  }

  Future<void> _skip(PlannedLecture lecture) async {
    if (_saving) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        alignment: Alignment.center,
        actionsAlignment: MainAxisAlignment.center,
        scrollable: true,
        title: const Text('تخطي المحاضرة', textAlign: TextAlign.center),
        content: Text(
          '${lecture.title}\nالفئة ${lecture.group}',
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تخطّي'),
          ),
        ],
      ),
    );
    if (!mounted || confirm != true || _saving) return;
    setState(() => _saving = true);
    try {
      await widget.api.skipPlannedLecture(
        teacher: widget.teacher,
        lectureId: lecture.id,
      );
      if (mounted) setState(() => _schedule = _load());
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is ApiException ? error.message : 'تعذّر تخطي المحاضرة.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: barcodeAppBar(),
    body: SafeArea(
      top: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppScreenHeader(title: 'جدول الفصل'),
          Expanded(
            child: FutureBuilder<SemesterSchedule>(
              future: _schedule,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  final error = snapshot.error;
                  return AppLiquidRefresh(
                    onRefresh: _pullRefresh,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 64),
                        AppStatePlaceholder(
                          icon: Icons.calendar_today_outlined,
                          message: error is ApiException
                              ? error.message
                              : 'تعذّر عرض جدول الفصل.',
                          isError: true,
                        ),
                      ],
                    ),
                  );
                }
                final schedule = snapshot.data;
                if (schedule == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (schedule.lectures.isEmpty) {
                  return AppLiquidRefresh(
                    onRefresh: _pullRefresh,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 64),
                        AppStatePlaceholder(
                          icon: Icons.calendar_month_outlined,
                          message: 'لم يضف القسم محاضرات بعد.',
                        ),
                      ],
                    ),
                  );
                }
                final byWeek = <int, List<PlannedLecture>>{};
                for (final lecture in schedule.lectures) {
                  (byWeek[lecture.slot.weekNumber] ??= []).add(lecture);
                }
                final weeks = byWeek.keys.toList()..sort();
                final activeWeek = schedule.teachingWeekAt(DateTime.now());
                final expandedWeek = byWeek.containsKey(activeWeek)
                    ? activeWeek
                    : weeks.first;
                final theme = Theme.of(context);
                final colors = theme.colorScheme;
                final skipAccent = colors.error;

                return AppLiquidRefresh(
                  onRefresh: _pullRefresh,
                  child: ListView.separated(
                    padding: AppTheme.contentPadding,
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: weeks.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final week = weeks[index];
                      final isCurrent = week == activeWeek;
                      final headerColor = isCurrent
                          ? colors.primary
                          : colors.onSurface;
                      return Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 560),
                          child: Card(
                            margin: EdgeInsets.zero,
                            clipBehavior: Clip.antiAlias,
                            child: ExpansionTile(
                              key: PageStorageKey(week),
                              initiallyExpanded: week == expandedWeek,
                              backgroundColor: colors.surfaceContainerLow,
                              collapsedBackgroundColor: isCurrent
                                  ? colors.primaryContainer.withValues(
                                      alpha: 0.48,
                                    )
                                  : colors.surfaceContainerLow,
                              shape: const Border(),
                              collapsedShape: const Border(),
                              textColor: headerColor,
                              collapsedTextColor: headerColor,
                              iconColor: headerColor,
                              collapsedIconColor: colors.onSurfaceVariant,
                              title: Text(
                                'الأسبوع $week',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: headerColor,
                                  fontFeatures: AppTheme.tabular,
                                ),
                              ),
                              children: [
                                for (final lecture in byWeek[week]!) ...[
                                  const Divider(height: 1),
                                  _lectureRow(lecture, skipAccent),
                                ],
                              ],
                            ),
                          ),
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

  Widget _lectureRow(PlannedLecture lecture, Color skipAccent) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final activeSession = _activeSessionFor(lecture);
    final (status, statusColor) = activeSession != null
        ? ('جارية الآن', colors.primary)
        : switch (lecture.status) {
            PlannedLectureStatus.planned => ('مجدولة', colors.primary),
            PlannedLectureStatus.started => (
              'منتهية',
              AppTheme.successColor(context),
            ),
            PlannedLectureStatus.skipped => (
              'تم التخطي',
              colors.onSurfaceVariant,
            ),
            PlannedLectureStatus.pendingSync => (
              'بانتظار المزامنة',
              colors.secondary,
            ),
            PlannedLectureStatus.syncRejected => (
              'رفض الخادم البدء دون اتصال',
              colors.error,
            ),
          };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${lecture.slot.kind.label} · المحاضرة ${lecture.slot.lectureNumber}',
            style: theme.textTheme.titleMedium?.copyWith(
              fontFeatures: AppTheme.tabular,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'الفئة ${lecture.group} · $status',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontFeatures: AppTheme.tabular,
                  ),
                ),
              ),
            ],
          ),
          if (activeSession != null)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: _saving
                    ? null
                    : () => _resumeLecture(activeSession),
                style: TextButton.styleFrom(
                  foregroundColor: colors.primary,
                  minimumSize: const Size(0, 44),
                ),
                child: const Text('متابعة الباركود'),
              ),
            )
          else if (lecture.status == PlannedLectureStatus.planned)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: _saving ? null : () => _skip(lecture),
                style: TextButton.styleFrom(
                  foregroundColor: skipAccent,
                  minimumSize: const Size(0, 48),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.skip_next_outlined),
                    SizedBox(width: 8),
                    Flexible(child: Text('تخطي المحاضرة')),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
