import 'dart:async';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../home.dart';
import '../services/firebase_service.dart';
import 'medicationDetails.dart';
import 'medicationManagement/addName.dart';
import 'medicationModel.dart';
import 'medicationReport.dart';
import '../services/app_localizations.dart';
import '../ReminderModule/reminderRepository.dart';


class MedicationHomePage extends StatefulWidget {
  final String? targetUserId;
  final String? targetUserName;
  final String accessLevel;

  const MedicationHomePage({
    super.key, 
    this.targetUserId,
    this.targetUserName,
    this.accessLevel = 'manage',
  });

  @override
  State<MedicationHomePage> createState() => _MedicationHomePageState();
}

class _MedicationHomePageState extends State<MedicationHomePage> {
  List<Medication> _medications = [];
  bool _isLoading = true;
  String searchQuery = "";
  String selectedCategory = "All";
  bool showLowStockOnly = false;
  bool showSuspendedOnly = false;
  final ReminderRepository _reminderRepo = ReminderRepository();
  final ScrollController _scrollController = ScrollController();
  bool _showScrollToTop = false;
  StreamSubscription<List<Medication>>? _medicationSub;

  @override
  void initState() {
    super.initState();
    _listenToMedications();
    _scrollController.addListener(() {
      if (_scrollController.offset > 400 && !_showScrollToTop) {
        setState(() => _showScrollToTop = true);
      } else if (_scrollController.offset <= 400 && _showScrollToTop) {
        setState(() => _showScrollToTop = false);
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _medicationSub?.cancel();
    super.dispose();
  }

  void _scrollToTop() {
    _scrollController.animateTo(0,
        duration: const Duration(milliseconds: 500), curve: Curves.easeInOut);
  }

  void _listenToMedications() {
    _medicationSub?.cancel();
    _medicationSub = FirebaseService.getMedicationsStream(userId: widget.targetUserId)
        .listen((meds) {
      if (mounted) {
        setState(() {
          _medications = meds;
          _isLoading = false;
        });
      }
    }, onError: (e) {
      print("Error in medication stream: $e");
      if (mounted) setState(() => _isLoading = false);
    });
  }

  Future<void> _loadMedications() async {
    setState(() => _isLoading = true);
    try {
      final userId = widget.targetUserId;
      print("Loading medications for user: ${userId ?? 'Current User'}");
      final medications = await FirebaseService.getMedicationsFromFirebase(userId: userId);
      setState(() {
        _medications = medications.cast<Medication>();
        _isLoading = false;
      });
    } catch (e) {
      print("Error loading medications: $e");
      setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteMedication(String medicationId) async {
    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception("No user logged in");
      final userId = widget.targetUserId ?? user.uid;

      // 1. Delete associated reminders first
      final associatedReminders = await _reminderRepo.getReminders(medicationId: medicationId);
      for (var reminder in associatedReminders) {
        await _reminderRepo.deleteReminder(reminder.id, confirmed: true);
      }

      // 2. Delete the medication
      await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('medications')
          .doc(medicationId)
          .delete();

      // await _loadMedications(); // Stream handles this
    } catch (e) {
      print("Error deleting medication: $e");
      rethrow;
    }
  }

  Future<void> _toggleSuspensionStatus(Medication medication) async {
    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception("No user logged in");
      final userId = widget.targetUserId ?? user.uid;

      print("Toggling suspension for medication: ${medication.id} under user: $userId (Current Auth User: ${user.uid})");

      final newSuspendedStatus = !medication.suspended;

      await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('medications')
          .doc(medication.id)
          .update({
        'suspended': newSuspendedStatus,
        'suspendedDate': newSuspendedStatus ? Timestamp.now() : null,
      });

      // await _loadMedications(); // Stream handles this

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "${medication.name} ${newSuspendedStatus ? AppLocalizations.of(context)!.translate('medication_suspended_msg') : AppLocalizations.of(context)!.translate('medication_recovered_msg')}",
          ),
          backgroundColor: newSuspendedStatus ? Colors.orange : Colors.green,
        ),
      );
    } catch (e) {
      print("Error updating suspension status: $e");
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.translate('status_update_failed')),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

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

  // Helper method to format dosage quantity based on unit
  String _formatDosage(double quantity, String unit) {
    final cleanUnit = unit.toLowerCase();
    // List of units that should be displayed as integers when possible
    final integerUnits = [
      'tablet(s)',
      'capsule(s)',
      'application(s)',
      'pill(s)',
      'patch',
      'puff(s)',
      'spray(s)',
      'drops'
    ];

    if (integerUnits.contains(cleanUnit)) {
      if (quantity % 1 == 0) {
        return quantity.toInt().toString();
      }
    }
    // For ml, mg, etc., or if not a whole number, return as is (double string)
    return quantity.toString();
  }

  String _formatStockValue(double value) {
     return value % 1 == 0 ? value.toInt().toString() : value.toString();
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

  String _formatStockWithBottles(Medication med) {
    if (med.packageSize != null && med.packageSize! > 0 && med.stock >= med.packageSize! && med.stock % med.packageSize! == 0) {
      final bottles = (med.stock / med.packageSize!).toInt();
      final size = med.packageSize!.toInt();
      final unit = _getLocalizedUnit(med.dosageUnit);
      final bottleStr = AppLocalizations.of(context)!.translate('bottle');
      final s = AppLocalizations.of(context)!.locale.languageCode == 'zh' ? '' : '(s)';
      return "$bottles $bottleStr$s";
    }
    return "${_formatStockValue(med.stock)} ${_getLocalizedUnit(med.dosageUnit)}";
  }

  // Method to build medication image/icon with minimal design
  Widget _buildMedicationImage(Medication med, bool isSuspended) {
    // Check for image path first
    String? imagePathToUse = med.imagePath;

    // Check if imagePath is a network URL
    if (imagePathToUse.isNotEmpty &&
        (imagePathToUse.startsWith('http://') || imagePathToUse.startsWith('https://'))) {
      return Container(
        width: 65,
        height: 65,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.network(
            imagePathToUse,
            width: 65,
            height: 65,
            fit: BoxFit.cover,
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return Center(
                child: CircularProgressIndicator(
                  value: loadingProgress.expectedTotalBytes != null
                      ? loadingProgress.cumulativeBytesLoaded /
                      loadingProgress.expectedTotalBytes!
                      : null,
                  strokeWidth: 2,
                ),
              );
            },
            errorBuilder: (context, error, stackTrace) {
              // If image fails to load, show icon
              return _buildMedicationIcon(med, isSuspended);
            },
          ),
        ),
      );
    }
    // Check if imagePath is a local file path
    else if (imagePathToUse.isNotEmpty) {
      try {
        final file = File(imagePathToUse);
        if (file.existsSync()) {
          return Container(
            width: 65,
            height: 65,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(
                file,
                width: 65,
                height: 65,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return _buildMedicationIcon(med, isSuspended);
                },
              ),
            ),
          );
        } else {
          return _buildMedicationIcon(med, isSuspended);
        }
      } catch (e) {
        return _buildMedicationIcon(med, isSuspended);
      }
    }

    // No image, show icon
    return _buildMedicationIcon(med, isSuspended);
  }

  // Method to build medication icon with minimal design
  Widget _buildMedicationIcon(Medication med, bool isSuspended) {
    return Container(
      width: 65,
      height: 65,
      decoration: BoxDecoration(
        color: isSuspended ? Colors.grey[300] : _getColorFromValue(med.color).withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        child: Icon(
          _getIconFromCodePoint(med.icon),
          size: 40,
          color: isSuspended ? Colors.grey[600] : _getColorFromValue(med.color),
        ),
      ),
    );
  }

  // Keep your original category icons for category chips
  IconData getCategoryIcon(String category) {
    switch (category) {
      case "Pain Relief":
        return Icons.healing;
      case "Antibiotics":
        return Icons.vaccines;
      case "Vitamins":
        return Icons.energy_savings_leaf;
      case "Heart & BP":
        return Icons.favorite;
      case "Diabetes":
        return Icons.water_drop;
      default:
        return Icons.medication;
    }
  }

  // Keep your original category colors for category chips
  Color getCategoryColor(String category) {
    switch (category) {
      case "Pain Relief":
        return Color(0xFFFF6B6B);
      case "Antibiotics":
        return Color(0xFF4ECDC4);
      case "Vitamins":
        return Color(0xFFFFE66D);
      case "Heart & BP":
        return Color(0xFFFF6B9D);
      case "Diabetes":
        return Color(0xFF95E1D3);
      default:
        return Color(0xFF2E96B2);
    }
  }

  List<Medication> searchMedications(String query) {
    if (query.isEmpty) return _medications;

    final lowercaseQuery = query.toLowerCase();

    return _medications.where((med) {
      final nameMatch = med.name.toLowerCase().contains(lowercaseQuery);
      final categoryMatch = med.categories.any((c) => c.toLowerCase().contains(lowercaseQuery));
      final categoryKeywordsMatch = med.categories.any((c) => _matchesCategoryKeywords(c, lowercaseQuery));
      return nameMatch || categoryMatch || categoryKeywordsMatch;
    }).toList();
  }

  bool _matchesCategoryKeywords(String? category, String query) {
    if (category == null) return false;
    final categoryMap = {
      "diabetes": ["diabetes", "sugar", "glucose", "metformin", "insulin"],
      "pain relief": ["pain", "relief", "headache", "ache", "ibuprofen", "aspirin"],
      "antibiotics": ["antibiotics", "infection", "bacterial", "amoxicillin"],
      "vitamins": ["vitamins", "vitamin", "supplement", "health"],
      "heart & bp": ["heart", "blood pressure", "bp", "pressure", "cardio"],
    };
    final categoryLower = category.toLowerCase();
    final keywords = categoryMap[categoryLower];
    if (keywords != null) {
      return keywords.any((keyword) => keyword.contains(query) || query.contains(keyword));
    }
    return false;
  }

  void _showFilterMenu() {
    showModalBottomSheet(
      context: context,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (context) {
        return Container(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              SizedBox(height: 20),
              Text(
                AppLocalizations.of(context)!.translate('filter_title'),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[800],
                ),
              ),
              SizedBox(height: 16),

              // Low Stock Filter
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: showLowStockOnly ? Colors.orange.withOpacity(0.1) : Colors.grey.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.warning_amber_rounded,
                    color: showLowStockOnly ? Colors.orange : Colors.grey,
                  ),
                ),
                title: Text(
                  AppLocalizations.of(context)!.translate('filter_low_stock'),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  AppLocalizations.of(context)!.translate('filter_low_stock_subtitle'),
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
                trailing: Switch(
                  value: showLowStockOnly,
                  activeColor: Colors.orange,
                  onChanged: (value) {
                    setState(() {
                      showLowStockOnly = value;
                      if (value) showSuspendedOnly = false;
                    });
                    Navigator.pop(context);
                  },
                ),
                onTap: () {
                  setState(() {
                    showLowStockOnly = !showLowStockOnly;
                    if (showLowStockOnly) showSuspendedOnly = false;
                  });
                  Navigator.pop(context);
                },
              ),

              Divider(height: 20),

              // Suspended Filter
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: showSuspendedOnly ? Colors.grey.withOpacity(0.2) : Colors.grey.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.pause_circle_outline,
                    color: showSuspendedOnly ? Colors.grey[700] : Colors.grey,
                  ),
                ),
                title: Text(
                  AppLocalizations.of(context)!.translate('filter_suspended'),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                   AppLocalizations.of(context)!.translate('filter_suspended_subtitle'),
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
                trailing: Switch(
                  value: showSuspendedOnly,
                  activeColor: Colors.grey[700],
                  onChanged: (value) {
                    setState(() {
                      showSuspendedOnly = value;
                      if (value) showLowStockOnly = false;
                    });
                    Navigator.pop(context);
                  },
                ),
                onTap: () {
                  setState(() {
                    showSuspendedOnly = !showSuspendedOnly;
                    if (showSuspendedOnly) showLowStockOnly = false;
                  });
                  Navigator.pop(context);
                },
              ),

              SizedBox(height: 20),

              // Clear Filters Button
              if (showLowStockOnly || showSuspendedOnly || selectedCategory != "All")
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      setState(() {
                        showLowStockOnly = false;
                        showSuspendedOnly = false;
                        selectedCategory = "All";
                      });
                      Navigator.pop(context);
                    },
                    icon: Icon(Icons.clear_all, size: 20),
                    label: Text(AppLocalizations.of(context)!.translate('clear_filters')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Color(0xFF2E96B2),
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    var meds = searchMedications(searchQuery);

    // Apply category filter
    if (selectedCategory != "All") {
      meds = meds.where((med) =>
      med.categories.contains(selectedCategory) ||
          (med.categories.isEmpty && selectedCategory == "Other")
      ).toList();
    }

    // Apply status filter: Exclude suspended unless specifically requested
    if (showSuspendedOnly) {
      meds = meds.where((med) => med.suspended).toList();
    } else {
      // By default (Total view) or Low Stock view, hide suspended medications
      meds = meds.where((med) => !med.suspended).toList();
      if (showLowStockOnly) {
        meds = meds.where((med) => med.stock <= med.refillThreshold).toList();
      }
    }

    // Sort: critical stock first, then low stock, then alphabetical
    meds.sort((a, b) {
      // Critical stock
      final aCritical = a.stock <= (a.refillThreshold * 0.5);
      final bCritical = b.stock <= (b.refillThreshold * 0.5);
      if (aCritical && !bCritical) return -1;
      if (!aCritical && bCritical) return 1;

      // Then low stock
      final aLowStock = a.stock <= a.refillThreshold;
      final bLowStock = b.stock <= b.refillThreshold;
      if (aLowStock && !bLowStock) return -1;
      if (!aLowStock && bLowStock) return 1;

      // Default to alphabetical
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    final totalMeds = _medications.where((m) => !m.suspended).length;
    final lowStockCount = _medications.where((m) => m.stock <= m.refillThreshold && !m.suspended).length;
    final suspendedCount = _medications.where((m) => m.suspended).length;

    // Dynamically build all category chips
    final allCategories = ["All"] +
        _medications.expand((m) => m.categories).toSet().toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      body: Stack(
        children: [
          CustomScrollView(
            controller: _scrollController,
            physics: const ClampingScrollPhysics(),
            slivers: [
              // Header & Statistics
              SliverToBoxAdapter(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF2E96B2), Color(0xFF3AA8C6)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(40),
                      bottomRight: Radius.circular(40),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF2E96B2).withOpacity(0.3),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Top Bar
                          Row(
                            children: [
                              _buildModernBackButton(),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                                  child: Text(
                                    AppLocalizations.of(context)!.translate('my_medications'),
                                    textAlign: TextAlign.center,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 23,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ),
                              ),
                              _buildModernReportButton(),
                            ],
                          ),
                          const SizedBox(height: 24),
                          // Statistics Cards
                          Row(
                            children: [
                              Expanded(
                                child: _buildStatCard(
                                  icon: Icons.medication_liquid,
                                  count: totalMeds.toString(),
                                  label: AppLocalizations.of(context)!.translate('total'),
                                  color: const Color(0xFF2E7D32), // Green
                                  isActive: !showLowStockOnly && !showSuspendedOnly,
                                  onTap: () {
                                    setState(() {
                                      showLowStockOnly = false;
                                      showSuspendedOnly = false;
                                    });
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _buildStatCard(
                                  icon: Icons.warning_amber_rounded,
                                  count: lowStockCount.toString(),
                                  label: AppLocalizations.of(context)!.translate('low_stock'),
                                  color: Colors.orange[800]!,
                                  isActive: showLowStockOnly,
                                  onTap: () {
                                    setState(() {
                                      showLowStockOnly = !showLowStockOnly;
                                      if (showLowStockOnly) showSuspendedOnly = false;
                                    });
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _buildStatCard(
                                  icon: Icons.pause_circle_outline_rounded,
                                  count: suspendedCount.toString(),
                                  label: AppLocalizations.of(context)!.translate('suspended'),
                                  color: Colors.blueGrey[600]!,
                                  isActive: showSuspendedOnly,
                                  onTap: () {
                                    setState(() {
                                      showSuspendedOnly = !showSuspendedOnly;
                                      if (showSuspendedOnly) showLowStockOnly = false;
                                    });
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Search Bar & Filter Section
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    if (_isLoading)
                      const LinearProgressIndicator(
                        backgroundColor: Color(0xFF2E96B2),
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                        minHeight: 2,
                      ),
                    
                    // Search Bar
                    Container(
                      margin: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.05),
                            blurRadius: 20,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: TextField(
                        decoration: InputDecoration(
                          hintText: AppLocalizations.of(context)!.translate('search_hint'),
                          prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF2E96B2), size: 28),
                          suffixIcon: searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: Icon(Icons.clear_rounded, color: Colors.grey[400], size: 20),
                                  onPressed: () => setState(() => searchQuery = ""),
                                )
                              : null,
                          border: InputBorder.none,
                          hintStyle: TextStyle(color: Colors.grey[400], fontSize: 16),
                          contentPadding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                        onChanged: (v) => setState(() => searchQuery = v),
                      ),
                    ),

                    // Category Chips
                    Container(
                      height: 50,
                      margin: const EdgeInsets.only(bottom: 16),
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        itemCount: allCategories.length,
                        itemBuilder: (context, index) {
                          final category = allCategories[index];
                          final isSelected = selectedCategory == category;

                          return GestureDetector(
                            onTap: () => setState(() => selectedCategory = category),
                            child: Container(
                              margin: const EdgeInsets.only(right: 12),
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                              decoration: BoxDecoration(
                                gradient: isSelected
                                    ? const LinearGradient(colors: [Color(0xFF2E96B2), Color(0xFF3AA8C6)])
                                    : null,
                                color: isSelected ? null : Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                    color: isSelected
                                        ? const Color(0xFF2E96B2).withOpacity(0.3)
                                        : Colors.black.withOpacity(0.05),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  Icon(getCategoryIcon(category),
                                      size: 20, color: isSelected ? Colors.white : const Color(0xFF2E96B2)),
                                  const SizedBox(width: 8),
                                  Text(category,
                                      style: TextStyle(
                                          color: isSelected ? Colors.white : const Color(0xFF2E96B2),
                                          fontWeight: FontWeight.w600,
                                          fontSize: 14)),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),

                    // Results Count Header
                    Padding(
                      padding: const EdgeInsets.fromLTRB(28, 0, 28, 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                showLowStockOnly
                                    ? AppLocalizations.of(context)!.translate('header_low_stock')
                                    : showSuspendedOnly
                                        ? AppLocalizations.of(context)!.translate('header_suspended_meds')
                                        : selectedCategory == "All"
                                            ? AppLocalizations.of(context)!.translate('header_all_meds')
                                            : selectedCategory,
                                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.grey[800]),
                              ),
                              if (searchQuery.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text('${AppLocalizations.of(context)!.translate('search_prefix')} "$searchQuery"',
                                      style: const TextStyle(fontSize: 12, color: Color(0xFF2E96B2), fontWeight: FontWeight.w500)),
                                ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2E96B2),
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF2E96B2).withOpacity(0.3),
                                  blurRadius: 8,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Text(
                              "${meds.length} ${meds.length == 1 ? AppLocalizations.of(context)!.translate('item_count') : AppLocalizations.of(context)!.translate('items_count')}",
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Medication List
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                sliver: meds.isEmpty && !_isLoading
                    ? SliverFillRemaining(
                        hasScrollBody: false,
                        child: _buildEmptyState(),
                      )
                    : SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final med = meds[index];
                            final lowStock = med.stock <= med.refillThreshold;
                            final criticalStock = med.stock <= (med.refillThreshold * 0.5);
                            final isSuspended = med.suspended;

                            return Container(
                              margin: const EdgeInsets.only(bottom: 20),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(24),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.06),
                                    blurRadius: 16,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: Material(
                                color: Colors.transparent,
                                borderRadius: BorderRadius.circular(24),
                                child: InkWell(
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => MedicationDetailPage(
                                          medication: med,
                                          onMedicationUpdated: _loadMedications,
                                          accessLevel: widget.accessLevel,
                                          targetUserId: widget.targetUserId,
                                        ),
                                      ),
                                    );
                                  },
                                  borderRadius: BorderRadius.circular(24),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(24),
                                    child: IntrinsicHeight(
                                      child: Row(
                                        children: [
                                          // Status Strip
                                          Container(
                                            width: 8,
                                            decoration: BoxDecoration(
                                              color: isSuspended
                                                  ? Colors.grey[400]
                                                  : criticalStock
                                                      ? const Color(0xFFFF5252)
                                                      : lowStock
                                                          ? Colors.orangeAccent
                                                          : const Color(0xFF43A047), // Green for Normal stock
                                            ),
                                          ),

                                          Expanded(
                                            child: Padding(
                                              padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
                                              child: Row(
                                                crossAxisAlignment: CrossAxisAlignment.center,
                                                children: [
                                                  Container(
                                                    decoration: BoxDecoration(
                                                      boxShadow: [
                                                        BoxShadow(
                                                          color: Colors.black.withOpacity(0.08),
                                                          blurRadius: 10,
                                                          offset: const Offset(0, 4),
                                                        ),
                                                      ],
                                                    ),
                                                    child: _buildMedicationImage(med, isSuspended),
                                                  ),
                                                  const SizedBox(width: 18),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment: CrossAxisAlignment.start,
                                                      children: [
                                                        Text(
                                                          med.name,
                                                          style: TextStyle(
                                                            fontWeight: FontWeight.w800,
                                                            fontSize: 19,
                                                            height: 1.2,
                                                            color: isSuspended ? Colors.grey[600] : const Color(0xFF1A1A1A),
                                                            letterSpacing: -0.5,
                                                          ),
                                                        ),
                                                        const SizedBox(height: 10),
                                                        Container(
                                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                                          decoration: BoxDecoration(
                                                            color: isSuspended
                                                                ? Colors.grey.withOpacity(0.12)
                                                                : criticalStock
                                                                    ? Colors.red.withOpacity(0.08)
                                                                    : lowStock
                                                                        ? Colors.orange.withOpacity(0.08)
                                                                        : Colors.green.withOpacity(0.08),
                                                            borderRadius: BorderRadius.circular(10),
                                                          ),
                                                          child: Text(
                                                            "${AppLocalizations.of(context)!.translate('stock')}: ${_formatStockWithBottles(med)}",
                                                            style: TextStyle(
                                                              color: isSuspended
                                                                  ? Colors.grey[700]
                                                                  : criticalStock
                                                                      ? Colors.red[700]
                                                                      : lowStock
                                                                          ? Colors.orange[800]
                                                                          : const Color(0xFF2E7D32),
                                                              fontWeight: FontWeight.w700,
                                                              fontSize: 13,
                                                            ),
                                                          ),
                                                        ),
                                                        const SizedBox(height: 12),
                                                        Wrap(
                                                          spacing: 6,
                                                          runSpacing: 6,
                                                          children: med.categories.take(3).map((c) => Container(
                                                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                                                decoration: BoxDecoration(
                                                                  color: Colors.grey[100],
                                                                  borderRadius: BorderRadius.circular(8),
                                                                  border: Border.all(color: Colors.grey[200]!),
                                                                ),
                                                                child: Text(
                                                                  c,
                                                                  style: TextStyle(
                                                                    color: Colors.grey[600],
                                                                    fontSize: 11,
                                                                    fontWeight: FontWeight.w600,
                                                                  ),
                                                                ),
                                                              )).toList(),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          if (widget.accessLevel == 'manage' || isSuspended)
                                            Padding(
                                              padding: const EdgeInsets.only(left: 12, right: 16),
                                              child: Column(
                                                mainAxisAlignment: MainAxisAlignment.center,
                                                children: [
                                                  if (isSuspended)
                                                    Padding(
                                                      padding: const EdgeInsets.only(bottom: 6),
                                                      child: Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                        decoration: BoxDecoration(
                                                          color: Colors.grey[200],
                                                          borderRadius: BorderRadius.circular(6),
                                                        ),
                                                        child: Text(
                                                          AppLocalizations.of(context)!.translate('suspended_status').toUpperCase(),
                                                          style: TextStyle(
                                                            color: Colors.grey[600],
                                                            fontWeight: FontWeight.w900,
                                                            fontSize: 9,
                                                            letterSpacing: 0.5,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  if (widget.accessLevel == 'manage')
                                                    InkWell(
                                                      onTap: () => _showDeleteDialog(med),
                                                      borderRadius: BorderRadius.circular(12),
                                                      child: Container(
                                                        padding: const EdgeInsets.all(10),
                                                        decoration: BoxDecoration(
                                                          color: Colors.red.withOpacity(0.05),
                                                          borderRadius: BorderRadius.circular(12),
                                                        ),
                                                        child: Icon(Icons.delete_outline_rounded,
                                                            color: Colors.red[300], size: 28),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                          childCount: meds.length,
                        ),
                      ),
              ),
            ],
          ),

          // Scroll to Top Button
          Positioned(
            bottom: 24,
            right: 24,
            child: AnimatedOpacity(
              opacity: _showScrollToTop ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 300),
              child: FloatingActionButton(
                onPressed: _scrollToTop,
                backgroundColor: const Color(0xFF2E96B2),
                child: const Icon(Icons.arrow_upward, color: Colors.white),
              ),
            ),
          ),

          // Add Medication Button
          if (widget.accessLevel == 'manage')
            Positioned(
              bottom: 24,
              right: _showScrollToTop ? 96 : 24, // Move if scroll button is visible
              child: FloatingActionButton.extended(
                elevation: 4,
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => AddMedicationNamePage(
                        targetUserId: widget.targetUserId,
                      ),
                    ),
                  );
                  // await _loadMedications(); // No longer needed with Stream
                },
                backgroundColor: const Color(0xFF2E96B2).withOpacity(0.95),
                icon: const Icon(Icons.add_rounded, color: Colors.white, size: 28),
                label: Text(
                  AppLocalizations.of(context)!.translate('add'),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // Modern Back Button Widget
  Widget _buildModernBackButton() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          if (Navigator.canPop(context)) {
            Navigator.pop(context);
          } else {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const HomePage()),
            );
          }
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 50,
          height: 50,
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
          child: const Center(
            child: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Color(0xFF1A1A1A),
              size: 26,
            ),
          ),
        ),
      ),
    );
  }


  // Modern Report Button Widget
  Widget _buildModernReportButton() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => MedicationReportPage(medications: _medications),
            ),
          );
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 50,
          height: 50,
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
          child: const Center(
            child: Icon(
              Icons.analytics_outlined,
              color: Color(0xFF2E96B2),
              size: 26,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required String count,
    required String label,
    required Color color,
    VoidCallback? onTap,
    bool isActive = false,
  }) {
    // Optimized for 3-card layout
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          decoration: BoxDecoration(
            color: isActive ? Colors.white : Colors.white.withOpacity(0.6),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isActive ? color : Colors.grey.withOpacity(0.15),
              width: isActive ? 2.5 : 1,
            ),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: color.withOpacity(0.2),
                      blurRadius: 15,
                      offset: const Offset(0, 8),
                    )
                  ]
                : [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.03),
                      blurRadius: 5,
                      offset: const Offset(0, 2),
                    )
                  ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isActive ? color.withOpacity(0.12) : Colors.grey.withOpacity(0.08),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  color: isActive ? color : Colors.grey[400],
                  size: 20,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                count,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: isActive ? Colors.black87 : Colors.grey[500],
                  height: 1,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: isActive ? color.withOpacity(0.8) : Colors.grey[400],
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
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

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(
            color: Color(0xFF2E96B2),
          ),
          SizedBox(height: 16),
          Text(
            AppLocalizations.of(context)!.translate('loading_medications'),
            style: TextStyle(
              color: Colors.grey[600],
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                color: const Color(0xFF2E96B2).withOpacity(0.1),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF2E96B2).withOpacity(0.2), width: 2),
              ),
              child: Icon(
                showLowStockOnly
                    ? Icons.inventory_2_outlined
                    : showSuspendedOnly
                        ? Icons.pause_circle_outline_rounded
                        : (searchQuery.isNotEmpty || selectedCategory != "All")
                            ? Icons.search_off_rounded
                            : Icons.medication_outlined,
                size: 70,
                color: const Color(0xFF2E96B2).withOpacity(0.6),
              ),
            ),
            const SizedBox(height: 32),
            Text(
              showLowStockOnly
                  ? AppLocalizations.of(context)!.translate('no_low_stock_medications')
                  : showSuspendedOnly
                      ? AppLocalizations.of(context)!.translate('no_suspended_medications')
                      : searchQuery.isNotEmpty || selectedCategory != "All"
                          ? AppLocalizations.of(context)!.translate('no_medications_found')
                          : AppLocalizations.of(context)!.translate('no_medications_yet'),
              style: TextStyle(
                fontSize: 22,
                color: Colors.grey[800],
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              showLowStockOnly
                  ? AppLocalizations.of(context)!.translate('all_stock_sufficient')
                  : showSuspendedOnly
                      ? AppLocalizations.of(context)!.translate('all_active')
                      : searchQuery.isNotEmpty || selectedCategory != "All"
                          ? AppLocalizations.of(context)!.translate('no_matching_medications_desc')
                          : AppLocalizations.of(context)!.translate('tap_to_add'),
              style: TextStyle(
                color: Colors.grey[500],
                fontSize: 16,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            if (searchQuery.isNotEmpty || selectedCategory != "All" || showLowStockOnly || showSuspendedOnly)
              Padding(
                padding: const EdgeInsets.only(top: 32),
                child: Material(
                  color: const Color(0xFF2E96B2).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        searchQuery = "";
                        selectedCategory = "All";
                        showLowStockOnly = false;
                        showSuspendedOnly = false;
                      });
                      FocusScope.of(context).unfocus();
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.refresh_rounded, color: Color(0xFF2E96B2), size: 20),
                          const SizedBox(width: 10),
                          Text(
                            AppLocalizations.of(context)!.translate('clear_all'),
                            style: const TextStyle(
                              color: Color(0xFF2E96B2),
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _showDeleteDialog(Medication med) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        title: Column(
          children: [
             Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.delete_outline_rounded, 
                color: Colors.red,
                size: 32,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              AppLocalizations.of(context)!.translate('delete_medication_title'),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              AppLocalizations.of(context)!.translate('delete_medication_confirm').replaceFirst('{name}', med.name),
              style: TextStyle(color: Colors.grey[600], fontSize: 15),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(
                    AppLocalizations.of(context)!.translate('cancel'),
                    style: TextStyle(color: Colors.grey[600], fontSize: 16),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  onPressed: () async {
                    try {
                      await _deleteMedication(med.id);
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(AppLocalizations.of(context)!.translate('deleted_success').replaceFirst('{name}', med.name)),
                          backgroundColor: Colors.green,
                        ),
                      );
                    } catch (e) {
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(AppLocalizations.of(context)!.translate('delete_failed')),
                          backgroundColor: Colors.red,
                        ),
                      );
                    }
                  },
                  child: Text(AppLocalizations.of(context)!.translate('delete'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}