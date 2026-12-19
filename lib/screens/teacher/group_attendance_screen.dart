import 'package:flutter/material.dart';

import '../../models/group_attendance_table.dart';
import '../../models/student_options.dart';
import '../../models/user.dart';
import '../../services/api_exception.dart';
import '../../services/attendance_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_chrome.dart';

class GroupAttendanceScreen extends StatefulWidget {
  const GroupAttendanceScreen({
    super.key,
    required this.api,
    required this.teacher,
  });

  final AttendanceApi api;
  final User teacher;

  @override
  State<GroupAttendanceScreen> createState() => _GroupAttendanceScreenState();
}

class _GroupAttendanceScreenState extends State<GroupAttendanceScreen> {
  late String _year;
  late String _group;
  Future<GroupAttendanceTable>? _table;
  List<String>? _courseGroups;
  bool _loadingCourse = false;
  String? _courseError;

  @override
  void initState() {
    super.initState();
    _year = StudentOptions.years.keys.first;
    _group = StudentOptions.groupsByYear[_year]!.first;
    if (widget.teacher.subjectName != null) {
      _loadCourse();
    } else {
      _table = _requestTable();
    }
  }

  Future<void> _loadCourse() async {
    setState(() {
      _loadingCourse = true;
      _courseError = null;
    });
    try {
      final plan = await widget.api.getSemesterSchedule(
        teacher: widget.teacher,
      );
      final groups = plan.lectures.map((item) => item.group).toSet().toList();
      if (!mounted) return;
      setState(() {
        _year = plan.studyYear;
        _courseGroups = groups;
        _loadingCourse = false;
        if (groups.isEmpty) return;
        _group = groups.first;
        _table = _requestTable();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingCourse = false;
        _courseError = error is ApiException
            ? error.message
            : 'تعذّر تحميل فئات المادة.';
      });
    }
  }

  Future<GroupAttendanceTable> _requestTable() => widget.api
      .getGroupAttendance(
        teacher: widget.teacher,
        studyYear: _year,
        groupNumber: _group,
      )
      .timeout(const Duration(seconds: 10));

  void _selectYear(String? year) {
    if (year == null || year == _year) return;
    setState(() {
      _year = year;
      _group = StudentOptions.groupsByYear[year]!.first;
      _table = _requestTable();
    });
  }

  void _selectGroup(String? group) {
    if (group == null || group == _group) return;
    setState(() {
      _group = group;
      _table = _requestTable();
    });
  }

  Future<void> _refresh() async {
    if (_loadingCourse) return;
    if (widget.teacher.subjectName != null && _courseGroups == null) {
      await _loadCourse();
    } else if (_courseGroups?.isEmpty != true) {
      final next = _requestTable();
      setState(() => _table = next);
      try {
        await next;
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: barcodeAppBar(),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AppScreenHeader(title: 'جداول الفئات'),
            Expanded(
              child: AppLiquidRefresh(
                onRefresh: _refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: AppTheme.contentPadding,
                  children: _loadingCourse
                      ? const [
                          Padding(
                            padding: EdgeInsets.symmetric(vertical: 48),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                        ]
                      : _courseError != null
                      ? [
                          AppStatePlaceholder(
                            icon: Icons.cloud_off_rounded,
                            message: _courseError!,
                            isError: true,
                            action: TextButton(
                              onPressed: _refresh,
                              child: const Text('إعادة المحاولة'),
                            ),
                          ),
                        ]
                      : _courseGroups?.isEmpty == true
                      ? const [
                          AppStatePlaceholder(
                            icon: Icons.table_chart_outlined,
                            message: 'لم يربط القسم فئات بهذه المادة بعد.',
                          ),
                        ]
                      : [
                          Card(
                            margin: EdgeInsets.zero,
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (_courseGroups != null)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 12,
                                      ),
                                      child: Text(
                                        StudentOptions.years[_year] ??
                                            'السنة $_year',
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(color: colors.primary),
                                      ),
                                    )
                                  else ...[
                                    DropdownButtonFormField<String>(
                                      decoration: const InputDecoration(
                                        labelText: 'السنة الدراسية',
                                      ),
                                      initialValue: _year,
                                      isExpanded: true,
                                      items: [
                                        for (final entry
                                            in StudentOptions.years.entries)
                                          DropdownMenuItem(
                                            value: entry.key,
                                            child: Text(entry.value),
                                          ),
                                      ],
                                      onChanged: _selectYear,
                                    ),
                                    const SizedBox(height: 12),
                                  ],
                                  DropdownButtonFormField<String>(
                                    key: ValueKey(_year),
                                    decoration: const InputDecoration(
                                      labelText: 'الفئة',
                                    ),
                                    initialValue: _group,
                                    isExpanded: true,
                                    items: [
                                      for (final group
                                          in _courseGroups ??
                                              StudentOptions
                                                  .groupsByYear[_year]!)
                                        DropdownMenuItem(
                                          value: group,
                                          child: Text('الفئة $group'),
                                        ),
                                    ],
                                    onChanged: _selectGroup,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          FutureBuilder<GroupAttendanceTable>(
                            future: _table,
                            builder: (context, snapshot) {
                              if (snapshot.connectionState !=
                                  ConnectionState.done) {
                                return const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 32),
                                  child: Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                );
                              }
                              final error = snapshot.error;
                              if (error != null) {
                                return AppStatePlaceholder(
                                  icon: Icons.cloud_off_rounded,
                                  message: error is ApiException
                                      ? error.message
                                      : 'تعذّر تحميل جدول الفئة.',
                                  isError: true,
                                  action: TextButton(
                                    onPressed: _refresh,
                                    child: const Text('إعادة المحاولة'),
                                  ),
                                );
                              }

                              final table = snapshot.data!;
                              if (table.students.isEmpty) {
                                return const AppStatePlaceholder(
                                  icon: Icons.people_outline_rounded,
                                  message:
                                      'لا توجد أسماء مسجّلة لهذه الفئة بعد.',
                                );
                              }
                              return _GroupAttendanceGrid(table: table);
                            },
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
}

class _GroupAttendanceGrid extends StatefulWidget {
  const _GroupAttendanceGrid({required this.table});

  final GroupAttendanceTable table;

  @override
  State<_GroupAttendanceGrid> createState() => _GroupAttendanceGridState();
}

class _GroupAttendanceGridState extends State<_GroupAttendanceGrid> {
  late final _GroupAttendanceRows _rows;

  @override
  void initState() {
    super.initState();
    _rows = _GroupAttendanceRows(widget.table);
  }

  @override
  void didUpdateWidget(covariant _GroupAttendanceGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.table != widget.table) _rows.update(widget.table);
  }

  @override
  void dispose() {
    _rows.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final table = widget.table;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    _rows.updateColors(
      present: AppTheme.successColor(context),
      muted: colors.onSurfaceVariant,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (table.columns.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'لا توجد أعمدة حضور لهذه الفئة بعد.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        DataTableTheme(
          data: DataTableThemeData(
            headingRowColor: WidgetStatePropertyAll(
              AppTheme.tokensOf(context).heroStart,
            ),
            headingTextStyle: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
            ),
          ),
          child: PaginatedDataTable(
            header: Text(
              'عدد الطلاب: ${table.students.length}',
              style: theme.textTheme.titleMedium?.copyWith(
                fontFeatures: AppTheme.tabular,
              ),
            ),
            headingRowHeight:
                16.0 + MediaQuery.textScalerOf(context).scale(20) * 2,
            showEmptyRows: false,
            columns: [
              const DataColumn(label: Text('الطالب')),
              for (final column in table.columns)
                DataColumn(
                  label: Text(
                    'الأسبوع ${column.slot.weekNumber} · ${column.slot.kind.label}\n'
                    'المحاضرة ${column.slot.lectureNumber}',
                    style: const TextStyle(fontFeatures: AppTheme.tabular),
                  ),
                ),
            ],
            source: _rows,
          ),
        ),
      ],
    );
  }
}

class _GroupAttendanceRows extends DataTableSource {
  _GroupAttendanceRows(this._table);

  GroupAttendanceTable _table;
  Color _presentColor = AppTheme.successLight;
  Color _mutedColor = AppTheme.mutedLight;

  void update(GroupAttendanceTable table) {
    _table = table;
    notifyListeners();
  }

  void updateColors({required Color present, required Color muted}) {
    _presentColor = present;
    _mutedColor = muted;
  }

  @override
  DataRow? getRow(int index) {
    if (index >= _table.students.length) return null;
    final student = _table.students[index];
    return DataRow(
      key: ValueKey(student.id),
      cells: [
        DataCell(
          Text(
            student.fullName,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        for (final column in _table.columns)
          DataCell(
            switch (column.statusFor(student.id)) {
              GroupAttendanceStatus.present => Text(
                'حاضر',
                style: TextStyle(
                  color: _presentColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
              GroupAttendanceStatus.notRecorded => Text(
                'غير مسجّل',
                style: TextStyle(color: _mutedColor),
              ),
              GroupAttendanceStatus.notApplicable => Text(
                '—',
                semanticsLabel: 'لا ينطبق',
                style: TextStyle(color: _mutedColor),
              ),
            },
          ),
      ],
    );
  }

  @override
  int get rowCount => _table.students.length;

  @override
  bool get isRowCountApproximate => false;

  @override
  int get selectedRowCount => 0;
}
