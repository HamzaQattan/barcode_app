import 'package:flutter/material.dart';

import '../../models/semester_schedule.dart';
import '../../models/user.dart';
import '../../services/api_exception.dart';
import '../../services/attendance_api.dart';
import '../../theme/app_theme.dart';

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
  bool _saving = false;

  Future<SemesterSchedule> _load() =>
      widget.api.getSemesterSchedule(teacher: widget.teacher);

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
              backgroundColor: AppTheme.burgundy,
              foregroundColor: Colors.white,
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
    appBar: AppBar(
      title: const Text('جدول الفصل'),
      actions: [
        IconButton(
          onPressed: _saving ? null : () => setState(() => _schedule = _load()),
          icon: const Icon(Icons.refresh),
          tooltip: 'تحديث الجدول',
        ),
      ],
    ),
    body: FutureBuilder<SemesterSchedule>(
      future: _schedule,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          final error = snapshot.error;
          return Center(
            child: Text(
              error is ApiException ? error.message : 'تعذّر عرض جدول الفصل.',
            ),
          );
        }
        final schedule = snapshot.data;
        if (schedule == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (schedule.lectures.isEmpty) {
          return const Center(child: Text('لم يضف القسم محاضرات بعد.'));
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
        final accent = theme.brightness == Brightness.dark
            ? colors.error
            : AppTheme.burgundy;
        return SafeArea(
          top: false,
          child: ListView.separated(
            padding: AppTheme.contentPadding,
            itemCount: weeks.length,
            separatorBuilder: (context, index) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final week = weeks[index];
              return Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: ExpansionTile(
                  key: PageStorageKey(week),
                  initiallyExpanded: week == expandedWeek,
                  backgroundColor: colors.surfaceContainerLow,
                  collapsedBackgroundColor: Color.alphaBlend(
                    accent.withValues(alpha: 0.08),
                    colors.surface,
                  ),
                  shape: const Border(),
                  collapsedShape: const Border(),
                  textColor: accent,
                  collapsedTextColor: accent,
                  iconColor: accent,
                  collapsedIconColor: accent,
                  leading: const Icon(Icons.calendar_today_outlined),
                  title: Text(
                    'الأسبوع $week',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  children: [
                    for (final lecture in byWeek[week]!) ...[
                      const Divider(height: 1),
                      _lectureRow(lecture, accent),
                    ],
                  ],
                ),
              );
            },
          ),
        );
      },
    ),
  );

  Widget _lectureRow(PlannedLecture lecture, Color accent) {
    final status = switch (lecture.status) {
      PlannedLectureStatus.planned => 'مجدولة',
      PlannedLectureStatus.started => 'بدأت',
      PlannedLectureStatus.skipped => 'تم التخطي',
      PlannedLectureStatus.pendingSync => 'بانتظار المزامنة',
      PlannedLectureStatus.syncRejected => 'رفض الخادم البدء دون اتصال',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${lecture.slot.kind.label} · المحاضرة ${lecture.slot.lectureNumber}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text('الفئة ${lecture.group} · $status'),
          if (lecture.status == PlannedLectureStatus.planned)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: _saving ? null : () => _skip(lecture),
                style: TextButton.styleFrom(
                  foregroundColor: accent,
                  minimumSize: const Size(0, 48),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.skip_next_outlined),
                    SizedBox(width: 10),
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
