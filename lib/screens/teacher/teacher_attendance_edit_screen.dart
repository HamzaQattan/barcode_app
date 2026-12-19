import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

import '../../models/attendance_visit.dart';
import '../../models/user.dart';
import '../../services/api_exception.dart';
import '../../services/attendance_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_chrome.dart';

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
  final _dismissedKeys = <String>{};
  Timer? _timer;
  bool _saving = false;
  bool _loading = false;

  String _visitKey(AttendanceVisit visit) =>
      '${visit.sessionId}-${visit.student.studentId}';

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
      final activeKeys = visits.map(_visitKey).toSet();
      _dismissedKeys.removeWhere((key) => !activeKeys.contains(key));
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

  Future<void> _pullRefresh() async {
    if (_saving || _loading) return;
    final next = _load();
    setState(() => _visits = next);
    try {
      await next;
    } catch (_) {}
  }

  Future<void> _review(
    AttendanceVisit visit,
    bool accept, {
    bool dismissed = false,
  }) async {
    final key = _visitKey(visit);
    if (_saving) {
      if (dismissed && mounted) {
        setState(() => _dismissedKeys.add(key));
      }
      return;
    }
    setState(() {
      _saving = true;
      if (dismissed) _dismissedKeys.add(key);
    });
    try {
      await widget.api.reviewAttendanceVisit(
        teacher: widget.teacher,
        sessionId: visit.sessionId,
        studentId: visit.student.studentId,
        accept: accept,
      );
      if (mounted) {
        setState(() {
          _visits = _load();
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _dismissedKeys.remove(key));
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
    appBar: barcodeAppBar(),
    body: SafeArea(
      top: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppScreenHeader(title: 'طلبات الحضور من غير فئة'),
          Expanded(
            child: FutureBuilder<List<AttendanceVisit>>(
              future: _visits,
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
                          icon: Icons.cloud_off_rounded,
                          message: error is ApiException
                              ? error.message
                              : 'تعذّر تحميل طلبات الحضور.',
                          isError: true,
                        ),
                      ],
                    ),
                  );
                }
                final rawVisits = snapshot.data;
                if (rawVisits == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                final visits = rawVisits
                    .where((item) => !_dismissedKeys.contains(_visitKey(item)))
                    .toList();
                if (visits.isEmpty) {
                  return AppLiquidRefresh(
                    onRefresh: _pullRefresh,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 64),
                        AppStatePlaceholder(
                          icon: Icons.inbox_outlined,
                          message: 'لا توجد طلبات حضور معلّقة.',
                        ),
                      ],
                    ),
                  );
                }
                return AppLiquidRefresh(
                  onRefresh: _pullRefresh,
                  child: SlidableAutoCloseBehavior(
                    child: ListView.separated(
                      padding: AppTheme.contentPadding,
                      physics: const AlwaysScrollableScrollPhysics(),
                      itemCount: visits.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final visit = visits[index];
                        return Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 560),
                            child: _VisitSlidableCard(
                              key: ValueKey(_visitKey(visit)),
                              visit: visit,
                              enabled: !_saving,
                              onReview: (accept, {bool dismissed = false}) =>
                                  _review(visit, accept, dismissed: dismissed),
                            ),
                          ),
                        );
                      },
                    ),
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

class _VisitSlidableCard extends StatefulWidget {
  const _VisitSlidableCard({
    super.key,
    required this.visit,
    required this.enabled,
    required this.onReview,
  });

  final AttendanceVisit visit;
  final bool enabled;
  final void Function(bool accept, {bool dismissed}) onReview;

  @override
  State<_VisitSlidableCard> createState() => _VisitSlidableCardState();
}

class _VisitSlidableCardState extends State<_VisitSlidableCard>
    with SingleTickerProviderStateMixin {
  late final SlidableController _controller = SlidableController(this);
  bool _armedForAccept = false;

  @override
  void initState() {
    super.initState();
    _controller.animation.addListener(_trackPaneState);
  }

  void _trackPaneState() {
    if (_controller.ratio.abs() < 0.05 && _armedForAccept) {
      setState(() => _armedForAccept = false);
    }
  }

  @override
  void dispose() {
    _controller.animation.removeListener(_trackPaneState);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visit = widget.visit;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final originalGroup =
        visit.originalGroupNumber ?? visit.student.groupNumber;
    final attendedGroup = visit.attendedGroupNumber;
    final date = visit.lectureDate ?? visit.student.scannedAt;
    final numericDate = date == null ? '—' : formatNumericDate(date);

    final tokens = AppTheme.tokensOf(context);
    final isDark = theme.brightness == Brightness.dark;
    final acceptBg = isDark ? const Color(0xFF136B52) : tokens.success;
    final rejectBg = isDark ? const Color(0xFF9E1F36) : tokens.danger;

    final actionPane = ActionPane(
      extentRatio: 0.44,
      dragDismissible: _armedForAccept,
      motion: const DrawerMotion(),
      dismissible: DismissiblePane(
        dismissThreshold: 0.58,
        confirmDismiss: () async {
          if (!widget.enabled) return false;
          widget.onReview(true, dismissed: true);
          return false;
        },
        onDismissed: () {},
      ),
      children: [
        CustomSlidableAction(
          onPressed: widget.enabled ? (_) => widget.onReview(true) : null,
          backgroundColor: acceptBg,
          foregroundColor: Colors.white,
          borderRadius: BorderRadius.circular(10),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: const Tooltip(
            message: 'قبول الطلب',
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.check_rounded, size: 22),
                SizedBox(height: 4),
                Text(
                  'قبول',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
              ],
            ),
          ),
        ),
        CustomSlidableAction(
          onPressed: widget.enabled ? (_) => widget.onReview(false) : null,
          backgroundColor: rejectBg,
          foregroundColor: Colors.white,
          borderRadius: BorderRadius.circular(10),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: const Tooltip(
            message: 'رفض الطلب',
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.close_rounded, size: 22),
                SizedBox(height: 4),
                Text(
                  'رفض',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    return Listener(
      onPointerUp: (_) {
        if (!_armedForAccept && _controller.ratio.abs() >= 0.22) {
          setState(() => _armedForAccept = true);
        }
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Slidable(
          key: ValueKey(
            'slidable-${visit.sessionId}-${visit.student.studentId}',
          ),
          controller: _controller,
          enabled: widget.enabled,
          startActionPane: isRtl ? actionPane : null,
          endActionPane: isRtl ? null : actionPane,
          child: Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          visit.student.fullName,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        numericDate,
                        textDirection: TextDirection.ltr,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                          fontFeatures: AppTheme.tabular,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Divider(),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _InfoItem(
                          label: 'فئة الطالب',
                          value: originalGroup ?? '—',
                          accentColor: colors.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _InfoItem(
                          label: 'الفئة التي حضر بها',
                          value: attendedGroup ?? '—',
                          accentColor: colors.secondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoItem extends StatelessWidget {
  const _InfoItem({
    required this.label,
    required this.value,
    required this.accentColor,
  });

  final String label;
  final String value;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            color: accentColor,
            fontFeatures: AppTheme.tabular,
          ),
        ),
      ],
    );
  }
}
