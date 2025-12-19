import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'reminderModel.dart';
import 'notificationService.dart';

/// Safety Net Service - Handles time-sensitive follow-up logic for unacknowledged reminders
class SafetyNetService {
  static final SafetyNetService _instance = SafetyNetService._internal();
  factory SafetyNetService() => _instance;
  SafetyNetService._internal();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final NotificationService _notificationService = NotificationService();
  Timer? _safetyNetTimer;

  // Configuration
  static const Duration acknowledgmentWindow = Duration(minutes: 15); // Time window before safety net triggers
  static const Duration persistentNotificationInterval = Duration(minutes: 5); // Retry interval
  static const int maxRetries = 6; // Maximum retry attempts

  /// Start monitoring for unacknowledged notifications
  void startMonitoring() {
    _safetyNetTimer?.cancel();
    // Run check every minute
    _safetyNetTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      _checkUnacknowledgedReminders();
    });
  }

  /// Stop monitoring
  void stopMonitoring() {
    _safetyNetTimer?.cancel();
  }

  /// Check for reminders that haven't been acknowledged
  Future<void> _checkUnacknowledgedReminders() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      final now = DateTime.now();
      // We look for reminders scheduled *before* (now - 15 mins)
      final windowStart = now.subtract(acknowledgmentWindow);

      // Get all pending notifications that are OLDER than the window
      // Note: This query depends on your indexes. Simple check:
      final pendingSnapshot = await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('pendingNotifications')
          .get();

      for (var doc in pendingSnapshot.docs) {
        final data = doc.data();

        // Parse the pending notification
        final pending = PendingNotification(
          reminderId: data['reminderId'],
          reminderName: data['reminderName'],
          dosage: data['dosage'],
          scheduledTime: (data['scheduledTime'] as Timestamp).toDate(),
          isCritical: data['isCritical'] ?? false,
          notificationId: data['notificationId'],
          createdAt: (data['createdAt'] as Timestamp).toDate(),
          retryCount: data['retryCount'] ?? 0,
        );

        final timeSinceScheduled = now.difference(pending.scheduledTime);

        // 1. Check if it's been ignored too long (passed window)
        if (timeSinceScheduled >= acknowledgmentWindow) {
          // We pass doc.id so we know exactly which document to delete/update
          await _handleUnacknowledgedReminder(pending, doc.id);
        }
        // 2. Check if we need to send a nagging reminder (Persistent)
        else if (pending.retryCount < maxRetries && timeSinceScheduled.inMinutes > 0) {
          // Calculate when the next retry should be based on creation time + (interval * count)
          final nextRetryTime = pending.createdAt.add(persistentNotificationInterval * (pending.retryCount + 1));

          if (now.isAfter(nextRetryTime)) {
            await _sendPersistentNotification(pending, doc.id);
          }
        }
      }
    } catch (e) {
      print('Error checking unacknowledged reminders: $e');
    }
  }

  /// Handle unacknowledged reminder based on criticality
  Future<void> _handleUnacknowledgedReminder(PendingNotification pending, String docId) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      if (pending.isCritical) {
        // Critical: Trigger urgent alert to caregivers
        await _triggerCriticalAlert(pending, user.uid);
      } else {
        // Non-critical: Send gentle reminder and log as Missed
        await _sendGentleReminder(pending);
        await _logMissedDose(pending);
      }

      // Remove from pending notifications using the specific DOC ID
      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('pendingNotifications')
          .doc(docId)
          .delete();

    } catch (e) {
      print('Error handling unacknowledged reminder: $e');
    }
  }

  /// Send persistent notification (every 5 minutes until acknowledged)
  Future<void> _sendPersistentNotification(PendingNotification pending, String docId) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      // Increment retry count in Firestore
      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('pendingNotifications')
          .doc(docId)
          .update({
        'retryCount': pending.retryCount + 1,
        // We don't update createdAt, we calculate intervals from the original time
      });

      // Construct Payload
      final payload = {
        'id': pending.reminderId,
        'medication': pending.reminderName,
        'dosage': pending.dosage,
        'time': 'Overdue',
        'type': 'reminder'
      };

      // Send IMMEDIATE notification
      await _notificationService.scheduleReminder(
        id: pending.notificationId + 10000 + pending.retryCount,
        title: "Reminder: ${pending.reminderName}",
        body: "You haven't marked this as taken yet.",
        scheduledTime: DateTime.now().add(const Duration(seconds: 1)), // Fire immediately
        payload: payload,
      );

    } catch (e) {
      print('Error sending persistent notification: $e');
    }
  }

  /// Send gentle reminder for non-critical medications
  Future<void> _sendGentleReminder(PendingNotification pending) async {
    final payload = {
      'id': pending.reminderId,
      'medication': pending.reminderName,
      'dosage': pending.dosage,
      'time': 'Missed',
      'type': 'reminder'
    };

    await _notificationService.scheduleReminder(
      id: pending.notificationId + 20000,
      title: "Missed Dose: ${pending.reminderName}",
      body: "We've logged this as missed. Tap to correct.",
      scheduledTime: DateTime.now().add(const Duration(seconds: 1)),
      payload: payload,
    );
  }

  /// Log missed dose
  Future<void> _logMissedDose(PendingNotification pending) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      final log = AdherenceLog(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        reminderId: pending.reminderId,
        reminderName: pending.reminderName,
        scheduledTime: pending.scheduledTime,
        status: 'Missed',
        createdAt: DateTime.now(),
      );

      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('adherenceLogs')
          .doc(log.id)
          .set(log.toMap());
    } catch (e) {
      print('Error logging missed dose: $e');
    }
  }

  /// Trigger critical alert to caregivers via Family Connect
  Future<void> _triggerCriticalAlert(PendingNotification pending, String userId) async {
    try {
      // 1. Store in urgent alerts collection
      // (This should act as the trigger for your backend/Cloud Functions to send Push Notifications)
      await _firestore
          .collection('urgentAlerts')
          .add({
        'type': 'medication_missed',
        'severity': 'critical',
        'elderlyUserId': userId,
        'reminderId': pending.reminderId,
        'reminderName': pending.reminderName,
        'scheduledTime': Timestamp.fromDate(pending.scheduledTime),
        'status': 'active',
        'createdAt': Timestamp.now(),
        'resolvedAt': null,
        'resolvedBy': null,
      });

      // 2. Log as missed locally
      await _logMissedDose(pending);

      print("Critical Alert Triggered for ${pending.reminderName}");

    } catch (e) {
      print('Error triggering critical alert: $e');
    }
  }

  /// Mark notification as acknowledged (called when user responds via Dialog)
  Future<void> acknowledgeNotification(String reminderId) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      // We need to find the pending document(s) for this reminder ID
      // Because the doc ID is composite, we query by field
      final query = await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('pendingNotifications')
          .where('reminderId', isEqualTo: reminderId)
          .get();

      for (var doc in query.docs) {
        await doc.reference.delete();
      }

    } catch (e) {
      print('Error acknowledging notification: $e');
    }
  }
}