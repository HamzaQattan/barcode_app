import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../models/attendance_entry.dart';
import '../../models/attendance_submission.dart';
import '../../services/attendance_sync.dart';
import '../../services/read_attendance_qr.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_chrome.dart';
import 'scan_result_view.dart';

class StudentScannerScreen extends StatefulWidget {
  const StudentScannerScreen({
    super.key,
    required this.sync,
    this.clock = DateTime.now,
    this.cameraBuilder = _buildCamera,
  });

  final AttendanceSync sync;
  final DateTime Function() clock;
  final Widget Function(ValueChanged<String> onRead) cameraBuilder;

  @override
  State<StudentScannerScreen> createState() => _StudentScannerScreenState();
}

class _StudentScannerScreenState extends State<StudentScannerScreen> {
  ScanResult? _result;

  bool _processing = false;
  AttendanceEntry? _lastSubmission;

  void _onRead(String raw) {
    if (!mounted || _result != null) return;
    final result = readAttendanceQr(raw, widget.clock(), checkExpiry: false);
    setState(() {
      _result = result;
      _processing = result is ScanRead;
      _lastSubmission = null;
    });
    if (result case ScanRead(:final submission)) {
      unawaited(_submit(submission));
    }
  }

  Future<void> _submit(AttendanceSubmission submission) async {
    try {
      final entry = await widget.sync.submit(submission);
      if (mounted) _lastSubmission = entry;
    } catch (_) {
      if (!mounted) return;
      _lastSubmission = AttendanceEntry.rejected(
        submission.sessionId,
        'تعذّر حفظ طلب الحضور على هذا الجهاز. أعد المسح وحاول مرة أخرى.',
      );
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: barcodeAppBar(),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppScreenHeader(
              title: result == null ? 'مسح رمز الحضور' : 'نتيجة المسح',
            ),
            Expanded(
              child: result == null
                  ? Column(
                      children: [
                        Expanded(
                          child: SizedBox.expand(
                            child: widget.cameraBuilder(_onRead),
                          ),
                        ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerLow,
                            border: Border(
                              top: BorderSide(color: colors.outlineVariant),
                            ),
                          ),
                          child: SizedBox(
                            width: double.infinity,
                            child: Padding(
                              padding: AppTheme.contentPadding,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.qr_code_scanner_rounded,
                                    size: 20,
                                    color: colors.primary,
                                  ),
                                  const SizedBox(width: 10),
                                  Flexible(
                                    child: Text(
                                      'وجّه الكاميرا نحو رمز الحضور',
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.bodyLarge,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListenableBuilder(
                      listenable: widget.sync,
                      builder: (context, child) {
                        final attendance = result is ScanRead
                            ? (_lastSubmission?.status ==
                                      AttendanceStatus.rejected
                                  ? _lastSubmission
                                  : widget.sync.entryFor(
                                          result.submission.sessionId,
                                        ) ??
                                        _lastSubmission)
                            : null;
                        return ScanResultView(
                          result: result,
                          attendance: attendance,
                          onRescan: _processing
                              ? null
                              : () => setState(() => _result = null),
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

Widget _buildCamera(ValueChanged<String> onRead) {
  return MobileScanner(
    fit: BoxFit.cover,
    overlayBuilder: (context, constraints) {
      final size = math.min(
        260.0,
        constraints.biggest.shortestSide * 0.68,
      );
      return IgnorePointer(
        child: CustomPaint(
          size: constraints.biggest,
          painter: _ScannerViewfinderPainter(windowSize: size),
        ),
      );
    },
    onDetect: (capture) {
      for (final barcode in capture.barcodes) {
        final raw = barcode.rawValue;
        if (barcode.format == BarcodeFormat.qrCode && raw != null) {
          onRead(raw);
          return;
        }
      }
    },
    errorBuilder: (context, error) {
      final message = switch (error.errorCode) {
        MobileScannerErrorCode.permissionDenied =>
          'اسمح للتطبيق باستخدام الكاميرا من إعدادات الهاتف، ثم أعد فتح شاشة المسح.',
        MobileScannerErrorCode.unsupported =>
          'تعذّر العثور على كاميرا تدعم المسح على هذا الجهاز.',
        _ => 'تعذّر تشغيل الكاميرا. ارجع ثم افتح شاشة المسح مجدداً.',
      };
      return AppStatePlaceholder(
        icon: Icons.videocam_off_outlined,
        message: message,
        isError: true,
      );
    },
  );
}

class _ScannerViewfinderPainter extends CustomPainter {
  const _ScannerViewfinderPainter({required this.windowSize});

  final double windowSize;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: windowSize,
      height: windowSize,
    );
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(24));

    // Subtle dimmed outer mask framing the scan window
    final maskPath = Path()
      ..addRect(Offset.zero & size)
      ..addRRect(rrect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(
      maskPath,
      Paint()..color = Colors.black.withValues(alpha: 0.44),
    );

    // Subtle hairline outline around the scan window
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Crisp optical corner brackets
    const bracketLen = 30.0;
    const cornerRadius = 24.0;
    final cornerPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;

    void drawCorner(Offset origin, double dx, double dy) {
      final path = Path()
        ..moveTo(origin.dx + dx * bracketLen, origin.dy)
        ..lineTo(origin.dx + dx * cornerRadius, origin.dy)
        ..quadraticBezierTo(
          origin.dx,
          origin.dy,
          origin.dx,
          origin.dy + dy * cornerRadius,
        )
        ..lineTo(origin.dx, origin.dy + dy * bracketLen);
      canvas.drawPath(path, cornerPaint);
    }

    drawCorner(rect.topLeft, 1, 1);
    drawCorner(rect.topRight, -1, 1);
    drawCorner(rect.bottomLeft, 1, -1);
    drawCorner(rect.bottomRight, -1, -1);
  }

  @override
  bool shouldRepaint(covariant _ScannerViewfinderPainter oldDelegate) =>
      oldDelegate.windowSize != windowSize;
}
