import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'reminderModel.dart';
import 'notificationService.dart';
import 'reminderRepository.dart';

class SafetyNetService {
  static final SafetyNetService _instance = SafetyNetService._internal();
  factory SafetyNetService() => _instance;
  SafetyNetService._internal();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final NotificationService _notificationService = NotificationService();

  Timer? _safetyNetTimer;

  static const Duration acknowledgmentWindow = Duration(minutes: 17);
  static const Duration persistentInterval = Duration(minutes: 5);
  static const int maxPersistentRetries = 3;
  static const Duration _monitorInterval = Duration(minutes: 1);
  static const Duration _rescheduleBuffer = Duration(seconds: 3);

  void startMonitoring() {
    _safetyNetTimer?.cancel();
    _safetyNetTimer = Timer.periodic(_monitorInterval, (_) => _checkPendingNotifications());
    _checkPendingNotifications();
    print("🛡️ SafetyNet: Monitoring started (interval: ${_monitorInterval.inMinutes} min).");
  }

  void stopMonitoring() {
    _safetyNetTimer?.cancel();
    _safetyNetTimer = null;
    print("🛡️ SafetyNet: Monitoring stopped.");
  }

  Future<void> _checkPendingNotifications() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final snapshot = await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('pendingNotifications')
          .get();

      final now = DateTime.now();

      for (final doc in snapshot.docs) {
        final data = doc.data();
        final Timestamp? ts = data['scheduledTime'] is Timestamp ? data['scheduledTime'] as Timestamp : null;
        final DateTime scheduledTime = ts?.toDate() ?? now;
        final int notificationId = data['notificationId'] is int ? data['notificationId'] as int : (DateTime.now().millisecondsSinceEpoch % 1000000000);
        final String reminderId = data['reminderId']?.toString() ?? '';
        final bool isCritical = data['isCritical'] == true;
        final int retryCount = (data['retryCount'] is int) ? data['retryCount'] as int : 0;

        final difference = now.difference(scheduledTime);

        if (difference >= Duration.zero && difference < acknowledgmentWindow) {
          final int expectedRetries = (difference.inMinutes / persistentInterval.inMinutes).floor();
          if (expectedRetries > retryCount && retryCount < maxPersistentRetries) {
            await _sendPersistentNudgeWithTransaction(doc.reference, retryCount + 1);
          }
        } else if (difference >= acknowledgmentWindow) {
          await _handleMissedDose(doc);
        }
      }
    } catch (e) {
      print("🛡️ SafetyNet: Error checking pending notifications: $e");
    }
  }

  Future<void> _sendPersistentNudgeWithTransaction(DocumentReference docRef, int newCount) async {
    try {
      await _firestore.runTransaction((transaction) async {
        final fresh = await transaction.get(docRef);
        if (!fresh.exists) return;
        final data = fresh.data() as Map<String, dynamic>;
        final int currentRetry = (data['retryCount'] is int) ? data['retryCount'] as int : 0;
        final int notificationId = data['notificationId'] is int ? data['notificationId'] as int : (DateTime.now().millisecondsSinceEpoch % 1000000000);
        if (currentRetry >= newCount) return;
        transaction.update(docRef, {
          'retryCount': newCount,
          'lastNudgeAt': FieldValue.serverTimestamp(),
        });
      });

      final freshDoc = await docRef.get();
      if (!freshDoc.exists) return;
      final data = freshDoc.data() as Map<String, dynamic>;
      final int notificationId = data['notificationId'] is int ? data['notificationId'] as int : (DateTime.now().millisecondsSinceEpoch % 1000000000);

      try {
        await _notificationService.cancel(notificationId);
      } catch (_) {}

      await Future.delayed(const Duration(seconds: 1));

      final payload = <String, dynamic>{
        'type': 'reminder',
        'reminderId': data['reminderId'],
        'medication': data['reminderName'],
        'dosage': data['dosage'],
        'time': 'Overdue',
        'isCritical': data['isCritical'],
        'notificationId': notificationId,
      };

      await _notificationService.scheduleReminder(
        id: notificationId,
        title: "REMINDER: ${data['reminderName']}",
        body: "You haven't marked your medication as taken yet. Please act now.",
        scheduledTime: DateTime.now().add(const Duration(seconds: 3)),
        isAlarm: true,
        payload: payload,
      );

      print("🛡️ SafetyNet: Persistent nudge sent for ${data['reminderName']} (notificationId: $notificationId)");
    } catch (e) {
      print("🛡️ SafetyNet: Failed to send persistent nudge: $e");
    }
  }

  Future<void> _handleMissedDose(QueryDocumentSnapshot doc) async {
    final data = doc.data() as Map<String, dynamic>;
    final String reminderName = data['reminderName']?.toString() ?? 'Reminder';
    final String reminderId = data['reminderId']?.toString() ?? '';
    final int notificationId = data['notificationId'] is int ? data['notificationId'] as int : (DateTime.now().millisecondsSinceEpoch % 1000000000);
    final bool isCritical = data['isCritical'] == true;

    try {
      print("🛡️ SafetyNet: Marking missed for $reminderName (reminderId: $reminderId)");

      try {
        await _logMissedDoseLocal(reminderId, reminderName, data['scheduledTime']);
      } catch (e) {
        print("🛡️ SafetyNet: Failed to log missed dose: $e");
      }

      if (isCritical) {
        try {
          await _triggerCaregiverAlert(doc, FirebaseAuth.instance.currentUser?.uid ?? '');
        } catch (e) {
          print("🛡️ SafetyNet: Error triggering caregiver alert: $e");
        }
      } else {
        try {
          await _notificationService.cancel(notificationId);
        } catch (_) {}
        await Future.delayed(const Duration(seconds: 1));
        final payload = <String, dynamic>{
          'type': 'missed',
          'reminderId': reminderId,
          'medication': reminderName,
          'dosage': data['dosage'],
          'time': 'Missed',
          'notificationId': notificationId,
        };
        await _notificationService.scheduleReminder(
          id: notificationId,
          title: "Missed Dose: $reminderName",
          body: "We've logged this as missed. Tap to update if you took it.",
          scheduledTime: DateTime.now().add(const Duration(seconds: 3)),
          isAlarm: false,
          payload: payload,
        );
        print("🛡️ SafetyNet: Sent gentle missed notification for $reminderName");
      }

      try {
        await doc.reference.delete();
      } catch (e) {
        print("🛡️ SafetyNet: Failed to delete pendingNotifications doc: $e");
      }

      try {
        await Future.delayed(_rescheduleBuffer);
        await ReminderRepository().rescheduleReminder(reminderId);
        print("🔁 SafetyNet: Rescheduled next instance for reminderId: $reminderId");
      } catch (e) {
        print("🛡️ SafetyNet: Failed to reschedule reminder: $e");
      }
    } catch (e) {
      print("🛡️ SafetyNet: Error handling missed dose: $e");
    }
  }

  Future<void> _logMissedDoseLocal(String reminderId, String reminderName, dynamic scheduledTimeField) async {
    DateTime scheduledTime = DateTime.now();
    if (scheduledTimeField is Timestamp) scheduledTime = scheduledTimeField.toDate();
    else if (scheduledTimeField is DateTime) scheduledTime = scheduledTimeField;

    final log = AdherenceLog(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      reminderId: reminderId,
      reminderName: reminderName,
      scheduledTime: scheduledTime,
      status: 'Missed',
      createdAt: DateTime.now(),
      notes: 'Auto-logged by Safety Net',
    );

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('adherenceLogs')
          .doc(log.id)
          .set(log.toMap());
    } catch (e) {
      print("🛡️ SafetyNet: Error writing missed log: $e");
    }
  }

  Future<void> _triggerCaregiverAlert(QueryDocumentSnapshot doc, String userId) async {
    final data = doc.data() as Map<String, dynamic>;
    try {
      await _logMissedDoseLocal(data['reminderId'] ?? '', data['reminderName'] ?? '', data['scheduledTime']);

      final caregiverQuery = await _firestore
          .collectionGroup('elderlyConnections')
          .where('uid', isEqualTo: userId)
          .get();

      if (caregiverQuery.docs.isEmpty) {
        print("🛡️ SafetyNet: No caregiver connections found for user: $userId");
        return;
      }

      for (final connectionDoc in caregiverQuery.docs) {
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
      print("🛡️ SafetyNet: Caregiver alert(s) created.");
    } catch (e) {
      print("🛡️ SafetyNet: Error triggering caregiver alerts: $e");
    }
  }

  Future<void> acknowledgeNotification(String reminderId) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final query = await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('pendingNotifications')
          .where('reminderId', isEqualTo: reminderId)
          .get();

      for (final doc in query.docs) {
        try {
          final data = doc.data();
          final int? notificationId = data['notificationId'] is int ? data['notificationId'] as int : null;
          if (notificationId != null) {
            try {
              await _notificationService.cancel(notificationId);
            } catch (e) {
              print("🛡️ SafetyNet: cancel failed for notificationId $notificationId: $e");
            }
          }
          await doc.reference.delete();
        } catch (e) {
          print("🛡️ SafetyNet: Error acknowledging/removing pending doc: $e");
        }
      }

      print("✅ Notification Acknowledged for reminderId: $reminderId. SafetyNet stopped for this dose.");
    } catch (e) {
      print("🛡️ SafetyNet: Error during acknowledgeNotification: $e");
    }
  }
}