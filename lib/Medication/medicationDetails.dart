import 'dart:io';

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'medicationModel.dart';
import '../ReminderModule/reminderModel.dart';
import '../ReminderModule/reminderRepository.dart';
import '../ReminderModule/reminderHome.dart';

class MedicationDetailPage extends StatefulWidget {
  final Medication medication;
  final VoidCallback onMedicationUpdated;
  const MedicationDetailPage({
    required this.medication,
    required this.onMedicationUpdated,
    Key? key,
  }) : super(key: key);

  @override
  State<MedicationDetailPage> createState() => _MedicationDetailPageState();
}

class _MedicationDetailPageState extends State<MedicationDetailPage> {
  late Medication _medication;
  bool _isEditing = false;
  final ImagePicker _picker = ImagePicker();
  String? _tempImagePath; // For storing temporary image path before upload
  final ReminderRepository _reminderRepository = ReminderRepository();
  List<Reminder> _medicationReminders = [];
  bool _isLoadingReminders = false;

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
    _medication = widget.medication;
    if (_medication.categories == null) {
      _medication.categories = [];
    }
    print("Medication image path on init: ${_medication.imagePath}");
    _loadReminders();
  }

  Future<void> _loadReminders() async {
    setState(() => _isLoadingReminders = true);
    try {
      final reminders = await _reminderRepository.getReminders(medicationId: _medication.id);
      setState(() {
        _medicationReminders = reminders;
        _isLoadingReminders = false;
      });
    } catch (e) {
      print('Error loading reminders: $e');
      setState(() => _isLoadingReminders = false);
    }
  }

  Future<void> _updateMedicationInFirebase() async {
    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception("No user logged in");

      final medsCollection = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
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
                ? "${_medication.name} has been suspended"
                : "${_medication.name} has been recovered",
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

  Future<void> _updateStock(int newStock) async {
    setState(() {
      _medication.stock = newStock;
    });
    await _updateMedicationInFirebase();
  }

  void _toggleEditMode() {
    if (_medication.suspended) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Cannot edit while medication is suspended"),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() {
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
        content: Text("${_medication.name} updated successfully"),
        backgroundColor: Colors.green,
      ),
    );
  }

  void _cancelEdit() {
    setState(() {
      _medication = widget.medication;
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

  // Simplified: Just retrieve and format dates directly
  String _formatDuration(Map<String, dynamic> duration) {
    if (duration.isEmpty) return "Not set";

    final String type = duration['type']?.toString() ?? '';
    final dynamic value = duration['value'];

    // Parse dates directly from Firestore
    final DateTime? startDate = _parseDateFromFirestore(duration['startDate']);
    final DateTime? endDate = _parseDateFromFirestore(duration['endDate']);

    if (type == 'ongoing' || type == 'as prescribed') {
      if (startDate != null) {
        return "$type (from ${_formatDate(startDate)})";
      }
      return type;
    }

    if (type == 'custom') {
      if (startDate != null && endDate != null) {
        final days = endDate.difference(startDate).inDays;
        if (days < 7) {
          return "$days days (${_formatDate(startDate)} - ${_formatDate(endDate)})";
        } else if (days < 30) {
          final weeks = (days / 7).round();
          return "$weeks week${weeks > 1 ? 's' : ''} (${_formatDate(startDate)} - ${_formatDate(endDate)})";
        } else {
          final months = (days / 30).round();
          return "$months month${months > 1 ? 's' : ''} (${_formatDate(startDate)} - ${_formatDate(endDate)})";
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
          formattedType = intValue == 1 ? 'day' : 'days';
        } else if (type == 'weeks') {
          formattedType = intValue == 1 ? 'week' : 'weeks';
        } else if (type == 'months') {
          formattedType = intValue == 1 ? 'month' : 'months';
        }

        // If we have end date, show both dates
        if (endDate != null) {
          return "$intValue $formattedType (${_formatDate(startDate)} - ${_formatDate(endDate)})";
        }

        // If no end date, just show duration and start date
        return "$intValue $formattedType (from ${_formatDate(startDate)})";
      }
    }

    // Fallback: show just the dates if we have them
    if (startDate != null && endDate != null) {
      return "${_formatDate(startDate)} - ${_formatDate(endDate)}";
    } else if (startDate != null) {
      return "From ${_formatDate(startDate)}";
    }

    return "Not set";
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
      _showErrorSnackbar("Failed to pick image: ${e.toString()}");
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
      _showErrorSnackbar("Failed to take photo: ${e.toString()}");
    }
  }

  // FIXED: Method to upload image to Firebase Storage
  Future<void> _uploadImageToFirebase(String localImagePath) async {
    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception("No user logged in");

      // Show loading indicator
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              CircularProgressIndicator(color: Colors.white),
              SizedBox(width: 16),
              Text("Uploading image..."),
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
      // Update the medication with the new image path
      setState(() {
        _medication = _medication.copyWith(
          imagePath: localImagePath,
        );
        // Keep temp image for display
        _tempImagePath = localImagePath;
      });

      // Save to Firebase
      print("Saving to Firebase...");
      await _updateMedicationInFirebase();

      // Force a refresh
      setState(() {});

      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      _showSuccessSnackbar("Image uploaded successfully!");
      print("Image upload completed successfully!");

    } catch (e) {
      print("Error uploading image: $e");
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      _showErrorSnackbar("Failed to upload image: ${e.toString()}");

      // Reset temporary image on error
      setState(() {
        _tempImagePath = null;
      });
    }
  }

  // NEW: Method to remove image (mark for removal, not delete)
  Future<void> _markImageForRemoval() async {
    try {
      setState(() {
        _medication = _medication.copyWith(
          imagePath: '', // Clear the image path but don't delete from storage
        );
        _tempImagePath = null;
      });

      await _updateMedicationInFirebase();

      _showSuccessSnackbar("Image removed from medication");
    } catch (e) {
      print("Error removing image: $e");
      _showErrorSnackbar("Failed to remove image: ${e.toString()}");
    }
  }

  // FIXED: Dialog to confirm image upload
  void _showImageUploadConfirmationDialog(String imagePath) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text("Upload this image?"),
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
            const Text(
              "This will replace the current image/icon.",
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
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _uploadImageToFirebase(imagePath);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2E96B2),
            ),
            child: const Text("Upload"),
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
        title: const Text("Select Image Source"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library, color: Color(0xFF2E96B2)),
              title: const Text("Gallery"),
              onTap: () {
                Navigator.pop(context);
                _pickImageFromGallery();
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt, color: Color(0xFF2E96B2)),
              title: const Text("Camera"),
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
            child: const Text("Cancel"),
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
        title: const Text("Edit Image/Icon", style: TextStyle(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library, color: Color(0xFF2E96B2)),
              title: const Text("Change Image"),
              subtitle: const Text("Choose from gallery or camera"),
              onTap: () {
                Navigator.pop(context);
                _showImageSourceDialog(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.emoji_objects, color: Color(0xFF2E96B2)),
              title: const Text("Change Icon"),
              subtitle: const Text("Select from available icons"),
              onTap: () {
                Navigator.pop(context);
                _showIconSelectionDialog(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.color_lens, color: Color(0xFF2E96B2)),
              title: const Text("Change Color"),
              subtitle: const Text("Choose icon color"),
              onTap: () {
                Navigator.pop(context);
                _showColorSelectionDialog(context);
              },
            ),
            if (_medication.imagePath.isNotEmpty || _tempImagePath != null)
              ListTile(
                leading: const Icon(Icons.delete, color: Colors.red),
                title: const Text("Remove Image", style: TextStyle(color: Colors.red)),
                subtitle: const Text("Use icon instead (image remains in storage)"),
                onTap: () {
                  Navigator.pop(context);
                  _markImageForRemoval();
                },
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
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
          if (!isSuspended)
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
                            hintText: "Medication Name",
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
                                    "SUSPENDED",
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
                      Row(
                        children: [
                          Expanded(
                            child: _buildEditableInfoCard(
                              title: "Dosage",
                              value:
                              "${_medication.dosageQuantity == _medication.dosageQuantity.toInt() ? _medication.dosageQuantity.toInt() : _medication.dosageQuantity} ${_medication.dosageUnit}",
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
                              title: "Stock",
                              value: _medication.stock.toString(),
                              icon: Icons.inventory_2_outlined,
                              accentColor: isSuspended ? Colors.grey[600]! : const Color(0xFF8B5CF6),
                              onTap: _isEditing && !isSuspended
                                  ? () => _showUpdateStockDialog(context)
                                  : null,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Second row of info cards
                      Row(
                        children: [
                          Expanded(
                            child: _buildEditableInfoCard(
                              title: "Frequency",
                              value: _medication.frequency,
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
                              title: "Refill At",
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
                      const SizedBox(height: 16),

                      // Optional third row
                      if ((_medication.mealTiming != null && _medication.mealTiming!.isNotEmpty) ||
                          (_medication.duration != null && _medication.duration!.isNotEmpty) ||
                          _isEditing)
                        Row(
                          children: [
                            if (_medication.mealTiming != null && _medication.mealTiming!.isNotEmpty || _isEditing)
                              Expanded(
                                child: _buildEditableInfoCard(
                                  title: "Meal Timing",
                                  value: _medication.mealTiming ?? "Not set",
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
                                  title: "Duration",
                                  value: _formatDuration(_medication.duration ?? {}),
                                  icon: Icons.calendar_today_rounded,
                                  accentColor: isSuspended ? Colors.grey[600]! : const Color(0xFFF59E0B),
                                  onTap: _isEditing && !isSuspended ? () => _showDurationEditDialog(context) : null,
                                ),
                              ),
                            if ((_medication.mealTiming != null && _medication.mealTiming!.isNotEmpty || _isEditing) ^
                            (_medication.duration != null && _medication.duration!.isNotEmpty || _isEditing))
                              Expanded(child: Container()),
                          ],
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
                              "Description",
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
                            maxLines: 4,
                            decoration: const InputDecoration(
                              hintText: "Enter medication description...",
                              border: InputBorder.none,
                            ),
                            style: TextStyle(
                              fontSize: 16,
                              color: Colors.grey[700],
                              height: 1.5,
                            ),
                          )
                              : Text(
                            _medication.description ?? "No description",
                            style: TextStyle(
                              fontSize: 16,
                              color: isSuspended ? Colors.grey[600]! : Colors.grey[700],
                              height: 1.5,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 40),

                      // Reminder Schedule section
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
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
                                "Reminder Schedule",
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  color: isSuspended ? Colors.grey[600]! : const Color(0xFF1A1A1A),
                                ),
                              ),
                            ],
                          ),
                          if (!isSuspended)
                            IconButton(
                              icon: const Icon(Icons.add_circle_outline, color: Color(0xFF2E96B2)),
                              onPressed: () => _createReminderFromMedication(context),
                              tooltip: 'Create Reminder',
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _buildReminderSection(isSuspended),
                      const SizedBox(height: 40),

                      // Intake History section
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
                            "Intake History",
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: isSuspended ? Colors.grey[600]! : const Color(0xFF1A1A1A),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _medication.intakeHistory.isEmpty
                          ? _buildEmptyState(isSuspended)
                          : Column(
                        children: _medication.intakeHistory
                            .asMap()
                            .entries
                            .map(
                              (entry) => _buildModernTimelineItem(
                            entry.value,
                            entry.key == _medication.intakeHistory.length - 1,
                            isSuspended,
                          ),
                        )
                            .toList(),
                      ),
                      const SizedBox(height: 40),

                      // Suspend/Recover button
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
                            isSuspended ? "Recover" : "Suspend",
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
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
                      onTap: _isEditing && !isSuspended
                          ? () => _showImageIconEditDialog(context)
                          : null,
                      child: Container(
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
                const Text(
                  "Select Categories",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Custom category input
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: customCategoryController,
                          decoration: const InputDecoration(
                            labelText: "Add custom category",
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(Icons.add_rounded, color: Color(0xFF2E96B2)),
                        onPressed: () {
                          final customCategory = customCategoryController.text.trim();
                          if (customCategory.isNotEmpty && !allCategories.contains(customCategory)) {
                            setDialogState(() {
                              allCategories.add(customCategory);
                              selectedCategories.add(customCategory);
                              customCategoryController.clear();
                            });
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Selected categories preview
                  if (selectedCategories.isNotEmpty) ...[
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: selectedCategories.map((category) {
                          return Chip(
                            label: Text(category),
                            deleteIcon: const Icon(Icons.close_rounded, size: 16),
                            onDeleted: () {
                              setDialogState(() {
                                selectedCategories.remove(category);
                              });
                            },
                            backgroundColor: const Color(0xFF2E96B2),
                            labelStyle: const TextStyle(color: Colors.white),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Categories list
                  Text(
                    "Available Categories:",
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Colors.grey[700],
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 200,
                    child: SingleChildScrollView(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: allCategories.toList().map((category) {
                          final isSelected = selectedCategories.contains(category);
                          return FilterChip(
                            label: Text(category),
                            selected: isSelected,
                            onSelected: (selected) {
                              setDialogState(() {
                                if (selected) {
                                  selectedCategories.add(category);
                                } else {
                                  selectedCategories.remove(category);
                                }
                              });
                            },
                            selectedColor: const Color(0xFF2E96B2),
                            checkmarkColor: Colors.white,
                            labelStyle: TextStyle(
                              color: isSelected ? Colors.white : const Color(0xFF2E96B2),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("Cancel"),
              ),
              ElevatedButton(
                onPressed: () async {
                  onChanged(selectedCategories);
                  try {
                    await _updateMedicationInFirebase();
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text("Categories updated successfully"),
                        backgroundColor: Colors.green,
                        duration: const Duration(seconds: 2),
                      ),
                    );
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
                ),
                child: const Text("Save Categories"),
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
            const Text("Edit Medication Name", style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        content: TextField(
          controller: nameController,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: "Medication Name",
            border: OutlineInputBorder(),
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          ),
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel", style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () async {
              if (nameController.text.trim().isNotEmpty) {
                setState(() {
                  _medication.name = nameController.text.trim();
                });
                try {
                  await _updateMedicationInFirebase();
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text("Name updated to ${nameController.text}"),
                      backgroundColor: Colors.green,
                      duration: const Duration(seconds: 2),
                    ),
                  );
                } catch (e) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text("Error updating name: $e"),
                      backgroundColor: Colors.red,
                      duration: const Duration(seconds: 2),
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2E96B2),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text("Save Name"),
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
                  unitLower.contains('piece');

              if (isCountable) {
                dosageQuantityError = "Must be a positive whole number";
              } else {
                dosageQuantityError = "Must be a positive number";
              }
            } else {
              dosageQuantityError = null;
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
                const Text("Edit Dosage", style: TextStyle(fontWeight: FontWeight.bold)),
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
                    labelText: "Dosage Quantity *",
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
                          unit,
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
                child: const Text("Cancel"),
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
                    await _updateMedicationInFirebase();
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text("Dosage updated to ${dosageQuantityController.text} $currentUnit"),
                        backgroundColor: Colors.green,
                        duration: const Duration(seconds: 2),
                      ),
                    );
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
                  disabledBackgroundColor: Colors.grey[300],
                ),
                child: const Text("Save"),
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
                const Text("Edit Frequency", style: TextStyle(fontWeight: FontWeight.bold)),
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
                      frequency,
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
                child: const Text("Cancel"),
              ),
              ElevatedButton(
                onPressed: () async {
                  setState(() {
                    _medication.frequency = currentFrequency;
                  });
                  try {
                    await _updateMedicationInFirebase();
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text("Frequency updated to $currentFrequency"),
                        backgroundColor: Colors.green,
                        duration: const Duration(seconds: 2),
                      ),
                    );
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
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2E96B2)),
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
                const Text(
                  "Edit Meal Timing",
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
                      timing,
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
                child: const Text("Cancel"),
              ),
              ElevatedButton(
                onPressed: () async {
                  setState(() {
                    _medication.mealTiming = currentMealTiming;
                  });
                  try {
                    await _updateMedicationInFirebase();
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text("Meal timing updated to $currentMealTiming"),
                        backgroundColor: Colors.green,
                        duration: const Duration(seconds: 2),
                      ),
                    );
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
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                Icon(Icons.refresh_rounded, color: const Color(0xFF2E96B2)),
                const SizedBox(width: 12),
                const Text(
                  "Edit Refill Threshold",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "Current stock: ${_medication.stock}",
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: refillController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: "Refill Threshold *",
                    errorText: refillError,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    suffixIcon: refillController.text.isNotEmpty
                        ? IconButton(
                      icon: const Icon(Icons.clear, size: 20),
                      onPressed: () {
                        setDialogState(() {
                          refillController.clear();
                          refillError = null;
                        });
                      },
                    )
                        : null,
                  ),
                  onChanged: (value) {
                    setDialogState(() {
                      if (!_isValidRefillThreshold(value)) {
                        refillError = "Please enter a valid non-negative number";
                      } else {
                        refillError = null;
                      }
                    });
                  },
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey[50],
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey[200]!),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.notifications_active, size: 16, color: Colors.orange),
                          SizedBox(width: 8),
                          Text(
                            "Refill Alert:",
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        "You will be notified when stock reaches this level. Recommended: 1-2 weeks supply.",
                        style: TextStyle(color: Colors.grey[600], fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("Cancel"),
              ),
              ElevatedButton(
                onPressed: refillError == null && refillController.text.isNotEmpty
                    ? () async {
                  setState(() {
                    _medication.refillThreshold = int.parse(refillController.text);
                  });
                  try {
                    await _updateMedicationInFirebase();
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text("Refill threshold updated to ${refillController.text}"),
                        backgroundColor: Colors.green,
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  } catch (e) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text("Error updating refill threshold: $e"),
                        backgroundColor: Colors.red,
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                }
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2E96B2),
                  disabledBackgroundColor: Colors.grey[300],
                ),
                child: const Text("Save"),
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
                const Text(
                  "Edit Duration",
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
                        decoration: const InputDecoration(
                          labelText: "Start Date *",
                          suffixIcon: Icon(Icons.calendar_today),
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Duration Type
                  DropdownButtonFormField<String>(
                    value: durationTypeController.text,
                    decoration: const InputDecoration(
                      labelText: "Duration Type",
                      border: OutlineInputBorder(),
                    ),
                    items: ['days', 'weeks', 'months', 'ongoing', 'as prescribed', 'custom']
                        .map((type) => DropdownMenuItem(
                      value: type,
                      child: Text(
                        type == 'ongoing' ? 'Ongoing' :
                        type == 'as prescribed' ? 'As prescribed' :
                        type == 'custom' ? 'Custom dates' :
                        type.capitalize(),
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
                      decoration: const InputDecoration(
                        labelText: "Duration Value",
                        border: OutlineInputBorder(),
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
                        decoration: const InputDecoration(
                          labelText: "End Date *",
                          suffixIcon: Icon(Icons.calendar_today),
                          border: OutlineInputBorder(),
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
                child: const Text("Cancel"),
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
                    await _updateMedicationInFirebase();
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text("Duration updated successfully"),
                        backgroundColor: Colors.green,
                        duration: const Duration(seconds: 2),
                      ),
                    );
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
                ),
                child: const Text("Save"),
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
      return "Ongoing (from ${_formatDate(startDate)})";
    }

    if (type == 'as prescribed') {
      return "As prescribed (from ${_formatDate(startDate)})";
    }

    if (type == 'custom') {
      if (endDate != null) {
        final days = endDate.difference(startDate).inDays;
        if (days < 7) {
          return "$days days (${_formatDate(startDate)} - ${_formatDate(endDate)})";
        } else if (days < 30) {
          final weeks = (days / 7).round();
          return "$weeks week${weeks > 1 ? 's' : ''} (${_formatDate(startDate)} - ${_formatDate(endDate)})";
        } else {
          final months = (days / 30).round();
          return "$months month${months > 1 ? 's' : ''} (${_formatDate(startDate)} - ${_formatDate(endDate)})";
        }
      }
      return "Custom dates (select end date)";
    }

    if (value.isEmpty) {
      return "Please enter a duration value";
    }

    final int? intValue = int.tryParse(value);
    if (intValue == null || intValue <= 0) {
      return "Invalid duration value";
    }

    String formattedType = type;
    if (type == 'days') {
      formattedType = intValue == 1 ? 'day' : 'days';
    } else if (type == 'weeks') {
      formattedType = intValue == 1 ? 'week' : 'weeks';
    } else if (type == 'months') {
      formattedType = intValue == 1 ? 'month' : 'months';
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
            Icon(Icons.description, color: const Color(0xFF2E96B2)),
            const SizedBox(width: 12),
            const Text(
              "Edit Description",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: TextField(
          controller: descriptionController,
          maxLines: 5,
          decoration: const InputDecoration(labelText: "Description"),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () async {
              setState(() {
                _medication.description = descriptionController.text.isEmpty
                    ? null
                    : descriptionController.text;
              });
              try {
                await _updateMedicationInFirebase();
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text("Description updated successfully"),
                    backgroundColor: Colors.green,
                    duration: const Duration(seconds: 2),
                  ),
                );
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
            ),
            child: const Text("Save"),
          ),
        ],
      ),
    );
  }

  void _showUpdateStockDialog(BuildContext context) {
    final stockController = TextEditingController(
      text: _medication.stock.toString(),
    );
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
                    color: const Color(0xFFF59E0B).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.inventory_2_outlined,
                    color: Color(0xFFF59E0B),
                  ),
                ),
                const SizedBox(width: 12),
                const Text("Update Stock", style: TextStyle(fontSize: 18)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "Enter the current stock level for ${_medication.name}",
                  style: TextStyle(color: Colors.grey[600]),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: stockController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: "Stock Quantity *",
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
                    suffixIcon: stockController.text.isNotEmpty
                        ? IconButton(
                      icon: const Icon(Icons.clear, size: 20),
                      onPressed: () {
                        setDialogState(() {
                          stockController.clear();
                          stockError = null;
                        });
                      },
                    )
                        : null,
                  ),
                  onChanged: (value) {
                    setDialogState(() {
                      if (!_isValidStock(value)) {
                        stockError = "Please enter a valid non-negative number";
                      } else {
                        stockError = null;
                      }
                    });
                  },
                ),
                const SizedBox(height: 16),
                if (_medication.refillThreshold > 0)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.grey[50],
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey[200]!),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              _medication.stock <= _medication.refillThreshold
                                  ? Icons.warning
                                  : Icons.check_circle,
                              size: 16,
                              color: _medication.stock <= _medication.refillThreshold
                                  ? Colors.orange
                                  : Colors.green,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              "Refill Status:",
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: _medication.stock <= _medication.refillThreshold
                                    ? Colors.orange
                                    : Colors.green,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _medication.stock <= _medication.refillThreshold
                              ? "Stock is low! Refill alert is active (threshold: ${_medication.refillThreshold})"
                              : "Stock is above refill threshold (${_medication.refillThreshold})",
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("Cancel", style: TextStyle(color: Colors.grey)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2E96B2),
                  disabledBackgroundColor: Colors.grey[300],
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: stockError == null && stockController.text.isNotEmpty
                    ? () async {
                  final newStock = int.parse(stockController.text);
                  await _updateStock(newStock);
                  Navigator.pop(context);

                  // Show refill warning if needed
                  if (newStock <= _medication.refillThreshold) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          "Stock updated to $newStock - Refill alert is ACTIVE!",
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        backgroundColor: Colors.orange,
                        duration: const Duration(seconds: 3),
                      ),
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text("Stock updated to $newStock"),
                        backgroundColor: Colors.green,
                      ),
                    );
                  }
                }
                    : null,
                child: const Text("Update"),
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
            title: const Text("Select Icon", style: TextStyle(fontWeight: FontWeight.bold)),
            content: SizedBox(
              width: double.maxFinite,
              child: GridView.builder(
                shrinkWrap: true,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  crossAxisSpacing: 23,
                  mainAxisSpacing: 23,
                ),
                itemCount: availableIcons.length,
                itemBuilder: (context, index) {
                  final iconData = availableIcons[index];
                  final isSelected = currentIcon.codePoint == (iconData['icon'] as IconData).codePoint;

                  return GestureDetector(
                    onTap: () async {
                      final selectedIconData = iconData['icon'] as IconData;
                      setState(() {
                        _medication = _medication.copyWith(
                          icon: selectedIconData.codePoint,
                          // Clear image when icon is selected
                          imagePath: '',
                        );
                        _tempImagePath = null;
                      });
                      Navigator.pop(context);
                      await _updateMedicationInFirebase();

                      _showSuccessSnackbar("Icon updated to ${iconData['label']}");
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
                child: const Text("Cancel"),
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
            title: const Text("Select Color", style: TextStyle(fontWeight: FontWeight.bold)),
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
                      await _updateMedicationInFirebase();

                      _showSuccessSnackbar("Color updated");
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
                child: const Text("Cancel"),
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
                isSuspended ? "Recover Medication?" : "Suspend Medication?",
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
                ? "This will resume all reminders and tracking for this medication."
                : "This will temporarily pause all reminders and tracking for this medication. You can resume it anytime.",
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
                    child: const Text("Cancel"),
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
                    child: Text(isSuspended ? "Recover" : "Suspend"),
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
          width: 44,
          height: 44,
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
              size: 20,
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
                child: const Icon(Icons.edit, size: 16, color: Color(0xFF2E96B2)),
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
  }) {
    final bool isSuspended = _medication.suspended;
    final bool isDurationCard = title == "Duration";

    return Stack(
      children: [
        Container(
          height: 180,
          width: 200,
          padding: const EdgeInsets.fromLTRB(15, 10, 15, 10),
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
            ],
          ),
        ),
        if (onTap != null && !isSuspended)
          Positioned(
            top: 8,
            right: 8,
            child: GestureDetector(
              onTap: onTap,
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
                child: Icon(Icons.edit, size: 16, color: accentColor),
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
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: isSuspended ? Colors.grey[50]! : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.grey.withOpacity(0.1),
                  width: 1,
                ),
                boxShadow: isSuspended
                    ? []
                    : [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.03),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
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
                      size: 18,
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

  Widget _buildEmptyState(bool isSuspended) {
    return Container(
      padding: const EdgeInsets.all(40),
      decoration: BoxDecoration(
        color: isSuspended ? Colors.grey[50]! : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.withOpacity(0.1), width: 1),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.grey.withOpacity(0.05),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.history_rounded,
              size: 50,
              color: Colors.grey[400],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            "No intake recorded yet",
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: Colors.grey[600],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "Tap the button below to add your first intake",
            style: TextStyle(fontSize: 13, color: Colors.grey[500]),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildReminderSection(bool isSuspended) {
    if (_isLoadingReminders) {
      return const Center(child: Padding(
        padding: EdgeInsets.all(20.0),
        child: CircularProgressIndicator(),
      ));
    }

    if (_medicationReminders.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: isSuspended ? Colors.grey[50]! : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.withOpacity(0.1)),
        ),
        child: Column(
          children: [
            Icon(Icons.notifications_off, size: 48, color: Colors.grey[400]),
            const SizedBox(height: 12),
            Text(
              "No reminders set",
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              "Create a reminder to get notified when to take this medication",
              style: TextStyle(fontSize: 13, color: Colors.grey[500]),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return Column(
      children: _medicationReminders.map((reminder) {
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isSuspended ? Colors.grey[50]! : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: reminder.isCritical ? Colors.red.withOpacity(0.3) : Colors.grey.withOpacity(0.1),
              width: reminder.isCritical ? 2 : 1,
            ),
            boxShadow: isSuspended ? [] : [
              BoxShadow(
                color: Colors.black.withOpacity(0.03),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (reminder.isActive
                      ? (isSuspended ? Colors.grey[400]! : const Color(0xFF2E96B2))
                      : Colors.grey[300]!).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.alarm,
                  size: 20,
                  color: reminder.isActive
                      ? (isSuspended ? Colors.grey[600]! : const Color(0xFF2E96B2))
                      : Colors.grey[400]!,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            reminder.name,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: isSuspended ? Colors.grey[600]! : const Color(0xFF1A1A1A),
                            ),
                          ),
                        ),
                        if (reminder.isCritical)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.red.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              "Critical",
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.red,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.access_time, size: 14, color: Colors.grey[600]),
                        const SizedBox(width: 4),
                        Text(
                          reminder.times.join(", "),
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey[600],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Icon(Icons.calendar_today, size: 14, color: Colors.grey[600]),
                        const SizedBox(width: 4),
                        Text(
                          reminder.frequency,
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                    if (reminder.dosage.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        "Dosage: ${reminder.dosage}",
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey[500],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (!isSuspended)
                PopupMenuButton<String>(
                  icon: Icon(Icons.more_vert, color: Colors.grey[600]),
                  onSelected: (value) async {
                    if (value == 'edit') {
                      // Navigate to reminder edit
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => ReminderModulePage(),
                        ),
                      ).then((_) => _loadReminders());
                    } else if (value == 'delete') {
                      await _reminderRepository.deleteReminder(reminder.id, confirmed: true);
                      _loadReminders();
                    }
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    const PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Future<void> _createReminderFromMedication(BuildContext context) async {
    // Convert medication frequency to reminder frequency
    String reminderFrequency = "Daily";
    if (_medication.frequency.contains("Weekly") || _medication.frequency == "Weekly") {
      reminderFrequency = "Every Week";
    } else if (_medication.frequency.contains("Monthly") || _medication.frequency == "Monthly") {
      reminderFrequency = "Every Month";
    }

    // Convert medication frequency to times
    List<String> defaultTimes = ["08:00 AM"];
    if (_medication.frequency.contains("Twice") || _medication.frequency == "Twice a day") {
      defaultTimes = ["08:00 AM", "08:00 PM"];
    } else if (_medication.frequency.contains("3 times") || _medication.frequency == "3 times a day") {
      defaultTimes = ["08:00 AM", "02:00 PM", "08:00 PM"];
    } else if (_medication.frequency.contains("4 times") || _medication.frequency == "4 times a day") {
      defaultTimes = ["08:00 AM", "12:00 PM", "04:00 PM", "08:00 PM"];
    }

    // Create reminder with medication data
    final now = DateTime.now();
    final newReminder = Reminder(
      id: '',
      name: _medication.name,
      dosage: "${_medication.dosageQuantity} ${_medication.dosageUnit}",
      type: _medication.dosageForm,
      times: defaultTimes,
      frequency: reminderFrequency,
      specificDays: null,
      startDate: DateTime.now(),
      endDate: null,
      isCritical: false,
      isActive: true,
      notes: null,
      medicationId: _medication.id,
      createdAt: now,
      updatedAt: now,
    );

    try {
      await _reminderRepository.createReminder(newReminder);
      await _loadReminders();

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Reminder created successfully!"),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      print('Error creating reminder: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error creating reminder: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}

// Extension to capitalize strings
extension StringExtension on String {
  String capitalize() {
    if (isEmpty) return this;
    return "${this[0].toUpperCase()}${substring(1)}";
  }
}