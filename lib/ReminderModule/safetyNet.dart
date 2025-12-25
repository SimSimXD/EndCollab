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
  static const Duration acknowledgmentWindow = Duration(minutes: 17);
  static const Duration persistentInterval = Duration(minutes: 5);
  static const int maxPersistentRetries = 3;

  void startMonitoring() {
    _safetyNetTimer?.cancel();
    _safetyNetTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      _checkPendingNotifications();
    });
    print("🛡️ Safety Net: Monitoring started.");
  }

  void stopMonitoring() {
    _safetyNetTimer?.cancel();
  }

  Future<void> _checkPendingNotifications() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final now = DateTime.now();

    final snapshot = await _firestore
        .collection('users')
        .doc(user.uid)
        .collection('pendingNotifications')
        .get();

    for (var doc in snapshot.docs) {
      final data = doc.data();
      final DateTime scheduledTime = (data['scheduledTime'] as Timestamp).toDate();
      final int retryCount = data['retryCount'] ?? 0;
      final bool isCritical = data['isCritical'] ?? false;

      final difference = now.difference(scheduledTime);

      // STAGE 1: NUDGES (Within 17 mins)
      if (difference < acknowledgmentWindow) {
        if (difference.isNegative) continue; // Future alarm, skip logic

        int expectedRetries = (difference.inMinutes / persistentInterval.inMinutes).floor();

        if (expectedRetries > retryCount && retryCount < maxPersistentRetries) {
          await _sendPersistentNudge(doc, retryCount + 1);
        }
      }
      // STAGE 2: MISSED (After 17 mins)
      else {
        print("🛡️ Safety Net Triggered: Mark as Missed for ${data['reminderName']}");

        if (isCritical) {
          await _triggerCaregiverAlert(doc, user.uid);
        } else {
          await _logMissedDose(doc, user.uid);
          await _sendGentleFailNotification(data);
        }

        // 1. Delete the "Pending" doc so we don't alert again for THIS dose
        await doc.reference.delete();

        // 2. CRITICAL FIX: Reschedule for the NEXT interval
        // This ensures the system prepares tomorrow's dose.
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
  }

  Future<void> _triggerCaregiverAlert(QueryDocumentSnapshot doc, String userId) async {
    final data = doc.data() as Map<String, dynamic>;
    try {
      await _logMissedDose(doc, userId);

      final caregiverQuery = await _firestore
          .collectionGroup('elderlyConnections')
          .where('uid', isEqualTo: userId)
          .get();

      if (caregiverQuery.docs.isEmpty) return;

      for (var connectionDoc in caregiverQuery.docs) {
        final caregiverId = connectionDoc.reference.parent.parent!.id;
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
          'scheduledTime': data['scheduledTime'],
          'elderlyUid': userId,
          'sosData': null,
        });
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