import 'package:flutter/material.dart';
import 'notificationService.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class HydrationReminderService {
  static final HydrationReminderService _instance = HydrationReminderService._internal();
  factory HydrationReminderService() => _instance;
  HydrationReminderService._internal();

  final NotificationService _notifier = NotificationService();

  static const int _reminderHourMorning = 15; // 3 PM
  static const int _reminderMinuteMorning = 0;
  static const int _notificationIdMorning = 88888;

  static const int _reminderHourEvening = 18; // 6 PM
  static const int _reminderMinuteEvening = 0;
  static const int _notificationIdEvening = 88889;

  Future<void> updateReminder(int currentIntake, int dailyGoal) async {
    final int remaining = dailyGoal - currentIntake;
    final DateTime now = DateTime.now();

    final DateTime scheduledTimeMorning = DateTime(
      now.year,
      now.month,
      now.day,
      _reminderHourMorning,
      _reminderMinuteMorning,
    );

    final DateTime scheduledTimeEvening = DateTime(
      now.year,
      now.month,
      now.day,
      _reminderHourEvening,
      _reminderMinuteEvening,
    );

    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final payload = {
        'type': 'hydration', // matches HomePage bell query
        'title': 'Hydration Check',
        'body': "You have $remaining ml left to reach your goal.",
        'timestamp': FieldValue.serverTimestamp(),
        'read': false,
        'status': 'active',
        'source': 'system',
        'meta': {
          'scheduledTime': scheduledTimeMorning.toIso8601String(),
          'notificationId': _notificationIdMorning,
        },
      };
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('notifications')
          .add(payload);
    }

    if (remaining <= 0) {
      print("💧 Hydration: Goal met ($currentIntake/$dailyGoal). Cancelling reminders.");
      await _notifier.cancel(_notificationIdMorning);
      await _notifier.cancel(_notificationIdEvening);
      return;
    }

    if (now.isBefore(scheduledTimeMorning)) {
      final payloadMorning = {
        'type': 'reminder',
        'subtype': 'hydration',
        'medication': 'Hydration Check',
        'dosage': '$remaining ml remaining',
        'time': '3:00 PM',
        'notificationId': _notificationIdMorning,
        'reminderId': 'hydration_check_morning',
      };

      await _notifier.scheduleReminder(
        id: _notificationIdMorning,
        title: "Hydration Check",
        body: "You have $remaining ml left to reach your goal!",
        scheduledTime: scheduledTimeMorning,
        payload: payloadMorning,
      );

      print("💧 Hydration: Scheduled for 3:00 PM (Remaining: $remaining ml)");
    } else {
      print("💧 Hydration: 3:00 PM already passed or will not be scheduled.");
    }

    if (now.isBefore(scheduledTimeEvening)) {
      final payloadEvening = {
        'type': 'reminder',
        'subtype': 'hydration',
        'medication': 'Hydration Check',
        'dosage': '$remaining ml remaining',
        'time': '6:00 PM',
        'notificationId': _notificationIdEvening,
        'reminderId': 'hydration_check_evening',
      };

      await _notifier.scheduleReminder(
        id: _notificationIdEvening,
        title: "Hydration Check",
        body: "You have $remaining ml left to reach your goal!",
        scheduledTime: scheduledTimeEvening,
        payload: payloadEvening,
      );

      print("💧 Hydration: Scheduled for 6:00 PM (Remaining: $remaining ml)");
    } else {
      print("💧 Hydration: 6:00 PM already passed or will not be scheduled.");
    }
  }
}