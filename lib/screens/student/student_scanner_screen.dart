import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../models/attendance_entry.dart';
import '../../models/attendance_submission.dart';
import '../../services/attendance_sync.dart';
import '../../services/read_attendance_qr.dart';
import '../../theme/app_theme.dart';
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
    return Scaffold(
      appBar: AppBar(
        title: Text(result == null ? 'مسح رمز الحضور' : 'نتيجة المسح'),
      ),
      body: SafeArea(
        top: false,
        child: result == null
            ? Column(
                children: [
                  Expanded(
                    child: SizedBox.expand(
                      child: widget.cameraBuilder(_onRead),
                    ),
                  ),
                  Material(
                    color: Theme.of(context).colorScheme.surfaceContainerHigh,
                    child: const SizedBox(
                      width: double.infinity,
                      child: Padding(
                        padding: AppTheme.contentPadding,
                        child: Text(
                          'وجّه الكاميرا نحو رمز الحضور',
                          textAlign: TextAlign.center,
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
                      ? (_lastSubmission?.status == AttendanceStatus.rejected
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
        child: Center(
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white, width: 2),
              borderRadius: BorderRadius.circular(24),
            ),
          ),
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
        MobileScannerErrorCode.permissionDenied => 'اسمح للتطبيق باستخدام الكاميرا من إعدادات الهاتف، ثم أعد فتح شاشة المسح.',
        MobileScannerErrorCode.unsupported =>
          'تعذّر العثور على كاميرا تدعم المسح على هذا الجهاز.',
        _ => 'تعذّر تشغيل الكاميرا. ارجع ثم افتح شاشة المسح مجدداً.',
      };
      return Center(
        child: Padding(
          padding: AppTheme.contentPadding,
          child: Text(message, textAlign: TextAlign.center),
        ),
      );
    },
  );
}
