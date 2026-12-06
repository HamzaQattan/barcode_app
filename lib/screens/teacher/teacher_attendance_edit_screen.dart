import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/attendance_visit.dart';
import '../../models/user.dart';
import '../../services/api_exception.dart';
import '../../services/attendance_api.dart';
import '../../theme/app_theme.dart';

class TeacherAttendanceVisitsScreen extends StatefulWidget {
  const TeacherAttendanceVisitsScreen({
    super.key,
    required this.api,
    required this.teacher,
    this.onPendingCountChanged,
  });

  final AttendanceApi api;
  final User teacher;
  final ValueChanged<int>? onPendingCountChanged;

  @override
  State<TeacherAttendanceVisitsScreen> createState() =>
      _TeacherAttendanceVisitsScreenState();
}

class _TeacherAttendanceVisitsScreenState
    extends State<TeacherAttendanceVisitsScreen> {
  late Future<List<AttendanceVisit>> _visits;
  Timer? _timer;
  bool _saving = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _visits = _load();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!_saving &&
          !_loading &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          ModalRoute.of(context)?.isCurrent != false) {
        setState(() => _visits = _load());
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<List<AttendanceVisit>> _load() async {
    _loading = true;
    try {
      final visits = await widget.api.getAttendanceVisits(
        teacher: widget.teacher,
      );
      if (mounted) {
        widget.onPendingCountChanged?.call(
          visits.map((item) => item.student.studentId).toSet().length,
        );
      }
      return visits;
    } finally {
      _loading = false;
    }
  }

  Future<void> _review(AttendanceVisit visit, bool accept) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.api.reviewAttendanceVisit(
        teacher: widget.teacher,
        sessionId: visit.sessionId,
        studentId: visit.student.studentId,
        accept: accept,
      );
      if (mounted) setState(() => _visits = _load());
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is ApiException ? error.message : 'تعذّر حفظ القرار.',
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
      title: const Text('طلاب من فئة أخرى'),
      actions: [
        IconButton(
          onPressed: _saving || _loading
              ? null
              : () => setState(() => _visits = _load()),
          icon: const Icon(Icons.refresh),
          tooltip: 'تحديث الطلبات',
        ),
      ],
    ),
    body: FutureBuilder<List<AttendanceVisit>>(
      future: _visits,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          final error = snapshot.error;
          return Center(
            child: Text(
              error is ApiException
                  ? error.message
                  : 'تعذّر تحميل طلبات الحضور.',
            ),
          );
        }
        final visits = snapshot.data;
        if (visits == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (visits.isEmpty) {
          return const Center(child: Text('لا توجد طلبات حضور معلّقة.'));
        }
        return SafeArea(
          top: false,
          child: ListView.separated(
            padding: AppTheme.contentPadding,
            itemCount: visits.length,
            separatorBuilder: (context, index) => const SizedBox(height: 12),
            itemBuilder: (context, index) => _visitCard(context, visits[index]),
          ),
        );
      },
    ),
  );

  Widget _visitCard(BuildContext context, AttendanceVisit visit) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final originalGroup =
        visit.originalGroupNumber ?? visit.student.groupNumber;
    final attendedGroup = visit.attendedGroupNumber;
    final week = visit.weekNumber;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  visit.student.fullName,
                  style: theme.textTheme.titleMedium,
                ),
                if (originalGroup != null)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.secondaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Text(
                        'الفئة الأصلية $originalGroup',
                        style: TextStyle(color: colors.onSecondaryContainer),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              [
                if (attendedGroup != null)
                  'حضر مع الفئة $attendedGroup'
                else
                  'الفئة التي حضر معها غير محدّدة',
                if (week != null) 'الأسبوع $week',
              ].join(' · '),
            ),
            const SizedBox(height: 4),
            Text(
              visit.lectureTitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            OverflowBar(
              spacing: 8,
              overflowSpacing: 8,
              alignment: MainAxisAlignment.end,
              children: [
                Tooltip(
                  message: 'قبول الطلب',
                  child: FilledButton.icon(
                    onPressed: _saving ? null : () => _review(visit, true),
                    icon: const Icon(Icons.check),
                    label: const Text('قبول'),
                  ),
                ),
                Tooltip(
                  message: 'رفض الطلب',
                  child: OutlinedButton.icon(
                    onPressed: _saving ? null : () => _review(visit, false),
                    icon: const Icon(Icons.close),
                    label: const Text('رفض'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
