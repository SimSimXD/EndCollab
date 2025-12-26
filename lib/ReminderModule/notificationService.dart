
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  // Broadcast stream for in-app deliveries
  final StreamController<Map<String, dynamic>> _onNotificationStream =
  StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get onNotificationStream =>
      _onNotificationStream.stream;

  // Persistent notifications (in-app indicator)
  final Map<int, Map<String, dynamic>> _persistentNotifications = {};
  final StreamController<Map<int, Map<String, dynamic>>> _persistentController =
  StreamController<Map<int, Map<String, dynamic>>>.broadcast();
  Stream<Map<int, Map<String, dynamic>>> get persistentNotificationsStream =>
      _persistentController.stream;

  // Foreground flag (kept for compatibility)
  bool _isAppInForeground = true;
  void setAppInForeground(bool isForeground) {
    _isAppInForeground = isForeground;
    if (kDebugMode) print('NotificationService: appInForeground=$_isAppInForeground');
  }

  // Internal state (in-app timers)
  final Map<int, Timer> _activeTimers = {};
  final Set<int> _acknowledgedNotifications = {};
  final Map<int, DateTime> _recentlyDelivered = {};
  static const Duration _dedupeWindow = Duration(seconds: 10);

  // Keep init() to allow current startup code to call it (no-op)
  Future<void> init() async {
    if (kDebugMode) print('NotificationService initialized (in-app only)');
    // Nothing to initialize for in-app timers
    return;
  }

  // --- Public API kept similar to previous ---
  void triggerNotification(Map<String, dynamic> payload) {
    final Map<String, dynamic> copy = Map<String, dynamic>.from(payload);
    copy['notificationId'] ??= DateTime.now().millisecondsSinceEpoch.remainder(1000000000);
    copy['reminderId'] ??= copy['id'] ?? 'ad-hoc-${copy['notificationId']}';
    _deliverPayload(copy);
  }

  /// Schedule an in-app delivery only.
  Future<void> scheduleReminder({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledTime,
    required Map<String, dynamic> payload,
    bool isAlarm = true,
    bool persistent = false,
  }) async {
    // Normalize payload and ensure ids
    final Map<String, dynamic> payloadCopy = Map<String, dynamic>.from(payload);
    payloadCopy['notificationId'] = id;
    payloadCopy['reminderId'] = payloadCopy['reminderId'] ?? payloadCopy['id'];

    // Cancel any existing active timer for this id to avoid duplicates
    _activeTimers[id]?.cancel();
    _activeTimers.remove(id);

    // If already acknowledged, don't schedule
    if (_acknowledgedNotifications.contains(id)) {
      if (kDebugMode) print('scheduleReminder: id $id already acknowledged — skipping scheduling');
      return;
    }

    final Duration delay = scheduledTime.difference(DateTime.now());
    if (delay.isNegative) {
      // deliver immediately (but still dedupe)
      await _deliverPayload(payloadCopy);
      return;
    }

    // If caller set persistent and scheduledTime is near, we'll treat that as a request to show persistent
    // in-app indicator. We won't call any system API here.
    if (persistent && scheduledTime.isBefore(DateTime.now().add(const Duration(seconds: 5)))) {
      if (kDebugMode) {
        print('scheduleReminder: persistent requested — delivering in-app immediately for id:$id');
      }
      await _deliverPayload(payloadCopy);
      return;
    }

    // We'll schedule delivery at (delay - small window) so UI can preview before exact time if needed.
    final Duration timerDelay = delay > const Duration(seconds: 3)
        ? delay - const Duration(seconds: 2)
        : Duration.zero;

    _activeTimers[id] = Timer(timerDelay, () async {
      // double-check acknowledged
      if (!_acknowledgedNotifications.contains(id)) {
        await _deliverPayload(payloadCopy);
      } else {
        if (kDebugMode) print("Skipping in-app timer for ID:$id - already acknowledged");
      }
      _activeTimers.remove(id);
    });
    if (kDebugMode) print("In-app timer scheduled for ID:$id in ${timerDelay.inSeconds}s");
  }

  Future<void> _deliverPayload(Map<String, dynamic> payload) async {
    final int? id = payload['notificationId'] is int ? payload['notificationId'] as int : null;
    if (id != null) {
      final last = _recentlyDelivered[id];
      final now = DateTime.now();
      if (last != null && now.difference(last) <= _dedupeWindow) {
        if (kDebugMode) print("Skipping duplicate delivery for notificationId: $id (within ${_dedupeWindow.inSeconds}s)");
        return;
      }
      _recentlyDelivered[id] = now;
      // schedule removal after window + buffer
      Timer(_dedupeWindow + const Duration(seconds: 5), () {
        final l = _recentlyDelivered[id];
        if (l != null && DateTime.now().difference(l) > _dedupeWindow) {
          _recentlyDelivered.remove(id);
        }
      });
    }

    // push to stream
    if (!_onNotificationStream.isClosed) {
      _onNotificationStream.add(Map<String, dynamic>.from(payload));
      if (kDebugMode) print("Delivered in-app payload: ${jsonEncode(payload)}");
    }
  }

  void acknowledgeNotification(int id) {
    _acknowledgedNotifications.add(id);
    _activeTimers[id]?.cancel();
    _activeTimers.remove(id);
    if (kDebugMode) print("Notification $id acknowledged - in-app timer cancelled");
  }

  Future<void> cancel(int id) async {
    acknowledgeNotification(id);
    // no external plugin to cancel
  }

  Future<void> cancelAll() async {
    _acknowledgedNotifications.clear();
    _activeTimers.forEach((_, t) => t.cancel());
    _activeTimers.clear();
  }

  // Clean shutdown (optional)
  Future<void> disposeService() async {
    await cancelAll();
    try {
      await _onNotificationStream.close();
      await _persistentController.close();
    } catch (_) {}
  }

  // --- Persistent in-app "notification" API ---
  Future<void> showPersistentNotification({
    required int id,
    required String title,
    required String body,
    Map<String, dynamic>? payload,
    bool isAlarm = false,
  }) async {
    final Map<String, dynamic> effective = {
      'notificationId': id,
      'title': title,
      'body': body,
      'payload': payload ?? {},
      'isAlarm': isAlarm,
      'timestamp': DateTime.now().toIso8601String(),
    };

    _persistentNotifications[id] = effective;
    // emit a copy to avoid mutation surprises downstream
    _persistentController.add(Map<int, Map<String, dynamic>>.from(_persistentNotifications));
    if (kDebugMode) print("Persistent (in-app) notification shown ID:$id");
  }

  Future<void> cancelPersistentNotification(int id) async {
    _persistentNotifications.remove(id);
    _persistentController.add(Map<int, Map<String, dynamic>>.from(_persistentNotifications));
    if (kDebugMode) print("Persistent (in-app) notification cancelled ID:$id");
  }

}
