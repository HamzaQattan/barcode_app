import 'package:flutter/material.dart';

import '../../models/subject_attendance.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_chrome.dart';

class StudentAttendanceSummaryScreen extends StatefulWidget {
  const StudentAttendanceSummaryScreen({super.key, required this.load});

  final Future<List<SubjectAttendance>> Function() load;

  @override
  State<StudentAttendanceSummaryScreen> createState() =>
      _StudentAttendanceSummaryScreenState();
}

class _StudentAttendanceSummaryScreenState
    extends State<StudentAttendanceSummaryScreen> {
  late Future<List<SubjectAttendance>> _summary;

  @override
  void initState() {
    super.initState();
    _summary = widget.load();
  }

  Future<void> _reload() async {
    final next = widget.load();
    setState(() => _summary = next);
    try {
      await next;
    } catch (_) {}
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
            const AppScreenHeader(title: 'حضورك حسب المادة'),
            Expanded(
              child: FutureBuilder<List<SubjectAttendance>>(
                future: _summary,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return AppLiquidRefresh(
                      onRefresh: _reload,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          const SizedBox(height: 64),
                          AppStatePlaceholder(
                            icon: Icons.cloud_off_rounded,
                            message: 'تعذّر تحميل ملخص الحضور.',
                            isError: true,
                            action: TextButton(
                              onPressed: _reload,
                              child: const Text('إعادة المحاولة'),
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  final subjects = snapshot.requireData;
                  if (subjects.isEmpty) {
                    return AppLiquidRefresh(
                      onRefresh: _reload,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: const [
                          SizedBox(height: 64),
                          AppStatePlaceholder(
                            icon: Icons.fact_check_outlined,
                            message: 'لا توجد محاضرات بحضور مؤكّد بعد.',
                          ),
                        ],
                      ),
                    );
                  }
                  return AppLiquidRefresh(
                    onRefresh: _reload,
                    child: ListView.separated(
                      padding: AppTheme.contentPadding,
                      physics: const AlwaysScrollableScrollPhysics(),
                      itemCount: subjects.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final subject = subjects[index];
                        return Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 540),
                            child: Card(
                              margin: EdgeInsets.zero,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 14,
                                ),
                                child: Row(
                                  children: [
                                    AppIconTile(
                                      backgroundColor: colors.primaryContainer,
                                      foregroundColor:
                                          colors.onPrimaryContainer,
                                      icon: const Icon(
                                        Icons.fact_check_outlined,
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            subject.subjectName,
                                            style: theme.textTheme.titleMedium,
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            'مرات الحضور المؤكّد: ${subject.confirmedCount}',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color:
                                                      colors.onSurfaceVariant,
                                                  fontFeatures:
                                                      AppTheme.tabular,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Text(
                                      '${subject.confirmedCount}',
                                      style: theme.textTheme.headlineSmall
                                          ?.copyWith(
                                            color: colors.primary,
                                            fontFeatures: AppTheme.tabular,
                                          ),
                                    ),
                                  ],
                                ),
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
  }
}
