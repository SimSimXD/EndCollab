import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter_timezone/flutter_timezone.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();

  final StreamController<Map<String, dynamic>> _onNotificationStream = StreamController.broadcast();
  Stream<Map<String, dynamic>> get onNotificationStream => _onNotificationStream.stream;

  // Config
  bool useSystemNotifications = true;
  bool preferInAppWhenForeground = true;

  // Foreground state (call setAppInForeground from app lifecycle)
  bool _isAppInForeground = true;

  // Internal state
  final Map<int, Timer> _activeTimers = {};
  final Set<int> _acknowledgedNotifications = {};
  final Map<int, DateTime> _recentlyDelivered = {};
  static const Duration _dedupeWindow = Duration(seconds: 10);

  static const String _channelId = 'medication_channel_critical_v3';
  static const String _channelName = 'Critical Medication Reminders';

  Future<void> init() async {
    // initialize timezone
    if (!kIsWeb) {
      tz.initializeTimeZones();
      try {
        final dynamic localTz = await FlutterTimezone.getLocalTimezone();
        String timeZoneName = 'UTC';
        if (localTz is String) {
          timeZoneName = localTz;
        } else {
          try {
            timeZoneName = (localTz as dynamic).id ?? (localTz as dynamic).identifier ?? localTz.toString();
          } catch (e) {
            timeZoneName = localTz.toString();
          }
        }

        if (timeZoneName.contains("TimezoneInfo") || timeZoneName.contains(",")) {
          final match = RegExp(r'\b[A-Za-z]+/[A-Za-z_]+\b').firstMatch(timeZoneName);
          if (match != null) timeZoneName = match.group(0)!;
          else timeZoneName = 'UTC';
        }

        try {
          tz.setLocalLocation(tz.getLocation(timeZoneName));
          print("✅ Timezone locked to: $timeZoneName");
        } catch (e) {
          print("⚠️ Timezone '$timeZoneName' invalid. Defaulting to UTC.");
          tz.setLocalLocation(tz.UTC);
        }
      } catch (e) {
        print("❌ Could not get local timezone: $e. Defaulting to UTC.");
        tz.setLocalLocation(tz.UTC);
      }
    }

    if (!kIsWeb && Platform.isAndroid) {
      await _createNotificationChannel();
    }

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    const webSettings = LinuxInitializationSettings(defaultActionName: 'Open');

    final initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
      linux: webSettings,
    );

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) async {
        if (response.payload == null) return;
        try {
          final Map<String, dynamic> data = (jsonDecode(response.payload!)) is Map
              ? Map<String, dynamic>.from(jsonDecode(response.payload!))
              : <String, dynamic>{};
          final nid = data['notificationId'] is int ? data['notificationId'] as int : null;
          if (nid != null) {
            acknowledgeNotification(nid);
          }
          await _deliverPayload(data);
        } catch (e) {
          print("Error parsing notification payload from platform: $e");
        }
      },
    );

    if (!kIsWeb && Platform.isAndroid) {
      final androidImplementation = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (androidImplementation != null) {
        try {
          await androidImplementation.requestNotificationsPermission();
        } catch (e) {
          print("⚠️ Notification permission request failed: $e");
        }
        try {
          await androidImplementation.requestExactAlarmsPermission();
        } catch (_) {}
      }
    }

    print('🔔 NotificationService initialized (system notifications ${useSystemNotifications ? "ENABLED" : "DISABLED"})');
  }

  void setAppInForeground(bool isForeground) {
    _isAppInForeground = isForeground;
    print('🔁 NotificationService: appInForeground=$_isAppInForeground');
  }

  void setUseSystemNotifications(bool enabled) {
    useSystemNotifications = enabled;
    print('🔁 NotificationService: useSystemNotifications=$useSystemNotifications');
  }

  void triggerNotification(Map<String, dynamic> payload) {
    final Map<String, dynamic> copy = Map<String, dynamic>.from(payload);
    if (copy['notificationId'] == null) {
      copy['notificationId'] = DateTime.now().millisecondsSinceEpoch.remainder(1000000000);
    }
    if (copy['reminderId'] == null) {
      copy['reminderId'] = copy['id'] ?? 'ad-hoc-${copy['notificationId']}';
    }
    _deliverPayload(copy);
  }

  Future<void> debugCheckPendingNotifications() async {
    if (!useSystemNotifications) {
      print("🔍 debugCheckPendingNotifications: system notifications are disabled.");
      return;
    }
    try {
      final pending = await _plugin.pendingNotificationRequests();
      print("🔍 Pending system notifications: ${pending.length}");
      for (var p in pending) {
        print("   ID:${p.id} Title:${p.title} Body:${p.body}");
      }
    } catch (e) {
      print("🔍 debugCheckPendingNotifications failed: $e");
    }
  }

  Future<void> scheduleReminder({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledTime,
    required Map<String, dynamic> payload,
    DateTimeComponents? matchDateTimeComponents,
    bool isAlarm = true,
  }) async {
    final Map<String, dynamic> payloadCopy = Map<String, dynamic>.from(payload);
    payloadCopy['notificationId'] = id;
    payloadCopy['reminderId'] = payloadCopy['reminderId'] ?? payloadCopy['id'];

    final bool shouldScheduleSystem = useSystemNotifications && (!_isAppInForeground || !preferInAppWhenForeground);

    if (shouldScheduleSystem && !kIsWeb) {
      try {
        var tzScheduledTime = tz.TZDateTime.from(scheduledTime, tz.local);
        final now = tz.TZDateTime.now(tz.local);
        if (tzScheduledTime.isBefore(now)) tzScheduledTime = now.add(const Duration(seconds: 5));

        await _plugin.zonedSchedule(
          id,
          title,
          body,
          tzScheduledTime,
          NotificationDetails(
            android: AndroidNotificationDetails(
              _channelId,
              _channelName,
              channelDescription: 'High priority notifications for medication',
              importance: isAlarm ? Importance.max : Importance.high,
              priority: isAlarm ? Priority.max : Priority.high,
              category: isAlarm ? AndroidNotificationCategory.alarm : AndroidNotificationCategory.status,
              fullScreenIntent: isAlarm,
              playSound: true,
              enableVibration: true,
              visibility: NotificationVisibility.public,
              styleInformation: BigTextStyleInformation(body),
            ),
            iOS: DarwinNotificationDetails(
              presentAlert: true,
              presentSound: true,
              presentBanner: true,
              interruptionLevel: isAlarm ? InterruptionLevel.timeSensitive : InterruptionLevel.active,
              sound: 'default',
            ),
          ),
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          matchDateTimeComponents: matchDateTimeComponents,
          payload: jsonEncode(payloadCopy),
        );
        print("🔔 Scheduled system notification ID:$id at $scheduledTime");
      } catch (e) {
        print("❌ Error scheduling system notification ID:$id : $e");
      }
    } else {
      print("ℹ️ Skipped system schedule for ID:$id (shouldScheduleSystem=$shouldScheduleSystem)");
    }

    final bool scheduleInAppTimer = (_isAppInForeground || !shouldScheduleSystem);

    if (isAlarm && !_acknowledgedNotifications.contains(id) && scheduleInAppTimer) {
      final Duration realDuration = scheduledTime.difference(DateTime.now());
      if (realDuration.isNegative) {
        print("⚠️ Skipping in-app timer for past notification ID: $id");
      } else {
        final Duration timerDelay = realDuration > const Duration(seconds: 4)
            ? realDuration - const Duration(seconds: 3)
            : Duration.zero;

        _activeTimers[id]?.cancel();
        _activeTimers[id] = Timer(timerDelay, () async {
          if (!_acknowledgedNotifications.contains(id)) {
            if (shouldScheduleSystem && !kIsWeb) {
              try {
                await _plugin.cancel(id);
                print("🔕 Cancelled system alarm ID:$id before in-app delivery");
              } catch (e) {
                print("⚠️ plugin.cancel failed for ID:$id : $e");
              }
            }
            await _deliverPayload(payloadCopy);
          } else {
            print("✅ Skipping in-app timer for ID:$id - already acknowledged");
          }
          _activeTimers.remove(id);
        });
        print("⏱ In-app timer scheduled for ID:$id in ${timerDelay.inSeconds}s");
      }
    } else {
      print("ℹ️ Not scheduling in-app timer for ID:$id (isAlarm=$isAlarm, acknowledged=${_acknowledgedNotifications.contains(id)}, scheduleInAppTimer=$scheduleInAppTimer)");
    }
  }

  Future<void> _deliverPayload(Map<String, dynamic> payload) async {
    final int? id = payload['notificationId'] is int ? payload['notificationId'] as int : null;
    if (id != null) {
      final last = _recentlyDelivered[id];
      final now = DateTime.now();
      if (last != null && now.difference(last) <= _dedupeWindow) {
        print("⛔ Skipping duplicate delivery for notificationId: $id (within ${_dedupeWindow.inSeconds}s)");
        return;
      }
      _recentlyDelivered[id] = now;
      Timer(_dedupeWindow + const Duration(seconds: 5), () {
        final l = _recentlyDelivered[id];
        if (l != null && DateTime.now().difference(l) > _dedupeWindow) _recentlyDelivered.remove(id);
      });
    }
    _onNotificationStream.add(payload);
  }

  void acknowledgeNotification(int id) {
    _acknowledgedNotifications.add(id);
    _activeTimers[id]?.cancel();
    _activeTimers.remove(id);
    print("✅ Notification $id acknowledged - in-app timer cancelled");
  }

  Future<void> cancel(int id) async {
    acknowledgeNotification(id);
    if (useSystemNotifications && !kIsWeb) {
      try {
        await _plugin.cancel(id);
        print("🔕 System alarm cancelled for ID: $id");
      } catch (e) {
        print("⚠️ Error cancelling system alarm ID:$id : $e");
      }
    }
  }

  Future<void> cancelAll() async {
    _acknowledgedNotifications.clear();
    _activeTimers.forEach((_, t) => t.cancel());
    _activeTimers.clear();
    if (useSystemNotifications && !kIsWeb) {
      try {
        await _plugin.cancelAll();
        print("🔕 All system alarms cancelled");
      } catch (e) {
        print("⚠️ cancelAll plugin failed: $e");
      }
    }
  }

  Future<void> _createNotificationChannel() async {
    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      _channelId,
      _channelName,
      description: 'High priority notifications for medication',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      ledColor: Color(0xFF2E96B2),
    );

    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
  }
}