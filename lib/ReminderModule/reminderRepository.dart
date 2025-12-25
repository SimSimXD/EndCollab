import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'reminderModel.dart';
import 'notificationService.dart';
import 'safetyNet.dart';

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

      // Schedule notifications using the new ID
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
      await _firestore
          .collection('users')
          .doc(effectiveUserId)
          .collection('reminders')
          .doc(reminder.id)
          .update(reminder.toMap());

      if (reminder.isActive) {
        await _scheduleNotificationsForReminder(reminder);
      } else {
        // If inactive, cancel all associated notifications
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
      // Fetch first to get time strings for cancellation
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

  /// Cancels all system alarms and reschedules only Active ones.
  Future<void> synchronizeNotifications() async {
    if (_userId == null) return;

    try {
      print("🔄 Starting Notification Sync...");

      // Nuke existing alarms to prevent duplicates or ghosts
      await _notificationService.cancelAll();

      // Fetch ONLY active reminders from DB
      final activeReminders = await getReminders(activeOnly: true);

      // Reschedule them one by one
      int count = 0;
      for (var reminder in activeReminders) {
        await _scheduleNotificationsForReminder(reminder);
        count++;
      }

      print("✅ Sync Complete: Rescheduled $count active reminders.");

    } catch (e) {
      print("❌ Error synchronizing notifications: $e");
    }
  }

  /// Decrements the medication stock and checks for Low Stock
  Future<void> decreaseMedicationStock(String reminderId) async {
    if (_userId == null) return;

    try {
      // Get the Reminder to find the linked Medication ID
      final reminderDoc = await _firestore
          .collection('users')
          .doc(_userId)
          .collection('reminders')
          .doc(reminderId)
          .get();

      if (!reminderDoc.exists) return;
      final reminderData = reminderDoc.data()!;
      final String? medicationId = reminderData['medicationId'];
      final String dosageString = reminderData['dosage'] ?? '1';

      if (medicationId == null || medicationId.isEmpty) return;

      // Calculate amount to take
      int amountTaken = 1;
      final RegExp digitRegExp = RegExp(r'\d+');
      final match = digitRegExp.firstMatch(dosageString);
      if (match != null) {
        amountTaken = int.tryParse(match.group(0)!) ?? 1;
      }

      final medRef = _firestore
          .collection('users')
          .doc(_userId)
          .collection('medications')
          .doc(medicationId);

      // Run Transaction & Return Stock Status
      final Map<String, dynamic>? stockStatus = await _firestore.runTransaction((transaction) async {
        final medSnapshot = await transaction.get(medRef);
        if (!medSnapshot.exists) return null;

        final medData = medSnapshot.data()!;
        final int currentStock = medData['stock'] ?? 0;
        final int refillThreshold = medData['refillThreshold'] ?? 0; // Get the threshold
        final String medName = medData['name'] ?? 'Medication';

        final int newStock = currentStock - amountTaken;

        // Create History
        final newHistoryItem = {
          'date': Timestamp.now(),
          'change': -amountTaken,
          'type': 'intake',
          'previousStock': currentStock,
          'newStock': newStock,
          'note': 'Taken via Reminder'
        };

        List<dynamic> history = List.from(medData['inventoryHistory'] ?? []);
        history.add(newHistoryItem);

        // Update DB
        transaction.update(medRef, {
          'stock': newStock,
          'inventoryHistory': history,
          'intakeHistory': FieldValue.arrayUnion([Timestamp.now()]),
        });

        // Return data for the alert check
        return {
          'newStock': newStock,
          'threshold': refillThreshold,
          'name': medName
        };
      });

      print("✅ Stock updated for medication: $medicationId ( -$amountTaken )");

      // Check for Low Stock Alert
      if (stockStatus != null) {
        final int newStock = stockStatus['newStock'];
        final int threshold = stockStatus['threshold'];
        final String name = stockStatus['name'];

        // Trigger alert if stock is below or equal to threshold (and threshold is set)
        if (threshold > 0 && newStock <= threshold) {
          await _sendLowStockAlert(name, newStock, threshold);
        }
      }

    } catch (e) {
      print("Error updating medication stock: $e");
    }
  }


  /// Helper to send the Low Stock Notification
  Future<void> _sendLowStockAlert(String medName, int currentStock, int threshold) async {
    print("⚠️ Low Stock Alert: $medName has $currentStock left (Threshold: $threshold)");

    await _notificationService.scheduleReminder(
      id: DateTime.now().millisecondsSinceEpoch % 100000, // Unique ID
      title: "Low Stock Warning: $medName",
      body: "You only have $currentStock left. Please refill soon.",
      scheduledTime: DateTime.now().add(const Duration(seconds: 2)), // Delay slightly so it appears after the "Taken" feedback
      payload: {
        'type': 'general', // General type so it doesn't trigger a popup dialog
        'title': "Low Stock: $medName",
        'body': "Current stock: $currentStock. Refill threshold: $threshold.",
      },
    );
  }

  // --- ADHERENCE LOGGING ---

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

      // Stop the safety net alarm
      await _safetyNetService.acknowledgeNotification(log.reminderId);
    } catch (e) {
      print('Error logging adherence: $e');
      rethrow;
    }
  }

  Future<List<AdherenceLog>> getAdherenceLogs({DateTime? startDate, DateTime? endDate, String? userId}) async {
    final effectiveUserId = userId ?? _userId;
    if (effectiveUserId == null) throw Exception('User not logged in');
    try {
      Query<Map<String, dynamic>> query = _firestore
          .collection('users')
          .doc(effectiveUserId)
          .collection('adherenceLogs')
          .orderBy('scheduledTime', descending: true);

      if (startDate != null) {
        query = query.where('scheduledTime', isGreaterThanOrEqualTo: Timestamp.fromDate(startDate));
      }
      if (endDate != null) {
        query = query.where('scheduledTime', isLessThanOrEqualTo: Timestamp.fromDate(endDate));
      }
      final snapshot = await query.get();
      return snapshot.docs.map((doc) => AdherenceLog.fromMap(doc.data(), doc.id)).toList();
    } catch (e) {
      print('Error fetching logs: $e');
      return [];
    }
  }

  Stream<List<AdherenceLog>> getAdherenceLogsStream({DateTime? startDate, DateTime? endDate, String? userId}) {
    final effectiveUserId = userId ?? _userId;
    if (effectiveUserId == null) return Stream.value([]);

    Query<Map<String, dynamic>> query = _firestore
        .collection('users')
        .doc(effectiveUserId)
        .collection('adherenceLogs')
        .orderBy('scheduledTime', descending: true);

    if (startDate != null) {
      query = query.where('scheduledTime', isGreaterThanOrEqualTo: Timestamp.fromDate(startDate));
    }
    if (endDate != null) {
      query = query.where('scheduledTime', isLessThanOrEqualTo: Timestamp.fromDate(endDate));
    }

    return query.snapshots().map((snapshot) {
      return snapshot.docs
          .map((doc) => AdherenceLog.fromMap(doc.data(), doc.id))
          .toList();
    });
  }

  // --- SCHEDULING HELPERS ---

  Future<void> _scheduleNotificationsForReminder(Reminder reminder) async {
    if (!reminder.isActive) return;

    // 1. FETCH CUSTOM STYLING (Icon & Color)
    int? customIconCode;
    int? customColorValue;

    if (reminder.medicationId != null && _userId != null) {
      try {
        final medDoc = await _firestore
            .collection('users')
            .doc(_userId)
            .collection('medications')
            .doc(reminder.medicationId)
            .get();

        if (medDoc.exists) {
          final data = medDoc.data();
          customIconCode = data?['icon'];
          customColorValue = data?['color'];
        }
      } catch (e) {
        print("⚠️ Could not fetch styling for notification: $e");
      }
    }

    for (var timeStr in reminder.times) {
      try {
        final TimeOfDay time = _parseTime(timeStr);
        final now = DateTime.now();
        var scheduledDate = DateTime(now.year, now.month, now.day, time.hour, time.minute);

        if (scheduledDate.isBefore(now)) {
          scheduledDate = scheduledDate.add(const Duration(days: 1));
        }

        final notificationId = _generateNotificationId(reminder.id, timeStr);

        // 2. INJECT CUSTOM STYLE INTO PAYLOAD
        final Map<String, dynamic> payload = {
          'id': reminder.id,
          'medication': reminder.name,
          'dosage': reminder.dosage,
          'time': timeStr,
          'type': 'reminder',
          'icon': customIconCode,
          'color': customColorValue,
          'scheduledDate': scheduledDate.millisecondsSinceEpoch,
        };

        await _notificationService.scheduleReminder(
          id: notificationId,
          title: "Time for ${reminder.name}",
          body: "Take ${reminder.dosage}. Tap to log.",
          scheduledTime: scheduledDate,
          payload: payload,
        );

        await _createPendingNotification(reminder, scheduledDate, notificationId);

      } catch (e) {
        print('Error scheduling: $e');
      }
    }
  }

  Future<void> _createPendingNotification(Reminder reminder, DateTime scheduledTime, int notificationId) async {
    if (_userId == null) return;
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

  int _generateNotificationId(String reminderId, String timeStr) {
    final hash = reminderId.hashCode + timeStr.hashCode;
    return hash.abs() % 1000000;
  }

  TimeOfDay _parseTime(String s) {
    try {
      final format = DateFormat.jm();
      return TimeOfDay.fromDateTime(format.parse(s));
    } catch (e) {
      return const TimeOfDay(hour: 8, minute: 0);
    }
  }
}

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
    String? medicationId,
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
      medicationId: medicationId ?? this.medicationId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}