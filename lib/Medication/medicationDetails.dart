import 'dart:io';

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:care_companion/services/app_localizations.dart';
import 'medicationModel.dart';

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
    'Every 4 hours',
    'Every 6 hours',
    'Every 8 hours',
    'Every 12 hours',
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
      print("Showing temporary image: $_tempImagePath");
      try {
        return ClipOval(
          child: Image.file(
            File(_tempImagePath!),
            width: 220,
            height: 220,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) {
              print("Error loading temp image: $error");
              return _buildMedicationIcon(isSuspended);
            },
          ),
        );
      } catch (e) {
        print("Exception loading temp image: $e");
        return _buildMedicationIcon(isSuspended);
      }
    }

    // Priority 2: Show stored image if available
    if (_medication.imagePath.isNotEmpty) {
      print("Showing stored image: ${_medication.imagePath}");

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
              print("Network image error: $error");
              return _buildMedicationIcon(isSuspended);
            },
          ),
        );
      }
      // Otherwise assume it's a local file path
      else {
        try {
          return ClipOval(
            child: Image.file(
              File(_medication.imagePath),
              width: 220,
              height: 220,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) {
                print("Local image error: $error");
                return _buildMedicationIcon(isSuspended);
              },
            ),
          );
        } catch (e) {
          print("Exception loading local image: $e");
          return _buildMedicationIcon(isSuspended);
        }
      }
    }

    // No image, show icon
    print("No image available, showing icon");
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

      // Keep temp image for display
      print("Update successful, keeping temp image: $_tempImagePath");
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

  Future<void> _updateStock(int newStock, {String action = 'update', String? reason}) async {
    final int oldStock = _medication.stock;
    final int change = newStock - oldStock;

    setState(() {
      _medication.stock = newStock;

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
      }
      _isEditing = !_isEditing;
    });
  }

  void _saveChanges() async {
    await _updateMedicationInFirebase();
    setState(() {
      _isEditing = false;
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
    return "${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}";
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
    else if (text == 'Every 4 hours') key = 'freq_every_4_hours';
    else if (text == 'Every 6 hours') key = 'freq_every_6_hours';
    else if (text == 'Every 8 hours') key = 'freq_every_8_hours';
    else if (text == 'Every 12 hours') key = 'freq_every_12_hours';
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
    } else if (lowerFreq.contains('every 4')) {
      return 'Every 4 hours';
    } else if (lowerFreq.contains('every 6')) {
      return 'Every 6 hours';
    } else if (lowerFreq.contains('every 8')) {
      return 'Every 8 hours';
    } else if (lowerFreq.contains('every 12')) {
      return 'Every 12 hours';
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

  bool _isValidStock(String value) {
    if (value.isEmpty) return false;
    final number = int.tryParse(value);
    return number != null && number >= 0;
  }

  // Updated: Removed the stock comparison validation
  bool _isValidRefillThreshold(String value) {
    if (value.isEmpty) return false;
    final number = int.tryParse(value);
    return number != null && number >= 0;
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

      // Save to Firebase DEFERRED
      // print("Saving to Firebase...");
      // await _updateMedicationInFirebase();

      // Force a refresh
      setState(() {});

      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      // _showSuccessSnackbar("Image uploaded successfully!"); // Defer message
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
    if (_medication.previousImagePath == null || _medication.previousImagePath!.isEmpty) return;

    try {
      setState(() {
        _medication = _medication.copyWith(
          imagePath: _medication.previousImagePath!,
        );
        // We can keep or clear previous path. Keeping it allows toggling back and forth if needed.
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
            if (_medication.previousImagePath != null && _medication.previousImagePath!.isNotEmpty && _medication.previousImagePath != _medication.imagePath)
              ListTile(
                leading: const Icon(Icons.restore, color: Color(0xFF2E96B2)),
                title: Text(AppLocalizations.of(context)!.translate('use_previous_image')),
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
                              value: _medication.stock.toString(),
                              icon: Icons.inventory_2_outlined,
                              accentColor: isSuspended ? Colors.grey[600]! : const Color(0xFF8B5CF6),
                              onTap: _isEditing && !isSuspended
                                  ? () => _showSimpleStockEditDialog(context)
                                  : null,
                              extraAction: !_isEditing && !isSuspended && widget.accessLevel == 'manage'
                                  ? SizedBox(
                                      width: double.infinity,
                                      child: ElevatedButton(
                                        onPressed: () => _showUpdateStockDialog(context),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(0xFF8B5CF6).withOpacity(0.1),
                                          foregroundColor: const Color(0xFF8B5CF6),
                                          elevation: 0,
                                          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                                          minimumSize: const Size(0, 36),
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
                              value: _medication.refillThreshold.toString(),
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
                              final history = _medication.suspensionHistory;
                              final displayCount = _showAllHistory ? history.length : 3;
                              final displayHistory = history.take(displayCount).toList();
                              
                              return Column(
                                children: [
                                  Column(
                                    children: displayHistory
                                        .asMap()
                                        .entries
                                        .map(
                                          (entry) => _buildSuspensionTimelineItem(
                                        entry.value,
                                        entry.key == displayHistory.length - 1 && !_showAllHistory && history.length > 3,
                                        isSuspended,
                                      ),
                                    )
                                        .toList(),
                                  ),
                                  if (history.length > 3)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 8.0),
                                      child: TextButton.icon(
                                        onPressed: () {
                                          setState(() {
                                            _showAllHistory = !_showAllHistory;
                                          });
                                        },
                                        icon: Icon(
                                          _showAllHistory ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                                          size: 20,
                                          color: const Color(0xFF2E96B2),
                                        ),
                                        label: Text(
                                          _showAllHistory 
                                              ? AppLocalizations.of(context)!.translate('show_less')
                                              : "${AppLocalizations.of(context)!.translate('view_all_updates')} (${history.length})",
                                          style: const TextStyle(
                                            color: Color(0xFF2E96B2),
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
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
                              final history = _medication.inventoryHistory;
                              final displayCount = _showAllInventoryHistory ? history.length : 3;
                              final displayHistory = history.take(displayCount).toList();
                              
                              return Column(
                                children: [
                                  Column(
                                    children: displayHistory
                                        .asMap()
                                        .entries
                                        .map(
                                          (entry) => _buildInventoryTimelineItem(
                                        entry.value,
                                        entry.key,
                                        entry.key == displayHistory.length - 1 && !_showAllInventoryHistory && history.length > 3,
                                        isSuspended,
                                      ),
                                    )
                                        .toList(),
                                  ),
                                  if (history.length > 3)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 8.0),
                                      child: TextButton.icon(
                                        onPressed: () {
                                          setState(() {
                                            _showAllInventoryHistory = !_showAllInventoryHistory;
                                          });
                                        },
                                        icon: Icon(
                                          _showAllInventoryHistory ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                                          size: 20,
                                          color: const Color(0xFF2E96B2),
                                        ),
                                        label: Text(
                                          _showAllInventoryHistory 
                                              ? AppLocalizations.of(context)!.translate('show_less')
                                              : "${AppLocalizations.of(context)!.translate('view_all_updates')} (${history.length})",
                                          style: const TextStyle(
                                            color: Color(0xFF2E96B2),
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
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
                      onTap: !isSuspended && widget.accessLevel == 'manage'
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
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(AppLocalizations.of(context)!.translate('cancel'), style: const TextStyle(color: Colors.grey)),
              ),
              ElevatedButton(
                onPressed: () async {
                  onChanged(selectedCategories); 
                   try {
                    if (!_isEditing) {
                      await _updateMedicationInFirebase();
                    }
                    Navigator.pop(context);
                    _showSuccessSnackbar(AppLocalizations.of(context)!.translate('categories_updated_success'));
                   } catch (e) {
                     Navigator.pop(context);
                     ScaffoldMessenger.of(context).showSnackBar(
                       SnackBar(
                         content: Text("Error updating categories: $e"),
                         backgroundColor: Colors.red,
                         duration: const Duration(seconds: 2),
                       ),
                     );
                   }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2E96B2),
                  foregroundColor: Colors.white,
                ),
                child: Text(AppLocalizations.of(context)!.translate('save')),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showNameEditDialog(BuildContext context) {
    final nameController = TextEditingController(text: _medication.name);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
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
          ),
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context)!.translate('cancel'), style: const TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () async {
              if (nameController.text.trim().isNotEmpty) {
                setState(() {
                  _medication.name = nameController.text.trim();
                });
                try {
                  if (!_isEditing) {
                    await _updateMedicationInFirebase();
                  }
                  Navigator.pop(context);
                  _showSuccessSnackbar("${AppLocalizations.of(context)!.translate('name_updated_msg')} ${nameController.text}");
                } catch (e) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text("${AppLocalizations.of(context)!.translate('error_saving_medication')} $e"),
                      backgroundColor: Colors.red,
                      duration: const Duration(seconds: 2),
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2E96B2),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(AppLocalizations.of(context)!.translate('save')),
          ),
        ],
      ),
    );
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
                dosageQuantityError = AppLocalizations.of(context)!.translate('max_quantity_error')
                    .replaceAll('{maxLimit}', maxLimit.toStringAsFixed(0))
                    .replaceAll('{unit}', _getLocalizedUnit(currentUnit));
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
                  decoration: InputDecoration(
                    labelText: "${AppLocalizations.of(context)!.translate('dosage_quantity')} *",
                    errorText: dosageQuantityError,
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
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(AppLocalizations.of(context)!.translate('cancel')),
              ),
              ElevatedButton(
                onPressed: dosageQuantityError == null &&
                    dosageQuantityController.text.isNotEmpty
                    ? () async {
                  // Parse based on unit type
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
                      _medication.dosageQuantity = double.parse(dosageQuantityController.text);
                    }
                    _medication.dosageUnit = currentUnit;
                  });

                  try {
                    if (!_isEditing) {
                      await _updateMedicationInFirebase();
                    }
                    Navigator.pop(context);
                    _showSuccessSnackbar(AppLocalizations.of(context)!.translate('dosage_updated_msg')
                        .replaceAll('{dosage}', dosageQuantityController.text)
                        .replaceAll('{unit}', _getLocalizedUnit(currentUnit)));
                  } catch (e) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text("Error updating dosage: $e"),
                        backgroundColor: Colors.red,
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                }
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2E96B2),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.grey[300],
                ),
                child: Text(AppLocalizations.of(context)!.translate('save')),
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
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(AppLocalizations.of(context)!.translate('cancel')),
              ),
              ElevatedButton(
                onPressed: () async {
                  setState(() {
                    _medication.frequency = currentFrequency;
                  });
                  try {
                    if (!_isEditing) {
                      await _updateMedicationInFirebase();
                    }
                    Navigator.pop(context);
                    _showSuccessSnackbar(AppLocalizations.of(context)!.translate('frequency_updated_msg')
                        .replaceAll('{frequency}', _getLocalizedDisplayValue(currentFrequency)));
                  } catch (e) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text("Error updating frequency: $e"),
                        backgroundColor: Colors.red,
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2E96B2),
                  foregroundColor: Colors.white,
                ),
                child: const Text("Save"),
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
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(AppLocalizations.of(context)!.translate('cancel')),
              ),
              ElevatedButton(
                onPressed: () async {
                  setState(() {
                    _medication.mealTiming = currentMealTiming;
                  });
                  try {
                    if (!_isEditing) {
                      await _updateMedicationInFirebase();
                    }
                    Navigator.pop(context);
                    _showSuccessSnackbar(AppLocalizations.of(context)!.translate('meal_timing_updated_msg')
                        .replaceAll('{timing}', _getLocalizedDisplayValue(currentMealTiming)));
                  } catch (e) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text("Error updating meal timing: $e"),
                        backgroundColor: Colors.red,
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2E96B2),
                  foregroundColor: Colors.white,
                ),
                child: const Text("Save"),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showRefillEditDialog(BuildContext context) {
    final refillController = TextEditingController(
      text: _medication.refillThreshold.toString(),
    );
    String? refillError;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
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
                const SizedBox(width: 12),
                Text(AppLocalizations.of(context)!.translate('refill_threshold'), style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocalizations.of(context)!.translate('alert_stock'),
                  style: TextStyle(color: Colors.grey[600], fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: refillController,
                  keyboardType: TextInputType.number,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: "e.g., 10",
                    errorText: refillError,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFF2E96B2), width: 2),
                    ),
                  ),
                  onChanged: (value) {
                    setDialogState(() {
                      if (!_isValidRefillThreshold(value) && value.isNotEmpty) {
                        refillError = AppLocalizations.of(context)!.translate('valid_threshold_error');
                      } else {
                        refillError = null;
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
                  disabledBackgroundColor: Colors.grey[300],
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: refillError == null && refillController.text.isNotEmpty
                    ? () async {
                        setState(() {
                          _medication.refillThreshold = int.parse(refillController.text);
                        });
                        try {
                          Navigator.pop(context);
                          if (!_isEditing) {
                            await _updateMedicationInFirebase();
                          }
                          _showSuccessSnackbar(AppLocalizations.of(context)!.translate('refill_threshold_updated_success'));
                        } catch (e) {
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
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(AppLocalizations.of(context)!.translate('cancel')),
              ),
              ElevatedButton(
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
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2E96B2),
                  foregroundColor: Colors.white,
                ),
                child: Text(AppLocalizations.of(context)!.translate('save')),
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
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context)!.translate('cancel')),
          ),
          ElevatedButton(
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
                Navigator.pop(context);
                _showSuccessSnackbar(AppLocalizations.of(context)!.translate('description_updated_success'));
              } catch (e) {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text("Error updating description: $e"),
                    backgroundColor: Colors.red,
                    duration: const Duration(seconds: 2),
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2E96B2),
              foregroundColor: Colors.white,
            ),
            child: Text(AppLocalizations.of(context)!.translate('save')),
          ),
        ],
      ),
    );
  }

  void _showSimpleStockEditDialog(BuildContext context) {
    final stockController = TextEditingController(text: _medication.stock.toString());
    String? stockError;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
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
                Text(
                  AppLocalizations.of(context)!.translate('edit_stock_level'),
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocalizations.of(context)!.translate('set_total_stock'),
                  style: TextStyle(color: Colors.grey[600], fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: stockController,
                  keyboardType: TextInputType.number,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: "e.g., 60",
                    errorText: stockError,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFF2E96B2), width: 2),
                    ),
                  ),
                  onChanged: (value) {
                    setDialogState(() {
                      if (!_isValidStock(value) && value.isNotEmpty) {
                        stockError = AppLocalizations.of(context)!.translate('enter_valid_number');
                      } else {
                        stockError = null;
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
                  disabledBackgroundColor: Colors.grey[300],
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: stockError == null && stockController.text.isNotEmpty
                    ? () async {
                        final newStock = int.parse(stockController.text);
                        await _updateStock(newStock, action: 'manual_edit', reason: 'Manual Adjustment');
                        Navigator.pop(context);
                        _showSuccessSnackbar(AppLocalizations.of(context)!.translate('stock_updated_msg')
                            .replaceAll('{stock}', newStock.toString()));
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
    int previewStock = _medication.stock;
    String? stockError;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          void updatePreview() {
            final inputVal = int.tryParse(stockController.text) ?? 0;
            previewStock = _medication.stock + inputVal;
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
                    AppLocalizations.of(context)!.translate('quick_refill'),
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                Text(
                  AppLocalizations.of(context)!.translate('quantity_added'),
                  style: TextStyle(color: Colors.grey[600], fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: stockController,
                  keyboardType: TextInputType.number,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: AppLocalizations.of(context)!.translate('stock_hint_30'),
                    errorText: stockError,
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
                      borderSide: const BorderSide(color: Color(0xFF2E96B2), width: 2),
                    ),
                  ),
                  onChanged: (value) {
                    setDialogState(() {
                      if (!_isValidStock(value) && value.isNotEmpty) {
                        stockError = AppLocalizations.of(context)!.translate('enter_valid_number');
                      } else {
                        stockError = null;
                      }
                      updatePreview();
                    });
                  },
                ),
                const SizedBox(height: 24),

                // Real-time Preview Card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFB),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.blue.withOpacity(0.1)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(AppLocalizations.of(context)!.translate('current_stock'), style: TextStyle(color: Colors.grey[600])),
                          Flexible(
                            child: Text(
                              "${_medication.stock}",
                              style: const TextStyle(fontWeight: FontWeight.bold),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(AppLocalizations.of(context)!.translate('new_total_stock'), style: TextStyle(fontWeight: FontWeight.w600)),
                          Flexible(
                            child: Text(
                              "$previewStock",
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF2E96B2),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      if (_medication.refillThreshold > 0) ...[
                        const Divider(height: 24),
                        Row(
                          children: [
                            Icon(
                              previewStock <= _medication.refillThreshold ? Icons.warning_amber_rounded : Icons.check_circle_outline,
                              size: 16,
                              color: previewStock <= _medication.refillThreshold ? Colors.orange : Colors.green,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                                child: Text(
                                  previewStock <= _medication.refillThreshold
                                      ? "${AppLocalizations.of(context)!.translate('stock_low_warning')} (${_medication.refillThreshold})"
                                      : AppLocalizations.of(context)!.translate('stock_sufficient_message'),
                                  style: TextStyle(
                                    fontSize: 15,
                                    color: previewStock <= _medication.refillThreshold ? Colors.orange[800] : Colors.green[800],
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ),
                          ],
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
                child: Text(AppLocalizations.of(context)!.translate('cancel'), style: const TextStyle(color: Colors.grey)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2E96B2),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.grey[300],
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: stockError == null && stockController.text.isNotEmpty
                    ? () async {
                        await _updateStock(previewStock, action: 'refill', reason: 'Quick Refill');
                        Navigator.pop(context);
                        _showSuccessSnackbar(AppLocalizations.of(context)!.translate('stock_updated_msg')
                            .replaceAll('{stock}', previewStock.toString()));
                      }
                    : null,
                child: Text(AppLocalizations.of(context)!.translate('refill_stock')),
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
    return Stack(
      alignment: Alignment.center,
      children: [
        if (isEditing)
          TextField(
            controller: TextEditingController(text: value),
            onChanged: onChanged,
            textAlign: textAlign ?? TextAlign.center,
            style: style,
            decoration: InputDecoration(
              hintText: hintText,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            ),
          )
        else
          Text(value, style: style, textAlign: textAlign),

        if (isEditing)
          Positioned(
            right: 0,
            child: GestureDetector(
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
          ),
      ],
    );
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

                  // Special handling for duration card
                  if (isDurationCard && value.contains("(") && value.contains(")"))
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Main duration text (before parentheses)
                        Text(
                          value.substring(0, value.indexOf("(")).trim(),
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: isSuspended ? Colors.grey[600]! : const Color(0xFF1A1A1A),
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          value.substring(value.indexOf("(")),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            color: isSuspended ? Colors.grey[500]! : Colors.grey[700],
                          ),
                        ),
                      ],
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
                          "${t.day}/${t.month}/${t.year}",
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
                      : LinearGradient(
                    colors: isSuspendAction
                        ? [Colors.orange, Colors.deepOrange]
                        : [Colors.green, Colors.teal],
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: (isSuspended
                          ? Colors.grey[400]!
                          : (isSuspendAction ? Colors.orange : Colors.green))
                          .withOpacity(0.3),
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
                        (isSuspended
                            ? Colors.grey[400]!
                            : (isSuspendAction ? Colors.orange : Colors.green))
                            .withOpacity(0.3),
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
                      color: (isSuspended
                          ? Colors.grey[400]!
                          : (isSuspendAction ? Colors.orange : Colors.green))
                          .withOpacity(0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isSuspendAction ? Icons.pause_circle_outline : Icons.play_circle_outline,
                      size: 24,
                      color: isSuspended
                          ? Colors.grey[600]!
                          : (isSuspendAction ? Colors.orange : Colors.green),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isSuspendAction ? AppLocalizations.of(context)!.translate('suspended_status') : AppLocalizations.of(context)!.translate('recovered_status'),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: isSuspended ? Colors.grey[600]! : const Color(0xFF1A1A1A),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          "${date.day}/${date.month}/${date.year} at $formattedTime",
                          style: TextStyle(
                            fontSize: 12,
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

  Widget _buildInventoryTimelineItem(Map<String, dynamic> item, int index, bool isLast, bool isSuspended) {
    final DateTime date = item['date'] as DateTime;
    final int previousStock = item['previousStock'] as int;
    final int newStock = item['newStock'] as int;
    final int change = item['change'] as int;
    final String reason = item['reason'] as String;
    
    final bool isIncrease = change > 0;
    final String period = date.hour >= 12 ? 'PM' : 'AM';
    final int hour = date.hour > 12 ? date.hour - 12 : (date.hour == 0 ? 12 : date.hour);
    final String formattedTime = "$hour:${date.minute.toString().padLeft(2, '0')} $period";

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
                      : LinearGradient(
                    colors: isIncrease
                        ? [const Color(0xFF2E96B2), const Color(0xFF1E7A8F)]
                        : [Colors.orange, Colors.deepOrange],
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: (isSuspended
                          ? Colors.grey[400]!
                          : (isIncrease ? const Color(0xFF2E96B2) : Colors.orange))
                          .withOpacity(0.3),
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
                        (isSuspended
                            ? Colors.grey[400]!
                            : (isIncrease ? const Color(0xFF2E96B2) : Colors.orange))
                            .withOpacity(0.3),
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
                      color: (isSuspended
                          ? Colors.grey[400]!
                          : (isIncrease ? const Color(0xFF2E96B2) : Colors.orange))
                          .withOpacity(0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isIncrease ? Icons.add_shopping_cart : Icons.edit_note,
                      size: 24,
                      color: isSuspended
                          ? Colors.grey[600]!
                          : (isIncrease ? const Color(0xFF2E96B2) : Colors.orange),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                reason == 'Manual Adjustment'
                                    ? AppLocalizations.of(context)!.translate('manual_adjustment')
                                    : reason == 'Manual Correction'
                                      ? AppLocalizations.of(context)!.translate('manual_correction')
                                      : reason == 'Stock Refill'
                                        ? AppLocalizations.of(context)!.translate('stock_refill')
                                        : reason == 'Quick Refill'
                                          ? AppLocalizations.of(context)!.translate('quick_refill')
                                          : reason == 'Edit Total Stock'
                                            ? AppLocalizations.of(context)!.translate('edit_total_stock')
                                            : reason,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: isSuspended ? Colors.grey[600]! : Colors.black87,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              isIncrease ? "+$change" : "$change",
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: isIncrease ? Colors.green[700] : Colors.orange[700],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                         Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                "${date.day}/${date.month}/${date.year} at $formattedTime",
                                style: TextStyle(
                                  fontSize: 11,
                                  color: isSuspended ? Colors.grey[500]! : Colors.grey[600],
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            Text(
                              "$previousStock → $newStock",
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey[500],
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (!isSuspended && widget.accessLevel == 'manage')
                    GestureDetector(
                      onTap: () => _showDeleteInventoryHistoryDialog(index, item),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.red[50],
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.delete_outline, color: Colors.red[400], size: 20),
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

  void _showDeleteInventoryHistoryDialog(int index, Map<String, dynamic> item) {
    // Determine if this is the most recent entry
    final bool isLatest = index == 0;
    final int previousValue = item['previousStock'] as int;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.orange),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                AppLocalizations.of(context)!.translate('delete_history_title'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(AppLocalizations.of(context)!.translate('delete_history_confirm')),
            if (isLatest) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.blue.withOpacity(0.1)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline, size: 18, color: Color(0xFF2E96B2)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        "${AppLocalizations.of(context)!.translate('latest_update_revert_warning')} $previousValue?",
                        style: const TextStyle(fontSize: 13, color: Color(0xFF1E7A8F)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context)!.translate('cancel'), style: const TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              await _deleteInventoryHistoryItem(index, revertStock: false);
            },
            child: Text(AppLocalizations.of(context)!.translate('delete_only'), style: const TextStyle(color: Colors.red)),
          ),
          if (isLatest)
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(context);
                await _deleteInventoryHistoryItem(index, revertStock: true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2E96B2),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(AppLocalizations.of(context)!.translate('delete_and_revert')),
            ),
        ],
      ),
    );
  }

  Future<void> _deleteInventoryHistoryItem(int index, {bool revertStock = false}) async {
    final item = _medication.inventoryHistory[index];
    final int previousStock = item['previousStock'] as int;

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
          ? AppLocalizations.of(context)!.translate('entry_deleted_reverted').replaceAll('{stock}', previousStock.toString())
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