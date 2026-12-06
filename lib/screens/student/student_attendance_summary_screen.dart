import 'package:flutter/material.dart';

import '../../models/subject_attendance.dart';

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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('حضورك حسب المادة')),
    body: FutureBuilder<List<SubjectAttendance>>(
      future: _summary,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('تعذّر تحميل ملخص الحضور.'),
                TextButton(
                  onPressed: () => setState(() => _summary = widget.load()),
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          );
        }
        final subjects = snapshot.requireData;
        if (subjects.isEmpty) {
          return const Center(child: Text('لا توجد محاضرات بحضور مؤكّد بعد.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: subjects.length,
          itemBuilder: (context, index) {
            final subject = subjects[index];
            return Card(
              child: ListTile(
                leading: const Icon(Icons.fact_check_outlined),
                title: Text(subject.subjectName),
                subtitle: Text(
                  'مرات الحضور المؤكّد: ${subject.confirmedCount}',
                ),
              ),
            );
          },
        );
      },
    ),
  );
}
