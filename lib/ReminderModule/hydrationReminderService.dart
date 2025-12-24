import 'package:flutter/material.dart';
import 'notificationService.dart';

class HydrationReminderService {
  static final HydrationReminderService _instance = HydrationReminderService._internal();
  factory HydrationReminderService() => _instance;
  HydrationReminderService._internal();

  final NotificationService _notifier = NotificationService();

  static const int _reminderHour = 15;
  static const int _reminderMinute = 0;
  static const int _notificationId = 88888;

  Future<void> updateReminder(int currentIntake, int dailyGoal) async {
    final int remaining = dailyGoal - currentIntake;
    final DateTime now = DateTime.now();

    DateTime scheduledTime = DateTime(
      now.year,
      now.month,
      now.day,
      _reminderHour,
      _reminderMinute,
    );

    // Case A: Goal met? Cancel.
    if (remaining <= 0) {
      print("💧 Hydration: Goal met ($currentIntake/$dailyGoal). Cancelling reminder.");
      await _notifier.cancel(_notificationId);
      return;
    }

    // Case B: Past 3 PM?
    if (now.isAfter(scheduledTime)) {
      print("💧 Hydration: It is past 3 PM. No reminder set for today.");
      return;
    }

    // --- SCHEDULE ---
    final Map<String, dynamic> payload = {
      'type': 'reminder',
      'subtype': 'hydration', // <--- NEW: Tells the dialog to show Water UI
      'medication': 'Hydration Check',
      'dosage': '$remaining ml remaining',
      'time': '3:00 PM',
      'id': 'hydration_check'
    };

    await _notifier.scheduleReminder(
      id: _notificationId,
      title: "Hydration Check",
      body: "You have $remaining ml left to reach your goal!",
      scheduledTime: scheduledTime,
      payload: payload,
    );

    print("💧 Hydration: Scheduled for 3:00 PM (Remaining: $remaining ml)");
  }
}