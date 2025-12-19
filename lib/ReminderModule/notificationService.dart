import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  // Singleton pattern
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();

  // Stream to handle navigation/dialogs when notification is triggered
  final StreamController<Map<String, dynamic>> _onNotificationStream = StreamController.broadcast();
  Stream<Map<String, dynamic>> get onNotificationStream => _onNotificationStream.stream;

  Future<void> init() async {
    tz.initializeTimeZones();

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(android: androidSettings, iOS: iosSettings);

    await _plugin.initialize(
      initSettings,
      // Handle foreground notification taps
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        if (response.payload != null) {
          try {
            final data = jsonDecode(response.payload!);
            _onNotificationStream.add(data);
          } catch (e) {
            print("Error parsing payload: $e");
          }
        }
      },
    );

    // --- NEW: Explicitly Request Permissions for Android 13+ ---
    final AndroidFlutterLocalNotificationsPlugin? androidImplementation =
    _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    if (androidImplementation != null) {
      await androidImplementation.requestNotificationsPermission();
      // Optional: Request exact alarm permission if needed specifically
      // await androidImplementation.requestExactAlarmsPermission();
    }
  }

  // --- THE KEY FUNCTION: Schedule a specific reminder ---
  Future<void> scheduleReminder({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledTime,
    required Map<String, dynamic> payload,
  }) async {

    // Convert payload Map to String for storage
    final String payloadString = jsonEncode(payload);

    await _plugin.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.from(scheduledTime, tz.local),
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'medication_channel', // id
          'Medication Reminders', // name
          channelDescription: 'Reminders to take medication',
          importance: Importance.max, // MAX makes it pop up (Heads up)
          priority: Priority.high,    // HIGH ensures sound/vibration
          fullScreenIntent: true,     // Attempts to show as full screen if allowed
          playSound: true,
          // Add icon if you have a specific notification icon, otherwise uses default
          // icon: 'notification_icon',
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
          interruptionLevel: InterruptionLevel.timeSensitive, // iOS 15+ focus break
        ),
      ),
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle, // Rings even in battery save mode
      matchDateTimeComponents: DateTimeComponents.time, // Repeats daily at this time
      payload: payloadString,
    );

    print("🔔 Scheduled ID: $id for ${scheduledTime.toString()}");
  }

  // --- BACKWARD COMPATIBILITY HELPER ---
  // This prevents "scheduleDaily is not defined" errors if you missed updating a file
  Future<void> scheduleDaily({
    required int id,
    required DateTime time,
    required String title,
    required String body,
    required String medicationName,
    required String dosage,
    bool isCritical = false,
  }) async {
    final payload = {
      'id': id,
      'medication': medicationName,
      'dosage': dosage,
      'time': '${time.hour}:${time.minute}',
      'type': 'reminder'
    };

    await scheduleReminder(
      id: id,
      title: title,
      body: body,
      scheduledTime: time,
      payload: payload,
    );
  }

  // --- Helper for immediate notifications (Safety Net) ---
  Future<void> scheduleImmediate({
    required int id,
    required String title,
    required String body,
    required String medicationName,
    required String dosage,
    bool isCritical = false,
  }) async {
    final payload = {
      'id': id,
      'medication': medicationName,
      'dosage': dosage,
      'time': 'Immediate',
      'type': 'reminder'
    };

    await scheduleReminder(
      id: id,
      title: title,
      body: body,
      scheduledTime: DateTime.now().add(const Duration(seconds: 1)),
      payload: payload,
    );
  }

  Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }

  Future<void> cancel(int id) async {
    await _plugin.cancel(id);
  }
}