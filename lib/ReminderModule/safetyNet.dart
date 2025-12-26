import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'reminderModel.dart';
import 'notificationService.dart';
import 'package:intl/intl.dart';
import 'reminderRepository.dart'; // REQUIRED IMPORT

class SafetyNetService {
  static final SafetyNetService _instance = SafetyNetService._internal();
  factory SafetyNetService() => _instance;
  SafetyNetService._internal();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final NotificationService _notificationService = NotificationService();
  Timer? _safetyNetTimer;

  // --- CONFIGURATION ---
  static const Duration acknowledgmentWindow = Duration(minutes: 20);
  static const Duration persistentInterval = Duration(minutes: 5);
  static const int maxPersistentRetries = 3;

  void startMonitoring() {
    _safetyNetTimer?.cancel();
    _safetyNetTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      _checkPendingNotifications();
    });
    print("🛡️ Safety Net: Monitoring started.");

    // Show an in-app persistent indicator so the UI (if subscribed) can reflect background monitoring.
    NotificationService().showPersistentNotification(
      id: 999999, // stable id reserved for the service
      title: "CareCompanion active",
      body: "Background monitoring is running",
      payload: {'type': 'service', 'service': 'safetynet'},
    );

    // NOTE: Do NOT cancel here — cancellation belongs in stopMonitoring()
  }

  void stopMonitoring() {
    _safetyNetTimer?.cancel();
    // Cancel the persistent in-app indicator when monitoring stops
    NotificationService().cancelPersistentNotification(999999);
  }

  // ... rest of file unchanged ...
  Future<void> _checkPendingNotifications() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final now = DateTime.now();

    final snapshot = await _firestore
        .collection('users')
        .doc(user.uid)
        .collection('pendingNotifications')
        .get();

    // Replace the start of the loop handling each pending doc with the resilient scheduledTime parsing
    for (var doc in snapshot.docs) {
      final data = doc.data();
      DateTime? scheduledTime;
      try {
        final raw = data['scheduledTime'];
        if (raw is Timestamp) {
          scheduledTime = (raw as Timestamp).toDate();
        } else if (raw is DateTime) {
          scheduledTime = raw;
        } else if (raw is String) {
          scheduledTime = DateTime.tryParse(raw);
        } else {
          // Unexpected type
          scheduledTime = null;
        }
      } catch (e) {
        print("⚠️ SafetyNet: failed to parse scheduledTime for pending doc ${doc.id}: $e");
        scheduledTime = null;
      }

      if (scheduledTime == null) {
        print("⚠️ SafetyNet: skipping pending doc ${doc.id} – scheduledTime missing or invalid.");
        // Optionally delete or log inconsistent doc for later cleanup
        continue;
      }

      final int retryCount = data['retryCount'] ?? 0;
      final bool isCritical = data['isCritical'] ?? false;
      final difference = now.difference(scheduledTime);

      // STAGE 1: NUDGES (Within acknowledgmentWindow)
      if (difference < acknowledgmentWindow) {
        if (difference.isNegative) continue; // Future alarm, skip logic

        int expectedRetries = (difference.inMinutes / persistentInterval.inMinutes).floor();

        if (expectedRetries > retryCount && retryCount < maxPersistentRetries) {
          await _sendPersistentNudge(doc, retryCount + 1);
        }
      }
      // STAGE 2: MISSED (After acknowledgmentWindow)
      else {
        print("🛡️ Safety Net Triggered: Mark as Missed for ${data['reminderName']} (doc ${doc.id})");

        if (isCritical) {
          await _triggerCaregiverAlert(doc, user.uid);
        } else {
          await _logMissedDose(doc, user.uid);
          await _sendGentleFailNotification(data);
        }

        // Ensure any scheduled or persistent in-app notification is removed
        try {
          final int notificationId = data['notificationId'] is int ? data['notificationId'] as int : int.tryParse('${data['notificationId']}') ?? -1;
          if (notificationId != -1) {
            await _notificationService.cancel(notificationId);
            // Also cancel persistent notification entry if used
            await _notificationService.cancelPersistentNotification(notificationId);
          }
        } catch (e) {
          print("⚠️ SafetyNet: Failed to cancel notification for pending doc ${doc.id}: $e");
        }

        // Delete the pending doc so we don't alert again for THIS dose
        await doc.reference.delete();
      }
    }
  }

  Future<void> _sendPersistentNudge(QueryDocumentSnapshot doc, int newCount) async {
    final data = doc.data() as Map<String, dynamic>;
    final int notificationId = data['notificationId'];
    final DateTime originalTime = (data['scheduledTime'] as Timestamp).toDate();
    final String timeStr = DateFormat.jm().format(originalTime);

    await doc.reference.update({'retryCount': newCount});
    await _notificationService.cancel(notificationId);

    await _notificationService.scheduleReminder(
        id: notificationId,
        title: "REMINDER: ${data['reminderName']}",
        body: "You haven't marked your medication as taken yet. Please act now.",
        scheduledTime: DateTime.now().add(const Duration(seconds: 1)),
        isAlarm: true, // ALARM
        payload: {
          'type': 'reminder',
          'id': data['reminderId'],
          'medication': data['reminderName'],
          'dosage': data['dosage'],
          'time': timeStr,
          'isCritical': data['isCritical'],
          'notificationId': notificationId,
          'scheduledDate': originalTime.millisecondsSinceEpoch,
        }
    );
    print("🛡️ Safety Net: Persistent Nudge #$newCount sent for $timeStr.");
  }

  Future<void> _sendGentleFailNotification(Map<String, dynamic> data) async {
    final int notificationId = data['notificationId'];
    final DateTime originalTime = (data['scheduledTime'] as Timestamp).toDate();
    final String timeStr = DateFormat.jm().format(originalTime);

    await _notificationService.cancel(notificationId);

    // Schedule the in-app "missed" delivery as before
    await _notificationService.scheduleReminder(
        id: notificationId,
        title: "Missed Dose: ${data['reminderName']}",
        body: "We've logged this as missed. Tap to update if you took it.",
        scheduledTime: DateTime.now().add(const Duration(seconds: 1)),
        isAlarm: false, // SILENT
        payload: {
          'type': 'missed',
          'id': data['reminderId'],
          'medication': data['reminderName'],
          'dosage': data['dosage'],
          'time': timeStr,
          'notificationId': notificationId,
          'scheduledDate': originalTime.millisecondsSinceEpoch,
        }
    );
    print("🛡️ Safety Net: Sent 'Missed' notification for $timeStr.");

    // Also write a persistent notification document into the user's bell (users/{uid}/notifications)
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        final notifDoc = {
          'type': data['isCritical'] == true ? 'critical_missed' : 'missed',
          'title': data['isCritical'] == true ? 'Critical: Missed Medication' : 'Missed Medication',
          'body': data['isCritical'] == true
              ? 'A critical dose (${data['reminderName']}) was missed — caregivers have been alerted.'
              : 'You missed ${data['reminderName']}. Tap to update if you took it.',
          'timestamp': FieldValue.serverTimestamp(),
          'read': false,
          'status': 'active',
          'reminderId': data['reminderId'],
          'reminderName': data['reminderName'],
          'dosage': data['dosage'],
          'notificationId': notificationId,
          // include scheduledTime if available (ensure it's a Timestamp)
          'scheduledTime': data['scheduledTime'] is Timestamp ? data['scheduledTime'] : (data['scheduledTime'] is DateTime ? Timestamp.fromDate(data['scheduledTime']) : null),
          'source': 'safetynet'
        };

        await _firestore.collection('users').doc(user.uid).collection('notifications').add(notifDoc);
        print('🛎️ Bell notification saved for user ${user.uid} (missed)');
      }
    } catch (e) {
      print('⚠️ Failed to write missed notification to user notifications collection: $e');
    }
  }

  Future<void> _triggerCaregiverAlert(QueryDocumentSnapshot doc, String userId) async {
    final data = doc.data() as Map<String, dynamic>;
    try {
      await _logMissedDose(doc, userId);

      // 1) Notify caregivers in their notifications collection (existing behavior)
      final caregiverQuery = await _firestore
          .collectionGroup('elderlyConnections')
          .where('uid', isEqualTo: userId)
          .get();

      if (caregiverQuery.docs.isNotEmpty) {
        for (var connectionDoc in caregiverQuery.docs) {
          final caregiverId = connectionDoc.reference.parent.parent!.id;
          try {
            await _firestore
                .collection('users')
                .doc(caregiverId)
                .collection('notifications')
                .add({
              'type': 'medication_missed',
              'title': 'Critical Medication Missed',
              'body': 'Patient missed critical dose of ${data['reminderName']}. Please contact them.',
              'timestamp': FieldValue.serverTimestamp(),
              'read': false,
              'status': 'active',
              'reminderId': data['reminderId'],
              'reminderName': data['reminderName'],
              'scheduledTime': data['scheduledTime'] is Timestamp ? data['scheduledTime'] : (data['scheduledTime'] is DateTime ? Timestamp.fromDate(data['scheduledTime']) : null),
              'elderlyUid': userId,
              'sosData': null,
              'source': 'safetynet'
            });
          } catch (e) {
            print('⚠️ Failed to write caregiver notification for $caregiverId: $e');
          }
        }
      } else {
        print('⚠️ No caregivers found to notify for user $userId');
      }

      // 2) ALSO create a bell-notification for the elderly user themselves
      //    This ensures the missed critical alert appears in the bell (persisted)
      try {
        final userNotif = {
          'type': 'critical_missed',
          'title': 'Critical Medication Missed',
          'body': 'You missed a critical medication: ${data['reminderName']}. Caregivers have been notified.',
          'timestamp': FieldValue.serverTimestamp(),
          'read': false,
          'status': 'active',
          'reminderId': data['reminderId'],
          'reminderName': data['reminderName'],
          'scheduledTime': data['scheduledTime'] is Timestamp ? data['scheduledTime'] : (data['scheduledTime'] is DateTime ? Timestamp.fromDate(data['scheduledTime']) : null),
          'source': 'safetynet',
          'isCritical': true,
        };
        await _firestore.collection('users').doc(userId).collection('notifications').add(userNotif);
        print('🛎️ Bell notification saved for user $userId (critical missed)');
      } catch (e) {
        print('⚠️ Failed to write bell notification for missed critical dose for user $userId: $e');
      }
    } catch (e) {
      print('Error triggering caregiver alert: $e');
    }
  }

  Future<void> _logMissedDose(QueryDocumentSnapshot doc, String userId) async {
    final data = doc.data() as Map<String, dynamic>;
    final DateTime scheduledTime = (data['scheduledTime'] as Timestamp).toDate();
    final String rId = data['reminderId'];
    
    final log = AdherenceLog(
      id: '${rId}_${scheduledTime.millisecondsSinceEpoch}',
      reminderId: rId,
      reminderName: data['reminderName'],
      scheduledTime: scheduledTime,
      status: 'Missed',
      createdAt: DateTime.now(),
      notes: 'Auto-logged by Safety Net',
    );

    await _firestore
        .collection('users')
        .doc(userId)
        .collection('adherenceLogs')
        .doc(log.id)
        .set(log.toMap());
  }

  Future<void> acknowledgeNotification(String reminderId) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final query = await _firestore
        .collection('users')
        .doc(user.uid)
        .collection('pendingNotifications')
        .where('reminderId', isEqualTo: reminderId)
        .get();

    for (var doc in query.docs) {
      await doc.reference.delete();
    }
    print("✅ Notification Acknowledged. Safety Net stopped for this dose.");
  }
}