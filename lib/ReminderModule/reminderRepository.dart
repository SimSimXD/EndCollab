import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'reminderModel.dart';
import 'notificationService.dart';
import 'safetyNet.dart';
import 'package:intl/intl.dart';
import 'package:flutter/material.dart'; // Added for TimeOfDay

/// Repository for CRUD operations on reminders
class ReminderRepository {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final NotificationService _notificationService = NotificationService();
  final SafetyNetService _safetyNetService = SafetyNetService();

  String? get _userId => FirebaseAuth.instance.currentUser?.uid;

  /// Create a new reminder
  Future<String> createReminder(Reminder reminder, {String? userId}) async {
    final effectiveUserId = userId ?? _userId;
    if (effectiveUserId == null) throw Exception('User not logged in');

    try {
      // Save to Firestore
      final docRef = await _firestore
          .collection('users')
          .doc(effectiveUserId)
          .collection('reminders')
          .add(reminder.toMap());

      // Schedule notifications for each time using the new ID
      final savedReminder = reminder.copyWith(id: docRef.id);
      await _scheduleNotificationsForReminder(savedReminder);

      return docRef.id;
    } catch (e) {
      print('Error creating reminder: $e');
      rethrow;
    }
  }

  /// Get a stream of reminders for real-time updates
  Stream<List<Reminder>> getRemindersStream({bool? activeOnly, String? medicationId, String? userId}) {
    final effectiveUserId = userId ?? _userId;
    if (effectiveUserId == null) return Stream.value([]);

    Query<Map<String, dynamic>> query = _firestore
        .collection('users')
        .doc(effectiveUserId)
        .collection('reminders');

    if (medicationId != null) {
      query = query.where('medicationId', isEqualTo: medicationId);
    }

    if (activeOnly == true) {
      query = query.where('isActive', isEqualTo: true);
    }

    return query.snapshots().map((snapshot) {
      return snapshot.docs
          .map((doc) => Reminder.fromMap(doc.data(), doc.id))
          .toList();
    });
  }

  /// Read all reminders for current user
  Future<List<Reminder>> getReminders({bool? activeOnly, String? medicationId, String? userId}) async {
    final effectiveUserId = userId ?? _userId;
    if (effectiveUserId == null) throw Exception('User not logged in');

    try {
      Query<Map<String, dynamic>> query = _firestore
          .collection('users')
          .doc(effectiveUserId)
          .collection('reminders');

      if (medicationId != null) {
        query = query.where('medicationId', isEqualTo: medicationId);
      }

      if (activeOnly == true) {
        query = query.where('isActive', isEqualTo: true);
      }

      final snapshot = await query.get();
      return snapshot.docs
          .map((doc) => Reminder.fromMap(doc.data(), doc.id))
          .toList();
    } catch (e) {
      print('Error getting reminders: $e');
      return [];
    }
  }

  /// Update an existing reminder
  Future<void> updateReminder(Reminder reminder, {String? userId}) async {
    final effectiveUserId = userId ?? _userId;
    if (effectiveUserId == null) throw Exception('User not logged in');

    try {
      // Cancel old notifications first (simple approach: cancel likely IDs)
      // Since we use deterministic IDs based on Hash, we can rely on overwriting
      // or explicit cancellation if times changed.
      // For safety, you might want to cancel old times if you tracked them,
      // but overwriting with new schedule is often sufficient for same-time updates.
      // Ideally, you cancel specific IDs, but here we proceed to schedule new ones.

      // Update in Firestore
      await _firestore
          .collection('users')
          .doc(effectiveUserId)
          .collection('reminders')
          .doc(reminder.id)
          .update(reminder.toMap());

      // Schedule new notifications if active
      if (reminder.isActive) {
        await _scheduleNotificationsForReminder(reminder);
      } else {
        // If inactive, we should try to cancel.
        // We iterate through the times to generate the IDs to cancel.
        for (String time in reminder.times) {
          final id = _generateNotificationId(reminder.id, time);
          await _notificationService.cancel(id);
        }
      }
    } catch (e) {
      print('Error updating reminder: $e');
      rethrow;
    }
  }

  /// Delete a reminder (with confirmation safety)
  Future<void> deleteReminder(String reminderId, {bool confirmed = false, String? userId}) async {
    final effectiveUserId = userId ?? _userId;
    if (effectiveUserId == null) throw Exception('User not logged in');
    if (!confirmed) throw Exception('Deletion must be confirmed');

    try {
      // We need to fetch the reminder first to know which notification IDs to cancel
      // (since IDs depend on the time strings)
      final doc = await _firestore
          .collection('users')
          .doc(effectiveUserId)
          .collection('reminders')
          .doc(reminderId)
          .get();

      if (doc.exists) {
        final reminder = Reminder.fromMap(doc.data()!, doc.id);
        for (String time in reminder.times) {
          final id = _generateNotificationId(reminder.id, time);
          await _notificationService.cancel(id);
        }
      }

      // Delete from Firestore
      await _firestore
          .collection('users')
          .doc(effectiveUserId)
          .collection('reminders')
          .doc(reminderId)
          .delete();

    } catch (e) {
      print('Error deleting reminder: $e');
      rethrow;
    }
  }

  Future<List<AdherenceLog>> getAdherenceLogs({
    DateTime? startDate,
    DateTime? endDate,
    String? userId,
  }) async {
    final effectiveUserId = userId ?? _userId;
    if (effectiveUserId == null) throw Exception('User not logged in');

    try {
      Query<Map<String, dynamic>> query = _firestore
          .collection('users')
          .doc(effectiveUserId)
          .collection('adherenceLogs')
          .orderBy('scheduledTime', descending: true);

      if (startDate != null) {
        query = query.where('scheduledTime',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startDate));
      }
      if (endDate != null) {
        query = query.where('scheduledTime',
            isLessThanOrEqualTo: Timestamp.fromDate(endDate));
      }

      final snapshot = await query.get();
      return snapshot.docs
          .map((doc) => AdherenceLog.fromMap(doc.data(), doc.id))
          .toList();
    } catch (e) {
      print('Error getting adherence logs: $e');
      return [];
    }
  }

  /// Log medication action (Taken, Skipped, etc.)
  Future<void> logAdherence(AdherenceLog log, {String? userId}) async {
    final effectiveUserId = userId ?? _userId;
    if (effectiveUserId == null) throw Exception('User not logged in');

    try {
      // Save log
      await _firestore
          .collection('users')
          .doc(effectiveUserId)
          .collection('adherenceLogs')
          .doc(log.id)
          .set(log.toMap());

      // Acknowledge pending notification
      await _safetyNetService.acknowledgeNotification(log.reminderId);
    } catch (e) {
      print('Error logging adherence: $e');
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // UPDATED SCHEDULING LOGIC FOR POP-UPS
  // ---------------------------------------------------------------------------

  /// Schedule notifications for a reminder
  Future<void> _scheduleNotificationsForReminder(Reminder reminder) async {
    if (!reminder.isActive) return;

    for (var timeStr in reminder.times) {
      try {
        // 1. Parse time string (e.g. "08:00 AM")
        final TimeOfDay time = _parseTime(timeStr);

        // 2. Calculate the specific DateTime for the next occurrence
        final now = DateTime.now();
        var scheduledDate = DateTime(now.year, now.month, now.day, time.hour, time.minute);

        // If the time has already passed today, schedule for tomorrow
        if (scheduledDate.isBefore(now)) {
          scheduledDate = scheduledDate.add(const Duration(days: 1));
        }

        // 3. Generate deterministic ID
        final notificationId = _generateNotificationId(reminder.id, timeStr);

        // 4. Create Payload Data (This is what makes the Pop-up work)
        final Map<String, dynamic> payload = {
          'id': reminder.id,
          'medication': reminder.name,
          'dosage': reminder.dosage,
          'time': timeStr,
          'type': 'reminder' // Key identifier for your main.dart listener
        };

        // 5. Call the Service
        await _notificationService.scheduleReminder(
          id: notificationId,
          title: "Time for ${reminder.name}",
          body: "Take ${reminder.dosage}. Tap to log.",
          scheduledTime: scheduledDate,
          payload: payload,
        );

        // 6. Create pending notification entry for Safety Net
        await _createPendingNotification(reminder, scheduledDate, notificationId);

      } catch (e) {
        print('Error scheduling notification for $timeStr: $e');
      }
    }
  }

  /// Create pending notification entry (Safety Net)
  Future<void> _createPendingNotification(
      Reminder reminder, DateTime scheduledTime, int notificationId) async {
    if (_userId == null) return;

    // Use a unique ID for the pending doc
    final docId = '${reminder.id}_${scheduledTime.millisecondsSinceEpoch}';

    await _firestore
        .collection('users')
        .doc(_userId)
        .collection('pendingNotifications')
        .doc(docId)
        .set({
      'reminderId': reminder.id,
      'reminderName': reminder.name,
      'dosage': reminder.dosage,
      'scheduledTime': Timestamp.fromDate(scheduledTime),
      'isCritical': reminder.isCritical,
      'notificationId': notificationId,
      'createdAt': Timestamp.now(),
      'retryCount': 0,
    });
  }

  /// Generate deterministic notification ID
  int _generateNotificationId(String reminderId, String timeStr) {
    final hash = reminderId.hashCode + timeStr.hashCode;
    return hash.abs() % 1000000;
  }

  /// Parse time string "HH:mm AM/PM" to TimeOfDay
  TimeOfDay _parseTime(String s) {
    try {
      final format = DateFormat.jm(); // requires package:intl
      return TimeOfDay.fromDateTime(format.parse(s));
    } catch (e) {
      print("Error parsing time: $s");
      return const TimeOfDay(hour: 8, minute: 0);
    }
  }
}

/// Extension to create copy of reminder
extension ReminderCopyWith on Reminder {
  Reminder copyWith({
    String? id,
    String? name,
    String? dosage,
    String? type,
    List<String>? times,
    String? frequency,
    List<int>? specificDays,
    DateTime? startDate,
    DateTime? endDate,
    bool? isCritical,
    bool? isActive,
    String? notes,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? medicationId, // Added this field
  }) {
    return Reminder(
      id: id ?? this.id,
      name: name ?? this.name,
      dosage: dosage ?? this.dosage,
      type: type ?? this.type,
      times: times ?? this.times,
      frequency: frequency ?? this.frequency,
      specificDays: specificDays ?? this.specificDays,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      isCritical: isCritical ?? this.isCritical,
      isActive: isActive ?? this.isActive,
      notes: notes ?? this.notes,
      medicationId: medicationId ?? this.medicationId, // Added this
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}