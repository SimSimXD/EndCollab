import 'package:flutter/material.dart';
import 'notificationService.dart';

class HydrationReminderService {
  // Singleton pattern to ensure we use the same instance everywhere
  static final HydrationReminderService _instance = HydrationReminderService._internal();
  factory HydrationReminderService() => _instance;
  HydrationReminderService._internal();

  final NotificationService _notifier = NotificationService();

  // Configuration: 3:00 PM
  static const int _reminderHour = 15;
  static const int _reminderMinute = 0;
  static const int _notificationId = 88888; // Unique constant ID for hydration

  /// Calculates progress and schedules/updates/cancels the 3 PM reminder
  Future<void> updateReminder(int currentIntake, int dailyGoal) async {
    final int remaining = dailyGoal - currentIntake;
    final DateTime now = DateTime.now();

    // 1. Calculate the scheduled time for TODAY at 3:00 PM
    DateTime scheduledTime = DateTime(
      now.year,
      now.month,
      now.day,
      _reminderHour,
      _reminderMinute,
    );

    // --- LOGIC CHECKS ---

    // Case A: Goal met? Cancel any pending reminder.
    if (remaining <= 0) {
      print("💧 Hydration: Goal met ($currentIntake/$dailyGoal). Cancelling reminder.");
      await _notifier.cancel(_notificationId);
      return;
    }

    // Case B: Is it already past 3:00 PM?
    // We don't schedule for the past. We also don't schedule for tomorrow yet
    // because we don't know tomorrow's intake (it resets to 0).
    if (now.isAfter(scheduledTime)) {
      print("💧 Hydration: It is past 3 PM. No reminder set for today.");
      return;
    }

    // --- SCHEDULE ---

    // Prepare the pop-up data
    final Map<String, dynamic> payload = {
      'type': 'reminder', // Uses the same 'reminder' type so your main.dart listener catches it
      'medication': 'Hydration Check', // Reusing the "medication" field for the title
      'dosage': '$remaining ml remaining', // Reusing "dosage" for the subtitle
      'time': '3:00 PM',
      'id': 'hydration_check'
    };

    // Schedule (or overwrite) the notification
    await _notifier.scheduleReminder(
      id: _notificationId,
      title: "💧 Hydration Check",
      body: "It's 3 PM! You are ${remaining}ml away from your goal. Drink up!",
      scheduledTime: scheduledTime,
      payload: payload,
    );

    print("💧 Hydration: Reminder set for 3:00 PM. Remaining: $remaining ml");
  }
}