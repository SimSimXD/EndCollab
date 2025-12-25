import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:care_companion/services/app_localizations.dart';
import 'medicationModel.dart';
import 'medicationReport.dart';
import '../ReminderModule/reminderRepository.dart';

class MedicationDetailPage extends StatefulWidget {
  final Medication medication;
  final VoidCallback onMedicationUpdated;
  final String accessLevel;
  final String? targetUserId;

  const MedicationDetailPage({
    required this.medication,
    required this.onMedicationUpdated,
    this.accessLevel = 'manage',
    this.targetUserId,
    Key? key,
  }) : super(key: key);

  @override
  State<MedicationDetailPage> createState() => _MedicationDetailPageState();
}

class _MedicationDetailPageState extends State<MedicationDetailPage> {
  late Medication _medication;
  late Medication _medicationBackup;
  bool _isEditing = false;
  String? _originalImagePath; // Track path before editing starts
  String? _originalPreviousPath; // Track previous path before editing starts
  final ImagePicker _picker = ImagePicker();
  String? _tempImagePath; // For storing temporary image path before upload
  bool _showAllHistory = false; // Add state for expanding history
  bool _showAllInventoryHistory = false; // Add state for expanding inventory history

  // Add these lists for dropdowns
  final List<String> frequencyOptions = [
    'Once daily',
    'Twice a day',
    '3 times a day',
    '4 times a day',
    'Weekly',
    'As needed',
  ];

  final List<String> mealTimingOptions = [
    'Before meal',
    'After meal',
    'With meal',
    'On empty stomach',
    'Before bedtime',
    'Anytime',
  ];

  final Map<String, String> formToDefaultUnit = {
    'Tablet': 'tablet(s)',
    'Pill': 'tablet(s)',
    'Capsule': 'capsule(s)',
    'Liquid': 'ml',
    'Solution (fluid)': 'ml',
    'Syrup': 'ml',
    'Injection': 'ml',
    'Drops': 'drops',
    'Inhaler': 'puff(s)',
    'Spray': 'spray(s)',
    'Cream': 'application(s)',
    'Ointment': 'application(s)',
    'Powder': 'mg',
    'Patch': 'patch',
  };

  final List<String> unitOptions = [
    'tablet(s)',
    'capsule(s)',
    'ml',
    'mg',
    'drops',
    'puff(s)',
    'spray(s)',
    'g',
    'tsp',
    'tbsp',
    'units',
    'inhalation(s)',
    'application(s)',
    'suppository',
    'piece(s)',
    'patch',
    'sachet(s)',
  ];

  final List<Map<String, dynamic>> availableIcons = [
    {'name': 'medication', 'icon': Icons.medication, 'label': 'Pill'},
    {'name': 'healing', 'icon': Icons.healing, 'label': 'Pain'},
    {'name': 'vaccines', 'icon': Icons.vaccines, 'label': 'Vaccine'},
    {'name': 'energy_savings_leaf', 'icon': Icons.energy_savings_leaf, 'label': 'Vitamin'},
    {'name': 'favorite', 'icon': Icons.favorite, 'label': 'Heart'},
    {'name': 'water_drop', 'icon': Icons.water_drop, 'label': 'Diabetes'},
    {'name': 'local_hospital', 'icon': Icons.local_hospital, 'label': 'Hospital'},
    {'name': 'medical_services', 'icon': Icons.medical_services, 'label': 'Medical'},
    {'name': 'health_and_safety', 'icon': Icons.health_and_safety, 'label': 'Safety'},
    {'name': 'coronavirus', 'icon': Icons.coronavirus, 'label': 'Virus'},
    {'name': 'spa', 'icon': Icons.spa, 'label': 'Wellness'},
  ];

  final List<Color> availableColors = [
    const Color(0xFF2E96B2), // Blue
    Colors.red,
    Colors.green,
    Colors.orange,
    Colors.purple,
    Colors.pink,
    Colors.teal,
    Colors.indigo,
    Colors.blueGrey,
    Colors.deepOrange,
  ];

  // Method to get IconData from stored icon code point
  IconData _getIconFromCodePoint(int? codePoint) {
    if (codePoint == null) return Icons.medication; // Default icon

    // Try to get from code point
    try {
      return IconData(codePoint, fontFamily: 'MaterialIcons');
    } catch (e) {
      print("Error loading icon from code point: $e");
      return Icons.medication; // Fallback to default icon
    }
  }

  // Method to get Color from stored color value
  Color _getColorFromValue(int? colorValue) {
    if (colorValue == null) return const Color(0xFF2E96B2); // Default blue color

    try {
      return Color(colorValue);
    } catch (e) {
      print("Error loading color from value: $e");
      return const Color(0xFF2E96B2); // Fallback to default color
    }
  }

  // Method to build medication icon
  Widget _buildMedicationIcon(bool isSuspended) {
    return Icon(
      _getIconFromCodePoint(_medication.icon),
      size: 80,
      color: isSuspended ? Colors.grey[600]! : _getColorFromValue(_medication.color),
    );
  }

  // FIXED: Method to build medication image/icon
  Widget _buildMedicationImage(bool isSuspended) {
    // Priority 1: Show temporary image if available (immediate feedback)
    if (_tempImagePath != null && _tempImagePath!.isNotEmpty) {
      print("[DEBUG] Showing temporary image: $_tempImagePath");
      try {
        final file = File(_tempImagePath!);
        if (file.existsSync()) {
          return ClipOval(
            child: Image.file(
              file,
              width: 220,
              height: 220,
              fit: BoxFit.cover,
              key: ValueKey(_tempImagePath), // Add key to force refresh
              errorBuilder: (context, error, stackTrace) {
                print("[DEBUG] Error loading temp image: $error");
                return _buildMedicationIcon(isSuspended);
              },
            ),
          );
        } else {
          print("[DEBUG] Temp image file does not exist at: $_tempImagePath");
        }
      } catch (e) {
        print("[DEBUG] Exception loading temp image: $e");
      }
    }

    // Priority 2: Show stored image if available
    if (_medication.imagePath.isNotEmpty) {
      print("[DEBUG] Showing stored image: ${_medication.imagePath}");

      // Check if it's a network URL (starts with http)
      if (_medication.imagePath.startsWith('http://') ||
          _medication.imagePath.startsWith('https://')) {
        return ClipOval(
          child: Image.network(
            _medication.imagePath,
            width: 220,
            height: 220,
            fit: BoxFit.cover,
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return Center(
                child: CircularProgressIndicator(
                  value: loadingProgress.expectedTotalBytes != null
                      ? loadingProgress.cumulativeBytesLoaded /
                      loadingProgress.expectedTotalBytes!
                      : null,
                ),
              );
            },
            errorBuilder: (context, error, stackTrace) {
              print("[DEBUG] Network image error: $error");
              return _buildMedicationIcon(isSuspended);
            },
          ),
        );
      }
      // Otherwise assume it's a local file path
      else {
        try {
          final file = File(_medication.imagePath);
          if (file.existsSync()) {
            return ClipOval(
              child: Image.file(
                file,
                width: 220,
                height: 220,
                fit: BoxFit.cover,
                key: ValueKey(_medication.imagePath), // Add key to force refresh
                errorBuilder: (context, error, stackTrace) {
                  print("[DEBUG] Local image error: $error");
                  return _buildMedicationIcon(isSuspended);
                },
              ),
            );
          } else {
            print("[DEBUG] Stored local image file does not exist at: ${_medication.imagePath}");
          }
        } catch (e) {
          print("[DEBUG] Exception loading local image: $e");
        }
      }
    }

    // No image, show icon
    print("[DEBUG] No image available, showing icon");
    return _buildMedicationIcon(isSuspended);
  }

  @override
  void initState() {
    super.initState();
    _medication = widget.medication.copyWith();
  _medicationBackup = _medication.copyWith();
    if (_medication.categories == null || _medication.categories.isEmpty) {
      _medication.categories = []; // Ensure it's not null and new list
    }
    print("Medication image path on init: ${_medication.imagePath}");
  }

  @override
  void didUpdateWidget(MedicationDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.medication != oldWidget.medication) {
      setState(() {
        if (!_isEditing) {
          _medication = widget.medication.copyWith();
          _medicationBackup = _medication.copyWith();
          _tempImagePath = null; // Reset temp image on external update
        }
      });
    }
  }

  Future<void> _updateMedicationInFirebase() async {
    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception("No user logged in");

      final userId = widget.targetUserId ?? user.uid;

      final medsCollection = FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('medications');

      final medMap = _medication.toMap();

      // Convert dosage quantity based on unit type
      final unit = _medication.dosageUnit.toLowerCase();
      final isCountable = unit.contains('tablet') ||
          unit.contains('capsule') ||
          unit.contains('pill') ||
          unit.contains('patch') ||
          unit.contains('suppository') ||
          unit.contains('piece') ||
          unit.contains('puff') ||
          unit.contains('spray');

      if (isCountable && _medication.dosageQuantity == _medication.dosageQuantity.toInt()) {
        // Store as integer for countable units with whole numbers
        medMap['dosageQuantity'] = _medication.dosageQuantity.toInt();
      } else {
        // Store as double for measurable units or decimal countable units
        medMap['dosageQuantity'] = _medication.dosageQuantity;
      }

      medMap['intakeHistory'] = _medication.intakeHistory
          .map((dt) => Timestamp.fromDate(dt))
          .toList();

      medMap['categories'] = _medication.categories;

      // Ensure icon and color are included
      medMap['icon'] = _medication.icon;
      medMap['color'] = _medication.color;
      medMap['imagePath'] = _medication.imagePath; // Store image path
      medMap['description'] = _medication.description;

      // Ensure suspension history is saved
      medMap['suspensionHistory'] = _medication.suspensionHistory.map((item) {
        return {
          'action': item['action'],
          'date': Timestamp.fromDate(item['date']),
          'reason': item['reason'],
        };
      }).toList();

      print("Updating medication in Firebase with image path: ${_medication.imagePath}");
      await medsCollection.doc(_medication.id).update(medMap);
      widget.onMedicationUpdated();

      // Clear temp image after successful save if not in global edit mode
      if (!_isEditing) {
        _tempImagePath = null;
      }
      print("Update successful, image updated: ${_medication.imagePath}");
    } catch (e) {
      print("Error updating medication: $e");
      rethrow;
    }
  }

  Future<void> _toggleSuspendStatus() async {
    try {
      setState(() {
        _medication = _medication.toggleSuspended();
      });

      await _updateMedicationInFirebase();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _medication.suspended
                ? "${_medication.name} ${AppLocalizations.of(context)!.translate('medication_suspended_msg')}"
                : "${_medication.name} ${AppLocalizations.of(context)!.translate('medication_recovered_msg')}",
          ),
          backgroundColor: _medication.suspended ? Colors.orange : Colors.green,
          duration: const Duration(seconds: 3),
        ),
      );
    } catch (e) {
      print("Error toggling suspend status: $e");
      _showErrorSnackbar("Error: ${e.toString()}");
    }
  }

  Future<void> _deleteMedication() async {
    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception("No user logged in");
      final userId = widget.targetUserId ?? user.uid;

      // 1. Delete associated reminders first
      final reminderRepo = ReminderRepository();
      final associatedReminders = await reminderRepo.getReminders(medicationId: _medication.id);
      for (var reminder in associatedReminders) {
        await reminderRepo.deleteReminder(reminder.id, confirmed: true);
      }

      // 2. Delete the medication
      await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('medications')
          .doc(_medication.id)
          .delete();

      if (mounted) {
        Navigator.of(context).pop(); // Close details page
        widget.onMedicationUpdated();
      }
    } catch (e) {
      print("Error deleting medication: $e");
      if (mounted) _showErrorSnackbar("Failed to delete medication");
    }
  }

  Future<void> _updateStock(double newStock, {String action = 'update', String? reason, bool recordHistory = true}) async {
    final double oldStock = _medication.stock;
    final double change = newStock - oldStock;

    setState(() {
      _medication.stock = newStock;

      if (recordHistory) {
        // Create new history item
        final newHistoryItem = {
          'action': action,
          'date': DateTime.now(),
          'previousStock': oldStock,
          'newStock': newStock,
          'change': change,
          'reason': reason ?? (change > 0 ? 'Stock Refill' : 'Manual Correction'),
        };

        // Update history list
        final newHistory = List<Map<String, dynamic>>.from(_medication.inventoryHistory)
          ..add(newHistoryItem);
        
        // Sort by date descending (newest first)
        newHistory.sort((a, b) => (b['date'] as DateTime).compareTo(a['date'] as DateTime));
        
        _medication.inventoryHistory = newHistory;
      }
    });

    // For updates outside of global edit mode, we should save immediately
    if (!_isEditing) {
      await _updateMedicationInFirebase();
    }
  }

  void _toggleEditMode() {
    if (_medication.suspended) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.translate('cannot_edit_suspended')),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() {
      if (!_isEditing) {
        // Entering edit mode: Create a fresh backup of current state
        _medicationBackup = _medication.copyWith();
        _originalImagePath = _medication.imagePath;
        _originalPreviousPath = _medication.previousImagePath;
        // Clear temp path if it's already been "committed" to the medication object
        if (_tempImagePath == _medication.imagePath) {
          _tempImagePath = null;
        }
      }
      _isEditing = !_isEditing;
    });
  }

  void _saveChanges() async {
    await _updateMedicationInFirebase();
    setState(() {
      _isEditing = false;
      _tempImagePath = null; // Clear temp image after confirmed save
      _originalImagePath = _medication.imagePath;
      _originalPreviousPath = _medication.previousImagePath;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("${_medication.name} ${AppLocalizations.of(context)!.translate('medication_updated_success')}"),
        backgroundColor: Colors.green,
      ),
    );
  }

  void _cancelEdit() {
    setState(() {
      _medication = _medicationBackup.copyWith();
      _isEditing = false;
      _tempImagePath = null; // Clear any temporary images
    });
  }

  // Helper method to parse date from Firestore
  DateTime? _parseDateFromFirestore(dynamic dateData) {
    if (dateData == null) return null;

    if (dateData is Timestamp) {
      return dateData.toDate();
    } else if (dateData is DateTime) {
      return dateData;
    } else if (dateData is String) {
      try {
        return DateTime.parse(dateData);
      } catch (e) {
        return null;
      }
    }
    return null;
  }

  // Helper method to format date
  String _formatDate(DateTime? date) {
    if (date == null) return "Not set";
    return "${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}";
  }

  // Localization Helpers
  String _getLocalizedDisplayValue(String text) {
    // Try to find a direct translation first
    String? key;
    
    // Frequency
    if (text == 'Once daily') key = 'freq_once_daily';
    else if (text == 'Twice a day') key = 'freq_twice_day';
    else if (text == '3 times a day') key = 'freq_3_times_day';
    else if (text == '4 times a day') key = 'freq_4_times_day';
    else if (text == 'Weekly') key = 'freq_weekly';
    else if (text == 'As needed') key = 'freq_as_needed';
    
    // Meal Timing
    else if (text == 'Before meal') key = 'timing_before_meal';
    else if (text == 'After meal') key = 'timing_after_meal';
    else if (text == 'With meal') key = 'timing_with_meal';
    else if (text == 'On empty stomach') key = 'timing_empty_stomach';
    else if (text == 'Before bedtime') key = 'timing_before_bedtime';
    else if (text == 'Anytime') key = 'timing_anytime';
    
    // Units (handling "7 tablet(s)" -> localized "tablet(s)")
    // This helper is for exact string matches. For dosage "X unit", handle separately.

    if (key != null) {
      return AppLocalizations.of(context)!.translate(key);
    }
    return text;
  }

  String _getLocalizedUnit(String unit) {
    String key = '';
    if (unit.contains('tablet')) key = 'unit_tablet';
    else if (unit.contains('capsule')) key = 'unit_capsule';
    else if (unit.contains('ml')) key = 'unit_ml';
    else if (unit.contains('mg')) key = 'unit_mg';
    else if (unit.contains('drops')) key = 'unit_drops';
    else if (unit.contains('puff')) key = 'unit_puff';
    else if (unit.contains('spray')) key = 'unit_spray';
    else if (unit.contains('tsp')) key = 'unit_tsp';
    else if (unit.contains('tbsp')) key = 'unit_tbsp';
    else if (unit.contains('units')) key = 'unit_units';
    else if (unit.contains('inhalation')) key = 'unit_inhalation';
    else if (unit.contains('application')) key = 'unit_application';
    else if (unit.contains('suppository')) key = 'unit_suppository';
    else if (unit.contains('piece')) key = 'unit_piece';
    else if (unit.contains('patch')) key = 'unit_patch';
    else if (unit.contains('sachet')) key = 'unit_sachet';
    else if (unit == 'g') key = 'unit_g';
    
    if (key.isNotEmpty) {
      return AppLocalizations.of(context)!.translate(key);
    }
    return unit;
  }

  // Simplified: Just retrieve and format dates directly
  String _formatDuration(Map<String, dynamic> duration) {
    if (duration.isEmpty) return AppLocalizations.of(context)!.translate('not_set_date');

    final String type = duration['type']?.toString() ?? '';
    final dynamic value = duration['value'];

    // Parse dates directly from Firestore
    final DateTime? startDate = _parseDateFromFirestore(duration['startDate']);
    final DateTime? endDate = _parseDateFromFirestore(duration['endDate']);

    if (type == 'ongoing' || type == 'as prescribed') {
      if (startDate != null) {
        final localizedType = type == 'ongoing' ? AppLocalizations.of(context)!.translate('dur_ongoing') : AppLocalizations.of(context)!.translate('dur_as_prescribed');
        return "$localizedType (${AppLocalizations.of(context)!.translate('from_date')} ${_formatDate(startDate)})";
      }
      return type == 'ongoing' ? AppLocalizations.of(context)!.translate('dur_ongoing') : AppLocalizations.of(context)!.translate('dur_as_prescribed');
    }

    if (type == 'custom') {
      if (startDate != null && endDate != null) {
        final days = endDate.difference(startDate).inDays;
        if (days < 7) {
          final unit = days == 1 ? AppLocalizations.of(context)!.translate('day_unit') : AppLocalizations.of(context)!.translate('days_unit');
          return "$days $unit (${_formatDate(startDate)} - ${_formatDate(endDate)})";
        } else if (days < 30) {
          final weeks = (days / 7).round();
          final unit = weeks == 1 ? AppLocalizations.of(context)!.translate('week_unit') : AppLocalizations.of(context)!.translate('weeks_unit');
          return "$weeks $unit (${_formatDate(startDate)} - ${_formatDate(endDate)})";
        } else {
          final months = (days / 30).round();
          final unit = months == 1 ? AppLocalizations.of(context)!.translate('month_unit') : AppLocalizations.of(context)!.translate('months_unit');
          return "$months $unit (${_formatDate(startDate)} - ${_formatDate(endDate)})";
        }
      }
    }

    // For regular durations (days/weeks/months)
    if (type.isNotEmpty && value != null && startDate != null) {
      final int? intValue = value is int ? value : int.tryParse(value.toString());

      if (intValue != null) {
        // Format the type nicely
        String formattedType = type;
        if (type == 'days') {
          formattedType = intValue == 1 ? AppLocalizations.of(context)!.translate('day_unit') : AppLocalizations.of(context)!.translate('days_unit');
        } else if (type == 'weeks') {
          formattedType = intValue == 1 ? AppLocalizations.of(context)!.translate('week_unit') : AppLocalizations.of(context)!.translate('weeks_unit');
        } else if (type == 'months') {
          formattedType = intValue == 1 ? AppLocalizations.of(context)!.translate('month_unit') : AppLocalizations.of(context)!.translate('months_unit');
        }

        // If we have end date, show both dates
        if (endDate != null) {
          return "$intValue $formattedType (${_formatDate(startDate)} - ${_formatDate(endDate)})";
        }

        // If no end date, just show duration and start date
        final calculatedEndDate = _calculateEndDate(startDate, intValue, type);
        return "$intValue $formattedType (${_formatDate(startDate)} - ${_formatDate(calculatedEndDate)})";
      }
    }

    // Fallback: show just the dates if we have them
    if (startDate != null && endDate != null) {
      return "${_formatDate(startDate)} - ${_formatDate(endDate)}";
    } else if (startDate != null) {
      return "${AppLocalizations.of(context)!.translate('from_date')} ${_formatDate(startDate)}";
    }

    return AppLocalizations.of(context)!.translate('not_set_date');
  }

  // Helper to normalize frequency
  String _normalizeFrequency(String frequency) {
    final lowerFreq = frequency.toLowerCase();

    if (lowerFreq.contains('twice') ||
        lowerFreq.contains('2 times') ||
        lowerFreq == 'twice daily') {
      return 'Twice a day';
    } else if (lowerFreq.contains('three') ||
        lowerFreq.contains('3 times') ||
        lowerFreq == 'three times daily') {
      return '3 times a day';
    } else if (lowerFreq.contains('four') ||
        lowerFreq.contains('4 times') ||
        lowerFreq == 'four times daily') {
      return '4 times a day';
    } else if (lowerFreq.contains('once') || lowerFreq == 'once daily') {
      return 'Once daily';
    } else if (lowerFreq.contains('weekly')) {
      return 'Weekly';
    } else if (lowerFreq.contains('as needed') || lowerFreq.contains('prn')) {
      return 'As needed';
    }

    for (var freq in frequencyOptions) {
      if (frequency.toLowerCase() == freq.toLowerCase()) {
        return freq;
      }
    }

    return frequencyOptions.first;
  }

  // Helper to get filtered units based on form
  List<String> _getFilteredUnits() {
    final form = _medication.dosageForm?.toLowerCase() ?? '';

    if (form.contains('tablet') || form.contains('pill')) {
      return ['tablet(s)', 'mg', 'g'];
    } else if (form.contains('capsule')) {
      return ['capsule(s)', 'mg', 'g'];
    } else if (form.contains('liquid') || form.contains('syrup') || form.contains('solution')) {
      return ['ml', 'tsp', 'tbsp', 'mg'];
    } else if (form.contains('injection')) {
      return ['ml', 'mg', 'units'];
    } else if (form.contains('drops')) {
      return ['drops', 'ml'];
    } else if (form.contains('inhaler')) {
      return ['puff(s)', 'inhalation(s)'];
    } else if (form.contains('spray')) {
      return ['spray(s)', 'puff(s)'];
    } else if (form.contains('cream') || form.contains('ointment')) {
      return ['application(s)', 'g', 'mg'];
    } else if (form.contains('powder')) {
      return ['mg', 'g', 'sachet(s)'];
    } else if (form.contains('patch')) {
      return ['patch', 'mg'];
    } else if (form.contains('suppository')) {
      return ['mg', 'suppository', 'piece(s)'];
    }

    return unitOptions;
  }

  // Validation functions
  bool _isValidDosageQuantity(String value, String unit) {
    if (value.isEmpty) return false;

    final unitLower = unit.toLowerCase();
    final isCountable = unitLower.contains('tablet') ||
        unitLower.contains('capsule') ||
        unitLower.contains('pill') ||
        unitLower.contains('patch') ||
        unitLower.contains('suppository') ||
        unitLower.contains('piece') ||
        unitLower.contains('puff') ||
        unitLower.contains('spray');

    if (isCountable) {
      // For countable units, must be a positive integer
      final number = int.tryParse(value);
      return number != null && number > 0;
    } else {
      // For measurable units (mg, ml, etc.), can be decimal
      final number = double.tryParse(value);
      return number != null && number > 0;
    }
  }
  bool _isValidDosageUnit(String value) {
    return value.isNotEmpty && !RegExp(r'^[0-9]+$').hasMatch(value);
  }

  bool _isIntegerUnit() {
    final form = _medication.dosageForm?.toLowerCase() ?? '';
    final unit = _medication.dosageUnit.toLowerCase();
    return form.contains('tablet') || form.contains('capsule') || form.contains('pill') ||
           unit.contains('tablet') || unit.contains('capsule') || unit.contains('pill') ||
           unit.contains('patch') || unit.contains('puff') || unit.contains('spray') ||
           unit.contains('application') || unit.contains('drops') || unit.contains('suppository') ||
           unit.contains('sachet') || unit.contains('piece');
  }

  String _formatValue(double value) {
    if (value % 1 == 0) return value.toInt().toString();
    String formatted = value.toStringAsFixed(2);
    if (formatted.endsWith('.00')) {
      return formatted.substring(0, formatted.length - 3);
    } else if (formatted.endsWith('0')) {
      return formatted.substring(0, formatted.length - 1);
    } else {
      return formatted;
    }
  }

  String _getMonthAbbreviation(int month) {
    return AppLocalizations.of(context)!.translate('month_$month');
  }

  String _formatCompactDate(DateTime date) {
    return "${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}";
  }

  void _navigateToReport() async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Center(
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: Color(0xFF2E96B2)),
              const SizedBox(height: 16),
              Text(
                AppLocalizations.of(context)!.translate('loading'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ),
    );

    try {
      final userId = widget.targetUserId ?? FirebaseAuth.instance.currentUser?.uid;
      if (userId == null) {
        Navigator.pop(context);
        return;
      }

      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('medications')
          .get();

      final medications = snapshot.docs
          .map((doc) => Medication.fromMap(doc.data(), doc.id))
          .toList();

      Navigator.pop(context);

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => MedicationReportPage(
            medications: medications,
            initialIndex: 1,
          ),
        ),
      );
    } catch (e) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error loading report: $e')),
      );
    }
  }

  bool _isValidStock(String value) {
    if (value.isEmpty) return true;
    final double? val = double.tryParse(value);
    if (val == null || val < 0) return false;
    if (_isIntegerUnit() && value.contains('.')) return false;
    return true;
  }

  bool _isValidRefillThreshold(String value) {
    if (value.isEmpty) return true;
    final double? val = double.tryParse(value);
    if (val == null || val < 0) return false;
    if (_isIntegerUnit() && value.contains('.')) return false;
    return true;
  }

  String _getContainerLabel() {
    final form = _medication.dosageForm.toLowerCase();
    if (form.contains('liquid') || form.contains('syrup') || form.contains('solu')) {
      return AppLocalizations.of(context)!.translate('bottle');
    } else if (form.contains('cream') || form.contains('gel') || form.contains('ointment')) {
      return AppLocalizations.of(context)!.translate('tube');
    } else if (form.contains('spray') || form.contains('inhaler')) {
      return AppLocalizations.of(context)!.translate('canister');
    } else if (form.contains('injection')) {
       return AppLocalizations.of(context)!.translate('vial');
    }
    return AppLocalizations.of(context)!.translate('pack_bottle');
  }

  Widget _buildCompactTextField(TextEditingController ctrl, String hint, IconData icon, {String? errorText, Function(String)? onChanged, bool isInteger = false, bool enabled = true}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: enabled ? Colors.white : Colors.grey.shade200,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: errorText != null ? Colors.red : Colors.grey.shade300,
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: errorText != null ? Colors.red : (enabled ? Colors.grey[600] : Colors.grey[400])),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: ctrl,
                  enabled: enabled,
                  keyboardType: TextInputType.numberWithOptions(decimal: !isInteger),
                  inputFormatters: isInteger 
                      ? [FilteringTextInputFormatter.digitsOnly] 
                      : [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                  onChanged: onChanged,
                  style: TextStyle(fontSize: 16, color: enabled ? Colors.black : Colors.grey[600]),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: hint,
                    hintStyle: TextStyle(fontSize: 16, color: Colors.grey.shade400),
                    contentPadding: const EdgeInsets.only(bottom: 2),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 4, top: 4),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 16),
            child: Text(
              errorText ?? "", 
              style: const TextStyle(color: Colors.red, fontSize: 12),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildModeToggle({required String title, required bool isSelected, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          boxShadow: isSelected 
              ? [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 2, offset: const Offset(0, 1))]
              : null,
        ),
        child: Text(
          title, 
          style: TextStyle(
            fontSize: 15, 
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            color: isSelected ? const Color(0xFF2E96B2) : Colors.grey[600],
          ),
        ),
      ),
    );
  }

  // FIXED: Method to pick image from gallery
  Future<void> _pickImageFromGallery() async {
    try {
      print("Picking image from gallery...");
      final XFile? pickedFile = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );

      if (pickedFile != null) {
        print("Image picked successfully: ${pickedFile.path}");
        // Immediately show the image
        setState(() {
          _tempImagePath = pickedFile.path;
        });

        // Show preview and ask to confirm upload
        _showImageUploadConfirmationDialog(pickedFile.path);
      } else {
        print("No image selected");
      }
    } catch (e) {
      print("Error picking image: $e");
      _showErrorSnackbar("${AppLocalizations.of(context)!.translate('failed_pick_image')}: ${e.toString()}");
    }
  }

  // FIXED: Method to take photo with camera
  Future<void> _takePhotoWithCamera() async {
    try {
      print("Taking photo with camera...");
      final XFile? pickedFile = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );

      if (pickedFile != null) {
        print("Photo taken successfully: ${pickedFile.path}");
        // Immediately show the image
        setState(() {
          _tempImagePath = pickedFile.path;
        });

        _showImageUploadConfirmationDialog(pickedFile.path);
      } else {
        print("No photo taken");
      }
    } catch (e) {
      print("Error taking photo: $e");
      _showErrorSnackbar("${AppLocalizations.of(context)!.translate('failed_take_photo')}: ${e.toString()}");
    }
  }

  // FIXED: Method to upload image to Firebase Storage
  Future<void> _uploadImageToFirebase(String localImagePath) async {
    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception("No user logged in");

      // Show loading indicator
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              CircularProgressIndicator(color: Colors.white),
              SizedBox(width: 16),
              Text(AppLocalizations.of(context)!.translate('uploading_image')),
            ],
          ),
        ),
      );

      // Check if file exists
      final localFile = File(localImagePath);
      if (!await localFile.exists()) {
        throw Exception("Image file not found: $localImagePath");
      }

      print("Starting image upload process...");
      print("Local image path: $localImagePath");

      // For now, store the local file path
      // In production, you would upload to Firebase Storage here
      await Future.delayed(const Duration(seconds: 1)); // Simulate upload delay

      print("Updating medication with new image...");
      
      final currentPath = _medication.imagePath;

      // Update the medication with the new image path and back up current
      setState(() {
        _medication = _medication.copyWith(
          imagePath: localImagePath,
          previousImagePath: currentPath.isNotEmpty ? currentPath : _medication.previousImagePath,
        );
        // Keep temp image for display
        _tempImagePath = localImagePath;
      });

      // Save to Firebase immediately if not in global edit mode
      if (!_isEditing) {
        print("Saving to Firebase...");
        await _updateMedicationInFirebase();
      }

      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      if (!_isEditing) {
        _showSuccessSnackbar(AppLocalizations.of(context)!.translate('stock_updated_msg')); // Reusing for success, or add a new msg
      }
      print("Image upload completed successfully!");

    } catch (e) {
      print("Error uploading image: $e");
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      _showErrorSnackbar("${AppLocalizations.of(context)!.translate('failed_upload_image')}: ${e.toString()}");

      // Reset temporary image on error
      setState(() {
        _tempImagePath = null;
      });
    }
  }

  // NEW: Method to remove image (mark for removal, not delete)
  // NEW: Method to remove image (mark for removal, not delete)
  Future<void> _markImageForRemoval() async {
    try {
      final currentPath = _medication.imagePath;
      setState(() {
        _medication = _medication.copyWith(
          imagePath: '', // Clear the image path but don't delete from storage
          previousImagePath: currentPath.isNotEmpty ? currentPath : _medication.previousImagePath,
        );
        _tempImagePath = null;
      });

      if (!_isEditing) {
        await _updateMedicationInFirebase();
        _showSuccessSnackbar(AppLocalizations.of(context)!.translate('image_removed'));
      }
    } catch (e) {
      print("Error removing image: $e");
      _showErrorSnackbar("${AppLocalizations.of(context)!.translate('failed_remove_image')}: ${e.toString()}");
    }
  }

  Future<void> _restorePreviousImage() async {
    // If editing, "previous" could mean restoring what was there before editing started
    final String? pathToRestore = _isEditing ? _originalImagePath : _medication.previousImagePath;

    if (pathToRestore == null || (pathToRestore.isEmpty && !_isEditing)) return;

    try {
    setState(() {
        _medication = _medication.copyWith(
          imagePath: pathToRestore,
          // If we restored the original, we should also restore the original's previous
          previousImagePath: _isEditing ? _originalPreviousPath : _medication.previousImagePath,
        );
        _tempImagePath = null; // Clear temp image so we see the restored path
        
        // If we just restored to the original path, sync the trackers
        if (_isEditing && pathToRestore == _originalImagePath) {
          _tempImagePath = null;
        }
      });

      if (!_isEditing) {
        await _updateMedicationInFirebase();
        _showSuccessSnackbar(AppLocalizations.of(context)!.translate('image_restored'));
      }
    } catch (e) {
      print("Error restoring image: $e");
      _showErrorSnackbar("${AppLocalizations.of(context)!.translate('failed_restore_image')}: ${e.toString()}");
    }
  }

  // FIXED: Dialog to confirm image upload
  void _showImageUploadConfirmationDialog(String imagePath) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(AppLocalizations.of(context)!.translate('upload_image_title')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                image: DecorationImage(
                  image: FileImage(File(imagePath)),
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              AppLocalizations.of(context)!.translate('upload_image_desc'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              setState(() {
                _tempImagePath = null; // Clear temp image if canceled
              });
            },
            child: Text(AppLocalizations.of(context)!.translate('cancel')),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _uploadImageToFirebase(imagePath);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2E96B2),
              foregroundColor: Colors.white,
            ),
            child: Text(AppLocalizations.of(context)!.translate('upload')),
          ),
        ],
      ),
    );
  }

  // NEW: Dialog for image source selection
  void _showImageSourceDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(AppLocalizations.of(context)!.translate('select_image_source')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library, color: Color(0xFF2E96B2)),
              title: Text(AppLocalizations.of(context)!.translate('gallery')),
              onTap: () {
                Navigator.pop(context);
                _pickImageFromGallery();
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt, color: Color(0xFF2E96B2)),
              title: Text(AppLocalizations.of(context)!.translate('camera')),
              onTap: () {
                Navigator.pop(context);
                _takePhotoWithCamera();
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context)!.translate('cancel')),
          ),
        ],
      ),
    );
  }

  // Modified: Updated image/icon edit dialog
  void _showImageIconEditDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(AppLocalizations.of(context)!.translate('edit_image_icon'), style: TextStyle(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library, color: Color(0xFF2E96B2)),
              title: Text(AppLocalizations.of(context)!.translate('change_image')),
              subtitle: Text(AppLocalizations.of(context)!.translate('change_image_subtitle')),
              onTap: () {
                Navigator.pop(context);
                _showImageSourceDialog(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.emoji_objects, color: Color(0xFF2E96B2)),
              title: Text(AppLocalizations.of(context)!.translate('change_icon')),
              subtitle: Text(AppLocalizations.of(context)!.translate('change_icon_subtitle')),
              onTap: () {
                Navigator.pop(context);
                _showIconSelectionDialog(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.color_lens, color: Color(0xFF2E96B2)),
              title: Text(AppLocalizations.of(context)!.translate('change_color')),
              subtitle: Text(AppLocalizations.of(context)!.translate('change_color_subtitle')),
              onTap: () {
                Navigator.pop(context);
                _showColorSelectionDialog(context);
              },
            ),
            if (_medication.imagePath.isNotEmpty || _tempImagePath != null)
              ListTile(
                leading: const Icon(Icons.delete, color: Colors.red),
                title: Text(AppLocalizations.of(context)!.translate('remove_image'), style: TextStyle(color: Colors.red)),
                subtitle: Text(AppLocalizations.of(context)!.translate('remove_image_subtitle')),
                onTap: () {
                  Navigator.pop(context);
                  _markImageForRemoval();
                },
              ),
            if (_isEditing 
                ? (_originalImagePath != null && _originalImagePath!.isNotEmpty && _medication.imagePath != _originalImagePath)
                : (_medication.previousImagePath != null && _medication.previousImagePath!.isNotEmpty && _medication.previousImagePath != _medication.imagePath))
              ListTile(
                leading: const Icon(Icons.restore, color: Color(0xFF2E96B2)),
                title: Text(_isEditing 
                    ? AppLocalizations.of(context)!.translate('use_previous_image') // "Restore Original" effectively
                    : AppLocalizations.of(context)!.translate('use_previous_image')),
                subtitle: Text(AppLocalizations.of(context)!.translate('use_previous_image_subtitle')),
                onTap: () {
                  Navigator.pop(context);
                  _restorePreviousImage();
                },
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context)!.translate('cancel')),
          ),
        ],
      ),
    );
  }

  // Helper methods for snackbars
  void _showErrorSnackbar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _showSuccessSnackbar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // Helper function to create consistent cancel button
  Widget _buildCancelButton(BuildContext context) {
    return OutlinedButton(
      onPressed: () => Navigator.pop(context),
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.grey[700],
        side: BorderSide(color: Colors.grey[300]!),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      ),
      child: Text(
        AppLocalizations.of(context)!.translate('cancel'),
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    );
  }

  // Helper function to create consistent confirm button
  Widget _buildConfirmButton(BuildContext context, {
    required String label,
    required VoidCallback? onPressed,  // Made nullable to support disabled state
    bool isDestructive = false,
  }) {
    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: isDestructive ? Colors.red : const Color(0xFF2E96B2),
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        elevation: 0,
        disabledBackgroundColor: Colors.grey[300],
        disabledForegroundColor: Colors.grey[600],
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    );
  }


  @override
  Widget build(BuildContext context) {
    final bool isSuspended = _medication.suspended;

    return Scaffold(
      backgroundColor: isSuspended ? Colors.grey[400] : const Color(0xFF2E96B2),
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12, top: 8),
          child: _buildModernBackButton(isSuspended),
        ),
        actions: [
          if (!isSuspended && widget.accessLevel == 'manage')
            Padding(
              padding: const EdgeInsets.only(right: 12, top: 8),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.9),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: _isEditing
                    ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.check_rounded,
                        color: Color(0xFF10B981),
                        size: 24,
                      ),
                      onPressed: _saveChanges,
                      tooltip: 'Save Changes',
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Color(0xFFEF4444),
                        size: 24,
                      ),
                      onPressed: _cancelEdit,
                      tooltip: 'Cancel',
                    ),
                  ],
                )
                    : IconButton(
                  icon: const Icon(
                    Icons.edit_note_rounded,
                    color: Color(0xFF2E96B2),
                    size: 24,
                  ),
                  onPressed: _toggleEditMode,
                  tooltip: 'Edit Medication',
                ),
              ),
            ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 220),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isSuspended
                      ? [Colors.grey[400]!, Colors.grey[400]!]
                      : [const Color(0xFF2E96B2), const Color(0xFF2E96B2)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
            ),
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: isSuspended ? Colors.grey[100] : const Color(0xFFF8FAFB),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(30),
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(20, 100, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Medication name with suspended badge
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                            _buildEditableField(
                            value: _medication.name,
                            onChanged: (value) =>
                                setState(() => _medication.name = value),
                            isEditing: _isEditing && !isSuspended,
                            hintText: AppLocalizations.of(context)!.translate('medication_name'),
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w700,
                              color: isSuspended
                                  ? Colors.grey[600]
                                  : const Color(0xFF1A1A1A),
                            ),
                             textAlign: TextAlign.center,
                           ),
                           if (isSuspended)
                             Container(
                               margin: const EdgeInsets.only(top: 8),
                               padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                               decoration: BoxDecoration(
                                 color: Colors.orange.withOpacity(0.1),
                                 borderRadius: BorderRadius.circular(20),
                                 border: Border.all(color: Colors.orange.withOpacity(0.3)),
                               ),
                               child: Row(
                                 mainAxisSize: MainAxisSize.min,
                                 children: [
                                   Icon(Icons.pause_circle_filled,
                                       size: 14,
                                       color: Colors.orange[700]),
                                   const SizedBox(width: 6),
                                   Text(
                                     AppLocalizations.of(context)!.translate('suspended_caps'),
                                     style: TextStyle(
                                       color: Colors.orange[700],
                                       fontSize: 12,
                                       fontWeight: FontWeight.w700,
                                       letterSpacing: 0.5,
                                     ),
                                   ),
                                 ],
                               ),
                             ),
                        ],
                      ),
                      SizedBox(height: isSuspended ? 20 : 10),

                      // Categories (non-editable when suspended)
                      _buildEditableChip(
                        values: _medication.categories ?? [],
                        onChanged: (newCategories) => setState(() => _medication.categories = newCategories),
                        isEditing: _isEditing && !isSuspended,
                      ),
                      const SizedBox(height: 30),

                      // First row of info cards
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                          Expanded(
                            child: _buildEditableInfoCard(
                              title: AppLocalizations.of(context)!.translate('dosage'),
                              value:
                              "${_medication.dosageQuantity == _medication.dosageQuantity.toInt() ? _medication.dosageQuantity.toInt() : _medication.dosageQuantity} ${_getLocalizedUnit(_medication.dosageUnit)}",
                              icon: Icons.water_drop_outlined,
                              accentColor: isSuspended ? Colors.grey[600]! : const Color(0xFF6366F1),
                              onTap: _isEditing && !isSuspended
                                  ? () => _showDosageEditDialog(context)
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _buildEditableInfoCard(
                              title: AppLocalizations.of(context)!.translate('stock'),
                                value: (_medication.packageSize != null && _medication.packageSize! > 0 && _medication.stock >= _medication.packageSize! && _medication.stock % _medication.packageSize! == 0)
                                  ? "${_formatValue(_medication.stock / _medication.packageSize!)} ${AppLocalizations.of(context)!.translate('bottle')}${AppLocalizations.of(context)!.locale.languageCode == 'zh' ? '' : '(s)'} (${_formatValue(_medication.packageSize!)} ${_getLocalizedUnit(_medication.dosageUnit)})"
                                  : "${_formatValue(_medication.stock)} ${_getLocalizedUnit(_medication.dosageUnit)}",
                              icon: Icons.inventory_2_outlined,
                              accentColor: isSuspended ? Colors.grey[600]! : const Color(0xFF8B5CF6),
                              onTap: _isEditing && !isSuspended
                                  ? () => _showSimpleStockEditDialog(context)
                                  : null,
                              extraAction: !_isEditing && !isSuspended && widget.accessLevel == 'manage'
                                  ? ElevatedButton(
                                      onPressed: () => _showUpdateStockDialog(context),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF8B5CF6).withOpacity(0.1),
                                        foregroundColor: const Color(0xFF8B5CF6),
                                        elevation: 0,
                                        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                                        minimumSize: const Size(double.infinity, 36),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(10),
                                          side: BorderSide(color: const Color(0xFF8B5CF6).withOpacity(0.2)),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          const Icon(Icons.add_shopping_cart_rounded, size: 14),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text(
                                              MediaQuery.of(context).size.width > 340 
                                                  ? AppLocalizations.of(context)!.translate('update_stock') 
                                                  : AppLocalizations.of(context)!.translate('update'),
                                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                      const SizedBox(height: 16),

                      // Second row of info cards
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                          Expanded(
                            child: _buildEditableInfoCard(
                              title: AppLocalizations.of(context)!.translate('frequency'),
                              value: _getLocalizedDisplayValue(_medication.frequency),
                              icon: Icons.access_time_rounded,
                              accentColor: isSuspended ? Colors.grey[600]! : const Color(0xFF10B981),
                              onTap: _isEditing && !isSuspended
                                  ? () => _showFrequencyEditDialog(context)
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _buildEditableInfoCard(
                              title: AppLocalizations.of(context)!.translate('refill_at'),
                              value: (_medication.packageSize != null && _medication.packageSize! > 0 && _medication.refillThreshold >= _medication.packageSize! && _medication.refillThreshold % _medication.packageSize! == 0)
                                  ? "${_formatValue(_medication.refillThreshold / _medication.packageSize!)} ${AppLocalizations.of(context)!.translate('bottle')}${AppLocalizations.of(context)!.locale.languageCode == 'zh' ? '' : '(s)'} (${_formatValue(_medication.packageSize!)} ${_getLocalizedUnit(_medication.dosageUnit)})"
                                  : "${_formatValue(_medication.refillThreshold)} ${_getLocalizedUnit(_medication.dosageUnit)}",
                              icon: Icons.refresh_rounded,
                              accentColor: isSuspended ? Colors.grey[600]! : const Color(0xFFEC4899),
                              onTap: _isEditing && !isSuspended
                                  ? () => _showRefillEditDialog(context)
                                  : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                      const SizedBox(height: 16),

                      // Optional third row
                      if ((_medication.mealTiming != null && _medication.mealTiming!.isNotEmpty) ||
                          (_medication.duration != null && _medication.duration!.isNotEmpty) ||
                          _isEditing)
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                            if (_medication.mealTiming != null && _medication.mealTiming!.isNotEmpty || _isEditing)
                              Expanded(
                                child: _buildEditableInfoCard(
                                  title: AppLocalizations.of(context)!.translate('meal_timing'),
                                  value: _medication.mealTiming != null ? _getLocalizedDisplayValue(_medication.mealTiming!) : AppLocalizations.of(context)!.translate('not_set'),
                                  icon: Icons.restaurant_rounded,
                                  accentColor: isSuspended ? Colors.grey[600]! : const Color(0xFF8B5CF6),
                                  onTap: _isEditing && !isSuspended ? () => _showMealTimingEditDialog(context) : null,
                                ),
                              ),
                            if (_medication.mealTiming != null && _medication.mealTiming!.isNotEmpty || _isEditing)
                              const SizedBox(width: 16),
                            if (_medication.duration != null && _medication.duration!.isNotEmpty || _isEditing)
                              Expanded(
                                child: _buildEditableInfoCard(
                                  title: AppLocalizations.of(context)!.translate('duration'),
                                  value: _formatDuration(_medication.duration ?? {}),
                                  icon: Icons.calendar_today_rounded,
                                  accentColor: isSuspended ? Colors.grey[600]! : const Color(0xFFF59E0B),
                                  onTap: _isEditing && !isSuspended ? () => _showDurationEditDialog(context) : null,
                                  isDurationCard: true,
                                ),
                              ),
                            if ((_medication.mealTiming != null && _medication.mealTiming!.isNotEmpty || _isEditing) ^
                            (_medication.duration != null && _medication.duration!.isNotEmpty || _isEditing))
                              Expanded(child: Container()),
                          ],
                        ),
                      ),
                      if ((_medication.mealTiming != null && _medication.mealTiming!.isNotEmpty) ||
                          (_medication.duration != null && _medication.duration!.isNotEmpty) ||
                          _isEditing)
                        const SizedBox(height: 16),

                      // Description section
                      if (_medication.description != null && _medication.description!.isNotEmpty || _isEditing) ...[
                        const SizedBox(height: 24),
                        Row(
                          children: [
                            Container(
                              width: 4,
                              height: 24,
                              decoration: BoxDecoration(
                                color: isSuspended ? Colors.grey[600]! : const Color(0xFF2E96B2),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              AppLocalizations.of(context)!.translate('description_section'),
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: isSuspended ? Colors.grey[600]! : const Color(0xFF1A1A1A),
                                letterSpacing: -0.5,
                              ),
                            ),
                            if (_isEditing && !isSuspended) ...[
                              const Spacer(),
                              IconButton(
                                icon: Icon(Icons.edit, color: isSuspended ? Colors.grey[600]! : const Color(0xFF2E96B2), size: 20),
                                onPressed: () => _showDescriptionEditDialog(context),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: isSuspended ? Colors.grey[50]! : Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: isSuspended
                                ? []
                                : [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.04),
                                blurRadius: 20,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: _isEditing && !isSuspended
                              ? TextField(
                            controller: TextEditingController(text: _medication.description ?? ''),
                            onChanged: (value) => setState(() => _medication.description = value),
                            maxLines: null,
                            minLines: 1,
                            keyboardType: TextInputType.multiline,
                            decoration: InputDecoration(
                              hintText: AppLocalizations.of(context)!.translate('enter_description'),
                              border: InputBorder.none,
                            ),
                            style: TextStyle(
                              fontSize: 16,
                              color: Colors.grey[700],
                              height: 1.5,
                            ),
                          )
                              : Text(
                            _medication.description ?? AppLocalizations.of(context)!.translate('no_description'),
                            style: TextStyle(
                              fontSize: 16,
                              color: isSuspended ? Colors.grey[600]! : Colors.grey[700],
                              height: 1.5,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 40),

                      // Status History section (Suspension History)
                      Row(
                        children: [
                          Container(
                            width: 4,
                            height: 24,
                            decoration: BoxDecoration(
                              color: isSuspended ? Colors.grey[600]! : const Color(0xFF2E96B2),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            AppLocalizations.of(context)!.translate('status_history'),
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: isSuspended ? Colors.grey[600]! : const Color(0xFF1A1A1A),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: isSuspended ? Colors.grey[50]! : Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: isSuspended
                              ? []
                              : [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.04),
                              blurRadius: 20,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: _medication.suspensionHistory.isEmpty
                            ? _buildEmptyHistoryState(
                                isSuspended,
                                AppLocalizations.of(context)!.translate('no_suspensions'),
                                Icons.pause_circle_outline,
                              )
                            : Builder(
                            builder: (context) {
                              final displayHistory = _medication.suspensionHistory.take(2).toList();
                              
                              Map<String, List<Map<String, dynamic>>> displayGrouped = {};
                              for (var item in displayHistory) {
                                final date = item['date'] as DateTime;
                                final dateKey = "${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}";
                                if (!displayGrouped.containsKey(dateKey)) {
                                  displayGrouped[dateKey] = [];
                                }
                                displayGrouped[dateKey]!.add(item);
                              }

                              return Column(
                                children: [
                                  ...displayGrouped.entries.map((entry) {
                                    final dateKey = entry.key;
                                    final items = entry.value;
                                    
                                    final dateParts = dateKey.split('/');
                                    final dateObj = DateTime(int.parse(dateParts[0]), int.parse(dateParts[1]), int.parse(dateParts[2]));

                                    return Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                          // Date Header
                                          Padding(
                                            padding: const EdgeInsets.only(bottom: 12, top: 8),
                                            child: Row(
                                              children: [
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFFF2FDFF), // Very light blue
                                                      borderRadius: BorderRadius.circular(20),
                                                      border: Border.all(color: const Color(0xFFB2EBF2)),
                                                    ),
                                                    child: Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        Icon(Icons.calendar_today_rounded, size: 14, color: Colors.black87),
                                                        const SizedBox(width: 8),
                                                        Text(
                                                          _formatCompactDate(dateObj),
                                                          style: const TextStyle(
                                                            color: Colors.black87,
                                                            fontWeight: FontWeight.w700,
                                                            fontSize: 14,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            ...items.map((item) => _buildSuspensionTimelineItem(
                                              item,
                                              displayHistory.last == item,
                                              isSuspended
                                            )).toList()
                                        ],
                                      );
                                    }).toList(),
                                  if (_medication.suspensionHistory.length > 2)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 16.0, bottom: 8.0),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(Icons.info_outline_rounded, size: 16, color: Colors.grey[500]),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              AppLocalizations.of(context)!.translate('click_report_to_view_details'),
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                color: Colors.grey[500],
                                                fontSize: 12,
                                                fontStyle: FontStyle.italic,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              );
                            }
                          ),
                      ),
                      const SizedBox(height: 40),

                      // Inventory History section
                      Row(
                        children: [
                          Container(
                            width: 4,
                            height: 24,
                            decoration: BoxDecoration(
                              color: isSuspended ? Colors.grey[600]! : const Color(0xFF2E96B2),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            AppLocalizations.of(context)!.translate('inventory_history'),
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: isSuspended ? Colors.grey[600]! : const Color(0xFF1A1A1A),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: isSuspended ? Colors.grey[50]! : Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: isSuspended
                              ? []
                              : [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.04),
                              blurRadius: 20,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: _medication.inventoryHistory.isEmpty
                            ? _buildEmptyHistoryState(
                                isSuspended,
                                AppLocalizations.of(context)!.translate('no_inventory_history'),
                                Icons.inventory_2_outlined,
                              )
                            : Builder(
                            builder: (context) {
                              final displayHistory = _medication.inventoryHistory.take(2).toList();
                              
                              Map<String, List<Map<String, dynamic>>> displayGrouped = {};
                              for (var item in displayHistory) {
                                final date = item['date'] as DateTime;
                                final dateKey = "${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}";
                                if (!displayGrouped.containsKey(dateKey)) {
                                  displayGrouped[dateKey] = [];
                                }
                                displayGrouped[dateKey]!.add(item);
                              }

                              return Column(
                                children: [
                                  ...displayGrouped.entries.map((entry) {
                                    final dateKey = entry.key;
                                    final items = entry.value;
                                      
                                      final dateParts = dateKey.split('/');
                                      final dateObj = DateTime(int.parse(dateParts[0]), int.parse(dateParts[1]), int.parse(dateParts[2]));

                                      return Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                            Padding(
                                              padding: const EdgeInsets.only(bottom: 12, top: 8),
                                              child: Row(
                                                children: [
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFFF2FDFF), // Very light blue
                                                      borderRadius: BorderRadius.circular(20),
                                                      border: Border.all(color: const Color(0xFFB2EBF2)),
                                                    ),
                                                    child: Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        Icon(Icons.calendar_today_rounded, size: 14, color: Colors.black87),
                                                        const SizedBox(width: 8),
                                                        Text(
                                                          _formatCompactDate(dateObj),
                                                          style: const TextStyle(
                                                            color: Colors.black87,
                                                            fontWeight: FontWeight.w700,
                                                            fontSize: 14,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            ...items.asMap().entries.map((e) {
                                               int overallIndex = displayHistory.indexOf(e.value);
                                               return _buildInventoryTimelineItem(
                                                e.value,
                                                overallIndex,
                                                overallIndex == displayHistory.length - 1,
                                                isSuspended,
                                              );
                                            }).toList()
                                        ],
                                      );
                                    }).toList(),
                                  if (_medication.inventoryHistory.length > 2)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 16.0, bottom: 8.0),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(Icons.info_outline_rounded, size: 16, color: Colors.grey[500]),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              AppLocalizations.of(context)!.translate('click_report_to_view_details'),
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                color: Colors.grey[500],
                                                fontSize: 12,
                                                fontStyle: FontStyle.italic,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              );
                            }
                          ),
                      ),
                      const SizedBox(height: 40),





                      // Suspend/Recover button
                      if (widget.accessLevel == 'manage')
                        Center(
                          child: ElevatedButton(
                            onPressed: () => _showSuspendDialog(context),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isSuspended
                                  ? const Color(0xFF10B981)  // Green for recover
                                  : const Color(0xFFF59E0B),  // Orange/Yellow for suspend
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 48,
                                vertical: 16,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: Text(
                              isSuspended ? AppLocalizations.of(context)!.translate('recover') : AppLocalizations.of(context)!.translate('suspend'),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      if (widget.accessLevel == 'manage')
                        const SizedBox(height: 50),
                    ],
                  ),
                ),
                Positioned(
                  top: -140,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: GestureDetector(
                      onTap: _isEditing && !isSuspended && widget.accessLevel == 'manage'
                          ? () => _showImageIconEditDialog(context)
                          : null,
                      child: Stack(
                        children: [
                          Container(
                            width: 230,
                            height: 230,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isSuspended ? Colors.grey[200]! : Colors.white,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(isSuspended ? 0.05 : 0.15),
                                  blurRadius: 10,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Center(
                              child: _buildMedicationImage(isSuspended),
                            ),
                          ),
                          if (_isEditing && !isSuspended)
                            Positioned(
                              bottom: 15,
                              right: 15,
                              child: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.2),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.edit,
                                  color: Color(0xFF2E96B2),
                                  size: 26,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showCategoryEditDialog(BuildContext context, List<String> currentCategories, ValueChanged<List<String>> onChanged) {
    final List<String> defaultCategories = [
      "Supplement",
      "Diabetes",
      "Blood Pressure",
      "Cholesterol",
      "Pain Relief",
      "Antibiotic",
      "Allergy",
      "Mental Health",
      "Heart Condition",
      "Vitamins"
    ];

    List<String> selectedCategories = List.from(currentCategories);
    final customCategoryController = TextEditingController();
    final Set<String> allCategories = {...defaultCategories, ...currentCategories};

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                Icon(Icons.category_rounded, color: const Color(0xFF2E96B2)),
                const SizedBox(width: 12),
                Text(
                  AppLocalizations.of(context)!.translate('edit_categories'),
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            content: SizedBox(
               width: double.maxFinite,
               child: SingleChildScrollView(
                 child: Column(
                   mainAxisSize: MainAxisSize.min,
                   crossAxisAlignment: CrossAxisAlignment.start,
                   children: [
                     Wrap(
                       spacing: 8,
                       runSpacing: 8,
                       children: allCategories.map((category) {
                         final isSelected = selectedCategories.contains(category);
                         return FilterChip(
                           label: Text(category),
                           selected: isSelected,
                           onSelected: (bool selected) {
                              setDialogState(() {
                                if (selected) {
                                  selectedCategories.add(category);
                                } else {
                                  selectedCategories.remove(category);
                                }
                              });
                           },
                           selectedColor: const Color(0xFF2E96B2).withOpacity(0.2),
                           checkmarkColor: const Color(0xFF2E96B2),
                           labelStyle: TextStyle(
                             color: isSelected ? const Color(0xFF2E96B2) : Colors.black87,
                             fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                           ),
                         );
                       }).toList(),
                     ),
                     const SizedBox(height: 16),
                     TextField(
                       controller: customCategoryController,
                       decoration: InputDecoration(
                         labelText: AppLocalizations.of(context)!.translate('add_custom_category'),
                         suffixIcon: IconButton(
                           icon: const Icon(Icons.add),
                           onPressed: () {
                             if (customCategoryController.text.isNotEmpty) {
                                setDialogState(() {
                                   final val = customCategoryController.text.trim();
                                   if (!allCategories.contains(val)) allCategories.add(val);
                                   if (!selectedCategories.contains(val)) selectedCategories.add(val);
                                   customCategoryController.clear();
                                });
                             }
                           },
                         ),
                       ),
                       onSubmitted: (value) {
                         if (value.isNotEmpty) {
                            setDialogState(() {
                               if (!allCategories.contains(value)) allCategories.add(value);
                               if (!selectedCategories.contains(value)) selectedCategories.add(value);
                               customCategoryController.clear();
                            });
                         }
                       },
                     ),
                   ],
                 ),
               ),
            ),
            actions: [
              _buildCancelButton(context),
              _buildConfirmButton(
                context,
                label: AppLocalizations.of(context)!.translate('save'),
                onPressed: () async {
                  onChanged(selectedCategories); 
                    try {
                      if (!_isEditing) {
                        await _updateMedicationInFirebase();
                      }
                      final successMsg = AppLocalizations.of(context)!.translate('categories_updated_success');
                      Navigator.pop(context);
                      _showSuccessSnackbar(successMsg);
                    } catch (e) {
                      _showErrorSnackbar("Error updating categories: $e");
                    }
                  },
              ),
            ],
          );
        },
      ),
    );
  }

  void _showNameEditDialog(BuildContext context) {
    final nameController = TextEditingController(text: _medication.name);
    String? nameError;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(Icons.medication_rounded, color: const Color(0xFF2E96B2)),
              const SizedBox(width: 12),
              Text(AppLocalizations.of(context)!.translate('edit_name'), style: TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          content: TextField(
            controller: nameController,
            autofocus: true,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context)!.translate('name_label'),
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              errorText: nameError,
            ),
            style: const TextStyle(fontSize: 16),
            onChanged: (val) {
              setDialogState(() {
                if (val.trim().isEmpty) {
                  nameError = AppLocalizations.of(context)!.translate('field_required') ?? 'Required';
                } else {
                  nameError = null;
                }
              });
            },
          ),
          actions: [
            _buildCancelButton(context),
            _buildConfirmButton(
              context,
              label: AppLocalizations.of(context)!.translate('save'),
              onPressed: nameController.text.trim().isNotEmpty 
                  ? () async {
                      setState(() {
                        _medication.name = nameController.text.trim();
                      });
                      try {
                        if (!_isEditing) {
                          await _updateMedicationInFirebase();
                        }
                        final successMsg = "${AppLocalizations.of(context)!.translate('name_updated_msg')} ${nameController.text}";
                        Navigator.pop(context);
                        _showSuccessSnackbar(successMsg);
                      } catch (e) {
                        _showErrorSnackbar("${AppLocalizations.of(context)!.translate('error_saving_medication')} $e");
                      }
                    } 
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Future<bool> _showHighDosageWarning(double quantity, String unit) async {
    return await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.warning_amber_rounded,
                color: Colors.orange,
                size: 40,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              AppLocalizations.of(context)!.translate('high_dosage_warning'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                height: 1.2,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              AppLocalizations.of(context)!.translate('error_unusually_high_dosage')
                  .replaceAll('{value}', _formatValue(quantity))
                  .replaceAll('{unit}', _getLocalizedUnit(unit)),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey[700],
                height: 1.4,
              ),
            ),
          ],
        ),
        actionsAlignment: MainAxisAlignment.spaceEvenly,
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(context, false),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              side: BorderSide(color: Colors.grey.shade300),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(
              AppLocalizations.of(context)!.translate('cancel'),
              style: TextStyle(color: Colors.grey[700], fontSize: 16),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(
              AppLocalizations.of(context)!.translate('yes_continue'),
              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    ) ?? false;
  }

  void _showDosageEditDialog(BuildContext context) {
    final dosageQuantityController = TextEditingController(
      text: _medication.dosageQuantity == _medication.dosageQuantity.toInt()
          ? _medication.dosageQuantity.toInt().toString()
          : _medication.dosageQuantity.toStringAsFixed(2),
    );
    String? dosageQuantityError;

    // Get current unit, normalized to dropdown options
    String currentUnit = _medication.dosageUnit;
    final filteredUnits = _getFilteredUnits();
    if (!filteredUnits.contains(currentUnit)) {
      currentUnit = filteredUnits.first;
    }

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          void validateQuantity() {
            if (dosageQuantityController.text.isEmpty) {
              dosageQuantityError = null;
              return;
            }

            if (!_isValidDosageQuantity(dosageQuantityController.text, currentUnit)) {
              final unitLower = currentUnit.toLowerCase();
              final isCountable = unitLower.contains('tablet') ||
                  unitLower.contains('capsule') ||
                  unitLower.contains('pill') ||
                  unitLower.contains('patch') ||
                  unitLower.contains('suppository') ||
                  unitLower.contains('sachet') ||
                  unitLower.contains('piece');

              if (isCountable) {
                dosageQuantityError = AppLocalizations.of(context)!.translate('error_positive_whole_number');
              } else {
                dosageQuantityError = AppLocalizations.of(context)!.translate('error_positive_number');
              }
            } else {
              // Logical validation based on unit
              double maxLimit = 10.0;
              final val = double.tryParse(dosageQuantityController.text) ?? 0;
              final unit = currentUnit.toLowerCase();

              if (unit.contains('tablet') || unit.contains('capsule') ||
                  unit.contains('pill') || unit.contains('patch') ||
                  unit.contains('suppository') || unit.contains('sachet')) {
                maxLimit = 5.0;
              } else if (unit == 'mg' || unit == 'units' || unit == 'iu') {
                maxLimit = 2000.0;
              } else if (unit == 'ml') {
                maxLimit = 100.0;
              } else if (unit == 'g') {
                maxLimit = 50.0;
              } else if (unit.contains('drop')) {
                maxLimit = 30.0;
              } else if (unit.contains('puff') || unit.contains('spray') || unit.contains('inhalation')) {
                maxLimit = 10.0;
              } else if (unit == 'tsp') {
                maxLimit = 10.0;
              } else if (unit == 'tbsp') {
                maxLimit = 5.0;
              }

              if (val > maxLimit) {
                // Allow it here, but we will check it on Save
                dosageQuantityError = null;
              } else {
                dosageQuantityError = null;
              }
            }
          }

          // Initial validation
          validateQuantity();

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                Icon(Icons.water_drop_outlined, color: const Color(0xFF2E96B2)),
                const SizedBox(width: 12),
                Text(AppLocalizations.of(context)!.translate('edit_dosage'), style: TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Dosage Quantity
                TextField(
                  controller: dosageQuantityController,
                  keyboardType: currentUnit.toLowerCase().contains('tablet') ||
                      currentUnit.toLowerCase().contains('capsule') ||
                      currentUnit.toLowerCase().contains('pill') ||
                      currentUnit.toLowerCase().contains('patch') ||
                      currentUnit.toLowerCase().contains('suppository') ||
                      currentUnit.toLowerCase().contains('piece')
                      ? TextInputType.number
                      : TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: currentUnit.toLowerCase().contains('tablet') ||
                      currentUnit.toLowerCase().contains('capsule') ||
                      currentUnit.toLowerCase().contains('pill') ||
                      currentUnit.toLowerCase().contains('patch') ||
                      currentUnit.toLowerCase().contains('suppository') ||
                      currentUnit.toLowerCase().contains('piece')
                      ? [FilteringTextInputFormatter.digitsOnly]
                      : [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                  decoration: InputDecoration(
                    labelText: "${AppLocalizations.of(context)!.translate('dosage_quantity')} *",
                    errorText: dosageQuantityError,
                    errorMaxLines: 3,
                    helperText: ' ',
                    helperStyle: const TextStyle(fontSize: 11),
                    errorStyle: const TextStyle(fontSize: 11, height: 1.2),
                    hintText: currentUnit.toLowerCase().contains('tablet') ||
                        currentUnit.toLowerCase().contains('capsule') ||
                        currentUnit.toLowerCase().contains('pill')
                        ? "e.g., 1, 2, 3"
                        : "e.g., 1.5, 2.0, 3.5",
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    suffixIcon: dosageQuantityController.text.isNotEmpty
                        ? IconButton(
                      icon: const Icon(Icons.clear, size: 20),
                      onPressed: () {
                        setDialogState(() {
                          dosageQuantityController.clear();
                          dosageQuantityError = null;
                        });
                      },
                    )
                        : null,
                  ),
                  onChanged: (value) {
                    setDialogState(() {
                      validateQuantity();
                    });
                  },
                ),
                const SizedBox(height: 16),

                // Dosage Unit Dropdown
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: currentUnit,
                      isExpanded: true,
                      items: filteredUnits
                          .map((unit) => DropdownMenuItem(
                        value: unit,
                        child: Text(
                          _getLocalizedUnit(unit),
                          style: const TextStyle(fontSize: 16),
                        ),
                      ))
                          .toList(),
                      onChanged: (newValue) {
                        if (newValue != null) {
                          setDialogState(() {
                            currentUnit = newValue;
                            validateQuantity(); // Re-validate with new unit
                          });
                        }
                      },
                      icon: const Icon(Icons.arrow_drop_down),
                      iconSize: 24,
                      elevation: 16,
                      style: const TextStyle(color: Colors.black87),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              _buildCancelButton(context),
              _buildConfirmButton(
                context,
                label: AppLocalizations.of(context)!.translate('save'),
                onPressed: dosageQuantityError == null &&
                    dosageQuantityController.text.isNotEmpty
                    ? () async {
                  final val = double.tryParse(dosageQuantityController.text) ?? 0;
                  
                  // Limit Validation
                  double maxLimit = 10.0;
                  final unit = currentUnit.toLowerCase();
                  if (unit.contains('tablet') || unit.contains('capsule') ||
                      unit.contains('pill') || unit.contains('patch') ||
                      unit.contains('suppository') || unit.contains('sachet')) {
                    maxLimit = 5.0;
                  } else if (unit == 'mg' || unit == 'units' || unit == 'iu') {
                    maxLimit = 2000.0;
                  } else if (unit == 'ml') {
                    maxLimit = 100.0;
                  } else if (unit == 'g') {
                    maxLimit = 50.0;
                  } else if (unit.contains('drop')) {
                    maxLimit = 30.0;
                  } else if (unit.contains('puff') || unit.contains('spray') || unit.contains('inhalation')) {
                    maxLimit = 10.0;
                  } else if (unit == 'tsp') {
                    maxLimit = 10.0;
                  } else if (unit == 'tbsp') {
                    maxLimit = 5.0;
                  }

                  if (val > maxLimit) {
                     bool confirmed = await _showHighDosageWarning(val, currentUnit);
                     if (!confirmed) return;
                  }

                  // Proceed with save
                  final unitLower = currentUnit.toLowerCase();
                  final isCountable = unitLower.contains('tablet') ||
                      unitLower.contains('capsule') ||
                      unitLower.contains('pill') ||
                      unitLower.contains('patch') ||
                      unitLower.contains('suppository') ||
                      unitLower.contains('piece');

                  setState(() {
                    if (isCountable) {
                      _medication.dosageQuantity = int.parse(dosageQuantityController.text).toDouble();
                    } else {
                      _medication.dosageQuantity = val;
                    }
                    _medication.dosageUnit = currentUnit;
                  });

                  try {
                    if (!_isEditing) {
                      await _updateMedicationInFirebase();
                    }
                    final successMsg = AppLocalizations.of(context)!.translate('dosage_updated_msg')
                        .replaceAll('{dosage}', dosageQuantityController.text)
                        .replaceAll('{unit}', _getLocalizedUnit(currentUnit));
                    if (mounted) {
                      Navigator.pop(context);
                      _showSuccessSnackbar(successMsg);
                    }
                  } catch (e) {
                    if (mounted) _showErrorSnackbar("Error updating dosage: $e");
                  }
                }
                    : null,
              ),
            ],
          );
        },
      ),
    );
  }

  void _showFrequencyEditDialog(BuildContext context) {
    // Normalize current frequency
    String currentFrequency = _normalizeFrequency(_medication.frequency);
    if (!frequencyOptions.contains(currentFrequency)) {
      currentFrequency = frequencyOptions.first;
    }

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                Icon(Icons.access_time_rounded, color: const Color(0xFF2E96B2)),
                const SizedBox(width: 12),
                Text(AppLocalizations.of(context)!.translate('edit_frequency'), style: TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
            content: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: currentFrequency,
                  isExpanded: true,
                  items: frequencyOptions
                      .map((frequency) => DropdownMenuItem(
                    value: frequency,
                    child: Text(
                      _getLocalizedDisplayValue(frequency),
                      style: const TextStyle(fontSize: 16),
                    ),
                  ))
                      .toList(),
                  onChanged: (newValue) {
                    if (newValue != null) {
                      setDialogState(() {
                        currentFrequency = newValue;
                      });
                    }
                  },
                  icon: const Icon(Icons.arrow_drop_down),
                  iconSize: 24,
                  elevation: 16,
                  style: const TextStyle(color: Colors.black87),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            actions: [
              _buildCancelButton(context),
              _buildConfirmButton(
                context,
                label: AppLocalizations.of(context)!.translate('save'),
                onPressed: () async {
                  setState(() {
                    _medication.frequency = currentFrequency;
                  });
                  try {
                    if (!_isEditing) {
                      await _updateMedicationInFirebase();
                    }
                    final successMsg = AppLocalizations.of(context)!.translate('frequency_updated_msg')
                        .replaceAll('{frequency}', _getLocalizedDisplayValue(currentFrequency));
                    Navigator.pop(context);
                    _showSuccessSnackbar(successMsg);
                  } catch (e) {
                    _showErrorSnackbar("Error updating frequency: $e");
                  }
                },
              ),
            ],
          );
        },
      ),
    );
  }

  void _showMealTimingEditDialog(BuildContext context) {
    // Get current meal timing
    String currentMealTiming = _medication.mealTiming ?? mealTimingOptions[1]; // Default to "After meal"
    if (!mealTimingOptions.contains(currentMealTiming)) {
      currentMealTiming = mealTimingOptions[1]; // Default to "After meal"
    }

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                Icon(Icons.restaurant_rounded, color: const Color(0xFF2E96B2)),
                const SizedBox(width: 12),
                Text(
                  AppLocalizations.of(context)!.translate('edit_meal_timing'),
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            content: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: currentMealTiming,
                  isExpanded: true,
                  items: mealTimingOptions
                      .map((timing) => DropdownMenuItem(
                    value: timing,
                    child: Text(
                      _getLocalizedDisplayValue(timing),
                      style: const TextStyle(fontSize: 16),
                    ),
                  ))
                      .toList(),
                  onChanged: (newValue) {
                    if (newValue != null) {
                      setDialogState(() {
                        currentMealTiming = newValue;
                      });
                    }
                  },
                  icon: const Icon(Icons.arrow_drop_down),
                  iconSize: 24,
                  elevation: 16,
                  style: const TextStyle(color: Colors.black87),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            actions: [
              _buildCancelButton(context),
              _buildConfirmButton(
                context,
                label: AppLocalizations.of(context)!.translate('save'),
                onPressed: () async {
                  setState(() {
                    _medication.mealTiming = currentMealTiming;
                  });
                  try {
                    if (!_isEditing) {
                      await _updateMedicationInFirebase();
                    }
                    final successMsg = AppLocalizations.of(context)!.translate('meal_timing_updated_msg')
                        .replaceAll('{timing}', _getLocalizedDisplayValue(currentMealTiming));
                    Navigator.pop(context);
                    _showSuccessSnackbar(successMsg);
                  } catch (e) {
                    _showErrorSnackbar("Error updating meal timing: $e");
                  }
                },
              ),
            ],
          );
        },
      ),
    );
  }

  void _showRefillEditDialog(BuildContext context) {
    final refillController = TextEditingController(
      text: _medication.refillThreshold % 1 == 0
          ? _medication.refillThreshold.toInt().toString()
          : _medication.refillThreshold.toString(),
    );

    // Calculator Controllers
    final containerSizeCtrl = TextEditingController(
      text: _medication.packageSize != null && _medication.packageSize! > 0
          ? (_medication.packageSize! % 1 == 0 ? _medication.packageSize!.toInt().toString() : _medication.packageSize!.toString())
          : "",
    );
    final containerCountCtrl = TextEditingController();

    bool showCalculator = false;
    String? refillError;
    String? sizeError;
    String? qtyError;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          void updateFromCalculator() {
            final size = double.tryParse(containerSizeCtrl.text);
            final count = double.tryParse(containerCountCtrl.text);
            if (size != null && count != null && size > 0) {
              final total = size * count;
              refillController.text = _formatValue(total);
              setDialogState(() {
                if ((_medication.dosageUnit.toLowerCase().contains('tablet') ||
                        _medication.dosageUnit.toLowerCase().contains('capsule') ||
                        _medication.dosageUnit.toLowerCase().contains('pill') ||
                        _medication.dosageUnit.toLowerCase().contains('patch') ||
                        _medication.dosageUnit.toLowerCase().contains('suppository') ||
                        _medication.dosageUnit.toLowerCase().contains('piece')) &&
                    _formatValue(total).contains('.')) {
                  refillError = AppLocalizations.of(context)!.translate('whole_numbers_only');
                } else {
                  refillError = null;
                }
              });
            } else {
                setDialogState(() {
                  if (size != null && size <= 0) {
                    sizeError = AppLocalizations.of(context)!.translate('must_be_positive');
                  }
                });
            }
          }

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2E96B2).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.notifications_active_outlined,
                    color: Color(0xFF2E96B2),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context)!.translate('refill_threshold'),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Row(
                          children: [
                            _buildModeToggle(
                              title: _getLocalizedUnit(_medication.dosageUnit).length < 8
                                  ? _getLocalizedUnit(_medication.dosageUnit)
                                  : AppLocalizations.of(context)!.translate('unit'),
                              isSelected: !showCalculator,
                              onTap: () => setDialogState(() => showCalculator = false),
                            ),
                            _buildModeToggle(
                              title: _getContainerLabel(),
                              isSelected: showCalculator,
                              onTap: () => setDialogState(() => showCalculator = true),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  if (!showCalculator) ...[
                    Text(
                      AppLocalizations.of(context)!.translate('alert_stock'),
                      style: TextStyle(color: Colors.grey[600], fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: refillController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: "e.g., 10",
                        errorText: refillError,
                        helperText: ' ',
                        helperStyle: const TextStyle(fontSize: 12),
                        errorStyle: const TextStyle(fontSize: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFF2E96B2), width: 2),
                        ),
                      ),
                      onChanged: (value) {
                        setDialogState(() {
                          final val = double.tryParse(value);
                          if (val == null && value.isNotEmpty) {
                            refillError = AppLocalizations.of(context)!.translate('enter_valid_number');
                          } else if ((_medication.dosageUnit.toLowerCase().contains('tablet') ||
                                  _medication.dosageUnit.toLowerCase().contains('capsule') ||
                                  _medication.dosageUnit.toLowerCase().contains('pill') ||
                                  _medication.dosageUnit.toLowerCase().contains('patch') ||
                                  _medication.dosageUnit.toLowerCase().contains('suppository') ||
                                  _medication.dosageUnit.toLowerCase().contains('piece')) &&
                              value.contains('.')) {
                            refillError = AppLocalizations.of(context)!.translate('whole_numbers_only');
                          } else {
                            refillError = null;
                          }
                        });
                      },
                    ),
                  ] else ...[
                    // CALCULATOR MODE
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2E96B2).withOpacity(0.05),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFF2E96B2).withOpacity(0.2)),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  "${AppLocalizations.of(context)!.translate('size_per_pack')} (${_getLocalizedUnit(_medication.dosageUnit)})",
                                  style: TextStyle(fontSize: 12, color: Colors.grey[700], fontWeight: FontWeight.w500),
                                ),
                              ),
                              const SizedBox(width: 36), // Space for '×'
                              Expanded(
                                child: Text(
                                  AppLocalizations.of(context)!.translate('quantity_label'),
                                  style: TextStyle(fontSize: 12, color: Colors.grey[700], fontWeight: FontWeight.w500),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _buildCompactTextField(
                                  containerSizeCtrl, "e.g. 30", Icons.fullscreen,
                                  errorText: sizeError,
                                  enabled: _medication.packageSize == null || _medication.packageSize! <= 0,
                                  onChanged: (val) {
                                    setDialogState(() {
                                      final isInt = _isIntegerUnit();
                                      if (val.isEmpty) sizeError = AppLocalizations.of(context)!.translate('field_required');
                                      else if (double.tryParse(val) == null) sizeError = AppLocalizations.of(context)!.translate('enter_valid_number');
                                      else if (double.parse(val) <= 0) sizeError = AppLocalizations.of(context)!.translate('must_be_positive');
                                      else if (isInt && val.contains('.')) sizeError = AppLocalizations.of(context)!.translate('whole_numbers_only');
                                      else sizeError = null;
                                      updateFromCalculator();
                                    });
                                  },
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                                child: Text('×', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: const Color(0xFF2E96B2))),
                              ),
                              Expanded(
                                child: _buildCompactTextField(
                                  containerCountCtrl, "e.g. 1", Icons.numbers,
                                  isInteger: true,
                                  errorText: qtyError,
                                  onChanged: (val) {
                                    setDialogState(() {
                                      if (val.isEmpty) qtyError = AppLocalizations.of(context)!.translate('field_required');
                                      else if (int.tryParse(val) == null) qtyError = AppLocalizations.of(context)!.translate('whole_numbers_only');
                                      else qtyError = null;
                                      if (qtyError == null) updateFromCalculator();
                                    });
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFF2E96B2).withOpacity(0.3)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  "${AppLocalizations.of(context)!.translate('total')}: ",
                                  style: TextStyle(color: Colors.grey[700], fontWeight: FontWeight.w500),
                                ),
                                Text(
                                  "${refillController.text.isEmpty ? '0' : refillController.text} ${_getLocalizedUnit(_medication.dosageUnit)}",
                                  style: const TextStyle(color: Color(0xFF2E96B2), fontSize: 16, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(AppLocalizations.of(context)!.translate('cancel'), style: const TextStyle(color: Colors.grey)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2E96B2),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.grey[300],
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: (refillError == null && refillController.text.isNotEmpty && (showCalculator ? (sizeError == null && qtyError == null && containerCountCtrl.text.isNotEmpty) : true))
                    ? () async {
                        double newVal = double.parse(refillController.text);
                        setState(() {
                          _medication.refillThreshold = newVal;
                          if (containerSizeCtrl.text.isNotEmpty) {
                            _medication.packageSize = double.tryParse(containerSizeCtrl.text);
                          }
                        });
                        try {
                          final successMsg = AppLocalizations.of(context)!.translate('refill_threshold_updated_success');
                          Navigator.pop(context);
                          await _updateMedicationInFirebase();
                          _showSuccessSnackbar(successMsg);
                        } catch (e) {
                          print("Error saving refill threshold: $e");
                          // Don't pop twice if already popped, but here we only pop on success. 
                          // If it fails before pop, we show error in dialog or pop and show error.
                          // Existing code pops then updates. If update fails, context is already gone.
                          _showErrorSnackbar("Error updating refill threshold: $e");
                        }
                      }
                    : null,
                child: Text(AppLocalizations.of(context)!.translate('save')),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showDurationEditDialog(BuildContext context) {
    // Map existing duration
    final Map<String, dynamic> existingDuration = _medication.duration;
    final String type = existingDuration['type']?.toString() ?? 'ongoing';
    final dynamic value = existingDuration['value'];
    
    DateTime? startDate = _parseDateFromFirestore(existingDuration['startDate']);
    DateTime? endDate = _parseDateFromFirestore(existingDuration['endDate']);

    // Default start date to now if not set
    startDate ??= DateTime.now();
    
    // Construct initial selection
    String selectedDurationOption;
    if (type == 'ongoing') {
      selectedDurationOption = 'Ongoing';
    } else if (type == 'as prescribed') {
      selectedDurationOption = 'As prescribed';
    } else if (type == 'custom') {
       selectedDurationOption = 'Custom dates';
    } else {
       if (type == 'weeks' && value != null) selectedDurationOption = "$value weeks";
       else if (type == 'days' && value != null) selectedDurationOption = "$value days";
       else if (type == 'months' && value != null) selectedDurationOption = "$value months";
       else selectedDurationOption = 'Ongoing';
    }

    final List<String> durationOptions = [
      '3 days', '5 days', '1 week', '2 weeks', '3 weeks', 
      '4 weeks (1 month)', '2 months', '3 months', '6 months',
      'Ongoing', 'As prescribed', 'Custom dates'
    ];
    
    String currentSelection = durationOptions.contains(selectedDurationOption) 
        ? selectedDurationOption 
        : (type == 'custom' ? 'Custom dates' : 'Ongoing');

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(Icons.calendar_today_rounded, color: const Color(0xFF2E96B2)),
              const SizedBox(width: 12),
              Text(
                AppLocalizations.of(context)!.translate('edit_duration'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: currentSelection,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context)!.translate('duration_label'),
                  border: const OutlineInputBorder(),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                items: durationOptions.map((opt) {
                  String localizedOpt = opt;
                  // Localize all options
                  if (opt == '3 days') localizedOpt = AppLocalizations.of(context)!.translate('dur_3_days');
                  else if (opt == '5 days') localizedOpt = AppLocalizations.of(context)!.translate('dur_5_days');
                  else if (opt == '1 week') localizedOpt = AppLocalizations.of(context)!.translate('dur_1_week');
                  else if (opt == '2 weeks') localizedOpt = AppLocalizations.of(context)!.translate('dur_2_weeks');
                  else if (opt == '3 weeks') localizedOpt = AppLocalizations.of(context)!.translate('dur_3_weeks');
                  else if (opt == '4 weeks (1 month)') localizedOpt = AppLocalizations.of(context)!.translate('dur_4_weeks');
                  else if (opt == '2 months') localizedOpt = AppLocalizations.of(context)!.translate('dur_2_months');
                  else if (opt == '3 months') localizedOpt = AppLocalizations.of(context)!.translate('dur_3_months');
                  else if (opt == '6 months') localizedOpt = AppLocalizations.of(context)!.translate('dur_6_months');
                  else if (opt == 'Ongoing') localizedOpt = AppLocalizations.of(context)!.translate('dur_ongoing');
                  else if (opt == 'As prescribed') localizedOpt = AppLocalizations.of(context)!.translate('dur_as_prescribed');
                  else if (opt == 'Custom dates') localizedOpt = AppLocalizations.of(context)!.translate('custom_dates');
                  
                  return DropdownMenuItem(value: opt, child: Text(localizedOpt));
                }).toList(),
                onChanged: (val) {
                   if (val != null) {
                     setDialogState(() {
                       currentSelection = val;
                       if (val != 'Custom dates') {
                         endDate = null;
                       }
                     });
                   }
                },
              ),
              const SizedBox(height: 16),
              _buildDatePickerField(
                context: context,
                label: AppLocalizations.of(context)!.translate('start_date'),
                date: startDate,
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: startDate ?? DateTime.now(),
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) {
                    setDialogState(() => startDate = picked);
                  }
                }
              ),
              if (currentSelection == 'Custom dates') ...[
                const SizedBox(height: 12),
                _buildDatePickerField(
                  context: context,
                  label: AppLocalizations.of(context)!.translate('end_date'),
                  date: endDate,
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: endDate ?? (startDate ?? DateTime.now()),
                      firstDate: startDate ?? DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) {
                      setDialogState(() => endDate = picked);
                    }
                  }
                ),
              ],
            ],
          ),
          actions: [
            _buildCancelButton(context),
            _buildConfirmButton(
              context,
              label: AppLocalizations.of(context)!.translate('save'),
              onPressed: () {
                // Validation
                if (currentSelection == 'Custom dates' && endDate == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(AppLocalizations.of(context)!.translate('end_date_required')),
                      backgroundColor: Colors.red,
                    ),
                  );
                  return;
                }

                if (currentSelection == 'Custom dates' && endDate != null && endDate!.isBefore(startDate!)) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(AppLocalizations.of(context)!.translate('end_date_before_start')),
                      backgroundColor: Colors.red,
                    ),
                  );
                  return;
                }

                Map<String, dynamic> newDuration = {};
                
                // Ensure startDate is set
                final DateTime s = startDate ?? DateTime.now();

                if (currentSelection == 'Custom dates') {
                  newDuration = {
                    'type': 'custom',
                    'startDate': s,
                    'endDate': endDate,
                    'value': null
                  };
                } else if (currentSelection == 'Ongoing') {
                  newDuration = {'type': 'ongoing', 'startDate': s, 'endDate': null, 'value': null};
                } else if (currentSelection == 'As prescribed') {
                   newDuration = {'type': 'as prescribed', 'startDate': s, 'endDate': null, 'value': null};
                } else {
                   // Calculate end date based on duration
                   final parts = currentSelection.split(' ');
                   int val = 1;
                   String unit = 'days';
                   if (parts.length >= 2) {
                     val = int.tryParse(parts[0]) ?? 1;
                     // Normalize
                     if (currentSelection.contains('month')) unit = 'months';
                     else if (currentSelection.contains('week')) unit = 'weeks';
                     else if (currentSelection.contains('day')) unit = 'days';
                   }
                   
                   DateTime? e;
                   if (unit == 'days') e = s.add(Duration(days: val));
                   else if (unit == 'weeks') e = s.add(Duration(days: val * 7));
                   else if (unit == 'months') e = DateTime(s.year, s.month + val, s.day);

                   newDuration = {
                     'type': unit, 
                     'value': val,
                     'startDate': s,
                     'endDate': e
                   };
                }

                setState(() {
                  _medication.duration = newDuration;
                });

                // Save if not in edit mode
                (() async {
                  try {
                    if (!_isEditing) {
                      await _updateMedicationInFirebase();
                    }
                    Navigator.pop(context);
                    _showSuccessSnackbar(AppLocalizations.of(context)!.translate('duration_updated_success'));
                  } catch (e) {
                    _showErrorSnackbar("Error updating duration: $e");
                  }
                })();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDatePickerField({
    required BuildContext context,
    required String label,
    required DateTime? date,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Row(
          children: [
            Icon(Icons.calendar_today, color: const Color(0xFF2E96B2), size: 20),
            const SizedBox(width: 12),
            Text(
              date != null ? _formatDate(date) : label,
              style: TextStyle(
                fontSize: 16,
                color: date != null ? Colors.black87 : Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showDurationEditDialog_OLD(BuildContext context) {
    // Get current duration data
    final Map<String, dynamic> currentDuration = _medication.duration ?? {};
    final String currentType = currentDuration['type'] ?? 'weeks';
    final dynamic currentValue = currentDuration['value'] ?? 1;

    // Parse dates directly from stored data
    final DateTime? currentStartDate = _parseDateFromFirestore(currentDuration['startDate']);
    final DateTime? currentEndDate = _parseDateFromFirestore(currentDuration['endDate']);

    // Default to today if no start date
    DateTime selectedStartDate = currentStartDate ?? DateTime.now();
    DateTime? selectedEndDate = currentEndDate;

    final durationTypeController = TextEditingController(text: currentType);
    final durationValueController = TextEditingController(text: currentValue.toString());
    final startDateController = TextEditingController(text: _formatDate(selectedStartDate));
    final endDateController = TextEditingController(
        text: selectedEndDate != null ? _formatDate(selectedEndDate) : ""
    );

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateDialog) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                Icon(Icons.calendar_today_rounded, color: const Color(0xFF2E96B2)),
                const SizedBox(width: 12),
                Text(
                  AppLocalizations.of(context)!.translate('edit_duration'),
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Start Date Picker
                  GestureDetector(
                    onTap: () async {
                      final DateTime? pickedDate = await showDatePicker(
                        context: context,
                        initialDate: selectedStartDate,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (pickedDate != null) {
                        setStateDialog(() {
                          selectedStartDate = pickedDate;
                          startDateController.text = _formatDate(pickedDate);
                        });
                      }
                    },
                    child: AbsorbPointer(
                      child: TextField(
                        controller: startDateController,
                        decoration: InputDecoration(
                          labelText: "${AppLocalizations.of(context)!.translate('start_date')} *",
                          suffixIcon: const Icon(Icons.calendar_today),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Duration Type
                  DropdownButtonFormField<String>(
                    value: durationTypeController.text,
                    decoration: InputDecoration(
                      labelText: AppLocalizations.of(context)!.translate('duration_type'),
                      border: const OutlineInputBorder(),
                    ),
                    items: ['days', 'weeks', 'months', 'ongoing', 'as prescribed', 'custom']
                        .map((type) => DropdownMenuItem(
                      value: type,
                      child: Text(
                        type == 'ongoing' ? AppLocalizations.of(context)!.translate('dur_ongoing') :
                        type == 'as prescribed' ? AppLocalizations.of(context)!.translate('dur_as_prescribed') :
                        type == 'custom' ? AppLocalizations.of(context)!.translate('dur_custom_dates') :
                        type == 'days' ? AppLocalizations.of(context)!.translate('days_unit') :
                        type == 'weeks' ? AppLocalizations.of(context)!.translate('weeks_unit') :
                        type == 'months' ? AppLocalizations.of(context)!.translate('months_unit') :
                        type,
                      ),
                    ))
                        .toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setStateDialog(() {
                          durationTypeController.text = value;
                          if (value == 'custom') {
                            durationValueController.text = '';
                          }
                        });
                      }
                    },
                  ),

                  // Duration Value (only for days/weeks/months)
                  if (durationTypeController.text != 'ongoing' &&
                      durationTypeController.text != 'as prescribed' &&
                      durationTypeController.text != 'custom') ...[
                    const SizedBox(height: 16),
                    TextField(
                      controller: durationValueController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: AppLocalizations.of(context)!.translate('duration_value'),
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (value) {
                        final int? intValue = int.tryParse(value);
                        if (intValue != null && intValue > 0) {
                          final DateTime calculatedEndDate = _calculateEndDate(
                              selectedStartDate,
                              intValue,
                              durationTypeController.text
                          );
                          setStateDialog(() {
                            selectedEndDate = calculatedEndDate;
                            endDateController.text = _formatDate(calculatedEndDate);
                          });
                        }
                      },
                    ),
                  ],

                  // End Date Picker
                  const SizedBox(height: 16),
                  GestureDetector(
                    onTap: () async {
                      final DateTime? pickedDate = await showDatePicker(
                        context: context,
                        initialDate: selectedEndDate ?? selectedStartDate.add(const Duration(days: 7)),
                        firstDate: selectedStartDate,
                        lastDate: DateTime(2100),
                      );
                      if (pickedDate != null) {
                        setStateDialog(() {
                          selectedEndDate = pickedDate;
                          endDateController.text = _formatDate(pickedDate);

                          // If custom dates, calculate duration
                          if (durationTypeController.text == 'custom') {
                            final days = selectedEndDate!.difference(selectedStartDate).inDays;
                            if (days > 0) {
                              durationValueController.text = days.toString();
                            }
                          }
                        });
                      }
                    },
                    child: AbsorbPointer(
                      child: TextField(
                        controller: endDateController,
                        decoration: InputDecoration(
                          labelText: "${AppLocalizations.of(context)!.translate('end_date')} *",
                          suffixIcon: const Icon(Icons.calendar_today),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Duration Preview
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2E96B2).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Duration:",
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF2E96B2),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _getDurationPreview(
                            selectedStartDate,
                            selectedEndDate,
                            durationTypeController.text,
                            durationValueController.text,
                          ),
                          style: const TextStyle(
                            fontSize: 14,
                            color: Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              _buildCancelButton(context),
              _buildConfirmButton(
                context,
                label: AppLocalizations.of(context)!.translate('save'),
                onPressed: () async {
                  if (selectedStartDate == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("Please select a start date"),
                        backgroundColor: Colors.red,
                      ),
                    );
                    return;
                  }

                  final String type = durationTypeController.text;
                  final int? value = (type == 'ongoing' || type == 'as prescribed' || type == 'custom')
                      ? null
                      : int.tryParse(durationValueController.text);

                  if ((type == 'days' || type == 'weeks' || type == 'months') && (value == null || value <= 0)) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("Please enter a valid duration value"),
                        backgroundColor: Colors.red,
                      ),
                    );
                    return;
                  }

                  if (selectedEndDate == null || selectedEndDate!.isBefore(selectedStartDate)) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("Please select a valid end date"),
                        backgroundColor: Colors.red,
                      ),
                    );
                    return;
                  }

                  final Map<String, dynamic> newDuration = {
                    'startDate': selectedStartDate,
                    'endDate': selectedEndDate,
                    'type': type,
                  };

                  if (value != null) {
                    newDuration['value'] = value;
                  }

                  setState(() {
                    _medication.duration = newDuration;
                  });

                  try {
                    if (!_isEditing) {
                      await _updateMedicationInFirebase();
                    }
                    Navigator.pop(context);
                    _showSuccessSnackbar(AppLocalizations.of(context)!.translate('duration_updated_success'));
                  } catch (e) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text("Error updating duration: $e"),
                        backgroundColor: Colors.red,
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                },
              ),
            ],
          );
        },
      ),
    );
  }

  // Helper to calculate end date
  DateTime _calculateEndDate(DateTime startDate, int value, String type) {
    switch (type) {
      case 'days':
        return startDate.add(Duration(days: value));
      case 'weeks':
        return startDate.add(Duration(days: value * 7));
      case 'months':
        return DateTime(startDate.year, startDate.month + value, startDate.day);
      default:
        return startDate;
    }
  }

  // Helper to get duration preview text
  String _getDurationPreview(DateTime startDate, DateTime? endDate, String type, String value) {
    if (type == 'ongoing') {
      return "${AppLocalizations.of(context)!.translate('dur_ongoing')} (${AppLocalizations.of(context)!.translate('from_date')} ${_formatDate(startDate)})";
    }

    if (type == 'as prescribed') {
      return "${AppLocalizations.of(context)!.translate('dur_as_prescribed')} (${AppLocalizations.of(context)!.translate('from_date')} ${_formatDate(startDate)})";
    }

    if (type == 'custom') {
      if (endDate != null) {
        final days = endDate.difference(startDate).inDays;
        if (days < 7) {
          final unit = days == 1 ? AppLocalizations.of(context)!.translate('day_unit') : AppLocalizations.of(context)!.translate('days_unit');
          return "$days $unit (${_formatDate(startDate)} - ${_formatDate(endDate)})";
        } else if (days < 30) {
          final weeks = (days / 7).round();
          final unit = weeks == 1 ? AppLocalizations.of(context)!.translate('week_unit') : AppLocalizations.of(context)!.translate('weeks_unit');
          return "$weeks $unit (${_formatDate(startDate)} - ${_formatDate(endDate)})";
        } else {
          final months = (days / 30).round();
          final unit = months == 1 ? AppLocalizations.of(context)!.translate('month_unit') : AppLocalizations.of(context)!.translate('months_unit');
          return "$months $unit (${_formatDate(startDate)} - ${_formatDate(endDate)})";
        }
      }
      return AppLocalizations.of(context)!.translate('dur_custom_dates');
    }

    if (value.isEmpty) {
      return ""; // Or some localized prompt to enter value
    }

    final int? intValue = int.tryParse(value);
    if (intValue == null || intValue <= 0) {
      return "";
    }

    String formattedType = type;
    if (type == 'days') {
      formattedType = intValue == 1 ? AppLocalizations.of(context)!.translate('day_unit') : AppLocalizations.of(context)!.translate('days_unit');
    } else if (type == 'weeks') {
      formattedType = intValue == 1 ? AppLocalizations.of(context)!.translate('week_unit') : AppLocalizations.of(context)!.translate('weeks_unit');
    } else if (type == 'months') {
      formattedType = intValue == 1 ? AppLocalizations.of(context)!.translate('month_unit') : AppLocalizations.of(context)!.translate('months_unit');
    }

    if (endDate != null) {
      return "$intValue $formattedType (${_formatDate(startDate)} - ${_formatDate(endDate)})";
    } else {
      final calculatedEndDate = _calculateEndDate(startDate, intValue, type);
      return "$intValue $formattedType (${_formatDate(startDate)} - ${_formatDate(calculatedEndDate)})";
    }
  }

  void _showDescriptionEditDialog(BuildContext context) {
    final descriptionController = TextEditingController(
      text: _medication.description ?? '',
    );

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.description, color: Color(0xFF2E96B2)),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                AppLocalizations.of(context)!.translate('edit_description'),
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: TextField(
          controller: descriptionController,
          maxLines: 1,
          decoration: InputDecoration(labelText: AppLocalizations.of(context)!.translate('description_section')),
        ),
        actions: [
          _buildCancelButton(context),
          _buildConfirmButton(
            context,
            label: AppLocalizations.of(context)!.translate('save'),
            onPressed: () async {
              setState(() {
                _medication.description = descriptionController.text.isEmpty
                    ? null
                    : descriptionController.text;
              });
              try {
                if (!_isEditing) {
                  await _updateMedicationInFirebase();
                }
                final successMsg = AppLocalizations.of(context)!.translate('description_updated_success');
                Navigator.pop(context);
                _showSuccessSnackbar(successMsg);
              } catch (e) {
                _showErrorSnackbar("Error updating description: $e");
              }
            },
          ),
        ],
      ),
    );
  }

  void _showSimpleStockEditDialog(BuildContext context) {
    final stockController = TextEditingController(
      text: _medication.stock % 1 == 0 
          ? _medication.stock.toInt().toString() 
          : _medication.stock.toString(),
    );
    
    // Calculator Controllers
    final containerSizeCtrl = TextEditingController(
      text: _medication.packageSize != null && _medication.packageSize! > 0 
          ? (_medication.packageSize! % 1 == 0 ? _medication.packageSize!.toInt().toString() : _medication.packageSize!.toString())
          : "",
    );
    final containerCountCtrl = TextEditingController();
    
    final bool canEditPackageSize = _medication.packageSize == null || _medication.packageSize! <= 0;
    bool showCalculator = false;
    String? stockError;
    String? sizeError;
    String? qtyError;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          void updateFromCalculator() {
            final size = double.tryParse(containerSizeCtrl.text);
            final count = double.tryParse(containerCountCtrl.text);
            if (size != null && count != null && size > 0) {
              final total = size * count;
              stockController.text = _formatValue(total);
              setDialogState(() {
                if ((_medication.dosageUnit.toLowerCase().contains('tablet') ||
                        _medication.dosageUnit.toLowerCase().contains('capsule') ||
                        _medication.dosageUnit.toLowerCase().contains('pill') ||
                        _medication.dosageUnit.toLowerCase().contains('patch') ||
                        _medication.dosageUnit.toLowerCase().contains('suppository') ||
                        _medication.dosageUnit.toLowerCase().contains('piece')) &&
                    _formatValue(total).contains('.')) {
                  stockError = AppLocalizations.of(context)!.translate('whole_numbers_only');
                } else {
                  stockError = null;
                }
              });
            } else {
              setDialogState(() {
                if (size != null && size <= 0) {
                  sizeError = AppLocalizations.of(context)!.translate('must_be_positive');
                }
              });
            }
          }

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2E96B2).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.inventory_2_outlined,
                    color: Color(0xFF2E96B2),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context)!.translate('edit_stock_level'), 
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                   Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Row(
                          children: [
                            _buildModeToggle(
                              title: _getLocalizedUnit(_medication.dosageUnit).length < 8 
                                  ? _getLocalizedUnit(_medication.dosageUnit) 
                                  : AppLocalizations.of(context)!.translate('unit'),
                              isSelected: !showCalculator,
                              onTap: () => setDialogState(() => showCalculator = false),
                            ),
                            _buildModeToggle(
                              title: _getContainerLabel(),
                              isSelected: showCalculator,
                              onTap: () => setDialogState(() => showCalculator = true),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  if (!showCalculator) ...[
                    Text(
                      AppLocalizations.of(context)!.translate('set_total_stock'),
                      style: TextStyle(color: Colors.grey[600], fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: stockController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: "e.g., 60",
                        errorText: stockError,
                        helperText: ' ',
                        helperStyle: const TextStyle(fontSize: 12),
                        errorStyle: const TextStyle(fontSize: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFF2E96B2), width: 2),
                        ),
                      ),
                      onChanged: (value) {
                        setDialogState(() {
                          final val = double.tryParse(value);
                          if (val == null && value.isNotEmpty) {
                            stockError = AppLocalizations.of(context)!.translate('enter_valid_number');
                          } else if ((_medication.dosageUnit.toLowerCase().contains('tablet') ||
                                  _medication.dosageUnit.toLowerCase().contains('capsule') ||
                                  _medication.dosageUnit.toLowerCase().contains('pill') ||
                                  _medication.dosageUnit.toLowerCase().contains('patch') ||
                                  _medication.dosageUnit.toLowerCase().contains('suppository') ||
                                  _medication.dosageUnit.toLowerCase().contains('piece')) &&
                              value.contains('.')) {
                            stockError = AppLocalizations.of(context)!.translate('whole_numbers_only');
                          } else {
                            stockError = null;
                          }
                        });
                      },
                    ),
                  ] else ...[
                    // CALCULATOR MODE
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2E96B2).withOpacity(0.05),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFF2E96B2).withOpacity(0.2)),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  "${AppLocalizations.of(context)!.translate('size_per_pack')} (${_getLocalizedUnit(_medication.dosageUnit)})",
                                  style: TextStyle(fontSize: 12, color: Colors.grey[700], fontWeight: FontWeight.w500),
                                ),
                              ),
                              const SizedBox(width: 36), // Space for '×'
                              Expanded(
                                child: Text(
                                  AppLocalizations.of(context)!.translate('quantity_label'),
                                  style: TextStyle(fontSize: 12, color: Colors.grey[700], fontWeight: FontWeight.w500),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _buildCompactTextField(
                                  containerSizeCtrl, "e.g. 30", Icons.fullscreen,
                                  enabled: _medication.packageSize == null || _medication.packageSize! <= 0,
                                  errorText: sizeError,
                                  onChanged: (val) {
                                    setDialogState(() {
                                      final isInt = _isIntegerUnit();
                                      if (val.isEmpty) sizeError = AppLocalizations.of(context)!.translate('field_required');
                                      else if (double.tryParse(val) == null) sizeError = AppLocalizations.of(context)!.translate('enter_valid_number');
                                      else if (double.parse(val) <= 0) sizeError = AppLocalizations.of(context)!.translate('must_be_positive');
                                      else if (isInt && val.contains('.')) sizeError = AppLocalizations.of(context)!.translate('whole_numbers_only');
                                      else sizeError = null;
                                      updateFromCalculator();
                                    });
                                  },
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                                child: Text('×', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: const Color(0xFF2E96B2))),
                              ),
                              Expanded(
                                child: _buildCompactTextField(
                                  containerCountCtrl, "e.g. 2", Icons.numbers,
                                  isInteger: true,
                                  errorText: qtyError,
                                  onChanged: (val) {
                                    setDialogState(() {
                                      if (val.isEmpty) qtyError = AppLocalizations.of(context)!.translate('field_required');
                                      else if (int.tryParse(val) == null) qtyError = AppLocalizations.of(context)!.translate('whole_numbers_only');
                                      else qtyError = null;
                                      if (qtyError == null) updateFromCalculator();
                                    });
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFF2E96B2).withOpacity(0.3)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  "${AppLocalizations.of(context)!.translate('total')}: ",
                                  style: TextStyle(color: Colors.grey[700], fontWeight: FontWeight.w500),
                                ),
                                Text(
                                  "${stockController.text.isEmpty ? '0' : stockController.text} ${_getLocalizedUnit(_medication.dosageUnit)}",
                                  style: const TextStyle(color: Color(0xFF2E96B2), fontSize: 16, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(AppLocalizations.of(context)!.translate('cancel'), style: const TextStyle(color: Colors.grey)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2E96B2),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.grey[300],
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: (stockError == null && stockController.text.isNotEmpty && (showCalculator ? (sizeError == null && qtyError == null && containerCountCtrl.text.isNotEmpty) : true))
                    ? () async {
                        final newStock = double.parse(stockController.text);
                        if (containerSizeCtrl.text.isNotEmpty) {
                           _medication.packageSize = double.tryParse(containerSizeCtrl.text);
                        }
                        final successMsg = AppLocalizations.of(context)!.translate('stock_updated_msg')
                            .replaceAll('{stock}', newStock % 1 == 0 ? newStock.toInt().toString() : newStock.toString());
                        Navigator.pop(context);
                        await _updateStock(newStock, action: 'manual_edit', reason: 'Manual Adjustment', recordHistory: false);
                        _showSuccessSnackbar(successMsg);
                      }
                    : null,
                child: Text(AppLocalizations.of(context)!.translate('save')),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showUpdateStockDialog(BuildContext context) {
    final stockController = TextEditingController();
    
    // Calculator Controllers
    final containerSizeCtrl = TextEditingController(
      text: _medication.packageSize != null && _medication.packageSize! > 0 
          ? (_medication.packageSize! % 1 == 0 ? _medication.packageSize!.toInt().toString() : _medication.packageSize!.toString())
          : "",
    );
    final containerCountCtrl = TextEditingController();

// 0: Add/Refill, 1: Reduce
    int stockUpdateMode = 0;
    bool showCalculator = false;
    double previewStock = _medication.stock;
    String? stockError;
    String? sizeError;
    String? qtyError;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          void updatePreview() {
            final double inputVal = double.tryParse(stockController.text) ?? 0.0;
            
            if (stockUpdateMode == 0) {
              previewStock = _medication.stock + inputVal;
              if (stockError == AppLocalizations.of(context)!.translate('error_reduction_exceeds_stock')) {
                  stockError = null;
              }
            } else {
              previewStock = _medication.stock - inputVal;
              if (previewStock < 0) previewStock = 0.0;
              
              if (inputVal > _medication.stock) {
                 stockError = AppLocalizations.of(context)!.translate('error_reduction_exceeds_stock');
              } else if (stockError == AppLocalizations.of(context)!.translate('error_reduction_exceeds_stock')) {
                 stockError = null;
              }
            }
          }

          void updateFromCalculator() {
            final size = double.tryParse(containerSizeCtrl.text);
            final count = double.tryParse(containerCountCtrl.text);
            if (size != null && count != null && size > 0) {
              final total = size * count;
              stockController.text = _formatValue(total);
              setDialogState(() {
                if ((_medication.dosageUnit.toLowerCase().contains('tablet') ||
                        _medication.dosageUnit.toLowerCase().contains('capsule') ||
                        _medication.dosageUnit.toLowerCase().contains('pill') ||
                        _medication.dosageUnit.toLowerCase().contains('patch') ||
                        _medication.dosageUnit.toLowerCase().contains('suppository') ||
                        _medication.dosageUnit.toLowerCase().contains('piece')) &&
                    _formatValue(total).contains('.')) {
                  stockError = AppLocalizations.of(context)!.translate('whole_numbers_only');
                } else {
                  stockError = null;
                }
              });
            } else {
              setDialogState(() {
                if (size != null && size <= 0) {
                  sizeError = AppLocalizations.of(context)!.translate('must_be_positive');
                } else if (size == null) {
                  sizeError = AppLocalizations.of(context)!.translate('enter_valid_number');
                }
                stockController.text = "";
              });
            }
            updatePreview();
          }

          IconData titleIcon;
          Color accentColor;
          if (stockUpdateMode == 0) {
            titleIcon = Icons.add_shopping_cart_rounded;
            accentColor = const Color(0xFF2E96B2);
          } else {
            titleIcon = Icons.remove_shopping_cart_rounded;
            accentColor = Colors.orange[800]!;
          }

          final double? inputSize = double.tryParse(containerSizeCtrl.text);
          final double effectivePackageSize = (showCalculator && inputSize != null && inputSize > 0)
              ? inputSize
              : (_medication.packageSize ?? 0.0);

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: accentColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(titleIcon, color: accentColor),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context)!.translate('update_stock'),
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Toggle: Refill vs Reduce
                  Container(
                    margin: const EdgeInsets.only(bottom: 20),
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.grey[100],
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey[300]!),
                    ),
                    child: Row(
                      children: [
                        _buildModeButton(
                          title: AppLocalizations.of(context)!.translate('add_refill'),
                          icon: Icons.add,
                          isSelected: stockUpdateMode == 0,
                          onTap: () => setDialogState(() { stockUpdateMode = 0; updatePreview(); }),
                          selectedColor: const Color(0xFF2E96B2),
                        ),
                        _buildModeButton(
                          title: AppLocalizations.of(context)!.translate('reduce_remove'),
                          icon: Icons.remove,
                          isSelected: stockUpdateMode == 1,
                          onTap: () => setDialogState(() { stockUpdateMode = 1; updatePreview(); }),
                          selectedColor: Colors.orange[800]!,
                        ),
                      ],
                    ),
                  ),

                  // By Unit / By Pack Toggle
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Row(
                          children: [
                            _buildModeToggle(
                              title: _getLocalizedUnit(_medication.dosageUnit).length < 8 
                                  ? _getLocalizedUnit(_medication.dosageUnit) 
                                  : AppLocalizations.of(context)!.translate('unit'),
                              isSelected: !showCalculator,
                              onTap: () => setDialogState(() => showCalculator = false),
                            ),
                            _buildModeToggle(
                              title: _getContainerLabel(),
                              isSelected: showCalculator,
                              onTap: () => setDialogState(() => showCalculator = true),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  if (!showCalculator) ...[
                    Text(
                      stockUpdateMode == 0 
                        ? AppLocalizations.of(context)!.translate('quantity_added')
                        : AppLocalizations.of(context)!.translate('quantity_removed'),
                      style: TextStyle(color: Colors.grey[600], fontSize: 15, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: stockController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: "e.g., 20",
                        errorText: stockError,
                        helperText: ' ',
                        helperStyle: const TextStyle(fontSize: 12),
                        labelStyle: const TextStyle(fontSize: 16),
                        hintStyle: const TextStyle(fontSize: 16),
                        errorStyle: const TextStyle(fontSize: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: accentColor, width: 2),
                        ),
                      ),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      onChanged: (value) {
                        setDialogState(() {
                          final val = double.tryParse(value);
                          if (val == null && value.isNotEmpty) {
                            stockError = AppLocalizations.of(context)!.translate('enter_valid_number');
                          } else if (val != null && val <= 0) {
                            stockError = AppLocalizations.of(context)!.translate('must_be_positive');
                          } else if ((_medication.dosageUnit.toLowerCase().contains('tablet') ||
                                  _medication.dosageUnit.toLowerCase().contains('capsule') ||
                                  _medication.dosageUnit.toLowerCase().contains('pill') ||
                                  _medication.dosageUnit.toLowerCase().contains('patch') ||
                                  _medication.dosageUnit.toLowerCase().contains('suppository') ||
                                  _medication.dosageUnit.toLowerCase().contains('piece')) &&
                              value.contains('.')) {
                            stockError = AppLocalizations.of(context)!.translate('whole_numbers_only');
                          } else {
                            stockError = null;
                          }
                          updatePreview();
                        });
                      },
                    ),
                  ] else ...[
                    // CALCULATOR MODE
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: accentColor.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: accentColor.withOpacity(0.2)),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  "${AppLocalizations.of(context)!.translate('size_per_pack')} (${_getLocalizedUnit(_medication.dosageUnit)})",
                                  style: TextStyle(fontSize: 14, color: Colors.grey[700], fontWeight: FontWeight.w600),
                                ),
                              ),
                              const SizedBox(width: 40), // Space for '×'
                              Expanded(
                                child: Text(
                                  AppLocalizations.of(context)!.translate('quantity_label'),
                                  style: TextStyle(fontSize: 14, color: Colors.grey[700], fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _buildCompactTextField(
                                  containerSizeCtrl, "e.g. 30", Icons.fullscreen,
                                  enabled: _medication.packageSize == null || _medication.packageSize! <= 0,
                                  errorText: sizeError,
                                  onChanged: (val) {
                                    setDialogState(() {
                                      final isInt = _isIntegerUnit();
                                      if (val.isEmpty) sizeError = AppLocalizations.of(context)!.translate('field_required');
                                      else if (double.tryParse(val) == null) sizeError = AppLocalizations.of(context)!.translate('enter_valid_number');
                                      else if (double.parse(val) <= 0) sizeError = AppLocalizations.of(context)!.translate('must_be_positive');
                                      else if (isInt && val.contains('.')) sizeError = AppLocalizations.of(context)!.translate('whole_numbers_only');
                                      else sizeError = null;
                                      updateFromCalculator();
                                    });
                                  },
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                                child: Text('×', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: accentColor)),
                              ),
                              Expanded(
                                child: _buildCompactTextField(
                                  containerCountCtrl, "e.g. 1", Icons.numbers,
                                  isInteger: true,
                                  errorText: qtyError,
                                  onChanged: (val) {
                                    setDialogState(() {
                                      if (val.isEmpty) qtyError = AppLocalizations.of(context)!.translate('field_required');
                                      else if (int.tryParse(val) == null) qtyError = AppLocalizations.of(context)!.translate('whole_numbers_only');
                                      else if (int.parse(val) <= 0) qtyError = AppLocalizations.of(context)!.translate('must_be_positive');
                                      else qtyError = null;
                                      if (qtyError == null) updateFromCalculator();
                                    });
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: accentColor.withOpacity(0.3)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  "${AppLocalizations.of(context)!.translate('total')}: ",
                                  style: TextStyle(color: Colors.grey[700], fontWeight: FontWeight.w500),
                                ),
                                Text(
                                  "${stockController.text.isEmpty ? '0' : stockController.text} ${_getLocalizedUnit(_medication.dosageUnit)}",
                                  style: TextStyle(color: accentColor, fontSize: 18, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),


                  // Real-time Preview Card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: accentColor.withOpacity(0.15)),
                      boxShadow: [
                        BoxShadow(
                          color: accentColor.withOpacity(0.05),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            // Current Stock Column
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    AppLocalizations.of(context)!.translate('current_stock'),
                                    style: TextStyle(color: Colors.grey[500], fontSize: 14, fontWeight: FontWeight.w500),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    "${_formatValue(_medication.stock)} ${_getLocalizedUnit(_medication.dosageUnit)}",
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                                  ),
                                  if (effectivePackageSize > 0)
                                    Text(
                                      "≈ ${_formatValue(_medication.stock / effectivePackageSize)} ${AppLocalizations.of(context)!.translate('bottle')}${AppLocalizations.of(context)!.locale.languageCode == 'zh' ? '' : '(s)'}",
                                      style: TextStyle(color: Colors.grey[600], fontSize: 13),
                                    ),
                                ],
                              ),
                            ),
                            
                            Icon(Icons.arrow_forward_rounded, color: accentColor.withOpacity(0.3), size: 24),
                            
                            // New Total Column
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    AppLocalizations.of(context)!.translate('new_total_stock'),
                                    style: TextStyle(color: accentColor.withOpacity(0.8), fontSize: 14, fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 4),
                                    Text(
                                    "${_formatValue(previewStock)} ${_getLocalizedUnit(_medication.dosageUnit)}",
                                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 19, color: accentColor),
                                  ),
                                  if (effectivePackageSize > 0)
                                    Text(
                                      "≈ ${_formatValue(previewStock / effectivePackageSize)} ${AppLocalizations.of(context)!.translate('bottle')}${AppLocalizations.of(context)!.locale.languageCode == 'zh' ? '' : '(s)'}",
                                      style: TextStyle(color: accentColor.withOpacity(0.7), fontSize: 13),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        if (_medication.refillThreshold > 0) ...[
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: (previewStock <= _medication.refillThreshold ? Colors.orange : Colors.green).withOpacity(0.08),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  previewStock <= _medication.refillThreshold ? Icons.warning_amber_rounded : Icons.check_circle_outline,
                                  size: 18,
                                  color: previewStock <= _medication.refillThreshold ? Colors.orange[800] : Colors.green[700],
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        previewStock <= _medication.refillThreshold
                                            ? AppLocalizations.of(context)!.translate('stock_low_warning')
                                            : AppLocalizations.of(context)!.translate('stock_sufficient_message'),
                                        style: TextStyle(
                                          fontSize: 15,
                                          color: previewStock <= _medication.refillThreshold ? Colors.orange[900] : Colors.green[800],
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      Text(
                                        "${AppLocalizations.of(context)!.translate('threshold_label')}: ${_formatValue(_medication.refillThreshold)} ${_getLocalizedUnit(_medication.dosageUnit)}",
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: (previewStock <= _medication.refillThreshold ? Colors.orange[800] : Colors.green[700])!.withOpacity(0.8),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  AppLocalizations.of(context)!.translate('cancel'), 
                  style: const TextStyle(color: Colors.grey, fontSize: 16),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: accentColor,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.grey[300],
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: (stockError == null && stockController.text.isNotEmpty && (showCalculator ? (sizeError == null && qtyError == null && containerCountCtrl.text.isNotEmpty) : true))
                    ? () async {
                        setState(() {
                           if (containerSizeCtrl.text.isNotEmpty) {
                               _medication.packageSize = double.tryParse(containerSizeCtrl.text);
                           }
                        });
                        final successMsg = AppLocalizations.of(context)!.translate('stock_updated_msg')
                            .replaceAll('{stock}', _formatValue(previewStock));
                        Navigator.pop(context);
                        
                        String action = stockUpdateMode == 0 ? 'refill' : 'manual_edit';
                        String reason = stockUpdateMode == 0 ? 'Manual Refill' : 'Manual Reduction';
                        
                        await _updateStock(
                          previewStock, 
                          action: action, 
                          reason: reason,
                          recordHistory: true, // Detailed dialog always records history
                        );
                        _showSuccessSnackbar(successMsg);
                      }
                    : null,
                child: Text(
                  AppLocalizations.of(context)!.translate('save'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildModeButton({
    required String title,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
    required Color selectedColor,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
            boxShadow: isSelected
                ? [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4)]
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: isSelected ? selectedColor : Colors.grey[600]),
              const SizedBox(height: 2),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: isSelected ? selectedColor : Colors.grey[600],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPackageConfigDialog(BuildContext context) {
    final sizeController = TextEditingController(
      text: _medication.packageSize != null && _medication.packageSize! > 0
          ? _medication.packageSize.toString()
          : '',
    );
    String? errorText;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Text(AppLocalizations.of(context)!.translate('configure_package'), style: const TextStyle(fontWeight: FontWeight.bold)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocalizations.of(context)!.translate('package_size_desc')
                      .replaceAll('{unit}', _getLocalizedUnit(_medication.dosageUnit)),
                  style: TextStyle(color: Colors.grey[600], fontSize: 13),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: sizeController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context)!.translate('size_per_bottle_pack'),
                    hintText: "e.g., 100",
                    suffixText: _getLocalizedUnit(_medication.dosageUnit),
                    errorText: errorText,
                    helperText: ' ',
                    helperStyle: const TextStyle(fontSize: 12),
                    errorStyle: const TextStyle(fontSize: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onChanged: (val) {
                     setDialogState(() {
                        if (val.isNotEmpty && double.tryParse(val) == null) {
                          errorText = AppLocalizations.of(context)!.translate('enter_valid_number');
                        } else {
                          errorText = null;
                        }
                     });
                  },
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(AppLocalizations.of(context)!.translate('cancel'), style: const TextStyle(color: Colors.grey)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2E96B2),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () async {
                  final val = double.tryParse(sizeController.text);
                  setState(() {
                      // If empty or 0, clear it (?) or just set to 0. Copylogic:
                      if (sizeController.text.isEmpty) {
                         // _medication.packageSize = null; // Can't set null if copyWith accepts double?
                         // actually copyWith accepts nullable.
                         _medication = _medication.copyWith(packageSize: 0.0); // Reset or use null logic
                         // My copyWith implementation: packageSize: packageSize ?? this.packageSize.
                         // Wait, if I pass null to copyWith, it keeps existing value unless I use a specific object to mean "unset".
                         // Common Dart copyWith pattern issue.
                         // I added packageSize to copyWith.
                         // Let's check my copyWith implementation in medicationModel.dart.
                         // packageSize: packageSize ?? this.packageSize
                         // This means I CANNOT unset it using copyWith(packageSize: null).
                         // I have to modify copyWith or access field directly if it's mutable (it is mutable in this file context `_medication`).
                         // `_medication` is a local field in `MedicationDetailsPage`.
                         // But `Medication` fields are final?
                         // Let's check Medication model lines 5-33. They are NOT final.
                         _medication.packageSize = null;
                      } else {
                         _medication.packageSize = val;
                      }
                  });
                  await _updateMedicationInFirebase();
                  final successMsg = AppLocalizations.of(context)!.translate('stock_updated_msg');
                Navigator.pop(context);
                _showSuccessSnackbar(successMsg);
              },
                child: Text(AppLocalizations.of(context)!.translate('save')),
              ),
            ],
          );
        },
      ),
    );
  }


  void _showIconSelectionDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final currentIcon = _getIconFromCodePoint(_medication.icon);
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Text(AppLocalizations.of(context)!.translate('select_icon'), style: TextStyle(fontWeight: FontWeight.bold)),
            content: SizedBox(
              width: double.maxFinite,
              child: GridView.builder(
                shrinkWrap: true,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: 0.75,
                ),
                itemCount: availableIcons.length,
                itemBuilder: (context, index) {
                  final iconData = availableIcons[index];
                  final isSelected = currentIcon.codePoint == (iconData['icon'] as IconData).codePoint;

                  return GestureDetector(
                    onTap: () async {
                      final selectedIconData = iconData['icon'] as IconData;
                      final currentPath = _medication.imagePath;
                      final currentTemp = _tempImagePath;

                      setState(() {
                        _medication = _medication.copyWith(
                          icon: selectedIconData.codePoint,
                          // Clear image when icon is selected
                          imagePath: '',
                          previousImagePath: currentPath.isNotEmpty
                            ? currentPath
                            : (currentTemp != null && currentTemp.isNotEmpty ? currentTemp : _medication.previousImagePath),
                        );
                        _tempImagePath = null;
                      });
                      Navigator.pop(context);
                      if (!_isEditing) {
                        await _updateMedicationInFirebase();
                        _showSuccessSnackbar("Icon updated");
                      }
                    },
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? _getColorFromValue(_medication.color).withOpacity(0.2)
                                : Colors.grey.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSelected ? _getColorFromValue(_medication.color) : Colors.transparent,
                              width: 2,
                            ),
                          ),
                          child: Icon(
                            iconData['icon'] as IconData,
                            size: 24,
                            color: isSelected ? _getColorFromValue(_medication.color) : Colors.grey[700],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          iconData['label'],
                          style: TextStyle(
                            fontSize: 10,
                            color: isSelected ? _getColorFromValue(_medication.color) : Colors.grey[600],
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(AppLocalizations.of(context)!.translate('cancel')),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showColorSelectionDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Text(AppLocalizations.of(context)!.translate('select_color'), style: TextStyle(fontWeight: FontWeight.bold)),
            content: SizedBox(
              width: double.maxFinite,
              child: GridView.builder(
                shrinkWrap: true,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                ),
                itemCount: availableColors.length,
                itemBuilder: (context, index) {
                  final color = availableColors[index];
                  final isSelected = _medication.color == color.value;

                  return GestureDetector(
                    onTap: () async {
                      setState(() {
                        _medication = _medication.copyWith(color: color.value);
                      });
                      Navigator.pop(context);
                      if (!_isEditing) {
                        await _updateMedicationInFirebase();
                        _showSuccessSnackbar("Color updated");
                      }
                    },
                    child: Column(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: isSelected
                                ? Border.all(width: 3, color: Colors.black)
                                : null,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(AppLocalizations.of(context)!.translate('cancel')),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showSuspendDialog(BuildContext context) {
    final isSuspended = _medication.suspended;

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isSuspended
                      ? const Color(0xFF10B981).withOpacity(0.1)
                      : const Color(0xFFF59E0B).withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isSuspended
                      ? Icons.play_circle_outline_rounded
                      : Icons.pause_circle_outline_rounded,
                  size: 40,
                  color: isSuspended ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                isSuspended ? AppLocalizations.of(context)!.translate('recover_medication') : AppLocalizations.of(context)!.translate('suspend_medication'),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1A1A1A),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
          content: Text(
            isSuspended
                ? AppLocalizations.of(context)!.translate('recover_desc')
                : AppLocalizations.of(context)!.translate('suspend_desc'),
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey[600]),
          ),
          actions: [
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.grey,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(AppLocalizations.of(context)!.translate('cancel')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      _toggleSuspendStatus();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isSuspended
                          ? const Color(0xFF10B981)
                          : const Color(0xFFF59E0B),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(isSuspended ? AppLocalizations.of(context)!.translate('recover') : AppLocalizations.of(context)!.translate('suspend')),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  // Helper widgets
  Widget _buildModernBackButton(bool isSuspended) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => Navigator.pop(context),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.9),
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Center(
            child: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: isSuspended ? Colors.grey[600]! : const Color(0xFF1A1A1A),
              size: 28,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEditableField({
    required String value,
    required ValueChanged<String> onChanged,
    required bool isEditing,
    String? hintText,
    TextStyle? style,
    TextAlign? textAlign,
  }) {
    if (isEditing) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => _showNameEditDialog(context),
              child: Text(
                value.isEmpty ? (hintText ?? '') : value,
                style: style?.copyWith(
                    color: value.isEmpty ? Colors.grey : style.color),
                textAlign: textAlign ?? TextAlign.center,
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => _showNameEditDialog(context),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(Icons.edit, size: 26, color: Color(0xFF2E96B2)),
            ),
          ),
        ],
      );
    } else {
      return Text(value, style: style, textAlign: textAlign);
    }
  }

  Widget _buildEditableChip({
    required List<String> values,
    required ValueChanged<List<String>> onChanged,
    required bool isEditing,
  }) {
    final isSuspended = _medication.suspended;

    if (isEditing && !isSuspended) {
      return Stack(
        alignment: Alignment.center,
        children: [
          GestureDetector(
            onTap: () => _showCategoryEditDialog(context, values, onChanged),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: isSuspended ? Colors.grey[100]! : const Color(0xFFE0E7FF),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(
                  color: isSuspended ? Colors.grey[300]! : const Color(0xFF2E96B2).withOpacity(0.3),
                  width: 2,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (values.isEmpty)
                    Text(
                      "Select Categories",
                      style: TextStyle(
                        color: isSuspended ? Colors.grey[600]! : const Color(0xFF2E96B2).withOpacity(0.7),
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      children: values.take(2).map((category) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: isSuspended ? Colors.grey[400]! : const Color(0xFF2E96B2),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            category,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  if (values.length > 2)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: isSuspended ? Colors.grey[300]! : const Color(0xFF2E96B2).withOpacity(0.2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '+${values.length - 2}',
                        style: TextStyle(
                          color: isSuspended ? Colors.grey[600]! : const Color(0xFF2E96B2),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.arrow_drop_down_rounded,
                    color: isSuspended ? Colors.grey[600]! : const Color(0xFF2E96B2),
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            right: 8,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Icon(Icons.edit, size: 16, color: isSuspended ? Colors.grey[600]! : const Color(0xFF2E96B2)),
            ),
          ),
        ],
      );
    } else if (values.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: isSuspended ? Colors.grey[100]! : const Color(0xFFE0E7FF).withOpacity(0.5),
          borderRadius: BorderRadius.circular(30),
        ),
        child: Text(
          "No categories",
          style: TextStyle(
            color: isSuspended ? Colors.grey[600]! : const Color(0xFF2E96B2).withOpacity(0.7),
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    } else {
      return Wrap(
        spacing: 8,
        children: values.map((category) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: isSuspended ? Colors.grey[200]! : const Color(0xFFE0E7FF),
              borderRadius: BorderRadius.circular(30),
            ),
            child: Text(
              category,
              style: TextStyle(
                color: isSuspended ? Colors.grey[600]! : const Color(0xFF2E96B2),
                fontWeight: FontWeight.w600,
              ),
            ),
          );
        }).toList(),
      );
    }
  }

  Widget _buildEditableInfoCard({
    required String title,
    required String value,
    required IconData icon,
    required Color accentColor,
    VoidCallback? onTap,
    Widget? extraAction,
    bool isDurationCard = false,
  }) {
    final bool isSuspended = _medication.suspended;

    return Stack(
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: !isSuspended ? onTap : null,
            borderRadius: BorderRadius.circular(20),
            child: Container(
              constraints: const BoxConstraints(minHeight: 165),
              // height: 195,
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(15, 12, 15, 12),
              decoration: BoxDecoration(
                color: isSuspended ? Colors.grey[50]! : Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: isSuspended
                    ? []
                    : [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 20,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: accentColor.withOpacity(isSuspended ? 0.05 : 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: accentColor, size: 24),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: isSuspended ? Colors.grey[500]! : Colors.grey[600],
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(height: 6),

                  // Handle cards with subtitle (text in parentheses) - looking for " (" to avoid splitting "(s)"
                  if (value.contains(" (") && value.contains(")"))
                    Builder(
                      builder: (context) {
                        final splitIndex = value.lastIndexOf(" (");
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Main text (before the last metadata parentheses)
                            Text(
                              value.substring(0, splitIndex).trim(),
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: isSuspended ? Colors.grey[600]! : const Color(0xFF1A1A1A),
                                letterSpacing: -0.5,
                              ),
                            ),
                            // Subtitle text (the metadata parentheses content)
                            Text(
                              value.substring(splitIndex).trim(),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: isSuspended ? Colors.grey[500]! : Colors.grey[700],
                              ),
                            ),
                          ],
                        );
                      }
                    )
                  else
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: isSuspended ? Colors.grey[600]! : const Color(0xFF1A1A1A),
                        letterSpacing: -0.5,
                      ),
                    ),
                  if (extraAction != null) ...[
                    const SizedBox(height: 12),
                    extraAction,
                  ],
                ],
              ),
            ),
          ),
        ),
        if (onTap != null && !isSuspended && _isEditing)
          Positioned(
            top: 8,
            right: 8,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.1),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Icon(Icons.edit, size: 20, color: accentColor),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildModernTimelineItem(DateTime t, bool isLast, bool isSuspended) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  gradient: isSuspended
                      ? LinearGradient(colors: [Colors.grey[400]!, Colors.grey[400]!])
                      : const LinearGradient(colors: [Color(0xFF2E96B2), Color(0xFF1E7A8F)]),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: (isSuspended ? Colors.grey[400]! : const Color(0xFF2E96B2)).withOpacity(0.3),
                      blurRadius: 8,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
              if (!isLast)
                Container(
                  width: 2,
                  height: 55,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        (isSuspended ? Colors.grey[400]! : const Color(0xFF2E96B2)).withOpacity(0.3),
                        Colors.grey.withOpacity(0.1),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: (isSuspended ? Colors.grey[400]! : const Color(0xFF2E96B2)).withOpacity(0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.calendar_today_rounded,
                      size: 22,
                      color: isSuspended ? Colors.grey[600]! : const Color(0xFF2E96B2),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "${t.year}/${t.month.toString().padLeft(2, '0')}/${t.day.toString().padLeft(2, '0')}",
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: isSuspended ? Colors.grey[600]! : const Color(0xFF1A1A1A),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          "${t.hour}:${t.minute.toString().padLeft(2, '0')}",
                          style: TextStyle(
                            fontSize: 13,
                            color: isSuspended ? Colors.grey[500]! : Colors.grey[600],
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

  }

  Widget _buildSuspensionTimelineItem(Map<String, dynamic> item, bool isLast, bool isSuspended) {
    final DateTime date = item['date'] as DateTime;
    final String action = item['action'] as String;
    final String reason = item['reason'] as String;
    final bool isSuspendAction = action == 'suspend';

    final String period = date.hour >= 12 ? 'PM' : 'AM';
    final int hour = date.hour > 12 ? date.hour - 12 : (date.hour == 0 ? 12 : date.hour);
    final String formattedTime = "$hour:${date.minute.toString().padLeft(2, '0')} $period";

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Timeline Indicator
          Column(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isSuspendAction ? const Color(0xFFFFF3E0) : const Color(0xFFE8F5E9),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSuspendAction ? Colors.orange : Colors.green,
                    width: 2,
                  ),
                ),
                child: Icon(
                  isSuspendAction ? Icons.pause_circle_outline_rounded : Icons.play_circle_outline_rounded,
                  size: 20,
                  color: isSuspendAction ? Colors.orange[800] : Colors.green[800],
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 16),
          // Content Card
          Expanded(
            child: Container(
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.withOpacity(0.1)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.02),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isSuspendAction 
                          ? AppLocalizations.of(context)!.translate('suspended_status') 
                          : AppLocalizations.of(context)!.translate('recovered_status'),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: isSuspendAction ? Colors.orange[800] : Colors.green[800],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.calendar_today_rounded, size: 14, color: Colors.grey[400]),
                        const SizedBox(width: 6),
                        Text(
                          "${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')} • $formattedTime",
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey[500],
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),

                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInventoryTimelineItem(Map<String, dynamic> item, int index, bool isLast, bool isSuspended) {
    final DateTime date = item['date'] as DateTime;
    final double previousStock = (item['previousStock'] as num).toDouble();
    final double newStock = (item['newStock'] as num).toDouble();
    final double change = (item['change'] as num).toDouble();
    final String reason = item['reason'] as String;
    
    final bool isIncrease = change > 0;
    final String period = date.hour >= 12 ? 'PM' : 'AM';
    final int hour = date.hour > 12 ? date.hour - 12 : (date.hour == 0 ? 12 : date.hour);
    final String formattedTime = "$hour:${date.minute.toString().padLeft(2, '0')} $period";

    // Format reason text
    String reasonText = reason == 'Manual Adjustment'
        ? AppLocalizations.of(context)!.translate('manual_adjustment')
        : reason == 'Manual Correction'
          ? AppLocalizations.of(context)!.translate('manual_correction')
          : reason == 'Stock Refill'
            ? AppLocalizations.of(context)!.translate('stock_refill')
            : reason == 'Quick Refill'
              ? AppLocalizations.of(context)!.translate('quick_refill')
              : reason == 'Edit Total Stock'
                ? AppLocalizations.of(context)!.translate('edit_total_stock')
                : reason == 'Manual Refill'
                  ? AppLocalizations.of(context)!.translate('manual_refill')
                  : reason == 'Manual Reduction'
                    ? AppLocalizations.of(context)!.translate('reduction') // Shortened for display
                    : reason;

    // Further robust check: if the translated string was still used and is "Manual Reduction", shorten it
    if (reason == 'Manual Reduction' && reasonText.contains('Manual')) {
       reasonText = AppLocalizations.of(context)!.translate('reduction');
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Timeline Indicator
          Column(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isSuspended
                      ? Colors.grey[200]
                      : (isIncrease ? const Color(0xFFE0F2F1) : const Color(0xFFFFEBEE)), // Custom light backgrounds
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSuspended
                        ? Colors.grey[400]!
                        : (isIncrease ? const Color(0xFF2E96B2) : Colors.redAccent),
                    width: 2,
                  ),
                ),
                child: Icon(
                  isIncrease ? Icons.add_rounded : Icons.remove_rounded,
                  size: 20,
                  color: isSuspended
                      ? Colors.grey[600]
                      : (isIncrease ? const Color(0xFF2E96B2) : Colors.redAccent),
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 16),
          // Content Card
          Expanded(
            child: Container(
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.withOpacity(0.1)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.02),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            reasonText,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF2D3748),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: isIncrease ? Colors.green.withOpacity(0.1) : Colors.red.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            "${isIncrease ? '+' : ''}${_formatValue(change)} ${_getLocalizedUnit(_medication.dosageUnit)}",
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: isIncrease ? Colors.green[700] : Colors.red[700],
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(Icons.calendar_today_rounded, size: 14, color: Colors.grey[400]),
                        const SizedBox(width: 6),
                        Text(
                          "${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')} • $formattedTime",
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey[500],
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.grey[50],
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _buildStockChangeItem(AppLocalizations.of(context)!.translate('previous_stock'), previousStock),
                            Icon(Icons.arrow_forward_rounded, size: 16, color: Colors.grey[400]),
                            _buildStockChangeItem(AppLocalizations.of(context)!.translate('new_stock'), newStock, isHighlight: true),
                          ],
                        ),
                      ),
                    if (widget.accessLevel == 'manage') ...[
                       const SizedBox(height: 12),
                       Align(
                         alignment: Alignment.centerRight,
                         child: InkWell(
                           onTap: () => _showDeleteInventoryHistoryDialog(index, item),
                           borderRadius: BorderRadius.circular(8),
                           child: Padding(
                             padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                             child: Row(
                               mainAxisSize: MainAxisSize.min,
                               children: [
                                 const Icon(Icons.delete_outline_rounded, size: 20, color: Colors.red),
                                 const SizedBox(width: 6),
                                 Text(
                                   AppLocalizations.of(context)!.translate('delete'),
                                   style: const TextStyle(fontSize: 14, color: Colors.red, fontWeight: FontWeight.w600),
                                 ),
                               ],
                             ),
                           ),
                         ),
                       ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStockChangeItem(String label, double value, {bool isHighlight = false}) {
    return Column(
      children: [
        Text(
          label.toUpperCase(),
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: Colors.grey[400],
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          _formatValue(value),
          style: TextStyle(
            fontSize: 16,
            fontWeight: isHighlight ? FontWeight.w800 : FontWeight.w600,
            color: isHighlight ? const Color(0xFF2E96B2) : Colors.grey[700],
          ),
        ),
      ],
    );
  }

  void _showDeleteInventoryHistoryDialog(int index, Map<String, dynamic> item) {
    // Determine if this is the most recent entry
    final bool isLatest = index == 0;
    final double previousValue = (item['previousStock'] as num).toDouble();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.red[50],
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.history_toggle_off, color: Colors.red[400], size: 32),
            ),
            const SizedBox(height: 16),
            Text(
              AppLocalizations.of(context)!.translate('delete_history_title'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              AppLocalizations.of(context)!.translate('delete_history_confirm'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey[600], fontSize: 15),
            ),
            const SizedBox(height: 20),
            
            // Details of the entry being deleted
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey[50],
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey[200]!),
              ),
              child: Row(
                children: [
                   Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: (item['change'] > 0 ? const Color(0xFF2E96B2) : Colors.orange).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      item['change'] > 0 ? Icons.add_circle_outline : Icons.remove_circle_outline,
                      color: item['change'] > 0 ? const Color(0xFF2E96B2) : Colors.orange,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item['reason'] == 'Manual Adjustment' ? 'Adjustment' : item['reason'],
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                        Text(
                          "${(item['date'] as DateTime).year}/${(item['date'] as DateTime).month.toString().padLeft(2, '0')}/${(item['date'] as DateTime).day.toString().padLeft(2, '0')}",
                          style: TextStyle(color: Colors.grey[500], fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    item['change'] > 0 ? "+${item['change']}" : "${item['change']}",
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: item['change'] > 0 ? Colors.green[700] : Colors.orange[700],
                    ),
                  ),
                ],
              ),
            ),

            if (isLatest) ...[
              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 16),
              Text(
                AppLocalizations.of(context)!.translate('stock_impact'),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.black54),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Column(
                    children: [
                      Text("Current", style: TextStyle(fontSize: 11, color: Colors.grey[500])),
                      Text(
                        "${_medication.stock % 1 == 0 ? _medication.stock.toInt() : _medication.stock}",
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const Icon(Icons.arrow_forward, color: Colors.grey, size: 16),
                  Column(
                    children: [
                      const Text("If Reverted", style: TextStyle(fontSize: 11, color: Color(0xFF2E96B2), fontWeight: FontWeight.bold)),
                      Text(
                        "${previousValue % 1 == 0 ? previousValue.toInt() : previousValue}",
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF2E96B2)),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ],
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(AppLocalizations.of(context)!.translate('cancel')),
                ),
              ),
              const SizedBox(width: 8),
              if (isLatest)
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      Navigator.pop(context);
                      await _deleteInventoryHistoryItem(index, revertStock: true);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2E96B2),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(
                      AppLocalizations.of(context)!.translate('revert_and_delete'),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                  ),
                )
              else
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      Navigator.pop(context);
                      await _deleteInventoryHistoryItem(index, revertStock: false);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red[400],
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(AppLocalizations.of(context)!.translate('delete_only')),
                  ),
                ),
            ],
          ),
          if (isLatest) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () async {
                  Navigator.pop(context);
                  await _deleteInventoryHistoryItem(index, revertStock: false);
                },
                child: Text(
                  AppLocalizations.of(context)!.translate('delete_only'),
                  style: TextStyle(color: Colors.red[400], fontSize: 13),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _deleteInventoryHistoryItem(int index, {bool revertStock = false}) async {
    final item = _medication.inventoryHistory[index];
    final double previousStock = (item['previousStock'] as num).toDouble();

    setState(() {
      if (revertStock) {
        _medication.stock = previousStock;
      }
      
      final newHistory = List<Map<String, dynamic>>.from(_medication.inventoryHistory);
      newHistory.removeAt(index);
      _medication.inventoryHistory = newHistory;
    });

    try {
      if (!_isEditing) {
        await _updateMedicationInFirebase();
      }
      _showSuccessSnackbar(revertStock 
          ? AppLocalizations.of(context)!.translate('entry_deleted_reverted').replaceAll('{stock}', previousStock % 1 == 0 ? previousStock.toInt().toString() : previousStock.toString())
          : AppLocalizations.of(context)!.translate('history_entry_deleted'));
    } catch (e) {
      _showErrorSnackbar("Failed to update: $e");
    }
  }

  Widget _buildEmptyHistoryState(bool isSuspended, String message, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(30),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey.withOpacity(0.05),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 40,
              color: Colors.grey[400],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: Colors.grey[600],
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }



  Widget _buildEmptyState(bool isSuspended) {
    return _buildEmptyHistoryState(
      isSuspended,
      AppLocalizations.of(context)!.translate('no_intake_recorded_yet'),
      Icons.history_rounded,
    );
  }
}

// Extension to capitalize strings
extension StringExtension on String {
  String capitalize() {
    if (isEmpty) return this;
    return "${this[0].toUpperCase()}${substring(1)}";
  }
}