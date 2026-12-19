import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/attendance_record.dart';
import '../../models/lecture_session.dart';
import '../../models/user.dart';
import '../../services/api_exception.dart';
import '../../services/attendance_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_chrome.dart';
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
      appBar: barcodeAppBar(
        actions: [
          IconButton(
            onPressed: _openVisits,
            icon: const Icon(Icons.notifications_outlined),
            tooltip: 'طلبات الحضور',
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AppScreenHeader(title: 'الحاضرون'),
            Expanded(
              child: records == null && error == null
                  ? const Center(child: CircularProgressIndicator())
                  : AppLiquidRefresh(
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
                                    itemBuilder: (context, index) =>
                                        _attendanceRow(
                                          context,
                                          records[index],
                                          index,
                                          isLast: index == records.length - 1,
                                        ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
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
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                AppIconTile(
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.onPrimaryContainer,
                  icon: const Icon(Icons.people_outline_rounded),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.session.title,
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      if (records != null)
                        Text(
                          records.isEmpty
                              ? 'لم يُسجّل حضور أي طالب بعد.'
                              : 'عدد الحاضرين: ${records.length}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontFeatures: AppTheme.tabular,
                          ),
                        ),
                      if (error != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          error,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.error,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (records != null && records.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  Text(
                    '${records.length}',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: colors.primary,
                      fontFeatures: AppTheme.tabular,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (records != null && records.isNotEmpty) ...[
          const SizedBox(height: 16),
          DecoratedBox(
            decoration: BoxDecoration(
              color: AppTheme.tokensOf(context).heroStart,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(10),
              ),
            ),
            child: DefaultTextStyle.merge(
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 14,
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
    int index, {
    required bool isLast,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final group = record.groupNumber;
    final scannedAt = record.scannedAt;
    final time = scannedAt == null
        ? '—'
        : MaterialLocalizations.of(context).formatTimeOfDay(
            TimeOfDay.fromDateTime(scannedAt.toLocal()),
          );
    final isVisitor = group != null && !widget.session.groups.contains(group);
    final details = group == null
        ? '—'
        : isVisitor
        ? 'الفئة $group · حضر مع فئة أخرى'
        : 'الفئة $group';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: index.isEven
            ? colors.surfaceContainerLow
            : colors.surfaceContainer,
        border: Border(
          left: BorderSide(color: colors.outlineVariant),
          right: BorderSide(color: colors.outlineVariant),
          bottom: BorderSide(color: colors.outlineVariant),
        ),
        borderRadius: isLast
            ? const BorderRadius.vertical(bottom: Radius.circular(10))
            : null,
      ),
      child: _AttendanceColumns(
        name: record.fullName,
        group: details,
        time: time,
        nameStyle: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
        groupStyle: theme.textTheme.bodySmall?.copyWith(
          color: isVisitor ? colors.secondary : colors.onSurfaceVariant,
          fontWeight: isVisitor ? FontWeight.w600 : FontWeight.w400,
        ),
        timeStyle: theme.textTheme.bodySmall?.copyWith(
          color: colors.onSurfaceVariant,
          fontFeatures: AppTheme.tabular,
        ),
      ),
    );
  }
}

class _AttendanceColumns extends StatelessWidget {
  const _AttendanceColumns({
    required this.name,
    required this.group,
    required this.time,
    this.nameStyle,
    this.groupStyle,
    this.timeStyle,
  });

  final String name;
  final String group;
  final String time;
  final TextStyle? nameStyle;
  final TextStyle? groupStyle;
  final TextStyle? timeStyle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    child: Row(
      children: [
        Expanded(flex: 3, child: Text(name, style: nameStyle)),
        const SizedBox(width: 8),
        Expanded(flex: 2, child: Text(group, style: groupStyle)),
        const SizedBox(width: 8),
        Expanded(flex: 2, child: Text(time, style: timeStyle)),
      ],
    ),
  );
}
