import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'reminderModel.dart';
import 'notificationService.dart';
import 'safetyNet.dart';
import 'package:intl/intl.dart';

/// Repository for CRUD operations on reminders
class ReminderRepository {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final NotificationService _notificationService = NotificationService();
  final SafetyNetService _safetyNetService = SafetyNetService();

  String? get _userId => FirebaseAuth.instance.currentUser?.uid;

  /// Create a new reminder
  Future<String> createReminder(Reminder reminder) async {
    if (_userId == null) throw Exception('User not logged in');

    try {
      // Save to Firestore
      final docRef = await _firestore
          .collection('users')
          .doc(_userId)
          .collection('reminders')
          .add(reminder.toMap());

      // Schedule notifications for each time
      await _scheduleReminderNotifications(reminder.copyWith(id: docRef.id));

      return docRef.id;
    } catch (e) {
      print('Error creating reminder: $e');
      rethrow;
    }
  }

  /// Read all reminders for current user
  Future<List<Reminder>> getReminders({bool? activeOnly, String? medicationId}) async {
    if (_userId == null) throw Exception('User not logged in');

    try {
      Query<Map<String, dynamic>> query = _firestore
          .collection('users')
          .doc(_userId)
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
  Future<void> updateReminder(Reminder reminder) async {
    if (_userId == null) throw Exception('User not logged in');

    try {
      // Cancel old notifications
      await _cancelReminderNotifications(reminder.id);

      // Update in Firestore
      await _firestore
          .collection('users')
          .doc(_userId)
          .collection('reminders')
          .doc(reminder.id)
          .update(reminder.toMap());

      // Schedule new notifications if active
      if (reminder.isActive) {
        await _scheduleReminderNotifications(reminder);
      }
    } catch (e) {
      print('Error updating reminder: $e');
      rethrow;
    }
  }

  /// Delete a reminder (with confirmation safety)
  Future<void> deleteReminder(String reminderId, {bool confirmed = false}) async {
    if (_userId == null) throw Exception('User not logged in');
    if (!confirmed) throw Exception('Deletion must be confirmed');

    try {
      // Cancel notifications
      await _cancelReminderNotifications(reminderId);

      // Delete from Firestore
      await _firestore
          .collection('users')
          .doc(_userId)
          .collection('reminders')
          .doc(reminderId)
          .delete();

      // Note: Adherence history is preserved (not deleted)
    } catch (e) {
      print('Error deleting reminder: $e');
      rethrow;
    }
  }

  /// Get adherence logs
  Future<List<AdherenceLog>> getAdherenceLogs({
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    if (_userId == null) throw Exception('User not logged in');

    try {
      Query<Map<String, dynamic>> query = _firestore
          .collection('users')
          .doc(_userId)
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
  Future<void> logAdherence(AdherenceLog log) async {
    if (_userId == null) throw Exception('User not logged in');

    try {
      // Save log
      await _firestore
          .collection('users')
          .doc(_userId)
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

  /// Schedule notifications for a reminder
  Future<void> _scheduleReminderNotifications(Reminder reminder) async {
    for (var timeStr in reminder.times) {
      try {
        final time = DateFormat('hh:mm a').parse(timeStr);
        final notificationId = _generateNotificationId(reminder.id, timeStr);

        await _notificationService.scheduleDaily(
          id: notificationId,
          time: time,
          title: "Time for Medication!",
          body: "${reminder.name} • ${reminder.dosage}",
          medicationName: reminder.name,
          dosage: reminder.dosage,
          isCritical: reminder.isCritical,
        );

        // Create pending notification entry for safety net
        await _createPendingNotification(reminder, time, notificationId);
      } catch (e) {
        print('Error scheduling notification for $timeStr: $e');
      }
    }
  }

  /// Cancel notifications for a reminder
  Future<void> _cancelReminderNotifications(String reminderId) async {
    // Cancel all notifications (IDs are generated deterministically)
    for (int i = 0; i < 24; i++) {
      for (int j = 0; j < 60; j += 5) {
        final id = _generateNotificationId(reminderId, '$i:$j');
        await _notificationService.cancel(id);
      }
    }
  }

  /// Create pending notification entry
  Future<void> _createPendingNotification(
      Reminder reminder, DateTime time, int notificationId) async {
    if (_userId == null) return;

    final scheduledTime = DateTime(
      DateTime.now().year,
      DateTime.now().month,
      DateTime.now().day,
      time.hour,
      time.minute,
    );

    // If time has passed today, schedule for tomorrow
    if (scheduledTime.isBefore(DateTime.now())) {
      scheduledTime.add(const Duration(days: 1));
    }

    await _firestore
        .collection('users')
        .doc(_userId)
        .collection('pendingNotifications')
        .doc('${reminder.id}_${time.hour}_${time.minute}')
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
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

