import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class VisitPushEvent {
  const VisitPushEvent({required this.teacherId, required this.cycleId});

  final String teacherId;
  final String cycleId;

  static VisitPushEvent? fromData(Map<String, dynamic> data) {
    final teacherId = data['teacherId'];
    final cycleId = data['cycleId'];
    if (data['type'] != 'teacher_attendance_visits' ||
        teacherId is! String ||
        teacherId.isEmpty ||
        teacherId.length > 200 ||
        cycleId is! String ||
        cycleId.isEmpty ||
        cycleId.length > 200) {
      return null;
    }
    return VisitPushEvent(teacherId: teacherId, cycleId: cycleId);
  }
}

abstract interface class TeacherVisitPush {
  Stream<VisitPushEvent> get foreground;
  Stream<VisitPushEvent> get opened;
  Stream<String> get registrationChanges;
  Future<VisitPushEvent?> initialEvent();
  Future<String?> registrationId({required bool askPermission});
  Future<void> unregister();
}

Future<TeacherVisitPush?> initializeTeacherVisitPush() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  try {
    await Firebase.initializeApp();
    return _FirebaseTeacherVisitPush(FirebaseMessaging.instance);
  } catch (error) {
    debugPrint('Notifications unavailable: ${error.runtimeType}');
    return null;
  }
}

class _FirebaseTeacherVisitPush implements TeacherVisitPush {
  _FirebaseTeacherVisitPush(this._messaging);

  final FirebaseMessaging _messaging;
  Future<void>? _unregistering;
  static const _promptKey = 'teacher_visit_notification_prompt_shown';

  Stream<VisitPushEvent> _events(Stream<RemoteMessage> messages) => messages
      .map((message) => VisitPushEvent.fromData(message.data))
      .where((event) => event != null)
      .cast<VisitPushEvent>();

  @override
  Stream<VisitPushEvent> get foreground => _events(FirebaseMessaging.onMessage);

  @override
  Stream<VisitPushEvent> get opened =>
      _events(FirebaseMessaging.onMessageOpenedApp);

  @override
  Stream<String> get registrationChanges => _messaging.onRegistered;

  @override
  Future<VisitPushEvent?> initialEvent() async {
    final message = await _messaging.getInitialMessage();
    return message == null ? null : VisitPushEvent.fromData(message.data);
  }

  @override
  Future<String?> registrationId({required bool askPermission}) async {
    try {
      await _unregistering;
    } catch (_) {}
    var settings = await _messaging.getNotificationSettings();
    if (settings.authorizationStatus != AuthorizationStatus.authorized &&
        askPermission) {
      final prefs = await SharedPreferences.getInstance();
      if (!(prefs.getBool(_promptKey) ?? false)) {
        settings = await _messaging.requestPermission();
        await prefs.setBool(_promptKey, true);
      }
    }
    if (settings.authorizationStatus != AuthorizationStatus.authorized) {
      return null;
    }
    final registration = _messaging.onRegistered
        .timeout(const Duration(seconds: 10))
        .first;
    final results = await Future.wait<Object?>([
      registration,
      _messaging
          .register()
          .then<Object?>((_) => null)
          .timeout(const Duration(seconds: 10)),
    ], eagerError: true);
    return results.first as String;
  }

  @override
  Future<void> unregister() => _unregistering ??= _messaging
      .unregister()
      .timeout(const Duration(seconds: 10))
      .whenComplete(() => _unregistering = null);
}
