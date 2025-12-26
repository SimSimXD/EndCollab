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

  /// --- Existing API preserved ---
  Future<String> createReminder(Reminder reminder) async {
    if (_userId == null) throw Exception('User not logged in');
    try {
      final docRef = await _firestore
          .collection('users')
          .doc(_userId)
          .collection('reminders')
          .add(reminder.toMap());

      await synchronizeNotifications();
      return docRef.id;
    } catch (e) {
      print('Error creating reminder: $e');
      rethrow;
    }
  }

  /// Compatibility wrapper:
  /// Accepts granular fields (endDate etc.) similar to the older API that callers may use.
  /// Optional userId allows older call sites that passed userId to continue working.
  Future<String> createReminderFromFields({
    String? userId,
    required String name,
    String dosage = '',
    String type = 'Pill',
    List<String>? times,
    String frequency = 'Daily',
    List<int>? specificDays,
    DateTime? startDate,
    DateTime? endDate,
    bool isCritical = false,
    bool isActive = true,
    String? notes,
    String? medicationId,
    String? imagePath,
  }) async {
    final uid = userId ?? _userId;
    if (uid == null) throw Exception('User not logged in');

    final now = DateTime.now();
    final reminder = Reminder(
      id: '',
      name: name,
      dosage: dosage,
      type: type,
      times: times ?? ['08:00 AM'],
      frequency: frequency,
      specificDays: specificDays,
      startDate: startDate ?? now,
      endDate: endDate,
      isCritical: isCritical,
      isActive: isActive,
      notes: notes,
      medicationId: medicationId,
      imagePath: imagePath,
      createdAt: now,
      updatedAt: now,
    );

    try {
      final docRef = await _firestore
          .collection('users')
          .doc(uid)
          .collection('reminders')
          .add(reminder.toMap());

      await synchronizeNotifications();
      return docRef.id;
    } catch (e) {
      print('Error creating reminder (fields): $e');
      rethrow;
    }
  }

  /// Get reminders (existing). Accepts optional userId for backwards compatibility.
  Future<List<Reminder>> getReminders({bool? activeOnly, String? medicationId, String? userId}) async {
    final uid = userId ?? _userId;
    if (uid == null) throw Exception('User not logged in');
    try {
      Query<Map<String, dynamic>> query = _firestore.collection('users').doc(uid).collection('reminders');

      if (medicationId != null) query = query.where('medicationId', isEqualTo: medicationId);
      if (activeOnly == true) query = query.where('isActive', isEqualTo: true);

      final snapshot = await query.get();
      return snapshot.docs.map((doc) => Reminder.fromMap(doc.data(), doc.id)).toList();
    } catch (e) {
      print('getReminders error: $e');
      return [];
    }
  }

  /// New: Stream-based API for UI (backwards compatibility for callers expecting getRemindersStream)
  Stream<List<Reminder>> getRemindersStream({bool? activeOnly, String? medicationId, String? userId}) {
    final uid = userId ?? _userId;
    if (uid == null) return const Stream.empty();

    Query<Map<String, dynamic>> query = _firestore.collection('users').doc(uid).collection('reminders');
    if (medicationId != null) query = query.where('medicationId', isEqualTo: medicationId);
    if (activeOnly == true) query = query.where('isActive', isEqualTo: true);

    return query.snapshots().map((snap) => snap.docs.map((d) => Reminder.fromMap(d.data(), d.id)).toList());
  }

  Future<void> updateReminder(Reminder reminder, {String? userId}) async {
    final uid = userId ?? _userId;
    if (uid == null) throw Exception('User not logged in');
    try {
      await _firestore
          .collection('users')
          .doc(uid)
          .collection('reminders')
          .doc(reminder.id)
          .update(reminder.toMap());

      await synchronizeNotifications();
    } catch (e) {
      rethrow;
    }
  }

  Future<void> deleteReminder(String reminderId, {bool confirmed = false, String? userId}) async {
    final uid = userId ?? _userId;
    if (uid == null) throw Exception('User not logged in');
    if (!confirmed) throw Exception('Deletion must be confirmed');
    try {
      await _firestore
          .collection('users')
          .doc(uid)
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

  // lib/ReminderModule/reminderRepository.dart
// Update logAdherence to create a notification doc for the user's bell (adherence/hydration logs).

  Future<void> logAdherence(AdherenceLog log) async {
    final user = FirebaseAuth.instance.currentUser;
    final uid = user?.uid ?? _userId;
    if (uid == null) throw Exception('User not logged in');

    try {
      await _firestore
          .collection('users')
          .doc(uid)
          .collection('adherenceLogs')
          .doc(log.id)
          .set(log.toMap());

      // Acknowledge SafetyNet so pendingNotifications are removed
      await _safetyNetService.acknowledgeNotification(log.reminderId);

      // ALSO: create a bell notification so the Notification Bell shows an adherence entry
      try {
        final bool isHydration = (log.reminderName?.toString().toLowerCase().contains('hydrate') ?? false)
            || (log.reminderName?.toString().toLowerCase().contains('hydration') ?? false);

        final notif = {
          'type': isHydration ? 'hydration_log' : 'adherence',
          'title': isHydration ? 'Hydration Logged' : '${log.status}: ${log.reminderName}',
          'body': isHydration
              ? 'Hydration logged at ${DateFormat('hh:mm a').format(log.actualTime ?? DateTime.now())}'
              : '${log.reminderName} marked ${log.status}',
          'timestamp': FieldValue.serverTimestamp(),
          'read': false,
          'status': 'active',
          'reminderId': log.reminderId,
          'reminderName': log.reminderName,
          'scheduledTime': Timestamp.fromDate(log.scheduledTime),
          'adherenceId': log.id,
          'source': 'reminder_module',
          'isHydration': isHydration,
        };

        await _firestore.collection('users').doc(uid).collection('notifications').add(notif);
        print('🛎️ Adherence/hydration notification saved for user $uid');
      } catch (e) {
        print('⚠️ Failed to write adherence notification for user $uid: $e');
      }

      // Re-schedule next instance, if applicable
      await rescheduleReminder(log.reminderId);
    } catch (e) {
      rethrow;
    }
  }

  Future<List<AdherenceLog>> getAdherenceLogs({DateTime? startDate, DateTime? endDate, String? userId}) async {
    final uid = userId ?? _userId;
    if (uid == null) return [];
    try {
      Query query = _firestore
          .collection('users')
          .doc(uid)
          .collection('adherenceLogs')
          .orderBy('createdAt', descending: true);

      if (startDate != null) {
        query = query.where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(startDate));
      }
      if (endDate != null) {
        query = query.where('createdAt', isLessThanOrEqualTo: Timestamp.fromDate(endDate));
      }

      final snapshot = await query.get();
      return snapshot.docs.map((doc) => AdherenceLog.fromMap(doc.data() as Map<String, dynamic>, doc.id)).toList();
    } catch (e) {
      print("getAdherenceLogs error: $e");
      return [];
    }
  }

  /// Stream-based API for adherence logs - provides real-time updates
  Stream<List<AdherenceLog>> getAdherenceLogsStream({DateTime? startDate, DateTime? endDate, String? userId}) {
    final uid = userId ?? _userId;
    if (uid == null) return const Stream.empty();
    
    try {
      Query query = _firestore
          .collection('users')
          .doc(uid)
          .collection('adherenceLogs')
          .orderBy('createdAt', descending: true);

      if (startDate != null) {
        query = query.where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(startDate));
      }
      if (endDate != null) {
        query = query.where('createdAt', isLessThanOrEqualTo: Timestamp.fromDate(endDate));
      }

      return query.snapshots().map((snap) => 
        snap.docs.map((d) => AdherenceLog.fromMap(d.data() as Map<String, dynamic>, d.id)).toList()
      );
    } catch (e) {
      print("getAdherenceLogsStream error: $e");
      return const Stream.empty();
    }
  }

  Future<void> decreaseMedicationStock(String reminderId) async {
    try {
      // Load reminder -> medicationId -> amountTaken
      final reminderDoc = await _firestore.collection('users').doc(_userId).collection('reminders').doc(reminderId).get();
      if (!reminderDoc.exists) return;

      final reminderData = reminderDoc.data()!;
      final medId = reminderData['medicationId'] as String?;
      if (medId == null || medId.isEmpty) return;

      // Determine amount to deduct (try to pull dosageQuantity from medication)
      int amountTaken = 1;
      // fetch medication to determine dosageQuantity (safeguard)
      final medSnapshot = await _firestore.collection('users').doc(_userId).collection('medications').doc(medId).get();
      if (medSnapshot.exists) {
        final med = medSnapshot.data()!;
        final dynamic dq = med['dosageQuantity'] ?? med['dosage'] ?? 1;
        amountTaken = (dq is num) ? (dq as num).round() : int.tryParse('$dq') ?? 1;
      }

      Map<String, dynamic>? stockStatus;

      await _firestore.runTransaction((transaction) async {
        final medRef = _firestore.collection('users').doc(_userId).collection('medications').doc(medId);
        final medSnap = await transaction.get(medRef);
        if (!medSnap.exists) throw Exception('Medication not found');

        final medData = medSnap.data()!;
        final int currentStock = (medData['stock'] is num) ? (medData['stock'] as num).toInt() : int.tryParse('${medData['stock']}') ?? 0;
        final int refillThreshold = (medData['refillThreshold'] is num) ? (medData['refillThreshold'] as num).toInt() : int.tryParse('${medData['refillThreshold']}') ?? 0;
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

        stockStatus = {'newStock': newStock, 'threshold': refillThreshold, 'name': medName, 'medId': medId};
      });

      if (stockStatus != null) {
        final newStock = stockStatus!['newStock'] as int;
        final threshold = stockStatus!['threshold'] as int;
        final medName = stockStatus!['name'] as String;
        final medId = stockStatus!['medId'] as String;

        if (threshold > 0 && newStock <= threshold) {
          await _sendLowStockAlert(medName, newStock, threshold);
        }

        // NEW: If stock reached zero, create a criticalAlerts doc to escalate immediately
        if (newStock == 0) {
          try {
            final alert = {
              'sourceUserId': _userId,
              'reminderId': reminderId,
              'medicationId': medId,
              'reminderName': reminderData['medication'] ?? medName,
              'status': 'pending', // pending | acknowledged | resolved
              'notified': [],
              'attempts': 0,
              'escalationStep': 0,
              'createdAt': DateTime.now().toIso8601String(),
              'lastNotifiedAt': DateTime.now().toIso8601String(),
              'isStockCritical': true,
              'type': 'stock_depleted'
            };
            await _firestore.collection('criticalAlerts').add(alert);
            print('✅ criticalAlerts entry created for out-of-stock medication: $medName');
          } catch (e) {
            print('❌ Failed to create criticalAlerts doc: $e');
          }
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
            final int currentStock = (medData['stock'] is num) ? (medData['stock'] as num).toInt() : int.tryParse('${medData['stock']}') ?? 0;
            final int refillThreshold = (medData['refillThreshold'] is num) ? (medData['refillThreshold'] as num).toInt() : int.tryParse('${medData['refillThreshold']}') ?? 0;

            // NEW: If out of stock, do NOT schedule the normal reminder notifications.
            // Instead, schedule an immediate low-stock warning and skip scheduling this reminder.
            if (currentStock == 0) {
              print('Skipping scheduling for reminder ${reminder.id} because medication is out of stock.');
              await _sendLowStockAlert(medData['name'] ?? 'Medication', currentStock, refillThreshold);
              continue; // skip scheduling for this time instance
            }
          }
        } catch (e) {
          print("Error checking medication before scheduling: $e");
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