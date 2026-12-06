import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/user.dart';
import '../../services/attendance_api.dart';
import '../../services/authenticated_attendance_api.dart';
import '../../services/teacher_visit_push.dart';
import '../../theme/app_theme.dart';
import '../../widgets/sign_out_button.dart';
import 'group_attendance_screen.dart';
import 'teacher_lecture_history_screen.dart';
import 'teacher_lecture_screen.dart';
import 'teacher_attendance_edit_screen.dart';
import 'teacher_semester_screen.dart';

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

  Future<void> _prepareSchedule() async {
    if (_preparingSchedule || _signingOut) return;
    _preparingSchedule = true;
    try {
      await widget.api.getSemesterSchedule(teacher: widget.user);
    } catch (_) {
      // The lecture form can use the existing timetable or request it again.
    } finally {
      _preparingSchedule = false;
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

  void _open(Widget screen, {bool fromDrawer = false}) {
    final navigator = Navigator.of(context);
    if (fromDrawer) navigator.pop();
    navigator.push(MaterialPageRoute<void>(builder: (context) => screen));
  }

  void _openSemester({bool fromDrawer = false}) => _open(
    TeacherSemesterScreen(api: widget.api, teacher: widget.user),
    fromDrawer: fromDrawer,
  );

  Widget _shortcut({
    required Widget icon,
    required String label,
    required VoidCallback onTap,
    String? tooltip,
  }) {
    final card = Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 96),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconTheme.merge(
                  data: IconThemeData(
                    color: Theme.of(context).brightness == Brightness.light
                        ? AppTheme.petrol
                        : Theme.of(context).colorScheme.primary,
                  ),
                  child: icon,
                ),
                const SizedBox(height: 8),
                Text(label),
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
    final dark = theme.brightness == Brightness.dark;
    final name = user.fullName?.trim();
    final subject = user.subjectName?.trim();

    return Scaffold(
      backgroundColor: dark ? colors.surface : AppTheme.dustyPink,
      onDrawerChanged: (open) {
        if (open) unawaited(_refreshVisits());
      },
      drawer: Drawer(
        shape: const RoundedRectangleBorder(),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 16),
            children: [
              Padding(
                padding: AppTheme.contentPadding,
                child: Text(
                  'القائمة الجانبية',
                  style: theme.textTheme.titleLarge,
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.calendar_month_outlined),
                title: const Text('جدول الفصل'),
                onTap: () => _openSemester(fromDrawer: true),
              ),
              ListTile(
                key: const ValueKey('teacher-visit-inbox'),
                leading: _visitBadge(),
                title: const Text('طلاب من فئة أخرى'),
                onTap: () {
                  Navigator.of(context).pop();
                  unawaited(_openVisits());
                },
              ),
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: const Text('الملف الشخصي'),
                onTap: () {
                  Navigator.of(context).pop();
                  widget.onOpenProfile();
                },
              ),
              const Divider(height: 1),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: SignOutButton(onSignOut: _signOut),
                ),
              ),
            ],
          ),
        ),
      ),
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,
        backgroundColor: dark ? colors.surface : AppTheme.dustyPink,
        title: Text(
          name == null || name.isEmpty ? 'المدرّس' : name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            onPressed: widget.onOpenProfile,
            tooltip: 'الملف الشخصي',
            icon: const Icon(Icons.person_outline),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            if (_showVisitNotice)
              MaterialBanner(
                content: const Text('لديك طلبات حضور من فئات أخرى.'),
                actions: [
                  TextButton(onPressed: _openVisits, child: const Text('عرض')),
                ],
              ),
            Expanded(
              child: ListView(
                padding: AppTheme.contentPadding,
                children: [
                  if (subject != null && subject.isNotEmpty) ...[
                    Text(
                      subject,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Card(
                    margin: EdgeInsets.zero,
                    color: AppTheme.petrol,
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _open(
                        TeacherLectureScreen(api: widget.api, teacher: user),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'إنشاء محاضرة',
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'عرض رمز الحضور',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            const DecoratedBox(
                              decoration: BoxDecoration(
                                color: AppTheme.coral,
                                borderRadius: BorderRadius.all(
                                  Radius.circular(14),
                                ),
                              ),
                              child: Padding(
                                padding: EdgeInsets.all(12),
                                child: Icon(
                                  Icons.qr_code_2,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      const gap = 12.0;
                      final width = constraints.maxWidth;
                      final tileWidth = width < 260 ? width : (width - gap) / 2;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final tile in [
                            _shortcut(
                              icon: const Icon(Icons.history),
                              label: 'سجل المحاضرات',
                              onTap: () => _open(
                                TeacherLectureHistoryScreen(
                                  api: widget.api,
                                  teacher: user,
                                ),
                              ),
                            ),
                            _shortcut(
                              icon: const Icon(Icons.table_chart_outlined),
                              label: 'جداول الفئات',
                              onTap: () => _open(
                                GroupAttendanceScreen(
                                  api: widget.api,
                                  teacher: user,
                                ),
                              ),
                            ),
                            _shortcut(
                              icon: const Icon(Icons.calendar_month_outlined),
                              label: 'جدول الفصل',
                              onTap: _openSemester,
                            ),
                            _shortcut(
                              icon: _visitBadge(),
                              label: 'طلاب من فئة أخرى',
                              onTap: _openVisits,
                              tooltip: 'طلبات الحضور',
                            ),
                          ])
                            SizedBox(width: tileWidth, child: tile),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  SignOutButton(onSignOut: _signOut),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
