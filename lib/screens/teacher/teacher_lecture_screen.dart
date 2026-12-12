import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../models/lecture_session.dart';
import '../../models/semester_schedule.dart';
import '../../models/user.dart';
import '../../services/api_exception.dart';
import '../../services/attendance_api.dart';
import '../../services/mock_attendance_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_chrome.dart';
import 'teacher_attendance_screen.dart';

class TeacherLectureScreen extends StatefulWidget {
  const TeacherLectureScreen({
    super.key,
    required this.api,
    required this.teacher,
    this.initialSession,
    this.clock = DateTime.now,
    this.isDemoPreview = false,
    this.allowEarlyLectures = false,
  });

  final AttendanceApi api;
  final User teacher;
  final LectureSession? initialSession;
  final DateTime Function() clock;
  final bool isDemoPreview;
  final bool allowEarlyLectures;

  @override
  State<TeacherLectureScreen> createState() => _TeacherLectureScreenState();
}

class _TeacherLectureScreenState extends State<TeacherLectureScreen> {
  SemesterSchedule? _schedule;
  Object? _scheduleError;
  int _scheduleRequest = 0;
  String? _group;
  LectureKind? _kind;
  LectureSession? _session;
  Timer? _timer;
  bool _busy = false;
  bool _ending = false;

  @override
  void initState() {
    super.initState();
    final session = widget.initialSession;
    if (session != null) {
      _session = session;
      _startCountdown(session);
    } else {
      unawaited(_loadSchedule());
    }
  }

  void _startCountdown(LectureSession session) {
    _timer?.cancel();
    if (session.fromOfflineCache || session.isEnded) return;
    final remaining = session.qr.expiresAt.difference(widget.clock());
    if (remaining <= Duration.zero) return;
    const tick = Duration(seconds: 1);
    _timer = Timer(remaining < tick ? remaining : tick, () {
      setState(() {});
      _startCountdown(session);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadSchedule() async {
    final request = ++_scheduleRequest;
    if (_scheduleError != null) setState(() => _scheduleError = null);
    if (_schedule == null) {
      try {
        final cached = await widget.api.getCachedSemesterSchedule(
          teacher: widget.teacher,
        );
        _showSchedule(request, cached);
      } catch (_) {
        // A missing cache can be recovered by refreshing the timetable.
      }
    }
    try {
      final fresh = await widget.api.getSemesterSchedule(
        teacher: widget.teacher,
      );
      _showSchedule(request, fresh);
    } catch (error) {
      if (mounted && request == _scheduleRequest && _schedule == null) {
        setState(() => _scheduleError = error);
      }
    }
  }

  void _showSchedule(int request, SemesterSchedule? schedule) {
    if (!mounted ||
        request != _scheduleRequest ||
        schedule == null ||
        _session != null) {
      return;
    }
    setState(() => _schedule = schedule);
  }

  Future<void> _updateSession(
    Future<LectureSession> Function() request, {
    bool ending = false,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _ending = ending;
    });
    try {
      final session = await request();
      if (!mounted) return;
      setState(() => _session = session);
      _startCountdown(session);
    } on ApiException catch (error) {
      if (!mounted) return;
      if (_session case final session? when error.code == 'sessionEnded') {
        setState(() => _session = session.withEnd(widget.clock()));
        _timer?.cancel();
      } else {
        _showMessage(error.message);
        if (error.code == 'lectureUnavailable' && _session == null) {
          unawaited(_loadSchedule());
        }
      }
    } catch (_) {
      if (mounted) _showMessage('تعذّر تحديث المحاضرة. حاول مرة أخرى.');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _ending = false;
        });
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openDemoPreview(
    SemesterSchedule schedule,
    PlannedLecture sample,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      // Use a separate demo API so preview sessions stay out of the timetable.
      final previewApi = MockAttendanceApi(clock: widget.clock);
      final session = await previewApi.createSession(
        teacher: widget.teacher,
        studyYear: schedule.studyYear,
        groups: [sample.group],
        weekNumber: sample.slot.weekNumber,
        kind: sample.slot.kind,
        lectureNumber: sample.slot.lectureNumber,
      );
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => TeacherLectureScreen(
            api: previewApi,
            teacher: widget.teacher,
            initialSession: session,
            clock: widget.clock,
            isDemoPreview: true,
          ),
        ),
      );
    } on ApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } catch (_) {
      if (mounted) _showMessage('تعذّر فتح معاينة الباركود.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    final headerTitle = session == null
        ? (widget.allowEarlyLectures ? 'محاضرة أخرى' : 'إنشاء محاضرة')
        : (widget.isDemoPreview ? 'معاينة الباركود' : 'رمز الحضور');
    return Scaffold(
      appBar: barcodeAppBar(),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppScreenHeader(title: headerTitle),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 500),
                  child: session == null ? _buildForm() : _buildQr(session),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm() {
    final schedule = _schedule;
    if (_scheduleError case final error?) {
      return AppStatePlaceholder(
        icon: Icons.calendar_today_outlined,
        message: error is ApiException
            ? error.message
            : 'تعذّر تحميل جدول الفصل.',
        isError: true,
        action: TextButton(
          onPressed: _loadSchedule,
          child: const Text('إعادة المحاولة'),
        ),
      );
    }
    if (schedule == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final groups = schedule.lectures.map((item) => item.group).toSet();
    final kinds = schedule.lectures.map((item) => item.slot.kind).toSet();
    final kind = kinds.contains(_kind)
        ? _kind
        : (kinds.length == 1 ? kinds.single : null);
    final group = groups.contains(_group)
        ? _group
        : (groups.length == 1 ? groups.single : null);
    final now = widget.clock();
    final week = schedule.teachingWeekAt(now);
    final currentWeek =
        schedule.lectures.any((item) => item.slot.weekNumber == week)
        ? week
        : null;
    final next = group == null || kind == null
        ? null
        : widget.allowEarlyLectures
        ? schedule.nextPlannedLecture(now, group: group, kind: kind)
        : schedule.nextLecture(now, group: group, kind: kind);
    final displayWeek = next?.slot.weekNumber ?? currentWeek;
    final matchedEarly =
        widget.allowEarlyLectures &&
        next != null &&
        next.slot.weekNumber != currentWeek;
    final previewSample =
        !widget.allowEarlyLectures &&
            currentWeek == null &&
            widget.api is MockAttendanceApi
        ? schedule.lectures
              .where(
                (item) =>
                    (group == null || item.group == group) &&
                    (kind == null || item.slot.kind == kind),
              )
              .firstOrNull
        : null;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  key: ValueKey(group),
                  initialValue: group,
                  decoration: const InputDecoration(labelText: 'الفئة'),
                  items: [
                    for (final value in groups)
                      DropdownMenuItem(
                        value: value,
                        child: Text('الفئة $value'),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _group = value),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<LectureKind>(
                  key: ValueKey(kind),
                  initialValue: kind,
                  decoration: const InputDecoration(labelText: 'نوع المحاضرة'),
                  items: [
                    for (final value in kinds)
                      DropdownMenuItem(value: value, child: Text(value.label)),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) {
                          if (value != null) setState(() => _kind = value);
                        },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _lectureSummary(
          displayWeek,
          next,
          selectionComplete: group != null && kind != null,
          matchedEarly: matchedEarly,
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _busy || next == null
              ? null
              : () => _updateSession(
                  () => widget.api.startPlannedLecture(
                    teacher: widget.teacher,
                    lectureId: next.id,
                  ),
                ),
          icon: const Icon(Icons.qr_code_rounded),
          label: const Text('إظهار رمز الحضور'),
        ),
        if (previewSample != null) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => _openDemoPreview(schedule, previewSample),
            icon: const Icon(Icons.preview_outlined),
            label: const Text('معاينة شاشة الباركود'),
          ),
        ],
      ],
    );
  }

  Widget _lectureSummary(
    int? week,
    PlannedLecture? next, {
    required bool selectionComplete,
    bool matchedEarly = false,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final slot = next?.slot;
    final detail = slot != null
        ? '${slot.kind.label} · المحاضرة ${slot.lectureNumber}'
        : (selectionComplete && (week != null || widget.allowEarlyLectures)
              ? 'لا توجد محاضرة متاحة.'
              : null);
    return Card(
      margin: EdgeInsets.zero,
      color: colors.primaryContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.primary.withValues(alpha: 0.16)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Row(
            children: [
              Expanded(
                child: AnimatedSize(
                  alignment: AlignmentDirectional.centerStart,
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        week == null
                            ? 'لا يوجد أسبوع دراسي اليوم'
                            : 'الأسبوع $week',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: colors.onPrimaryContainer,
                          fontWeight: FontWeight.w800,
                          fontFeatures: AppTheme.tabular,
                        ),
                      ),
                      if (detail != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          detail,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onPrimaryContainer.withValues(
                              alpha: 0.88,
                            ),
                            fontFeatures: AppTheme.tabular,
                          ),
                        ),
                      ],
                      if (matchedEarly) ...[
                        const SizedBox(height: 4),
                        Text(
                          'تُطابَق تلقائياً مع جدول الفصل وتُسجَّل منتهية',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onPrimaryContainer.withValues(
                              alpha: 0.78,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              AppIconTile(
                size: 44,
                radius: 12,
                backgroundColor: colors.primary.withValues(alpha: 0.14),
                foregroundColor: colors.onPrimaryContainer,
                icon: const Icon(Icons.event_available_outlined),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQr(LectureSession session) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final now = widget.clock();
    final subject = widget.teacher.subjectName ?? _schedule?.subjectName;
    final errorStyle = OutlinedButton.styleFrom(
      foregroundColor: colors.error,
      side: BorderSide(color: colors.error.withValues(alpha: 0.45)),
    );
    // Keep 24px outer + 16px card horizontal padding so narrow 260px displays
    // keep a full 180x180 scannable QR code.
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        if (widget.isDemoPreview)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'رمز تجريبي للمعاينة',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w700,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (subject != null) ...[
                  Text(
                    subject,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  session.title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 18),
                if (session.isEnded)
                  _status(
                    session.endPendingSync
                        ? 'أُنهيت المحاضرة على هذا الجهاز. بانتظار المزامنة.'
                        : 'انتهت المحاضرة',
                    icon: Icons.event_busy_outlined,
                  )
                else if (_ending)
                  _status(
                    'جارٍ إنهاء المحاضرة…',
                    icon: Icons.hourglass_top_rounded,
                  )
                else if (session.fromOfflineCache)
                  _status(
                    'آخر حالة محفوظة. حدّث الحالة لعرض الرمز.',
                    icon: Icons.cloud_off_outlined,
                  )
                else if (session.qr.isExpiredAt(now))
                  _status(
                    'انتهت صلاحية الرمز',
                    icon: Icons.timer_off_outlined,
                  )
                else
                  _activeQr(session, now),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            if (!session.isEnded && session.fromOfflineCache)
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _refreshStoredSession(session),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('تحديث حالة المحاضرة'),
              )
            else if (!session.isEnded)
              OutlinedButton.icon(
                onPressed: _busy || !session.canRenewAt(now)
                    ? null
                    : () => _updateSession(
                        () => widget.api.renewSession(
                          teacher: widget.teacher,
                          sessionId: session.id,
                        ),
                      ),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('تجديد الرمز'),
              ),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (context) => TeacherAttendanceScreen(
                    api: widget.api,
                    teacher: widget.teacher,
                    session: session,
                  ),
                ),
              ),
              icon: const Icon(Icons.people_outline_rounded),
              label: const Text('عرض الحاضرين'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (!session.isEnded)
          Center(
            child: OutlinedButton(
              style: errorStyle,
              onPressed: _busy ? null : () => _confirmEnd(session),
              child: const Text('إنهاء المحاضرة'),
            ),
          )
        else if (session.endPendingSync)
          Center(
            child: TextButton(
              onPressed: _busy ? null : () => _endSession(session),
              child: const Text('إعادة محاولة المزامنة'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _status(String message, {required IconData icon}) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(
          children: [
            AppIconTile(
              size: 52,
              radius: 16,
              backgroundColor: colors.surfaceContainer,
              foregroundColor: colors.onSurfaceVariant,
              icon: Icon(icon, size: 26),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _refreshStoredSession(LectureSession session) =>
      _updateSession(() async {
        final sessions = await widget.api.getSessions(teacher: widget.teacher);
        final latest = sessions
            .where((item) => item.id == session.id)
            .firstOrNull;
        if (latest == null || latest.fromOfflineCache) {
          throw const ApiException(
            message: 'تعذّر الحصول على حالة المحاضرة من الخادم.',
            code: 'lectureStateUnavailable',
          );
        }
        return latest;
      });

  Widget _activeQr(LectureSession session, DateTime now) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final remaining = session.qr.expiresAt.difference(now);
    final seconds = (remaining.inMicroseconds / Duration.microsecondsPerSecond)
        .ceil();
    final count =
        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final size = math.min(234.0, constraints.maxWidth);
            return ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: QrImageView(
                key: ValueKey(session.qr.token),
                data: session.qr.encode(),
                size: size,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: AppTheme.petrolDeep,
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: Color(0xFF0E1D23),
                ),
                semanticsLabel: 'رمز حضور المحاضرة',
              ),
            );
          },
        ),
        const SizedBox(height: 14),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: colors.primaryContainer,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.timer_outlined,
                  size: 16,
                  color: colors.onPrimaryContainer,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text.rich(
                    TextSpan(
                      text: 'الوقت المتبقي  ',
                      children: [
                        TextSpan(
                          text: '\u2066$count\u2069',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontFeatures: AppTheme.tabular,
                          ),
                        ),
                      ],
                    ),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: colors.onPrimaryContainer,
                      fontFeatures: AppTheme.tabular,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmEnd(LectureSession session) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إنهاء المحاضرة؟'),
        content: const Text(
          'سيتوقف رمز الحضور. لا يمكن إعادة فتح المحاضرة أو إصدار رمز جديد لها.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('إنهاء نهائي'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) await _endSession(session);
  }

  Future<void> _endSession(LectureSession session) => _updateSession(
    () => widget.api.endSession(teacher: widget.teacher, session: session),
    ending: true,
  );
}
