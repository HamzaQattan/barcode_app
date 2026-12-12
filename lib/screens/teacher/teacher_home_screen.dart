import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/semester_schedule.dart';
import '../../models/user.dart';
import '../../services/api_exception.dart';
import '../../services/attendance_api.dart';
import '../../services/authenticated_attendance_api.dart';
import '../../services/teacher_visit_push.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/sign_out_button.dart';
import 'group_attendance_screen.dart';
import 'teacher_attendance_edit_screen.dart';
import 'teacher_lecture_history_screen.dart';
import 'teacher_lecture_screen.dart';
import 'teacher_semester_screen.dart';

enum _LectureStartChoice { defaultLecture, otherLecture }

class TeacherHomeScreen extends StatefulWidget {
  const TeacherHomeScreen({
    super.key,
    required this.user,
    required this.api,
    required this.onSignOut,
    required this.onOpenProfile,
    this.visitPush,
  });

  final User user;
  final AttendanceApi api;
  final Future<void> Function() onSignOut;
  final VoidCallback onOpenProfile;
  final TeacherVisitPush? visitPush;

  @override
  State<TeacherHomeScreen> createState() => _TeacherHomeScreenState();
}

class _TeacherHomeScreenState extends State<TeacherHomeScreen>
    with WidgetsBindingObserver {
  Timer? _timer;
  Timer? _noticeTimer;
  bool _showVisitNotice = false;
  int _pending = 0;
  int _inboxRevision = 0;
  Future<void>? _refreshing;
  bool _syncingLectures = false;
  bool _preparingSchedule = false;
  bool _skippingLecture = false;
  bool _startingLecture = false;
  SemesterSchedule? _schedule;
  bool _inInbox = false;
  bool _signingOut = false;
  bool _bindingPush = false;
  String? _registeredInstallation;
  final _notifiedCycles = <String>{};
  final _openedCycles = <String>{};
  StreamSubscription<VisitPushEvent>? _foregroundPush;
  StreamSubscription<VisitPushEvent>? _pushTaps;
  StreamSubscription<String>? _pushRegistration;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final push = widget.visitPush;
    if (push != null) {
      _foregroundPush = push.foreground.listen(_handleForegroundPush);
      _pushTaps = push.opened.listen(_handlePushTap);
      _pushRegistration = push.registrationChanges.listen(
        (id) => unawaited(_bindPush(installationId: id)),
        onError: (Object _) {},
      );
      unawaited(_openInitialNotification(push));
      unawaited(_bindPush(askPermission: true));
    }
    _refreshDashboard();
    unawaited(_prepareSchedule());
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _refreshDashboard();
        if (_registeredInstallation == null) unawaited(_bindPush());
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _noticeTimer?.cancel();
    unawaited(_foregroundPush?.cancel());
    unawaited(_pushTaps?.cancel());
    unawaited(_pushRegistration?.cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshDashboard();
      unawaited(_prepareSchedule());
      unawaited(_bindPush());
    }
  }

  void _refreshDashboard() {
    unawaited(_refreshVisits());
    unawaited(_syncLectures());
  }

  Future<void> _pullRefresh() async {
    await Future.wait([_refreshVisits(), _prepareSchedule(), _syncLectures()]);
  }

  Future<void> _prepareSchedule() async {
    if (_preparingSchedule || _signingOut) return;
    _preparingSchedule = true;
    try {
      final schedule = await widget.api.getSemesterSchedule(
        teacher: widget.user,
      );
      if (mounted && !_signingOut) {
        setState(() => _schedule = schedule);
      }
    } catch (_) {
      // The lecture form can use the existing timetable or request it again.
    } finally {
      _preparingSchedule = false;
    }
  }

  PlannedLecture? _nextPlannedLecture() =>
      _schedule?.nextScheduledLecture(DateTime.now());

  Future<void> _onTapCreateLecture() async {
    if (_startingLecture || _signingOut) return;
    final nextLecture = _nextPlannedLecture();
    if (nextLecture == null) {
      await _open(
        TeacherLectureScreen(
          api: widget.api,
          teacher: widget.user,
          allowEarlyLectures: true,
        ),
        refreshScheduleOnReturn: true,
      );
      return;
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final choice = await showModalBottomSheet<_LectureStartChoice>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'إنشاء محاضرة',
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 14),
              Card(
                margin: EdgeInsets.zero,
                color: colors.primaryContainer,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: colors.primary.withValues(alpha: 0.2),
                  ),
                ),
                child: ListTile(
                  key: const ValueKey('start-default-lecture'),
                  leading: AppIconTile(
                    size: 42,
                    radius: 12,
                    backgroundColor: colors.primary,
                    foregroundColor: colors.onPrimary,
                    icon: const Icon(Icons.qr_code_2_rounded),
                  ),
                  title: Text(
                    'المحاضرة الافتراضية',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  subtitle: Text(
                    'الفئة ${nextLecture.group} · ${nextLecture.slot.kind.label} · المحاضرة ${nextLecture.slot.lectureNumber} · الأسبوع ${nextLecture.slot.weekNumber}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onPrimaryContainer.withValues(alpha: 0.85),
                      fontFeatures: AppTheme.tabular,
                    ),
                  ),
                  trailing: Icon(
                    Icons.chevron_left_rounded,
                    color: colors.onPrimaryContainer,
                  ),
                  onTap: () => Navigator.of(sheetContext)
                      .pop(_LectureStartChoice.defaultLecture),
                ),
              ),
              const SizedBox(height: 10),
              Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  key: const ValueKey('start-other-lecture'),
                  leading: AppIconTile(
                    size: 42,
                    radius: 12,
                    backgroundColor: colors.secondaryContainer,
                    foregroundColor: colors.onSecondaryContainer,
                    icon: const Icon(Icons.tune_rounded),
                  ),
                  title: const Text('محاضرة أخرى'),
                  subtitle: const Text('اختيار فئة ونوع محاضرة من جدول الفصل'),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () => Navigator.of(sheetContext)
                      .pop(_LectureStartChoice.otherLecture),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (!mounted || choice == null) return;
    switch (choice) {
      case _LectureStartChoice.defaultLecture:
        await _startDefaultLecture(nextLecture);
      case _LectureStartChoice.otherLecture:
        await _open(
          TeacherLectureScreen(
            api: widget.api,
            teacher: widget.user,
            allowEarlyLectures: true,
          ),
          refreshScheduleOnReturn: true,
        );
    }
  }

  Future<void> _startDefaultLecture(PlannedLecture lecture) async {
    if (_startingLecture || _signingOut) return;
    setState(() => _startingLecture = true);
    try {
      final session = await widget.api.startPlannedLecture(
        teacher: widget.user,
        lectureId: lecture.id,
      );
      if (!mounted) return;
      setState(() {
        _schedule = _schedule?.withLectureStatus(
          lecture.id,
          PlannedLectureStatus.started,
        );
      });
      await _open(
        TeacherLectureScreen(
          api: widget.api,
          teacher: widget.user,
          initialSession: session,
        ),
        refreshScheduleOnReturn: true,
      );
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
        unawaited(_prepareSchedule());
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذّر بدء المحاضرة. حاول مرة أخرى.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _startingLecture = false);
    }
  }

  Future<void> _skipNextLecture(PlannedLecture lecture) async {
    if (_skippingLecture || _signingOut) return;
    final confirmed = await showDialog<bool>(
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
    if (!mounted || confirmed != true || _skippingLecture) return;
    setState(() => _skippingLecture = true);
    try {
      await widget.api.skipPlannedLecture(
        teacher: widget.user,
        lectureId: lecture.id,
      );
      if (mounted) {
        setState(() {
          _schedule = _schedule?.withLectureStatus(
            lecture.id,
            PlannedLectureStatus.skipped,
          );
        });
        unawaited(_prepareSchedule());
      }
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
      if (mounted) setState(() => _skippingLecture = false);
    }
  }

  Future<void> _syncLectures() async {
    if (_syncingLectures || _signingOut) return;
    _syncingLectures = true;
    try {
      await widget.api.syncPendingLectures(teacher: widget.user);
    } catch (_) {
      // Pending starts and endings stay queued until the next retry.
    } finally {
      _syncingLectures = false;
    }
  }

  Future<void> _bindPush({
    bool askPermission = false,
    String? installationId,
  }) async {
    final push = widget.visitPush;
    final api = widget.api;
    if (_bindingPush ||
        _signingOut ||
        push == null ||
        api is! AuthenticatedAttendanceApi) {
      return;
    }
    _bindingPush = true;
    try {
      final id =
          installationId ??
          await push.registrationId(askPermission: askPermission);
      if (!mounted ||
          _signingOut ||
          id == null ||
          id == _registeredInstallation) {
        return;
      }
      await (api as AuthenticatedAttendanceApi)
          .registerTeacherNotificationDevice(
            teacher: widget.user,
            installationId: id,
          );
      _registeredInstallation = id;
    } catch (_) {
      _registeredInstallation = null;
    } finally {
      _bindingPush = false;
    }
  }

  Future<void> _openInitialNotification(TeacherVisitPush push) async {
    try {
      final event = await push.initialEvent();
      if (event != null) _handlePushTap(event);
    } catch (_) {
      // The inbox is available from the drawer.
    }
  }

  Future<void> _refreshVisits() {
    if (_signingOut) return Future.value();
    return _refreshing ??= _loadVisits().whenComplete(() => _refreshing = null);
  }

  Future<void> _loadVisits() async {
    final revision = _inboxRevision;
    try {
      final visits = await widget.api.getAttendanceVisits(teacher: widget.user);
      if (revision == _inboxRevision) {
        _updateCount(
          visits.map((visit) => visit.student.studentId).toSet().length,
        );
      }
    } catch (_) {
      // Retain the last count when connectivity is interrupted.
    }
  }

  void _updateCountFromInbox(int count) {
    _inboxRevision++;
    _updateCount(count);
  }

  void _updateCount(int count) {
    if (!mounted || _signingOut || _pending == count) return;
    final firstRequest = _pending == 0 && count > 0;
    setState(() => _pending = count);
    if (count == 0) _hideInboxAlert();
    if (firstRequest && widget.visitPush == null) _showInboxAlert();
  }

  void _handleForegroundPush(VisitPushEvent event) {
    if (!mounted ||
        _signingOut ||
        event.teacherId != widget.user.id ||
        !_rememberCycle(_notifiedCycles, event.cycleId)) {
      return;
    }
    unawaited(_refreshVisits().then((_) => _showInboxAlert()));
  }

  void _handlePushTap(VisitPushEvent event) {
    if (!mounted ||
        _signingOut ||
        event.teacherId != widget.user.id ||
        !_rememberCycle(_openedCycles, event.cycleId)) {
      return;
    }
    _rememberCycle(_notifiedCycles, event.cycleId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_signingOut) unawaited(_openVisits());
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  bool _rememberCycle(Set<String> cycles, String id) {
    if (!cycles.add(id)) return false;
    if (cycles.length > 32) cycles.remove(cycles.first);
    return true;
  }

  void _showInboxAlert() {
    if (!mounted ||
        _inInbox ||
        _signingOut ||
        _pending == 0 ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    _noticeTimer?.cancel();
    if (!_showVisitNotice) setState(() => _showVisitNotice = true);
    _noticeTimer = Timer(const Duration(seconds: 4), _hideInboxAlert);
  }

  void _hideInboxAlert() {
    _noticeTimer?.cancel();
    if (mounted && _showVisitNotice) {
      setState(() => _showVisitNotice = false);
    }
  }

  Future<void> _openVisits() async {
    if (_inInbox || _signingOut) return;
    _inInbox = true;
    _hideInboxAlert();
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (context) => TeacherAttendanceVisitsScreen(
            api: widget.api,
            teacher: widget.user,
            onPendingCountChanged: _updateCountFromInbox,
          ),
        ),
      );
    } finally {
      _inInbox = false;
    }
    if (mounted) await _refreshVisits();
  }

  Future<void> _signOut() async {
    _signingOut = true;
    try {
      await widget.onSignOut();
    } catch (_) {
      _signingOut = false;
      rethrow;
    }
    final push = widget.visitPush;
    if (push != null) {
      // The authenticated logout also unbinds the device on the server.
      unawaited(push.unregister().catchError((Object _) {}));
    }
  }

  Widget _visitBadge() => Badge.count(
    count: _pending,
    isLabelVisible: _pending > 0,
    backgroundColor: AppTheme.burgundy,
    textColor: Colors.white,
    child: const Icon(Icons.notifications_outlined),
  );

  Future<void> _open(
    Widget screen, {
    bool fromDrawer = false,
    bool refreshScheduleOnReturn = false,
  }) async {
    final navigator = Navigator.of(context);
    if (fromDrawer) navigator.pop();
    await navigator.push(MaterialPageRoute<void>(builder: (context) => screen));
    if (mounted && refreshScheduleOnReturn) {
      unawaited(_prepareSchedule());
    }
  }

  void _openSemester({bool fromDrawer = false}) => unawaited(
    _open(
      TeacherSemesterScreen(api: widget.api, teacher: widget.user),
      fromDrawer: fromDrawer,
      refreshScheduleOnReturn: true,
    ),
  );

  Widget _shortcut({
    required Widget icon,
    required String label,
    required VoidCallback onTap,
    required Color iconBackground,
    required Color iconForeground,
    String? tooltip,
  }) {
    final theme = Theme.of(context);
    final card = Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 112),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                AppIconTile(
                  size: 42,
                  radius: 12,
                  backgroundColor: iconBackground,
                  foregroundColor: iconForeground,
                  icon: icon,
                ),
                const SizedBox(height: 14),
                Text(
                  label,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? card : Tooltip(message: tooltip, child: card);
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final subject = user.subjectName?.trim();
    final nextLecture = _nextPlannedLecture();

    return Scaffold(
      onDrawerChanged: (open) {
        if (open) unawaited(_refreshVisits());
      },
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
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'القائمة الجانبية',
                            style: theme.textTheme.titleLarge,
                          ),
                          if (subject != null && subject.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              subject,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const Divider(),
                    const SizedBox(height: 8),
                    ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      leading: const Icon(Icons.calendar_month_outlined),
                      title: const Text('جدول الفصل'),
                      onTap: () => _openSemester(fromDrawer: true),
                    ),
                    ListTile(
                      key: const ValueKey('teacher-visit-inbox'),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      leading: _visitBadge(),
                      title: const Text('طلاب من فئة أخرى'),
                      onTap: () {
                        Navigator.of(context).pop();
                        unawaited(_openVisits());
                      },
                    ),
                    ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      leading: const Icon(Icons.person_outline_rounded),
                      title: const Text('الملف الشخصي'),
                      onTap: () {
                        Navigator.of(context).pop();
                        widget.onOpenProfile();
                      },
                    ),
                  ],
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SignOutButton(onSignOut: _signOut),
                ),
              ),
            ],
          ),
        ),
      ),
      appBar: barcodeAppBar(
        actions: [
          IconButton(
            onPressed: widget.onOpenProfile,
            tooltip: 'الملف الشخصي',
            icon: const Icon(Icons.person_outline_rounded),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            const AppDateStrip(),
            if (_showVisitNotice)
              MaterialBanner(
                backgroundColor: colors.tertiaryContainer,
                leading: Icon(
                  Icons.notifications_active_outlined,
                  color: colors.onTertiaryContainer,
                ),
                content: Text(
                  'لديك طلبات حضور من فئات أخرى.',
                  style: TextStyle(
                    color: colors.onTertiaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                actions: [
                  TextButton(onPressed: _openVisits, child: const Text('عرض')),
                ],
              ),
            Expanded(
              child: AppLiquidRefresh(
                onRefresh: _pullRefresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: AppTheme.contentPadding,
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (subject != null && subject.isNotEmpty) ...[
                              Text(
                                subject,
                                style: theme.textTheme.headlineSmall,
                              ),
                              const SizedBox(height: 16),
                            ],
                            // Primary lecture card with next group & compact skip action inside
                            Container(
                              decoration: BoxDecoration(
                                gradient: petrolHeroGradient(context),
                                borderRadius: BorderRadius.circular(22),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Material(
                                type: MaterialType.transparency,
                                child: InkWell(
                                  onTap: _startingLecture
                                      ? null
                                      : () => unawaited(_onTapCreateLecture()),
                                  child: Stack(
                                    children: [
                                      Positioned.fill(
                                        child: CustomPaint(
                                          painter:
                                              QrArchitecturalPatternPainter(
                                                color: Colors.white.withValues(
                                                  alpha: 0.1,
                                                ),
                                                isRtl: isRtl,
                                              ),
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.all(20),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        'إنشاء محاضرة',
                                                        style: theme
                                                            .textTheme
                                                            .titleLarge
                                                            ?.copyWith(
                                                              color:
                                                                  Colors.white,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                            ),
                                                      ),
                                                      const SizedBox(height: 4),
                                                      Text(
                                                        nextLecture != null
                                                            ? 'الفئة ${nextLecture.group}'
                                                            : 'عرض رمز الحضور',
                                                        style: theme
                                                            .textTheme
                                                            .bodyMedium
                                                            ?.copyWith(
                                                              color: Colors
                                                                  .white
                                                                  .withValues(
                                                                    alpha: 0.9,
                                                                  ),
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                              fontFeatures:
                                                                  AppTheme
                                                                      .tabular,
                                                            ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                const SizedBox(width: 14),
                                                const DecoratedBox(
                                                  decoration: BoxDecoration(
                                                    color: AppTheme.coral,
                                                    borderRadius:
                                                        BorderRadius.all(
                                                          Radius.circular(16),
                                                        ),
                                                  ),
                                                  child: SizedBox(
                                                    width: 52,
                                                    height: 52,
                                                    child: Icon(
                                                      Icons.qr_code_2_rounded,
                                                      color: Colors.white,
                                                      size: 28,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            if (nextLecture != null) ...[
                                              const SizedBox(height: 14),
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      '${nextLecture.slot.kind.label} · المحاضرة ${nextLecture.slot.lectureNumber}',
                                                      style: theme
                                                          .textTheme
                                                          .bodySmall
                                                          ?.copyWith(
                                                            color: Colors.white
                                                                .withValues(
                                                                  alpha: 0.78,
                                                                ),
                                                            fontFeatures:
                                                                AppTheme
                                                                    .tabular,
                                                          ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 10),
                                                  TextButton.icon(
                                                    key: const ValueKey(
                                                      'home-skip-lecture',
                                                    ),
                                                    style: TextButton.styleFrom(
                                                      foregroundColor:
                                                          Colors.white,
                                                      backgroundColor: Colors
                                                          .white
                                                          .withValues(
                                                            alpha: 0.16,
                                                          ),
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 12,
                                                            vertical: 6,
                                                          ),
                                                      minimumSize: const Size(
                                                        0,
                                                        34,
                                                      ),
                                                      tapTargetSize:
                                                          MaterialTapTargetSize
                                                              .shrinkWrap,
                                                      shape: RoundedRectangleBorder(
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              10,
                                                            ),
                                                      ),
                                                    ),
                                                    onPressed: _skippingLecture
                                                        ? null
                                                        : () =>
                                                              _skipNextLecture(
                                                                nextLecture,
                                                              ),
                                                    icon: const Icon(
                                                      Icons.skip_next_rounded,
                                                      size: 16,
                                                    ),
                                                    label: const Text(
                                                      'تخطي',
                                                      style: TextStyle(
                                                        fontSize: 13,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                const gap = 12.0;
                                final width = constraints.maxWidth;
                                final tileWidth =
                                    width < 260 ? width : (width - gap) / 2;
                                return Wrap(
                                  spacing: gap,
                                  runSpacing: gap,
                                  children: [
                                    for (final tile in [
                                      _shortcut(
                                        icon: const Icon(Icons.history_rounded),
                                        label: 'سجل المحاضرات',
                                        iconBackground: colors.primaryContainer,
                                        iconForeground:
                                            colors.onPrimaryContainer,
                                        onTap: () => unawaited(
                                          _open(
                                            TeacherLectureHistoryScreen(
                                              api: widget.api,
                                              teacher: user,
                                            ),
                                          ),
                                        ),
                                      ),
                                      _shortcut(
                                        icon: const Icon(
                                          Icons.table_chart_outlined,
                                        ),
                                        label: 'جداول الفئات',
                                        iconBackground: colors.primaryContainer,
                                        iconForeground:
                                            colors.onPrimaryContainer,
                                        onTap: () => unawaited(
                                          _open(
                                            GroupAttendanceScreen(
                                              api: widget.api,
                                              teacher: user,
                                            ),
                                          ),
                                        ),
                                      ),
                                      _shortcut(
                                        icon: const Icon(
                                          Icons.calendar_month_outlined,
                                        ),
                                        label: 'جدول الفصل',
                                        iconBackground:
                                            colors.secondaryContainer,
                                        iconForeground:
                                            colors.onSecondaryContainer,
                                        onTap: _openSemester,
                                      ),
                                      _shortcut(
                                        icon: _visitBadge(),
                                        label: 'طلاب من فئة أخرى',
                                        iconBackground:
                                            colors.tertiaryContainer,
                                        iconForeground:
                                            colors.onTertiaryContainer,
                                        onTap: _openVisits,
                                        tooltip: 'طلبات الحضور',
                                      ),
                                    ])
                                      SizedBox(width: tileWidth, child: tile),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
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
              constraints: const BoxConstraints(maxWidth: 560),
              child: Align(
                heightFactor: 1,
                alignment: AlignmentDirectional.centerStart,
                child: SignOutButton(onSignOut: _signOut),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
