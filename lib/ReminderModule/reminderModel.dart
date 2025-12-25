import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Model for medication reminders with all required fields
class Reminder {
  String id;
  String name;
  String dosage;
  String type; // Pill, Liquid, Injection, etc.
  List<String> times; // List of times like ["08:00 AM", "09:00 PM"]
  String frequency; // Daily, Weekly, Monthly, Specific Days
  List<int>? specificDays; // DateTime.weekday values (1=Monday .. 7=Sunday)
  DateTime startDate;
  DateTime? endDate;
  bool isCritical;
  bool isActive;
  String? notes;
  String? medicationId; // Link to medication in Firebase
  String? imagePath; // Path or URL to medication image
  DateTime createdAt;
  DateTime updatedAt;

  Reminder({
    required this.id,
    required this.name,
    required this.dosage,
    required this.type,
    required this.times,
    required this.frequency,
    this.specificDays,
    required this.startDate,
    this.endDate,
    this.isCritical = false,
    this.isActive = true,
    this.notes,
    this.medicationId,
    this.imagePath,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'dosage': dosage,
      'type': type,
      'times': times,
      'frequency': frequency,
      'specificDays': specificDays,
      'startDate': Timestamp.fromDate(startDate),
      'endDate': endDate != null ? Timestamp.fromDate(endDate!) : null,
      'isCritical': isCritical,
      'isActive': isActive,
      'notes': notes,
      'medicationId': medicationId,
      'imagePath': imagePath,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  factory Reminder.fromMap(Map<String, dynamic> map, String docId) {
    // Normalize specificDays to DateTime.weekday (1..7)
    List<int>? rawSpecific;
    if (map['specificDays'] != null) {
      try {
        rawSpecific = List<int>.from(map['specificDays']);
      } catch (_) {
        rawSpecific = null;
      }
    }

    List<int>? normalizedSpecific;
    if (rawSpecific != null) {
      normalizedSpecific = rawSpecific.map((d) {
        // Accept both conventions:
        // - If stored as 0..6 (0=Sunday), convert to 1..7: (d==0 ? 7 : d)
        // - If stored as 1..7, keep as-is
        if (d >= 1 && d <= 7) return d;
        if (d >= 0 && d <= 6) {
          // convert 0 (Sunday) -> 7
          return d == 0 ? 7 : d;
        }
        // fallback: map to Monday
        return 1;
      }).toList();
    }

    return Reminder(
      id: docId,
      name: map['name'] ?? '',
      dosage: map['dosage'] ?? '',
      type: map['type'] ?? 'Pill',
      times: List<String>.from(map['times'] ?? []),
      frequency: map['frequency'] ?? 'Daily',
      specificDays: normalizedSpecific,
      startDate: (map['startDate'] as Timestamp?)?.toDate() ?? DateTime.now(),
      endDate: (map['endDate'] as Timestamp?)?.toDate(),
      isCritical: map['isCritical'] ?? false,
      isActive: map['isActive'] ?? true,
      notes: map['notes'],
      medicationId: map['medicationId'],
      imagePath: map['imagePath'],
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      updatedAt: (map['updatedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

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
    String? medicationId,
    String? imagePath,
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
      medicationId: medicationId ?? this.medicationId,
      imagePath: imagePath ?? this.imagePath,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// Model for adherence log entries
class AdherenceLog {
  final String id;
  final String reminderId;
  final String reminderName;
  final DateTime scheduledTime;
  final DateTime? actualTime;
  final String status; // 'Taken', 'Skipped', 'Missed'
  final String? notes; // <-- reason stored here
  final DateTime createdAt;

  AdherenceLog({
    required this.id,
    required this.reminderId,
    required this.reminderName,
    required this.scheduledTime,
    this.actualTime,
    required this.status,
    this.notes,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'reminderId': reminderId,
      'reminderName': reminderName,
      'scheduledTime': Timestamp.fromDate(scheduledTime),
      'actualTime': actualTime != null ? Timestamp.fromDate(actualTime!) : null,
      'status': status,
      'notes': notes, // ensure this key exists
      'createdAt': Timestamp.fromDate(createdAt),
    }..removeWhere((k, v) => v == null);
  }

  factory AdherenceLog.fromMap(Map<String, dynamic> map, String id) {
    return AdherenceLog(
      id: id,
      reminderId: map['reminderId'] ?? '',
      reminderName: map['reminderName'] ?? '',
      scheduledTime: (map['scheduledTime'] as Timestamp).toDate(),
      actualTime: map['actualTime'] != null ? (map['actualTime'] as Timestamp).toDate() : null,
      status: map['status'] ?? 'Unknown',
      notes: map['notes'] as String?, // read the same key
      createdAt: map['createdAt'] != null ? (map['createdAt'] as Timestamp).toDate() : DateTime.now(),
    );
  }
}

/// Model for pending notifications that need acknowledgment
class PendingNotification {
  String reminderId;
  String reminderName;
  String dosage;
  DateTime scheduledTime;
  bool isCritical;
  int notificationId;
  DateTime createdAt;
  int retryCount;

  PendingNotification({
    required this.reminderId,
    required this.reminderName,
    required this.dosage,
    required this.scheduledTime,
    required this.isCritical,
    required this.notificationId,
    required this.createdAt,
    this.retryCount = 0,
  });

  Map<String, dynamic> toMap() {
    return {
      'reminderId': reminderId,
      'reminderName': reminderName,
      'dosage': dosage,
      'scheduledTime': scheduledTime is DateTime ? Timestamp.fromDate(scheduledTime) : scheduledTime,
      'isCritical': isCritical,
      'notificationId': notificationId,
      'createdAt': createdAt is DateTime ? Timestamp.fromDate(createdAt) : createdAt,
      'retryCount': retryCount ?? 0,
    };
  }
}