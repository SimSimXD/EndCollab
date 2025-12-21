import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'reminderModel.dart';
import 'notificationService.dart';

class SafetyNetService {
  static final SafetyNetService _instance = SafetyNetService._internal();
  factory SafetyNetService() => _instance;
  SafetyNetService._internal();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final NotificationService _notificationService = NotificationService();
  Timer? _safetyNetTimer;

  // --- CONFIGURATION ---
  static const Duration acknowledgmentWindow = Duration(minutes: 15);
  static const Duration persistentInterval = Duration(minutes: 5);
  static const int maxPersistentRetries = 3; // 5, 10, 15 mins

  /// Start the heartbeat that checks for missed meds every minute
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

    // Fetch all reminders currently waiting for action
    final snapshot = await _firestore
        .collection('users')
        .doc(user.uid)
        .collection('pendingNotifications')
        .get();

    for (var doc in snapshot.docs) {
      final data = doc.data();
      // Safely parse timestamps
      final DateTime scheduledTime = (data['scheduledTime'] as Timestamp).toDate();
      final int retryCount = data['retryCount'] ?? 0;
      final bool isCritical = data['isCritical'] ?? false;

      final difference = now.difference(scheduledTime);

      // --- STAGE 1: PERSISTENT NOTIFICATIONS (Every 5 mins within window) ---
      if (difference < acknowledgmentWindow) {
        // Calculate expected retries based on time passed
        // e.g. if 6 mins passed, we expect 1 retry to have happened
        int expectedRetries = (difference.inMinutes / persistentInterval.inMinutes).floor();

        if (expectedRetries > retryCount && retryCount < maxPersistentRetries) {
          await _sendPersistentNudge(doc, retryCount + 1);
        }
      }
      // --- STAGE 2: SAFETY NET TRIGGER (Window Exceeded) ---
      else {
        print("🛡️ Safety Net Triggered for ${data['reminderName']}");

        if (isCritical) {
          // BRANCH A: CRITICAL -> Alert Caregivers
          await _triggerCaregiverAlert(doc, user.uid);
        } else {
          // BRANCH B: NON-CRITICAL -> Gentle Nudge or Mark Missed
          // For simplicity: If we hit this point for non-critical, we log missed immediately
          // or send one last "Gentle Reminder" if you haven't already.
          await _logMissedDose(doc, user.uid);
          await _sendGentleFailNotification(data);
        }

        // Clean up the pending notification so we don't trigger again
        await doc.reference.delete();
      }
    }
  }

  Future<void> _sendPersistentNudge(QueryDocumentSnapshot doc, int newCount) async {
    final data = doc.data() as Map<String, dynamic>;

    // Update counter in Firebase
    await doc.reference.update({'retryCount': newCount});

    // Fire Notification
    // We assume notificationService handles the "Bypass Silent Mode" if importance is Max
    await _notificationService.scheduleReminder(
        id: (data['notificationId'] as int) + newCount, // Unique ID
        title: "REMINDER: ${data['reminderName']}",
        body: "You haven't marked your medication as taken yet. Please act now.",
        scheduledTime: DateTime.now().add(const Duration(seconds: 1)),
        payload: {
          'type': 'reminder',
          'id': data['reminderId'],
          'medication': data['reminderName'],
          'dosage': data['dosage'],
          'time': 'Overdue',
          'isCritical': data['isCritical']
        }
    );
    print("🛡️ Persistent Nudge #$newCount sent.");
  }

  Future<void> _triggerCaregiverAlert(QueryDocumentSnapshot doc, String userId) async {
    final data = doc.data() as Map<String, dynamic>;

    try {
      // 1. Log locally as 'Missed'
      await _logMissedDose(doc, userId);

      // 2. Find Connected Caregivers
      // We look for users who have this elderly person listed in their 'elderlyConnections'
      // Note: This query depends on your database structure.
      // Assuming you store connections in a subcollection or array.
      // If you don't have this set up, you might need to hardcode a caregiver ID for testing.
      final caregiverQuery = await _firestore
          .collectionGroup('elderlyConnections')
          .where('uid', isEqualTo: userId)
          .get();

      if (caregiverQuery.docs.isEmpty) {
        print("⚠️ No caregivers found for this user.");
        return;
      }

      // 3. Send Alert to EACH Caregiver
      for (var connectionDoc in caregiverQuery.docs) {
        // The parent of the 'elderlyConnections' subcollection is the Caregiver's User Doc
        final caregiverId = connectionDoc.reference.parent.parent!.id;

        await _firestore
            .collection('users')
            .doc(caregiverId)
            .collection('notifications')
            .add({
          'type': 'medication_missed', // Distinct type
          'title': 'Critical Medication Missed',
          'body': 'Patient missed critical dose of ${data['reminderName']}. Please contact them.',
          'timestamp': FieldValue.serverTimestamp(),
          'read': false,
          'status': 'active', // Active until resolved

          // Custom data for the card
          'reminderId': data['reminderId'],
          'reminderName': data['reminderName'],
          'scheduledTime': data['scheduledTime'],
          'elderlyUid': userId,

          // IMPORTANT: Set sosData to null to prevent the NotificationScreen
          // from trying to parse it as an SOS alert and crashing.
          'sosData': null,
        });

        print("🚨 Alert sent to caregiver: $caregiverId");
      }

    } catch (e) {
      print('Error triggering caregiver alert: $e');
    }
  }

  Future<void> _logMissedDose(QueryDocumentSnapshot doc, String userId) async {
    final data = doc.data() as Map<String, dynamic>;

    final log = AdherenceLog(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      reminderId: data['reminderId'],
      reminderName: data['reminderName'],
      scheduledTime: (data['scheduledTime'] as Timestamp).toDate(),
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

  Future<void> _sendGentleFailNotification(Map<String, dynamic> data) async {
    await _notificationService.scheduleReminder(
        id: (data['notificationId'] as int) + 999,
        title: "Missed Dose: ${data['reminderName']}",
        body: "We've logged this as missed. Tap to update if you took it.",
        scheduledTime: DateTime.now().add(const Duration(seconds: 1)),
        payload: {
          'type': 'reminder',
          'id': data['reminderId'],
          'medication': data['reminderName'],
          'dosage': data['dosage'],
          'time': 'Missed',
        }
    );
  }

  /// Called when user finally clicks "Taken" or "Skip" in the dialog
  Future<void> acknowledgeNotification(String reminderId) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    // Delete any pending checks for this reminder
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