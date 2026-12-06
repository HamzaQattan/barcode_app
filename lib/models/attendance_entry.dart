import 'attendance_submission.dart';

class AttendanceLocation {
  const AttendanceLocation({
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.capturedAt,
  });

  final double latitude;
  final double longitude;
  final double accuracyMeters;
  final DateTime capturedAt;

  bool get isValid =>
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180 &&
      accuracyMeters.isFinite &&
      accuracyMeters >= 0;

  factory AttendanceLocation.fromJson(Map<String, dynamic> json) =>
      AttendanceLocation(
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        accuracyMeters: (json['accuracyMeters'] as num).toDouble(),
        capturedAt: DateTime.parse(json['locationCapturedAt'] as String),
      );

  Map<String, dynamic> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
    'accuracyMeters': accuracyMeters,
    'locationCapturedAt': capturedAt.toUtc().toIso8601String(),
  };
}

class AttendanceRequest {
  const AttendanceRequest({
    required this.scan,
    required this.deviceId,
    required this.scannedOffline,
    this.deliveryDelayed = false,
    this.location,
  });

  final AttendanceSubmission scan;
  final String deviceId;
  final bool scannedOffline;
  final bool deliveryDelayed;
  final AttendanceLocation? location;

  AttendanceRequest withDelayedDelivery() => AttendanceRequest(
    scan: scan,
    deviceId: deviceId,
    scannedOffline: scannedOffline,
    deliveryDelayed: true,
    location: location,
  );

  factory AttendanceRequest.fromJson(Map<String, dynamic> json) {
    final rawLocation = json['location'] as Map<String, dynamic>?;
    return AttendanceRequest(
      scan: AttendanceSubmission(
        sessionId: json['sessionId'] as int,
        token: json['token'] as String,
        scannedAt: DateTime.parse(json['scannedAt'] as String),
      ),
      deviceId: json['deviceId'] as String,
      scannedOffline: json['scannedOffline'] as bool,
      deliveryDelayed: json['deliveryDelayed'] == true,
      location: rawLocation == null
          ? null
          : AttendanceLocation.fromJson(rawLocation),
    );
  }

  Map<String, dynamic> toJson() => {
    'sessionId': scan.sessionId,
    'token': scan.token,
    'scannedAt': scan.scannedAt.toUtc().toIso8601String(),
    'deviceId': deviceId,
    'scannedOffline': scannedOffline,
    if (deliveryDelayed) 'deliveryDelayed': true,
    'location': location?.toJson(),
  };
}

enum AttendanceStatus { pending, confirmed, rejected }

class AttendanceEntry {
  AttendanceEntry.pending(
    AttendanceRequest request, {
    bool awaitingApproval = false,
    DateTime? retryConfirmationAt,
  }) : this._(
         sessionId: request.scan.sessionId,
         status: AttendanceStatus.pending,
         message: awaitingApproval
             ? 'طلب الحضور بانتظار موافقة المدرّس.'
             : retryConfirmationAt != null
             ? 'استلم الخادم طلب الحضور. بانتظار التأكيد.'
             : 'حُفظ الطلب على هذا الجهاز وسيُعاد إرساله تلقائياً.',
         awaitingApproval: awaitingApproval,
         retryConfirmationAt: retryConfirmationAt,
         request: request,
       );

  const AttendanceEntry.confirmed(int sessionId)
    : this._(
        sessionId: sessionId,
        status: AttendanceStatus.confirmed,
        message: 'تم تسجيل حضورك لهذه المحاضرة.',
      );

  const AttendanceEntry.rejected(int sessionId, String message)
    : this._(
        sessionId: sessionId,
        status: AttendanceStatus.rejected,
        message: message,
      );

  const AttendanceEntry._({
    required this.sessionId,
    required this.status,
    required this.message,
    this.request,
    this.awaitingApproval = false,
    this.retryConfirmationAt,
  });

  final int sessionId;
  final AttendanceStatus status;
  final String message;
  final AttendanceRequest? request;
  final bool awaitingApproval;
  final DateTime? retryConfirmationAt;

  factory AttendanceEntry.fromJson(Map<String, dynamic> json) {
    final id = json['sessionId'] as int;
    return switch (AttendanceStatus.values.byName(json['status'] as String)) {
      AttendanceStatus.pending => AttendanceEntry.pending(
        AttendanceRequest.fromJson(json['request'] as Map<String, dynamic>),
        awaitingApproval: json['awaitingApproval'] == true,
        retryConfirmationAt: json['retryConfirmationAt'] is String
            ? DateTime.tryParse(json['retryConfirmationAt'] as String)
            : null,
      ),
      AttendanceStatus.confirmed => AttendanceEntry.confirmed(id),
      AttendanceStatus.rejected => AttendanceEntry.rejected(
        id,
        json['message'] as String,
      ),
    };
  }

  Map<String, dynamic> toJson() => {
    'sessionId': sessionId,
    'status': status.name,
    'message': message,
    if (awaitingApproval) 'awaitingApproval': true,
    if (retryConfirmationAt case final retry?)
      'retryConfirmationAt': retry.toUtc().toIso8601String(),
    if (request != null) 'request': request!.toJson(),
  };
}
