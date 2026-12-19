import 'package:flutter/material.dart';

import '../../models/attendance_entry.dart';
import '../../services/read_attendance_qr.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_chrome.dart';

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
        Icons.error_outline_rounded,
        colors.errorContainer,
        colors.onErrorContainer,
      ),
      AttendanceStatus.confirmed => (
        Icons.check_circle_outline_rounded,
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
      AttendanceStatus.pending => (
        Icons.schedule_rounded,
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      _ => (
        Icons.hourglass_top_rounded,
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
    };

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: ListView(
          padding: AppTheme.contentPadding,
          children: [
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 32,
                ),
                child: Semantics(
                  liveRegion: true,
                  child: Column(
                    children: [
                      AppIconTile(
                        size: 68,
                        radius: 20,
                        backgroundColor: background,
                        foregroundColor: foreground,
                        icon: Icon(icon, size: 34),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            if (onRescan == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              FilledButton.icon(
                onPressed: onRescan,
                icon: const Icon(Icons.qr_code_scanner_rounded),
                label: const Text('إعادة المسح'),
              ),
          ],
        ),
      ),
    );
  }
}
