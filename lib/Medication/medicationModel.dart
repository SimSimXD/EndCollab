import 'package:cloud_firestore/cloud_firestore.dart';
import '../database/medication_database.dart';

class Medication {
  String id;
  String name;
  String? genericName;
  double dosageQuantity;
  String dosageUnit;
  String dosageForm;
  String? dosageStrength;
  String frequency;
  String mealTiming;
  Map<String, dynamic> duration;
  double stock;
  double refillThreshold;
  List<String> categories;
  List<DateTime> intakeHistory;
  String? description;
  int? icon;
  int? color;
  String imagePath;
  String? previousImagePath;
  bool suspended;
  DateTime? suspendedDate;
  List<Map<String, dynamic>> suspensionHistory; // ADDED: History of suspend/recover actions
  String? medicationDatabaseId;
  List<String>? availableDosages;
  List<String>? availableForms;
  Map<String, dynamic>? databaseEntry;
  String? dataSource;
  bool? requiresMeal;
  double? packageSize; // ADDED: Quantity per package
  List<Map<String, dynamic>> inventoryHistory; // ADDED: History of stock changes
  // ADDED: Getter for convenient access
  String get form => dosageForm;
  String get unit => dosageUnit;

  Medication({
    required this.id,
    required this.name,
    this.genericName,
    required this.dosageQuantity,
    required this.dosageUnit,
    required this.dosageForm,
    this.dosageStrength,
    required this.frequency,
    required this.mealTiming,
    required this.duration,
    required this.stock,
    required this.refillThreshold,
    required this.categories,
    required this.intakeHistory,
    required this.description,
    this.icon,
    this.color,
    required this.imagePath,
    this.previousImagePath,
    this.suspended = false,
    this.suspendedDate,
    this.suspensionHistory = const [], // ADDED: Default empty list
    this.medicationDatabaseId,
    this.availableDosages,
    this.availableForms,
    this.databaseEntry,
    this.dataSource,

    this.requiresMeal,
    this.packageSize, // ADDED
    this.inventoryHistory = const [], // ADDED: Default empty list
  });

  // Add a factory constructor from MedicationDatabaseEntry
  factory Medication.fromDatabaseEntry(
      MedicationDatabaseEntry entry, {
        String? id,
      }) {
    final defaultDosage = entry.defaultDosage;
    final numericStrength = entry.numericStrength;

    return Medication(
      id: id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      name: entry.name,
      genericName: entry.genericName,
      dosageQuantity: numericStrength ?? 1.0,
      dosageUnit: entry.strengthUnit,
      dosageForm: defaultDosage.form,
      dosageStrength: entry.numericStrength?.toString() ?? '',
      frequency: entry.frequencyOptions.isNotEmpty
          ? entry.frequencyOptions.first
          : 'Once daily',
      mealTiming: entry.requiresMeal ? 'After meal' : 'Any time',
      duration: {'value': 0, 'type': 'Ongoing'},
      stock: 0.0,
      refillThreshold: 10.0,
      categories: [entry.category],
      intakeHistory: [],
      description: entry.commonDosage,
      icon: null,
      color: null,
      imagePath: '',
      previousImagePath: null,
      suspended: false,
      suspendedDate: null,
      suspensionHistory: [], // ADDED: Empty history
      medicationDatabaseId: entry.name,
      availableDosages: entry.dosageOptions.map((opt) => opt.strength).toList(),
      availableForms: entry.dosageOptions
          .map((opt) => opt.form)
          .toSet()
          .toList(),
      databaseEntry: entry.toMap(),
      dataSource: entry.source,

      requiresMeal: entry.requiresMeal,
      packageSize: null, // ADDED
      inventoryHistory: [], // ADDED: Empty history
    );
  }

  // Convert to Map for Firebase
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'genericName': genericName,
      'dosageQuantity': dosageQuantity,
      'dosageUnit': dosageUnit,
      'dosageForm': dosageForm,
      'dosageStrength': dosageStrength,
      'frequency': frequency,
      'mealTiming': mealTiming,
      'duration': duration,
      'stock': stock,
      'refillThreshold': refillThreshold,
      'categories': categories,
      'intakeHistory': intakeHistory
          .map((dt) => Timestamp.fromDate(dt))
          .toList(),
      'description': description,
      'icon': icon,
      'color': color,
      'imagePath': imagePath,
      'previousImagePath': previousImagePath,
      'suspended': suspended,
      'suspendedDate': suspendedDate != null
          ? Timestamp.fromDate(suspendedDate!)
          : null,
      'suspensionHistory': suspensionHistory.map((item) {
        return {
          'action': item['action'],
          'date': Timestamp.fromDate(item['date']),
          'reason': item['reason'],
        };
      }).toList(), // ADDED: Convert history to list of maps with Timestamps
      'medicationDatabaseId': medicationDatabaseId,
      'availableDosages': availableDosages,
      'availableForms': availableForms,
      'databaseEntry': databaseEntry,
      'dataSource': dataSource,

      'requiresMeal': requiresMeal,
      'packageSize': packageSize, // ADDED
      'inventoryHistory': inventoryHistory.map((item) {
        return {
          'action': item['action'],
          'date': Timestamp.fromDate(item['date']),
          'previousStock': item['previousStock'],
          'newStock': item['newStock'],
          'change': item['change'],
          'reason': item['reason'],
        };
      }).toList(), // ADDED: Convert history to list of maps with Timestamps
      'createdAt': Timestamp.now(),
      'updatedAt': Timestamp.now(),
    };
  }

  // Factory constructor from Map (from Firebase)
  factory Medication.fromMap(Map<String, dynamic> map, String id) {
    // Helper function to safely convert to int
    int safeToInt(dynamic value, [int defaultValue = 0]) {
      if (value == null) return defaultValue;
      if (value is int) return value;
      if (value is double) return value.toInt();
      if (value is String) return int.tryParse(value) ?? defaultValue;
      return defaultValue;
    }

    // Helper function to safely convert to double
    double safeToDouble(dynamic value, [double defaultValue = 0.0]) {
      if (value == null) return defaultValue;
      if (value is double) return value;
      if (value is int) return value.toDouble();
      if (value is String) return double.tryParse(value) ?? defaultValue;
      return defaultValue;
    }

    // Helper function to safely convert to bool
    bool safeToBool(dynamic value, [bool defaultValue = false]) {
      if (value == null) return defaultValue;
      if (value is bool) return value;
      if (value is String) return value.toLowerCase() == 'true';
      if (value is int) return value == 1;
      return defaultValue;
    }

    // Handle intakeHistory conversion
    List<DateTime> intakeHistory = [];
    if (map['intakeHistory'] != null && map['intakeHistory'] is List) {
      final timestamps = map['intakeHistory'] as List<dynamic>;
      intakeHistory = timestamps.map((ts) {
        if (ts is Timestamp) {
          return ts.toDate();
        } else if (ts is Map<String, dynamic> && ts['_seconds'] != null) {
          return DateTime.fromMillisecondsSinceEpoch(ts['_seconds'] * 1000);
        }
        return DateTime.now();
      }).toList();
    }

    // Handle suspendedDate conversion - ADDED
    DateTime? suspendedDate;
    try {
      if (map['suspendedDate'] != null) {
        if (map['suspendedDate'] is Timestamp) {
          suspendedDate = (map['suspendedDate'] as Timestamp).toDate();
        } else if (map['suspendedDate'] is Map<String, dynamic> &&
            map['suspendedDate']?['_seconds'] != null) {
          final tsMap = map['suspendedDate'] as Map<String, dynamic>;
          suspendedDate = DateTime.fromMillisecondsSinceEpoch(
            tsMap['_seconds'] * 1000 + (tsMap['_nanoseconds'] ?? 0) ~/ 1000000,
          );
        }
      }
    } catch (e) {
      print('Error parsing suspendedDate: $e');
      suspendedDate = null;
    }

    // Handle suspensionHistory conversion - ADDED
    List<Map<String, dynamic>> suspensionHistory = [];
    if (map['suspensionHistory'] != null && map['suspensionHistory'] is List) {
      final historyList = map['suspensionHistory'] as List<dynamic>;
      suspensionHistory = historyList.map((item) {
        final Map<String, dynamic> historyItem = Map<String, dynamic>.from(item as Map);
        if (historyItem['date'] is Timestamp) {
          historyItem['date'] = (historyItem['date'] as Timestamp).toDate();
        } else if (historyItem['date'] is Map && historyItem['date']['_seconds'] != null) {
           final tsMap = historyItem['date'] as Map<String, dynamic>;
           historyItem['date'] = DateTime.fromMillisecondsSinceEpoch(
             tsMap['_seconds'] * 1000 + (tsMap['_nanoseconds'] ?? 0) ~/ 1000000,
           );
        }
        return historyItem;
      }).toList();
    }

    // Handle inventoryHistory conversion - ADDED
    List<Map<String, dynamic>> inventoryHistory = [];
    if (map['inventoryHistory'] != null && map['inventoryHistory'] is List) {
      final historyList = map['inventoryHistory'] as List<dynamic>;
      inventoryHistory = historyList.map((item) {
        final Map<String, dynamic> historyItem = Map<String, dynamic>.from(item as Map);
        if (historyItem['date'] is Timestamp) {
          historyItem['date'] = (historyItem['date'] as Timestamp).toDate();
        } else if (historyItem['date'] is Map && historyItem['date']['_seconds'] != null) {
           final tsMap = historyItem['date'] as Map<String, dynamic>;
           historyItem['date'] = DateTime.fromMillisecondsSinceEpoch(
             tsMap['_seconds'] * 1000 + (tsMap['_nanoseconds'] ?? 0) ~/ 1000000,
           );
        }
        return historyItem;
      }).toList();
    }

    // Safely parse duration - ensure value is int (matching your declaration)
    Map<String, dynamic> duration;
    try {
      duration = Map<String, dynamic>.from(
        map['duration'] ?? {'value': 0, 'type': 'Ongoing'},
      );
      // Ensure value is int since you declared duration value as int in your front-end
      if (duration['value'] != null) {
        duration['value'] = safeToInt(duration['value'], 0);
      }
    } catch (e) {
      duration = {'value': 0, 'type': 'Ongoing'};
    }

    // Safely parse categories
    List<String> categories;
    try {
      categories = List<String>.from(map['categories'] ?? []);
    } catch (e) {
      categories = [];
    }

    // Safely parse availableDosages
    List<String>? availableDosages;
    try {
      availableDosages =
      map['availableDosages'] != null && map['availableDosages'] is List
          ? List<String>.from(map['availableDosages'])
          : null;
    } catch (e) {
      availableDosages = null;
    }

    // Safely parse availableForms
    List<String>? availableForms;
    try {
      availableForms =
      map['availableForms'] != null && map['availableForms'] is List
          ? List<String>.from(map['availableForms'])
          : null;
    } catch (e) {
      availableForms = null;
    }

    // Parse icon and color as int
    int? parseIcon(dynamic value) {
      if (value == null) return null;
      if (value is int) return value;
      if (value is String) return int.tryParse(value);
      if (value is double) return value.toInt();
      return null;
    }

    int? parseColor(dynamic value) {
      if (value == null) return null;
      if (value is int) return value;
      if (value is String) return int.tryParse(value);
      if (value is double) return value.toInt();
      return null;
    }

    return Medication(
      id: id,
      name: map['name']?.toString() ?? '',
      genericName: map['genericName']?.toString(),
      dosageQuantity: safeToDouble(map['dosageQuantity'], 1.0),
      dosageUnit: map['dosageUnit']?.toString() ?? 'mg',
      dosageForm: map['dosageForm']?.toString() ?? 'Tablet',
      dosageStrength: map['dosageStrength']?.toString(),
      frequency: map['frequency']?.toString() ?? 'Once daily',
      mealTiming: map['mealTiming']?.toString() ?? 'After meal',
      duration: duration,
      stock: safeToDouble(map['stock'], 0),
      refillThreshold: safeToDouble(
        map['refillThreshold'],
        10,
      ),
      categories: categories,
      intakeHistory: intakeHistory,
      description: map['description']?.toString(),
      icon: parseIcon(map['icon']),
      color: parseColor(map['color']),
      imagePath: map['imagePath']?.toString() ?? '',
      previousImagePath: map['previousImagePath']?.toString(),
      suspended: safeToBool(map['suspended'], false),
      suspendedDate: suspendedDate,
      suspensionHistory: suspensionHistory, // ADDED: Include in constructor
      medicationDatabaseId: map['medicationDatabaseId']?.toString(),
      availableDosages: availableDosages,
      availableForms: availableForms,
      databaseEntry: map['databaseEntry'] != null && map['databaseEntry'] is Map
          ? Map<String, dynamic>.from(map['databaseEntry'])
          : null,
      dataSource: map['dataSource']?.toString(),
      requiresMeal: safeToBool(map['requiresMeal']),
      packageSize: map['packageSize'] != null ? safeToDouble(map['packageSize']) : null, // ADDED
      inventoryHistory: inventoryHistory, // ADDED: Include in constructor
    );
  }

  // Add the copyWith method
  Medication copyWith({
    String? id,
    String? name,
    String? genericName,
    double? dosageQuantity,
    String? dosageUnit,
    String? dosageForm,
    String? dosageStrength,
    String? frequency,
    String? mealTiming,
    Map<String, dynamic>? duration,
    int? durationValue,
    double? stock,
    double? refillThreshold,
    List<String>? categories,
    List<DateTime>? intakeHistory,
    String? description,
    int? icon,
    int? color,
    String? imagePath,
    String? previousImagePath,
    bool? suspended,
    DateTime? suspendedDate,
    List<Map<String, dynamic>>? suspensionHistory, // ADDED: suspensionHistory parameter
    String? medicationDatabaseId,
    List<String>? availableDosages,
    List<String>? availableForms,
    Map<String, dynamic>? databaseEntry,
    String? dataSource,

    bool? requiresMeal,
    double? packageSize, // ADDED
    List<Map<String, dynamic>>? inventoryHistory, // ADDED: inventoryHistory parameter
  }) {
    return Medication(
      id: id ?? this.id,
      name: name ?? this.name,
      genericName: genericName ?? this.genericName,
      dosageQuantity: dosageQuantity ?? this.dosageQuantity,
      dosageUnit: dosageUnit ?? this.dosageUnit,
      dosageForm: dosageForm ?? this.dosageForm,
      dosageStrength: dosageStrength ?? this.dosageStrength,
      frequency: frequency ?? this.frequency,
      mealTiming: mealTiming ?? this.mealTiming,
      duration: duration ?? this.duration,
      stock: stock ?? this.stock,
      refillThreshold: refillThreshold ?? this.refillThreshold,
      categories: categories ?? this.categories,
      intakeHistory: intakeHistory ?? this.intakeHistory,
      description: description ?? this.description,
      icon: icon ?? this.icon,
      color: color ?? this.color,
      imagePath: imagePath ?? this.imagePath,
      previousImagePath: previousImagePath ?? this.previousImagePath,
      suspended: suspended ?? this.suspended,
      suspendedDate: suspendedDate ?? this.suspendedDate,
      suspensionHistory: suspensionHistory ?? this.suspensionHistory, // ADDED: Include suspensionHistory
      medicationDatabaseId: medicationDatabaseId ?? this.medicationDatabaseId,
      availableDosages: availableDosages ?? this.availableDosages,
      availableForms: availableForms ?? this.availableForms,
      databaseEntry: databaseEntry ?? this.databaseEntry,
      dataSource: dataSource ?? this.dataSource,

      requiresMeal: requiresMeal ?? this.requiresMeal,
      packageSize: packageSize ?? this.packageSize, // ADDED
      inventoryHistory: inventoryHistory ?? this.inventoryHistory, // ADDED: Include inventoryHistory
    );
  }

  // Helper method to toggle suspended status with date and history
  Medication toggleSuspended({DateTime? date, String? reason}) {
    final actionDate = date ?? DateTime.now();
    final newStatus = !suspended;
    
    // Create new history item
    final newHistoryItem = {
      'action': newStatus ? 'suspend' : 'recover',
      'date': actionDate,
      'reason': reason ?? (newStatus ? 'User suspended' : 'User recovered'),
    };
    
    // Create new list
    final newHistory = List<Map<String, dynamic>>.from(suspensionHistory)
      ..add(newHistoryItem);
      
    // Sort by date descending (newest first)
    newHistory.sort((a, b) => (b['date'] as DateTime).compareTo(a['date'] as DateTime));

    return copyWith(
      suspended: newStatus,
      suspendedDate: newStatus ? actionDate : null,
      suspensionHistory: newHistory,
    );
  }

  // Helper method to get suspension status text
  String get suspensionStatus {
    if (!suspended) return 'Active';
    if (suspendedDate != null) {
      return 'Suspended on ${suspendedDate!.toLocal().toString().split(' ')[0]}';
    }
    return 'Suspended';
  }

  // Check if medication was suspended recently (within last 7 days)
  bool get isRecentlySuspended {
    if (!suspended || suspendedDate == null) return false;
    final now = DateTime.now();
    final sevenDaysAgo = now.subtract(Duration(days: 7));
    return suspendedDate!.isAfter(sevenDaysAgo);
  }

  // Get days since suspension
  int? get daysSinceSuspension {
    if (!suspended || suspendedDate == null) return null;
    final now = DateTime.now();
    return now.difference(suspendedDate!).inDays;
  }
}