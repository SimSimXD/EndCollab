import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'reminderModel.dart';
import 'notificationService.dart';
import 'safetyNet.dart';

class ReminderRepository {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final NotificationService _notificationService = NotificationService();
  final SafetyNetService _safetyNetService = SafetyNetService();

  String? get _userId => FirebaseAuth.instance.currentUser?.uid;

  Future<String> createReminder(Reminder reminder) async {
    if (_userId == null) throw Exception('User not logged in');
    try {
      final docRef = await _firestore
          .collection('users')
          .doc(effectiveUserId)
          .collection('reminders')
          .add(reminder.toMap());

      await synchronizeNotifications();
      return docRef.id;
    } catch (e) {
      print('Error creating reminder: $e');
      rethrow;
    }
  }

  Future<List<Reminder>> getReminders({bool? activeOnly, String? medicationId}) async {
    if (_userId == null) throw Exception('User not logged in');
    try {
      Query<Map<String, dynamic>> query = _firestore
          .collection('users')
          .doc(effectiveUserId)
          .collection('reminders');

      if (medicationId != null) query = query.where('medicationId', isEqualTo: medicationId);
      if (activeOnly == true) query = query.where('isActive', isEqualTo: true);

      final snapshot = await query.get();
      return snapshot.docs.map((doc) => Reminder.fromMap(doc.data(), doc.id)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<void> updateReminder(Reminder reminder) async {
    if (_userId == null) throw Exception('User not logged in');
    try {
      await _firestore
          .collection('users')
          .doc(effectiveUserId)
          .collection('reminders')
          .doc(reminder.id)
          .update(reminder.toMap());

      await synchronizeNotifications();
    } catch (e) {
      rethrow;
    }
  }

  Future<void> deleteReminder(String reminderId, {bool confirmed = false}) async {
    if (_userId == null) throw Exception('User not logged in');
    if (!confirmed) throw Exception('Deletion must be confirmed');
    try {
      await _firestore
          .collection('users')
          .doc(effectiveUserId)
          .collection('reminders')
          .doc(reminderId)
          .delete();

      await synchronizeNotifications();
    } catch (e) {
      rethrow;
    }
  }

  Future<void> synchronizeNotifications() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    print("🔄 SYNC: Starting full synchronization...");

    // 1. Wipe everything
    await _notificationService.cancelAll();

    // 2. Clean DB
    final pendingRef = _firestore.collection('users').doc(user.uid).collection('pendingNotifications');
    final pendingSnapshot = await pendingRef.get();
    for (var doc in pendingSnapshot.docs) {
      await doc.reference.delete();
    }

    // 3. Re-schedule
    final reminders = await getReminders();
    final activeReminders = reminders.where((r) => r.isActive).toList();

    for (var reminder in activeReminders) {
      await _scheduleNotificationsForReminder(reminder, isCompletion: false);
    }
    print("✅ SYNC: Complete. ${activeReminders.length} reminders scheduled.");
  }

  Future<void> rescheduleReminder(String reminderId) async {
    if (_userId == null) return;
    try {
      final doc = await _firestore.collection('users').doc(_userId).collection('reminders').doc(reminderId).get();
      if (doc.exists) {
        final reminder = Reminder.fromMap(doc.data()!, doc.id);
        if (reminder.isActive) {
          print("🔄 Rescheduling next instances for ${reminder.name} (Completion Mode)...");
          await _scheduleNotificationsForReminder(reminder, isCompletion: true);
        }
      }
    } catch (e) {
      print("Error rescheduling: $e");
    }
  }

  Future<void> logAdherence(AdherenceLog log) async {
    if (_userId == null) throw Exception('User not logged in');
    try {
      await _firestore.collection('users').doc(_userId).collection('adherenceLogs').doc(log.id).set(log.toMap());
      await _safetyNetService.acknowledgeNotification(log.reminderId);

      await rescheduleReminder(log.reminderId);
    } catch (e) {
      rethrow;
    }
  }

  Future<List<AdherenceLog>> getAdherenceLogs({DateTime? startDate}) async {
    if (_userId == null) return [];
    Query query = _firestore.collection('users').doc(_userId).collection('adherenceLogs').orderBy('createdAt', descending: true);
    if (startDate != null) query = query.where('createdAt', isGreaterThanOrEqualTo: startDate);
    final snapshot = await query.get();
    return snapshot.docs.map((doc) => AdherenceLog.fromMap(doc.data() as Map<String, dynamic>, doc.id)).toList();
  }

  Future<void> decreaseMedicationStock(String reminderId) async {
    if (_userId == null) return;
    try {
      final reminderDoc = await _firestore.collection('users').doc(_userId).collection('reminders').doc(reminderId).get();
      if (!reminderDoc.exists) return;

      final reminderData = reminderDoc.data()!;
      final String? medicationId = reminderData['medicationId'];
      final String dosageString = reminderData['dosage'] ?? '1';

      if (medicationId == null || medicationId.isEmpty) return;

      int amountTaken = 1;
      final RegExp digitRegExp = RegExp(r'\d+');
      final match = digitRegExp.firstMatch(dosageString);
      if (match != null) amountTaken = int.tryParse(match.group(0)!) ?? 1;

      final medRef = _firestore.collection('users').doc(_userId).collection('medications').doc(medicationId);

      final Map<String, dynamic>? stockStatus = await _firestore.runTransaction((transaction) async {
        final medSnapshot = await transaction.get(medRef);
        if (!medSnapshot.exists) return null;

        final medData = medSnapshot.data()!;
        final int currentStock = medData['stock'] ?? 0;
        final int refillThreshold = medData['refillThreshold'] ?? 0;
        final String medName = medData['name'] ?? 'Medication';
        final int newStock = max(0, currentStock - amountTaken); // clamp to 0

        List<dynamic> history = List.from(medData['inventoryHistory'] ?? []);
        history.add({
          'date': Timestamp.now(),
          'change': -amountTaken,
          'type': 'intake',
          'previousStock': currentStock,
          'newStock': newStock,
          'note': 'Taken via Reminder'
        });

        transaction.update(medRef, {
          'stock': newStock,
          'inventoryHistory': history,
          'intakeHistory': FieldValue.arrayUnion([Timestamp.now()]),
        });

        return {'newStock': newStock, 'threshold': refillThreshold, 'name': medName};
      });

      if (stockStatus != null) {
        if (stockStatus['threshold'] > 0 && stockStatus['newStock'] <= stockStatus['threshold']) {
          await _sendLowStockAlert(stockStatus['name'], stockStatus['newStock'], stockStatus['threshold']);
        }
      }
    } catch (e) {
      print("Error updating medication stock: $e");
    }
  }

  Future<void> _sendLowStockAlert(String medName, int currentStock, int threshold) async {
    final int nid = DateTime.now().millisecondsSinceEpoch.remainder(1000000000);
    final payload = {
      'type': 'low_stock',
      'title': "Low Stock: $medName",
      'body': "Current stock: $currentStock. Refill threshold: $threshold.",
      'medication': medName,
      'notificationId': nid,
      'reminderId': 'low_stock_$medName',
    };
    await _notificationService.scheduleReminder(
      id: nid,
      title: "Low Stock Warning: $medName",
      body: "You only have $currentStock left. Please refill soon.",
      scheduledTime: DateTime.now().add(const Duration(seconds: 2)),
      payload: payload,
      isAlarm: false,
    );
  }

  Future<void> _scheduleNotificationsForReminder(Reminder reminder, {required bool isCompletion}) async {
    if (!reminder.isActive) return;

    for (String timeString in reminder.times) {
      final TimeOfDay time = _parseTime(timeString);
      DateTime nextInstance = _calculateNextInstance(reminder, time, isCompletion);

      DateTimeComponents? matchComponent;
      if (reminder.frequency == 'Daily') matchComponent = DateTimeComponents.time;
      else if (reminder.frequency == 'Every Week') matchComponent = DateTimeComponents.dayOfWeekAndTime;
      else if (reminder.frequency == 'Every Month') matchComponent = DateTimeComponents.dayOfMonthAndTime;

      // If this reminder is tied to a medication, check stock before scheduling.
      if (reminder.medicationId != null && reminder.medicationId!.isNotEmpty && _userId != null) {
        try {
          final medDoc = await _firestore
              .collection('users')
              .doc(_userId)
              .collection('medications')
              .doc(reminder.medicationId)
              .get();

          if (medDoc.exists) {
            final medData = medDoc.data()!;
            final int currentStock = medData['stock'] ?? 0;
            final int refillThreshold = medData['refillThreshold'] ?? 0;
            final String medName = medData['name'] ?? reminder.name;

            if (currentStock <= 0) {
              print("🔕 Skipping scheduling for '${reminder.name}' at $timeString — stock is zero.");
              await _sendLowStockAlert(medName, currentStock, refillThreshold);
              continue;
            }
          }
        } catch (e) {
          print("⚠️ Stock check failed for ${reminder.name}: $e — proceeding with scheduling.");
        }
      }

      // Make a deterministic-ish notification id: hash(reminderId + time) mapped to large space
      final String uniqueString = "${reminder.id}_${time.hour}_${time.minute}";
      final int notificationId = _generateNotificationId(uniqueString);

      final payload = {
        'type': 'reminder',
        'reminderId': reminder.id,
        'medication': reminder.name,
        'dosage': reminder.dosage,
        'time': timeString,
        'isCritical': reminder.isCritical,
        'notificationId': notificationId,
      };

      await _notificationService.scheduleReminder(
        id: notificationId,
        title: "Time to take ${reminder.name}",
        body: "Take ${reminder.dosage}. Tap to log.",
        scheduledTime: nextInstance,
        matchDateTimeComponents: matchComponent,
        isAlarm: true,
        payload: payload,
      );

      if (_userId != null) {
        final pendingData = PendingNotification(
          reminderId: reminder.id,
          reminderName: reminder.name,
          dosage: reminder.dosage,
          scheduledTime: nextInstance,
          isCritical: reminder.isCritical,
          notificationId: notificationId,
          createdAt: DateTime.now(),
        );

        await _firestore.collection('users').doc(_userId).collection('pendingNotifications').add(pendingData.toMap());
      }
    }
  }

  DateTime _calculateNextInstance(Reminder reminder, TimeOfDay time, bool isCompletion) {
    final now = DateTime.now();
    DateTime candidate = DateTime(now.year, now.month, now.day, time.hour, time.minute);

    final DateTime compareTime = isCompletion ? now.add(const Duration(minutes: 5)) : now;

    if (reminder.frequency == 'Daily') {
      if (candidate.isBefore(compareTime)) candidate = candidate.add(const Duration(days: 1));
    } else if (reminder.frequency == 'Every Week') {
      int desiredWeekday = reminder.startDate.weekday; // 1..7
      while (candidate.weekday != desiredWeekday || candidate.isBefore(compareTime)) {
        candidate = candidate.add(const Duration(days: 1));
      }
    } else if (reminder.frequency == 'Specific Days' && reminder.specificDays != null) {
      for (int i = 0; i < 14; i++) {
        if (reminder.specificDays!.contains(candidate.weekday) && candidate.isAfter(compareTime)) {
          break;
        }
        candidate = candidate.add(const Duration(days: 1));
      }
    } else {
      if (candidate.isBefore(compareTime)) candidate = candidate.add(const Duration(days: 1));
    }
    return candidate;
  }

  int _generateNotificationId(String uniqueString) {
    // Simple non-cryptographic hash expanded to larger space
    int hash = 2166136261;
    for (int i = 0; i < uniqueString.length; i++) {
      hash = (hash ^ uniqueString.codeUnitAt(i)) * 16777619;
    }
    // Map to positive 9-digit int
    return (hash & 0x7FFFFFFF) % 1000000000;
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