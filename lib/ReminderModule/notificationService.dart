import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui'; // Required for Color
import 'package:flutter/foundation.dart'; // REQUIRED for kIsWeb
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();

  // 1. Create a BROADCAST controller so the UI can listen to it
  final StreamController<Map<String, dynamic>> _onNotificationStream = StreamController.broadcast();
  Stream<Map<String, dynamic>> get onNotificationStream => _onNotificationStream.stream;

  // --- 2. THIS WAS MISSING: Allows the Preview Button to trigger the dialog ---
  void triggerNotification(Map<String, dynamic> payload) {
    _onNotificationStream.add(payload);
  }

  // Track web timers to allow cancelling
  final Map<int, Timer> _webTimers = {};

  Future<void> init() async {
    // Initialize Timezones (Mobile only)
    if (!kIsWeb) {
      tz.initializeTimeZones();
    }

    // Settings
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    // Web Settings
    const webSettings = LinuxInitializationSettings(defaultActionName: 'Open');

    final initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
      linux: webSettings,
    );

    await _plugin.initialize(
      initSettings,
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

    // Request Permissions (Android 13+)
    if (!kIsWeb && Platform.isAndroid) {
      final androidImplementation = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await androidImplementation?.requestNotificationsPermission();
    }
  }

  // --- SMART SCHEDULE FUNCTION ---
  Future<void> scheduleReminder({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledTime,
    required Map<String, dynamic> payload,
  }) async {
    final String payloadString = jsonEncode(payload);

    if (kIsWeb) {
      // --- WEB LOGIC (Simulated) ---
      final delay = scheduledTime.difference(DateTime.now());

      if (delay.isNegative) {
        // Time passed? Fire immediately
        _onNotificationStream.add(payload);
      } else {
        print("🌐 [Web] Timer set for $delay. Keep this tab open!");

        _webTimers[id]?.cancel();

        _webTimers[id] = Timer(delay, () {
          print("🌐 [Web] Triggering notification now!");
          // Trigger the stream -> Main.dart -> NotificationDialog
          // The NotificationDialog is responsible for playing the sound on Web
          _onNotificationStream.add(payload);
        });
      }

    } else {
      // --- MOBILE LOGIC  ---
      // Handles the SOUND and VIBRATION for Android/iOS
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        tz.TZDateTime.from(scheduledTime, tz.local),
        const NotificationDetails(
          // 1. ANDROID CONFIGURATION (High Priority / Heads-Up)
          android: AndroidNotificationDetails(
            'medication_channel_critical', // ID
            'Critical Medication Reminders', // Name
            channelDescription: 'High priority notifications for medication',

            // THESE LINES FORCE THE BANNER POP-UP
            importance: Importance.max, // Highest level (Heads-up display)
            priority: Priority.max,     // Highest priority

            // UI Customization
            color: Color(0xFF2E96B2),
            playSound: true,
            enableVibration: true,

            // Keeps the light blinking on supported phones
            ledColor: Color(0xFF2E96B2),
            enableLights: true,

            // This is the "Alarm Clock" style (Android 10+)
            category: AndroidNotificationCategory.alarm,

            // Shows notification even when screen is locked
            visibility: NotificationVisibility.public,

            // Makes it persistent (requires user interaction to dismiss)
            fullScreenIntent: true,
          ),

          // 2. iOS CONFIGURATION
          iOS: DarwinNotificationDetails(
            presentAlert: true, // Show the banner
            presentSound: true, // Play sound
            presentBanner: true, // Drop down from top
            interruptionLevel: InterruptionLevel.timeSensitive,

            sound: 'default', // Ensures standard alert sound plays
            badgeNumber: 1,   // Adds a red '1' badge to the app icon, // Break through Focus modes
          ),
        ),
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle, // Fires even in battery saver mode
        matchDateTimeComponents: DateTimeComponents.time,
        payload: payloadString,
      );
    }

    print("🔔 Scheduled ID: $id for ${scheduledTime.toString()}");
  }

  Future<void> cancel(int id) async {
    if (kIsWeb) {
      _webTimers[id]?.cancel();
      _webTimers.remove(id);
    } else {
      await _plugin.cancel(id);
    }
  }

  Future<void> cancelAll() async {
    if (kIsWeb) {
      for (var timer in _webTimers.values) {
        timer.cancel();
      }
      _webTimers.clear();
    } else {
      await _plugin.cancelAll(); // Nukes all pending alarms
    }
    print("🔔 All notifications cancelled/cleared.");
  }
}