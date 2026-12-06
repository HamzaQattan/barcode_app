import 'package:flutter/material.dart';

import '../../models/attendance_entry.dart';
import '../../services/read_attendance_qr.dart';
import '../../theme/app_theme.dart';

class ScanResultView extends StatelessWidget {
  const ScanResultView({
    super.key,
    required this.result,
    required this.attendance,
    required this.onRescan,
  });

  final ScanResult result;
  final AttendanceEntry? attendance;
  final VoidCallback? onRescan;

  @override
  Widget build(BuildContext context) {
    final status = attendance?.status;
    final (title, message) = switch (result) {
      ScanRead() => (
        switch (status) {
          AttendanceStatus.pending => 'بانتظار الإرسال',
          AttendanceStatus.confirmed => 'حضور مؤكّد',
          AttendanceStatus.rejected => 'تعذّر تسجيل الحضور',
          null => 'جارٍ معالجة الحضور',
        },
        attendance?.message ?? 'نتحقق من الموقع ونجهّز الطلب.',
      ),
      ScanRejected(issue: ScanIssue.invalidCode) => (
        'الرمز غير صالح',
        'وجّه الكاميرا نحو رمز الحضور الذي يعرضه المدرّس.',
      ),
      ScanRejected(issue: ScanIssue.expiredCode) => (
        'انتهت صلاحية الرمز',
        'اطلب من المدرّس تجديد الرمز، ثم امسح الرمز الجديد.',
      ),
    };

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (icon, background, foreground) = switch (status) {
      _ when result is ScanRejected || status == AttendanceStatus.rejected => (
        Icons.error_outline,
        colors.errorContainer,
        colors.onErrorContainer,
      ),
      AttendanceStatus.confirmed => (
        Icons.check_circle_outline,
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
      AttendanceStatus.pending => (
        Icons.schedule,
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      _ => (
        Icons.hourglass_top,
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
    };

    return ListView(
      padding: AppTheme.contentPadding,
      children: [
        Card(
          margin: EdgeInsets.zero,
          color: background,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Semantics(
              liveRegion: true,
              child: Column(
                children: [
                  Icon(icon, size: 40, color: foreground),
                  const SizedBox(height: 12),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: foreground),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (onRescan == null)
          const Center(child: CircularProgressIndicator())
        else
          FilledButton(onPressed: onRescan, child: const Text('إعادة المسح')),
      ],
    );
  }
}
