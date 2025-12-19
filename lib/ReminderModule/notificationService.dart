import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

/// Handles local notification initialization and scheduling.
class NotificationService {
  NotificationService._internal();
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  // Callback to show notification dialog when notification is tapped
  Function(BuildContext, Map<String, dynamic>)? onNotificationTapped;

  Future<void> init() async {
    if (_initialized) return;
    tz.initializeTimeZones();

    // Initialize Android settings with icon
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');

    // Initialize iOS settings
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    // Handle notification tap
    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );

    _initialized = true;
  }

  void _onNotificationTapped(NotificationResponse response) {
    // Parse payload if available
    final payload = response.payload;
    if (payload != null && onNotificationTapped != null) {
      // In a real app, you'd parse JSON payload here
      // For now, we'll use a simple structure
      final data = {
        'id': response.id,
        'title': 'Time for Medication!',
        'time': '08:00 AM',
        'medication': 'AliBaba',
        'dosage': 'Biomega',
      };

      // Get the current context - in production, use a navigator key
      final context = _getCurrentContext();
      if (context != null) {
        onNotificationTapped!(context, data);
      }
    }
  }

  BuildContext? _getCurrentContext() {
    // Use a navigator key in production
    // For now, return null - the dialog will be shown via the callback
    return null;
  }

  bool _criticalAlertsEnabled = true; // Toggle for critical alerts

  /// Enable/disable critical alerts
  void setCriticalAlertsEnabled(bool enabled) {
    _criticalAlertsEnabled = enabled;
  }

  bool get criticalAlertsEnabled => _criticalAlertsEnabled;

  /// Schedule immediate notification (for persistent notifications)
  Future<void> scheduleImmediate({
    required int id,
    required String title,
    required String body,
    bool isCritical = false,
    String? medicationName,
    String? dosage,
  }) async {
    if (!_initialized) await init();

    final now = tz.TZDateTime.now(tz.local);
    final scheduled = now.add(const Duration(seconds: 2)); // Schedule 2 seconds from now

    await _scheduleNotification(
      id: id,
      scheduled: scheduled,
      title: title,
      body: body,
      isCritical: isCritical,
      medicationName: medicationName,
      dosage: dosage,
    );
  }

  /// Schedule daily notification
  Future<void> scheduleDaily({
    required int id,
    required DateTime time,
    required String title,
    required String body,
    String? medicationName,
    String? dosage,
    bool isCritical = false,
  }) async {
    if (!_initialized) await init();

    final now = tz.TZDateTime.now(tz.local);
    final scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      time.hour,
      time.minute,
    ).add(scheduledIsPast(now, time) ? const Duration(days: 1) : Duration.zero);

    await _scheduleNotification(
      id: id,
      scheduled: scheduled,
      title: title,
      body: body,
      isCritical: isCritical,
      medicationName: medicationName,
      dosage: dosage,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  /// Internal method to schedule notification with all options
  Future<void> _scheduleNotification({
    required int id,
    required tz.TZDateTime scheduled,
    required String title,
    required String body,
    bool isCritical = false,
    String? medicationName,
    String? dosage,
    DateTimeComponents? matchDateTimeComponents,
  }) async {
    // Determine importance and priority based on criticality
    final importance = (isCritical && _criticalAlertsEnabled)
        ? Importance.max
        : Importance.high;
    final priority = (isCritical && _criticalAlertsEnabled)
        ? Priority.max
        : Priority.high;

    // Create rich notification with actions
    final androidDetails = AndroidNotificationDetails(
      isCritical ? 'critical_reminder_channel' : 'reminder_channel',
      isCritical ? 'Critical Medication Reminders' : 'Medication Reminders',
      channelDescription: isCritical
          ? 'Critical medication reminders that bypass Do Not Disturb'
          : 'Notifications for medication reminders',
      importance: importance,
      priority: priority,
      icon: '@mipmap/ic_launcher',
      color: isCritical ? const Color(0xFFC60505) : const Color(0xFF2E96B2),
      largeIcon: const DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
      styleInformation: BigTextStyleInformation(body),
      actions: <AndroidNotificationAction>[
        const AndroidNotificationAction(
          'taken',
          '✓ Taken',
          showsUserInterface: true,
        ),
        const AndroidNotificationAction(
          'snooze',
          '◷ Snooze',
          showsUserInterface: true,
        ),
        const AndroidNotificationAction(
          'skip',
          '✕ Skip',
          showsUserInterface: true,
        ),
      ],
      ticker: 'Medication reminder',
      enableVibration: true,
      vibrationPattern: Int64List.fromList([0, 250, 250, 250]),
      playSound: true,
      // Critical alerts bypass DND
      channelShowBadge: true,
      ongoing: isCritical && _criticalAlertsEnabled, // Ongoing for critical
    );

    final iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      sound: 'default',
    );

    // Create payload for notification tap handling
    final payload = {
      'id': id.toString(),
      'medication': medicationName ?? '',
      'dosage': dosage ?? '',
      'isCritical': isCritical.toString(),
    }.toString();

    await _plugin.zonedSchedule(
      id,
      title,
      body,
      scheduled,
      NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      ),
      payload: payload,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: matchDateTimeComponents,
    );
  }

  /// Send notification to caregiver
  Future<void> sendToCaregiver({
    required String caregiverId,
    required String title,
    required String body,
    required String alertType,
  }) async {
    if (!_initialized) await init();

    // This would typically use Firebase Cloud Messaging
    // For now, we'll use local notifications as a placeholder
    final id = DateTime.now().millisecondsSinceEpoch % 100000;

    final androidDetails = AndroidNotificationDetails(
      'caregiver_alerts',
      'Caregiver Alerts',
      channelDescription: 'Urgent alerts from elderly users',
      importance: Importance.max,
      priority: Priority.max,
      icon: '@mipmap/ic_launcher',
      color: const Color(0xFFC60505),
      styleInformation: BigTextStyleInformation(body),
      ticker: 'Urgent caregiver alert',
      enableVibration: true,
      vibrationPattern: Int64List.fromList([0, 500, 250, 500]),
      playSound: true,
    );

    final iosDetails = const DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      sound: 'default',
    );

    final now = tz.TZDateTime.now(tz.local);
    await _plugin.zonedSchedule(
      id,
      title,
      body,
      now.add(const Duration(seconds: 1)),
      NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      ),
      payload: alertType,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
      UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  Future<void> cancel(int id) async {
    if (!_initialized) await init();
    await _plugin.cancel(id);
  }

  Future<void> cancelAll() async {
    if (!_initialized) await init();
    await _plugin.cancelAll();
  }

  bool scheduledIsPast(tz.TZDateTime now, DateTime time) {
    final todayTarget = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      time.hour,
      time.minute,
    );
    return todayTarget.isBefore(now);
  }
}

