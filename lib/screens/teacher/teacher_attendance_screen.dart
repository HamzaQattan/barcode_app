import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/attendance_record.dart';
import '../../models/lecture_session.dart';
import '../../models/user.dart';
import '../../services/api_exception.dart';
import '../../services/attendance_api.dart';
import '../../theme/app_theme.dart';
import 'teacher_attendance_edit_screen.dart';

class TeacherAttendanceScreen extends StatefulWidget {
  const TeacherAttendanceScreen({
    super.key,
    required this.api,
    required this.teacher,
    required this.session,
  });

  final AttendanceApi api;
  final User teacher;
  final LectureSession session;

  @override
  State<TeacherAttendanceScreen> createState() =>
      _TeacherAttendanceScreenState();
}

class _TeacherAttendanceScreenState extends State<TeacherAttendanceScreen> {
  Timer? _timer;
  Future<void>? _refreshing;
  List<AttendanceRecord>? _records;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
    _timer = Timer.periodic(const Duration(seconds: 10), (_) {
      final state = WidgetsBinding.instance.lifecycleState;
      if ((state == null || state == AppLifecycleState.resumed) &&
          ModalRoute.of(context)?.isCurrent != false) {
        unawaited(_refresh());
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() => _refreshing ??= _load().whenComplete(() {
    _refreshing = null;
  });

  Future<void> _load() async {
    try {
      final records = await widget.api
          .getAttendance(teacher: widget.teacher, sessionId: widget.session.id)
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      setState(() {
        _records = records;
        _error = null;
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تعذّر تحديث قائمة الحاضرين.');
      }
    }
  }

  Future<void> _openVisits() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => TeacherAttendanceVisitsScreen(
          api: widget.api,
          teacher: widget.teacher,
        ),
      ),
    );
    if (!mounted) return;
    await _refreshing;
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final records = _records;
    final error = _error;
    return Scaffold(
      appBar: AppBar(
        title: const Text('الحاضرون'),
        actions: [
          IconButton(
            onPressed: _openVisits,
            icon: const Icon(Icons.notifications_outlined),
            tooltip: 'طلبات الحضور',
          ),
          IconButton(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث الحاضرين',
          ),
        ],
      ),
      body: records == null && error == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              top: false,
              child: RefreshIndicator(
                onRefresh: _refresh,
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverPadding(
                      padding: AppTheme.contentPadding,
                      sliver: SliverMainAxisGroup(
                        slivers: [
                          SliverToBoxAdapter(
                            child: _summary(context, records, error),
                          ),
                          if (records != null && records.isNotEmpty)
                            SliverList.builder(
                              itemCount: records.length,
                              itemBuilder: (context, index) => _attendanceRow(
                                context,
                                records[index],
                                index,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _summary(
    BuildContext context,
    List<AttendanceRecord>? records,
    String? error,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.session.title, style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        if (records != null)
          Text(
            records.isEmpty
                ? 'لم يُسجّل حضور أي طالب بعد.'
                : 'عدد الحاضرين: ${records.length}',
            style: theme.textTheme.bodyMedium,
          ),
        if (error != null)
          Text(error, style: TextStyle(color: theme.colorScheme.error)),
        if (records != null && records.isNotEmpty) ...[
          const SizedBox(height: 16),
          DecoratedBox(
            decoration: const BoxDecoration(
              color: AppTheme.petrol,
              borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: DefaultTextStyle.merge(
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
              child: const _AttendanceColumns(
                name: 'الطالب',
                group: 'الفئة',
                time: 'وقت المسح',
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _attendanceRow(
    BuildContext context,
    AttendanceRecord record,
    int index,
  ) {
    final colors = Theme.of(context).colorScheme;
    final group = record.groupNumber;
    final scannedAt = record.scannedAt;
    final time = scannedAt == null
        ? '—'
        : MaterialLocalizations.of(context).formatTimeOfDay(
            TimeOfDay.fromDateTime(scannedAt.toLocal()),
          );
    final details = group == null
        ? '—'
        : widget.session.groups.contains(group)
        ? 'الفئة $group'
        : 'الفئة $group · حضر مع فئة أخرى';

    return ColoredBox(
      color: index.isEven
          ? colors.surfaceContainerLow
          : colors.surfaceContainer,
      child: _AttendanceColumns(
        name: record.fullName,
        group: details,
        time: time,
      ),
    );
  }
}

class _AttendanceColumns extends StatelessWidget {
  const _AttendanceColumns({
    required this.name,
    required this.group,
    required this.time,
  });

  final String name;
  final String group;
  final String time;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    child: Row(
      children: [
        Expanded(flex: 3, child: Text(name)),
        const SizedBox(width: 8),
        Expanded(flex: 2, child: Text(group)),
        const SizedBox(width: 8),
        Expanded(flex: 2, child: Text(time)),
      ],
    ),
  );
}
