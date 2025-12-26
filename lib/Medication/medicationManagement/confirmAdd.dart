import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../services/app_localizations.dart';
import '../../services/firebase_service.dart';
import '../medicationHome.dart';
import '../medicationModel.dart';

class MedReviewPage extends StatefulWidget {
  final Medication medication;
  final String? targetUserId;

  const MedReviewPage({super.key, required this.medication, this.targetUserId});

  @override
  State<MedReviewPage> createState() => _MedReviewPageState();
}

class _MedReviewPageState extends State<MedReviewPage> {
  bool _isSaving = false;
  bool _highDosageConfirmed = false;
  late Medication _medication;

  @override
  void initState() {
    super.initState();
    // Create a deep copy of the medication to ensure edits don't affect previous pages
    _medication = widget.medication.copyWith(
      categories: List.from(widget.medication.categories),
      duration: Map.from(widget.medication.duration),
    );
  }
  
  final List<String> frequencyOptions = [
    'Once daily', 'Twice a day', '3 times a day', '4 times a day',
    'Weekly', 'As needed',
  ];

  final List<String> formOptions = [
    'Tablet', 'Pill', 'Capsule', 'Liquid', 'Solution (fluid)', 'Syrup',
    'Injection', 'Drops', 'Inhaler', 'Spray', 'Cream', 'Ointment',
    'Powder', 'Patch',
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

  final List<String> mealTimingOptions = [
    'Before meal', 'After meal', 'With meal', 'On empty stomach', 'Before bedtime', 'Anytime',
  ];

  final List<String> unitOptions = [
    'tablet(s)', 'capsule(s)', 'ml', 'mg', 'drops', 'puff(s)', 'spray(s)',
    'g', 'tsp', 'tbsp', 'units', 'inhalation(s)', 'application(s)',
    'suppository', 'piece(s)', 'patch', 'sachet(s)',
  ];

  Future<void> _saveAndNavigate() async {
    setState(() => _isSaving = true);

    // Validation
    if (_medication.name.trim().isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.translate('name_required_error')),
            backgroundColor: Colors.red,
          ),
        );
        setState(() => _isSaving = false);
      }
      return;
    }

    if (_medication.dosageQuantity <= 0) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.translate('dosage_error')),
            backgroundColor: Colors.red,
          ),
        );
        setState(() => _isSaving = false);
      }
      return;
    }
    
      // High dosage warning
      double maxLimit = 5.0; // Default safe limit for pills/tablets
      final String unit = _medication.dosageUnit.toLowerCase();

      if (['mg', 'units', 'iu'].contains(unit)) {
        maxLimit = 2000.0;
      } else if (unit == 'ml') {
        maxLimit = 100.0;
      } else if (unit == 'g') {
        maxLimit = 50.0;
      } else if (unit.contains('drop')) {
        maxLimit = 30.0;
      } else if (['puff(s)', 'spray(s)', 'inhalation(s)', 'application(s)', 'tsp'].contains(unit)) {
        maxLimit = 20.0;
      } else if (unit == 'tbsp') {
        maxLimit = 10.0;
      }

      if (_medication.dosageQuantity > maxLimit && !_highDosageConfirmed) {
        // Double check just in case, though usually handled in edit dialog
        bool confirm = await _showHighDosageWarning(_medication.dosageQuantity, _medication.dosageUnit);
        if (!confirm) {
          setState(() => _isSaving = false);
          return;
        }
        // If confirmed here (unlikely flow but possible), set flag
        _highDosageConfirmed = true;
      }

    try {
      await FirebaseService.saveMedicationToFirebase(_medication, targetUserId: widget.targetUserId);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.translate('medication_added_success')),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );

      // Wait a bit to show success message
      await Future.delayed(const Duration(seconds: 1));

      if (!mounted) return;
      
      if (widget.targetUserId != null) {
        Navigator.popUntil(context, (route) => route.isFirst);
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => MedicationHomePage(
              targetUserId: widget.targetUserId,
              // We should pass other necessary params if available, assume accessLevel='manage' or pass it down if we had it.
              // But MedicationHomePage default is 'manage', so it's fine.
            ),
          ),
        );
      } else {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (context) => MedicationHomePage()),
          (route) => false,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("${AppLocalizations.of(context)!.translate('error_saving_medication')}$e"),
            backgroundColor: Colors.red,
          ),
        );
        setState(() => _isSaving = false);
      }
    }
  }

  // Helper method to get IconData
  IconData _getIconFromCodePoint(int? codePoint) {
    if (codePoint == null) return Icons.medication;
    try {
      return IconData(codePoint, fontFamily: 'MaterialIcons');
    } catch (e) {
      return Icons.medication;
    }
  }

  // Helper method to get Color
  Color _getColorFromValue(int? colorValue) {
    if (colorValue == null) return const Color(0xFF2E96B2);
    try {
      return Color(colorValue);
    } catch (e) {
      return const Color(0xFF2E96B2);
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeColor = const Color(0xFF2E96B2);

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          // Blue Header Background
          Container(
            height: 250,
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF2E96B2), Color(0xFF3AA8C6)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                  // Header Content
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(15),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.1),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: IconButton(
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(
                                Icons.arrow_back_ios_new,
                                color: Color(0xFF2E96B2),
                                size: 28,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              _medication.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.center,
                              overflow: TextOverflow.visible,
                            ),
                          ),
                          // Invisible container to balance the row
                          Opacity(
                            opacity: 0,
                            child: Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(15),
                              ),
                              child: IconButton(
                                onPressed: null,
                                icon: const Icon(
                                  Icons.arrow_back_ios_new,
                                  size: 28,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 15),
                      Text(
                        AppLocalizations.of(context)!.translate('wizard_confirm_title'),
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        AppLocalizations.of(context)!.translate('wizard_confirm_subtitle'),
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.8),
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),

                // Main Content Card
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(30),
                        topRight: Radius.circular(30),
                      ),
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(left: 24, top: 24, right: 24, bottom: 120),
                      physics: const BouncingScrollPhysics(),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildMedicationHeader(themeColor),
                          const SizedBox(height: 30),
                          _buildSectionTitle(AppLocalizations.of(context)!.translate('schedule_dosage_header'), themeColor),
                          const SizedBox(height: 16),
                          _buildInfoRow(
                            Icons.access_time_rounded, 
                            AppLocalizations.of(context)!.translate('frequency'), 
 
                            _getLocalizedLabel(_medication.frequency),
                            onTap: () => _showEditFrequencyDialog(),
                          ),
                          _buildInfoRow(
                            Icons.restaurant_rounded, 
                            AppLocalizations.of(context)!.translate('timing_label'),
                            _getLocalizedLabel(_medication.mealTiming),
                            onTap: () => _showEditTimingDialog(),
                          ),
                          _buildInfoRow(
                            Icons.medication_rounded, 
                            AppLocalizations.of(context)!.translate('dosage'), 
                            "${_formatDosageQuantity(_medication.dosageQuantity)} ${_getLocalizedLabel(_medication.dosageUnit)}",
                            onTap: () => _showEditDosageDialog(),
                          ),
                          _buildInfoRow(
                            Icons.calendar_today_rounded, 
                            AppLocalizations.of(context)!.translate('duration_label'), 
                            _formatDuration(_medication.duration),
                            onTap: () => _showEditDurationDialog(),
                          ),
                          
                          const SizedBox(height: 30),
                          _buildSectionTitle(AppLocalizations.of(context)!.translate('inventory'), themeColor),
                          const SizedBox(height: 16),
                          _buildInfoRow(
                            Icons.inventory_2_rounded, 
                            AppLocalizations.of(context)!.translate('current_stock'), 
                            "${_formatStockValue(_medication.stock)} ${_getLocalizedLabel(_medication.dosageUnit)}",
                            onTap: () => _showEditStockDialog(),
                          ),
                          _buildInfoRow(
                            Icons.notifications_active_rounded, 
                            AppLocalizations.of(context)!.translate('refill_alert'), 
                            "${AppLocalizations.of(context)!.translate('refill_alert_desc_prefix')} ${_formatStockValue(_medication.refillThreshold)} ${_getLocalizedLabel(_medication.dosageUnit)}",
                            onTap: () => _showEditRefillDialog(),
                          ),
                          
                          const SizedBox(height: 30),
                          if (_medication.categories.isNotEmpty) ...[
                            _buildSectionTitle(AppLocalizations.of(context)!.translate('categories'), themeColor),
                            const SizedBox(height: 12),
                            GestureDetector(
                              onTap: () => _showEditCategoriesDialog(),
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  ..._medication.categories.map((cat) => Chip(
                                    label: Text(cat),
                                    backgroundColor: themeColor.withOpacity(0.1),
                                    labelStyle: TextStyle(color: themeColor, fontWeight: FontWeight.bold),
                                  )).toList(),
                                  Container(
                                    padding: EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Colors.grey.withOpacity(0.1),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(Icons.add, size: 24, color: themeColor),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 30),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          
          // Bottom Action Bar
          if (!_isSaving)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 10,
                      offset: const Offset(0, -5),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _saveAndNavigate,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: themeColor,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: Text(AppLocalizations.of(context)!.translate('confirm_btn'), style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            
          // Loading Overlay
          if (_isSaving)
            Container(
              color: Colors.black.withOpacity(0.5),
              child: Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }



  Widget _buildMedicationHeader(Color color) {
    return Row(
      children: [
        Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            color: _getColorFromValue(_medication.color).withOpacity(0.1),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _getColorFromValue(_medication.color).withOpacity(0.3)),
          ),
          child: _medication.imagePath.isNotEmpty 
            ? ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Image.file(
                  File(_medication.imagePath),
                  fit: BoxFit.cover,
                  errorBuilder: (c, e, s) => Icon(_getIconFromCodePoint(_medication.icon), size: 40, color: _getColorFromValue(_medication.color)),
                ),
              )
            : Icon(_getIconFromCodePoint(_medication.icon), size: 40, color: _getColorFromValue(_medication.color)),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: InkWell(
            onTap: () => _showEditNameDialog(),
            borderRadius: BorderRadius.circular(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _medication.name,
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.black87),
                      ),
                    ),
                    Icon(Icons.edit_rounded, size: 24, color: Colors.grey[600]),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _medication.dosageForm,
                  style: TextStyle(fontSize: 16, color: Colors.grey.shade600, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSectionTitle(String title, Color color) {
    return Row(
      children: [
        Container(width: 4, height: 24, color: color),
        const SizedBox(width: 12),
        Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Colors.black87)),
      ],
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value, {VoidCallback? onTap}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: Colors.grey.shade600, size: 22),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: TextStyle(fontSize: 14, color: Colors.grey.shade500, fontWeight: FontWeight.w500)),
                    Text(value, style: const TextStyle(fontSize: 18, color: Colors.black87, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              if (onTap != null) ...[
                const Spacer(),
                Icon(Icons.edit_rounded, size: 24, color: Colors.grey[600]),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showEditStockDialog() {
    showDialog(
      context: context,
      builder: (context) => _StockEditDialog(
        title: AppLocalizations.of(context)!.translate('edit_stock'),
        label: AppLocalizations.of(context)!.translate('current_stock'),
        unit: _getLocalizedLabel(_medication.dosageUnit),
        rawUnit: _medication.dosageUnit,
        initialStock: _medication.stock,
        medicationForm: _medication.dosageForm,
        currentPackageSize: _medication.packageSize, // Pass existing size
        onSaveWithSize: (newStock, newSize) {
          setState(() {
            _medication.stock = newStock;
            if (newSize != null) {
              _medication.packageSize = newSize; // Update consistent size
            }
          });
        },
      ),
    );
  }

  void _showEditRefillDialog() {
    showDialog(
      context: context,
      builder: (context) => _StockEditDialog(
        title: AppLocalizations.of(context)!.translate('edit_refill_threshold'),
        label: AppLocalizations.of(context)!.translate('remind_below'),
        unit: _getLocalizedLabel(_medication.dosageUnit),
        rawUnit: _medication.dosageUnit,
        initialStock: _medication.refillThreshold,
        medicationForm: _medication.dosageForm,
        currentPackageSize: _medication.packageSize, // Pass existing size
        onSaveWithSize: (newThreshold, newSize) {
          setState(() {
            _medication.refillThreshold = newThreshold;
            if (newSize != null) {
              _medication.packageSize = newSize; // Update consistent size
            }
          });
        },
      ),
    );
  }

  void _showEditFrequencyDialog() {
    String currentFrequency = _medication.frequency;
    if (!frequencyOptions.contains(currentFrequency)) {
      currentFrequency = frequencyOptions.first;
    }

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(AppLocalizations.of(context)!.translate('edit_frequency')),
          content: DropdownButtonFormField<String>(
            value: currentFrequency,
            items: frequencyOptions
                .map((f) => DropdownMenuItem(value: f, child: Text(_getLocalizedLabel(f))))
                .toList(),
            onChanged: (val) {
              if (val != null) setDialogState(() => currentFrequency = val);
            },
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: Text(AppLocalizations.of(context)!.translate('cancel'))),
            TextButton(
              onPressed: () {
                setState(() => _medication.frequency = currentFrequency);
                Navigator.pop(context);
              },
              child: Text(AppLocalizations.of(context)!.translate('save')),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditTimingDialog() {
    String currentTiming = _medication.mealTiming;
    if (!mealTimingOptions.contains(currentTiming)) {
      currentTiming = mealTimingOptions.first;
    }

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(AppLocalizations.of(context)!.translate('edit_timing')),
          content: DropdownButtonFormField<String>(
            value: currentTiming,
            items: mealTimingOptions
                .map((t) => DropdownMenuItem(value: t, child: Text(_getLocalizedLabel(t))))
                .toList(),
            onChanged: (val) {
              if (val != null) setDialogState(() => currentTiming = val);
            },
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: Text(AppLocalizations.of(context)!.translate('cancel'))),
            TextButton(
              onPressed: () {
                setState(() => _medication.mealTiming = currentTiming);
                Navigator.pop(context);
              },
              child: Text(AppLocalizations.of(context)!.translate('save')),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditDosageDialog() {
    final  qtyController = TextEditingController(text: _formatDosageQuantity(_medication.dosageQuantity));
    // Use filtered units based on current form
    final List<String> availableUnits = _getFilteredUnits();
    
    // Ensure current unit is in list, if not default to first available
    String currentUnit = _medication.dosageUnit;
    if (!availableUnits.contains(currentUnit)) {
       // Try to find a better match or default
       if (availableUnits.contains('tablet(s)') && currentUnit.contains('tablet')) currentUnit = 'tablet(s)';
       else if (availableUnits.contains('capsule(s)') && currentUnit.contains('capsule')) currentUnit = 'capsule(s)';
       else currentUnit = availableUnits.first;
    }
    
    String? qtyError;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(AppLocalizations.of(context)!.translate('edit_dosage')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: qtyController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context)!.translate('quantity_label'),
                  hintText: "e.g., 1, 0.5",
                  errorText: qtyError,
                  errorMaxLines: 3,
                ),
                onChanged: (_) {
                  if (qtyError != null) {
                    setDialogState(() => qtyError = null);
                  }
                },
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: currentUnit,
                items: availableUnits
                    .map((u) => DropdownMenuItem(value: u, child: Text(_getLocalizedLabel(u))))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setDialogState(() => currentUnit = val);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context), 
              child: Text(AppLocalizations.of(context)!.translate('cancel'))
            ),
            TextButton(
              onPressed: () {
                final double? qty = double.tryParse(qtyController.text);
                
                if (qty == null || qty <= 0 || qtyController.text.endsWith('.')) {
                   setDialogState(() {
                     if (qtyController.text.endsWith('.')) {
                        qtyError = AppLocalizations.of(context)!.translate('enter_valid_number');
                     } else {
                        qtyError = AppLocalizations.of(context)!.translate('dosage_error');
                     }
                   });
                   return;
                }
                
                // Unit-specific validation
                final bool isIntegerType = ['tablet(s)', 'capsule(s)', 'pill', 'patch', 'suppository', 'piece(s)'].contains(currentUnit);
                if (isIntegerType && qty % 1 != 0) {
                     setDialogState(() {
                       qtyError = AppLocalizations.of(context)!.translate('whole_numbers_only');
                     });
                     return;
                }
                
                // Limit checks
                double maxLimit = 5000.0;
                final lowerUnit = currentUnit.toLowerCase();
                
                if (['tablet(s)', 'capsule(s)', 'pill', 'suppository', 'patch', 'piece(s)'].contains(lowerUnit)) {
                   maxLimit = 5.0; // Changed from 10.0 to 5.0 as per user request
                } else if (['puff(s)', 'spray(s)', 'inhalation(s)', 'application(s)', 'tsp'].contains(lowerUnit)) {
                   maxLimit = 20.0;
                } else if (lowerUnit == 'drops') {
                   maxLimit = 50.0;
                } else if (lowerUnit == 'tbsp') {
                   maxLimit = 10.0;
                } else if (lowerUnit == 'g') {
                   maxLimit = 50.0;
                } else if (lowerUnit == 'mg') {
                   maxLimit = 2000.0; 
                } else if (lowerUnit == 'ml') {
                   maxLimit = 500.0; 
                }

                if (qty > maxLimit) {
                    _showHighDosageWarning(qty, currentUnit).then((confirmed) {
                       if (confirmed == true) {
                          setState(() {
                            _medication.dosageQuantity = qty;
                            _medication.dosageUnit = currentUnit;
                            _highDosageConfirmed = true;
                          });
                          Navigator.pop(context);
                       }
                    });
                    return;
                }

                setState(() {
                  _medication.dosageQuantity = qty;
                  _medication.dosageUnit = currentUnit;
                });
                Navigator.pop(context);
              },
              child: Text(AppLocalizations.of(context)!.translate('save')),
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
                  .replaceAll('{value}', _formatDosageQuantity(quantity))
                  .replaceAll('{unit}', _getLocalizedLabel(unit)),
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
          ElevatedButton(
            onPressed: () => Navigator.pop(context, false),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.grey,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              elevation: 0,
            ),
            child: Text(
              AppLocalizations.of(context)!.translate('cancel'),
              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2E96B2),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              elevation: 0,
            ),
            child: Text(
              AppLocalizations.of(context)!.translate('confirm'),
              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    ) ?? false;
  }

  void _showEditDurationDialog() {
    // Map existing duration
    final Map<String, dynamic> existingDuration = _medication.duration ?? {};
    final String type = existingDuration['type']?.toString() ?? 'Ongoing';
    final dynamic value = existingDuration['value'];
    
    DateTime? startDate = existingDuration['startDate'] is Timestamp 
        ? (existingDuration['startDate'] as Timestamp).toDate() 
        : existingDuration['startDate'];
    DateTime? endDate = existingDuration['endDate'] is Timestamp 
        ? (existingDuration['endDate'] as Timestamp).toDate() 
        : existingDuration['endDate'];

    // Default start date to now if not set
    startDate ??= DateTime.now();
    
    // Construct initial selection
    String selectedDurationOption;
    if (type == 'Ongoing') {
      selectedDurationOption = 'Ongoing';
    } else if (type == 'As prescribed') {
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
          title: Text(AppLocalizations.of(context)!.translate('edit_duration')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: currentSelection,
                items: durationOptions.map((opt) => DropdownMenuItem(value: opt, child: Text(_getLocalizedLabel(opt)))).toList(),
                onChanged: (val) {
                   if (val != null) {
                     setDialogState(() {
                       currentSelection = val;
                       // If we switch to Custom, keep current dates (or init if null). 
                       // If we switch away from Custom, we might want to keep Start Date but clear End Date (recalc on save).
                       if (val != 'Custom dates') {
                         endDate = null;
                       }
                     });
                   }
                },
              ),
              const SizedBox(height: 16),
              _buildDatePicker(
                context: context,
                label: "Start Date",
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
                const SizedBox(height: 8),
                _buildDatePicker(
                  context: context,
                  label: "End Date",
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
            TextButton(
              onPressed: () => Navigator.pop(context), 
              child: Text(AppLocalizations.of(context)!.translate('cancel'))
            ),
            TextButton(
              onPressed: () {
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
                  newDuration = {'type': 'Ongoing', 'startDate': s, 'endDate': null, 'value': null};
                } else if (currentSelection == 'As prescribed') {
                   newDuration = {'type': 'As prescribed', 'startDate': s, 'endDate': null, 'value': null};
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
                Navigator.pop(context);
              },
              child: Text(AppLocalizations.of(context)!.translate('save')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDatePicker({
    required BuildContext context,
    required String label,
    required DateTime? date,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 50),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Row(
          children: [
            Icon(Icons.calendar_today, color: Color(0xFF2E96B2), size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                date != null ? "${date.day}/${date.month}/${date.year}" : label,
                style: TextStyle(
                  fontSize: 16,
                  color: date != null ? Colors.black87 : Colors.grey.shade600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditNameDialog() {
    final nameController = TextEditingController(text: _medication.name);
    final formController = TextEditingController(text: _medication.dosageForm);
    
    // Check if initial form is in our list
    bool isCustomForm = !formOptions.contains(_medication.dosageForm);
    if (_medication.dosageForm.isEmpty) isCustomForm = false; // Default to dropdown if empty? Or just let user pick.

    String currentFormSelection = isCustomForm ? formOptions.first : _medication.dosageForm;
    if (!formOptions.contains(currentFormSelection)) currentFormSelection = formOptions.first;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(AppLocalizations.of(context)!.translate('edit_medication_name')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController, 
                decoration: InputDecoration(labelText: AppLocalizations.of(context)!.translate('name_label'))
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: isCustomForm 
                      ? TextField(
                          controller: formController, 
                          decoration: InputDecoration(labelText: AppLocalizations.of(context)!.translate('form_label'))
                        )
                      : DropdownButtonFormField<String>(
                          value: currentFormSelection,
                          decoration: InputDecoration(labelText: AppLocalizations.of(context)!.translate('form_label')),
                          items: formOptions.map((f) => DropdownMenuItem(value: f, child: Text(f))).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setDialogState(() {
                                currentFormSelection = val;
                                formController.text = val;
                                // Auto-update unit logic
                                if (formToDefaultUnit.containsKey(val)) {
                                  _medication.dosageUnit = formToDefaultUnit[val]!;
                                }
                              });
                            }
                          },
                        ),
                  ),
                  IconButton(
                    icon: Icon(isCustomForm ? Icons.list : Icons.add_circle_outline),
                    tooltip: isCustomForm ? "Select from list" : "Add custom form",
                    color: const Color(0xFF2E96B2),
                    onPressed: () {
                      setDialogState(() {
                        isCustomForm = !isCustomForm;
                        if (!isCustomForm) {
                          // Reset to list selection if switching back
                          if (formOptions.contains(formController.text)) {
                            currentFormSelection = formController.text;
                          } else {
                            currentFormSelection = formOptions.first;
                            formController.text = currentFormSelection;
                          }
                        } else {
                          // Switching to custom, clear if it was a default or keep generic? 
                          // Keep text is better UX usually.
                        }
                      });
                    },
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context), 
              child: Text(AppLocalizations.of(context)!.translate('cancel'))
            ),
            TextButton(
              onPressed: () {
                setState(() {
                  _medication.name = nameController.text;
                  _medication.dosageForm = formController.text;
                  // If switching back to custom, we might want to ensure unit is reasonable? 
                  // But existing logic handles unit update on dropdown change. 
                  // If custom, we keep the unit as is or let user edit it in dosage dialog.
                });
                Navigator.pop(context);
              },
              child: Text(AppLocalizations.of(context)!.translate('save')),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditCategoriesDialog() {
    // Basic predefined categories
    final List<String> allCategories = [
      'Heart', 'Pain', 'Antibiotic', 'Vitamin', 'Supplements', 
      'Blood Pressure', 'Diabetes', 'Allergy', 'Stomach', 'Sleep',
      'Anxiety', 'Depression', 'Cold/Flu'
    ];
    
    // Add any existing categories from the med that aren't in the list
    for (var cat in _medication.categories) {
      if (!allCategories.contains(cat)) {
        allCategories.add(cat);
      }
    }

    final customCategoryController = TextEditingController();
    List<String> selectedCategories = List.from(_medication.categories);

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(AppLocalizations.of(context)!.translate('edit_categories')),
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
                          if (customCategoryController.text.trim().isNotEmpty) {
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
                       if (value.trim().isNotEmpty) {
                          setDialogState(() {
                             final val = value.trim();
                             if (!allCategories.contains(val)) allCategories.add(val);
                             if (!selectedCategories.contains(val)) selectedCategories.add(val);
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
              child: Text(AppLocalizations.of(context)!.translate('cancel'))
            ),
             TextButton(
              onPressed: () {
                setState(() {
                  _medication.categories = selectedCategories;
                });
                Navigator.pop(context);
              }, 
              child: Text(AppLocalizations.of(context)!.translate('save'))
            ),
          ],
        ),
      ),
    );
  }

  String _formatDosageQuantity(double quantity) {
    return quantity % 1 == 0 ? quantity.toInt().toString() : quantity.toString();
  }

  String _formatStockValue(double value) {
     return value % 1 == 0 ? value.toInt().toString() : value.toString();
  }

  String _formatDuration(dynamic duration) {
    if (duration is Map) {
      final type = duration['type'];
      if (type == 'Ongoing') return AppLocalizations.of(context)!.translate('ongoing_treatment');
      if (type == 'As prescribed') return AppLocalizations.of(context)!.translate('dur_as_prescribed');
      if (type == 'custom') return AppLocalizations.of(context)!.translate('dur_custom_dates');
      return "${duration['value'] ?? ''} ${_getLocalizedDurationUnit(type)}";
    }
    return AppLocalizations.of(context)!.translate('ongoing_treatment'); // Fallback
  }

  String _getLocalizedDurationUnit(String type) {
    switch (type) {
      case 'Ongoing': return AppLocalizations.of(context)!.translate('dur_ongoing');
      case 'days': return AppLocalizations.of(context)!.translate('days_unit');
      case 'weeks': return AppLocalizations.of(context)!.translate('weeks_unit');
      case 'months': return AppLocalizations.of(context)!.translate('months_unit');
      default: return type;
    }
  }

  String _getLocalizedLabel(String key) {
    if (!mounted) return key;
    final loc = AppLocalizations.of(context);
    if (loc == null) return key;

    final Map<String, String> map = {
      // Frequencies
      'Once daily': loc.translate('freq_once_daily'),
      'Twice a day': loc.translate('freq_twice_day'),
      '3 times a day': loc.translate('freq_3_times_day'),
      '4 times a day': loc.translate('freq_4_times_day'),
      'Weekly': loc.translate('freq_weekly'),
      'As needed': loc.translate('freq_as_needed'),

      // Meal Timings
      'Before meal': loc.translate('timing_before_meal'),
      'After meal': loc.translate('timing_after_meal'),
      'With meal': loc.translate('timing_with_meal'),
      'On empty stomach': loc.translate('timing_empty_stomach'),
      'Before bedtime': loc.translate('timing_before_bedtime'),
      'Anytime': loc.translate('timing_anytime'),

      // Units
      'tablet(s)': loc.translate('unit_tablet'),
      'capsule(s)': loc.translate('unit_capsule'),
      'ml': loc.translate('unit_ml'),
      'mg': loc.translate('unit_mg'),
      'drops': loc.translate('unit_drops'),
      'puff(s)': loc.translate('unit_puff'),
      'spray(s)': loc.translate('unit_spray'),
      'g': loc.translate('unit_g'),
      'tsp': loc.translate('unit_tsp'),
      'tbsp': loc.translate('unit_tbsp'),
      'units': loc.translate('unit_units'),
      'inhalation(s)': loc.translate('unit_inhalation'),
      'application(s)': loc.translate('unit_application'),
      'suppository': loc.translate('unit_suppository'),
      'piece(s)': loc.translate('unit_piece'),
      'patch': loc.translate('unit_patch'),
      'sachet(s)': loc.translate('unit_sachet'),
      
      // Durations
      '3 days': loc.translate('dur_3_days'),
      '5 days': loc.translate('dur_5_days'),
      '1 week': loc.translate('dur_1_week'),
      '2 weeks': loc.translate('dur_2_weeks'),
      '3 weeks': loc.translate('dur_3_weeks'),
      '4 weeks (1 month)': loc.translate('dur_4_weeks'),
      '2 months': loc.translate('dur_2_months'),
      '3 months': loc.translate('dur_3_months'),
      '6 months': loc.translate('dur_6_months'),
      'Ongoing': loc.translate('dur_ongoing'),
      'As prescribed': loc.translate('dur_as_prescribed'),
      'Custom dates': loc.translate('dur_custom_dates'),
    };

    return map[key] ?? key;
  }
  
  List<String> _getFilteredUnits() {
    final form = _medication.dosageForm.toLowerCase();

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
}

class _StockEditDialog extends StatefulWidget {
  final String title;
  final String label;
  final String unit;
  final String rawUnit;
  final double initialStock;
  final Function(double, double?) onSaveWithSize;
  final String? medicationForm;
  final double? currentPackageSize;

  const _StockEditDialog({
    Key? key,
    required this.title,
    required this.label,
    required this.unit,
    required this.rawUnit,
    required this.initialStock,
    required this.onSaveWithSize,
    this.medicationForm,
    this.currentPackageSize,
  }) : super(key: key);

  @override
  _StockEditDialogState createState() => _StockEditDialogState();
}

class _StockEditDialogState extends State<_StockEditDialog> {
  late TextEditingController controller;
  final containerSizeCtrl = TextEditingController();
  final containerCountCtrl = TextEditingController();
  bool showCalculator = false;
  String? errorText;
  String? _sizeError;
  String? _qtyError;
  bool _isDecimalError = false;
  bool _hasFormatError = false;

  bool get isIntegerUnit {
    final form = widget.medicationForm?.toLowerCase() ?? '';
    if (form.contains('injection')) return false;

    final u = widget.rawUnit.toLowerCase();
    // Removed 'patch', 'piece' to be more permissive
    return ['tablet', 'capsule', 'pill', 'suppository', 'unit_tablet', 'unit_capsule'].any((k) => u.contains(k));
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

  @override
  void initState() {
    super.initState();
    controller = TextEditingController(text: _formatValue(widget.initialStock));
    if (widget.currentPackageSize != null && widget.currentPackageSize! > 0) {
       containerSizeCtrl.text = _formatValue(widget.currentPackageSize!);
       // Also enable calculator by default if package size is known?
       showCalculator = true;
    }
  }

  @override
  void dispose() {
    controller.dispose();
    containerSizeCtrl.dispose();
    containerCountCtrl.dispose();
    super.dispose();
  }

  void _calculateTotal() {
    if (!showCalculator) return;
    
    // Reset errors if valid numbers
    final sizeStr = containerSizeCtrl.text;
    final countStr = containerCountCtrl.text;
    
    final size = double.tryParse(sizeStr);
    final count = double.tryParse(countStr);
    
    // Only calculate if both are valid numbers
    if (size != null && count != null) {
       final total = size * count;
       
       if (isIntegerUnit) {
         _isDecimalError = (total % 1 != 0);
       } else {
         _isDecimalError = false;
       }

       if (total % 1 == 0) {
         controller.text = total.toInt().toString();
       } else {
         // Use up to 2 decimal places, trimming trailing zeros
         String formatted = total.toStringAsFixed(2);
         if (formatted.endsWith('.00')) {
           controller.text = formatted.substring(0, formatted.length - 3);
         } else if (formatted.endsWith('0')) {
           controller.text = formatted.substring(0, formatted.length - 1);
         } else {
           controller.text = formatted;
         }
       }
    }
  }

  void _validateMainInput(String val) {
    final isValidNum = double.tryParse(val) != null;
    
    setState(() {
      _hasFormatError = !isValidNum && val.isNotEmpty;
      
      if (isValidNum && isIntegerUnit) {
        final d = double.parse(val);
        _isDecimalError = (d % 1 != 0);
      } else {
        _isDecimalError = false;
      }
    });
  }

  void _validateAndCalculate(String val, bool isSize) {
     if (val.isEmpty) {
       setState(() {
         if (isSize) _sizeError = null;
         else _qtyError = null;
       });
       return;
     }

     final isInt = isSize ? isIntegerUnit : true; 
     final isValidNum = double.tryParse(val) != null;
     
     setState(() {
        if (!isValidNum) {
          if (isSize) _sizeError = AppLocalizations.of(context)!.translate('numbers_only');
          else _qtyError = AppLocalizations.of(context)!.translate('numbers_only');
        } else {
          final d = double.parse(val);
          if (isInt && (d % 1 != 0)) {
            if (isSize) _sizeError = AppLocalizations.of(context)!.translate('whole_numbers_only');
            else _qtyError = AppLocalizations.of(context)!.translate('whole_numbers_only');
          } else {
            if (isSize) _sizeError = null;
            else _qtyError = null;
          }
        }
        
        if (_sizeError == null && _qtyError == null) {
           _calculateTotal();
        }
     });
  }
  
  // ... _getContainerLabel, _buildCompactTextField, _buildModeToggle ...

  String _getContainerLabel() {
    final form = widget.medicationForm?.toLowerCase() ?? '';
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

  Widget _buildCompactTextField(TextEditingController ctrl, String hint, IconData icon, {String? errorText, Function(String)? onChanged, bool isInteger = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: errorText != null ? Colors.red : Colors.grey.shade300,
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: errorText != null ? Colors.red : Colors.grey[600]),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: ctrl,
                  keyboardType: TextInputType.numberWithOptions(decimal: !isInteger),
                  inputFormatters: isInteger 
                      ? [FilteringTextInputFormatter.digitsOnly] 
                      : [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                  onChanged: onChanged,
                  style: const TextStyle(fontSize: 14),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: hint,
                    hintStyle: TextStyle(fontSize: 14, color: Colors.grey.shade400),
                    contentPadding: const EdgeInsets.only(bottom: 2),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (errorText != null && errorText.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 4, top: 4),
            child: Text(
              errorText, 
              style: const TextStyle(color: Colors.red, fontSize: 11), // Slightly larger, clear font
              softWrap: true,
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
            fontSize: 13, 
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            color: isSelected ? const Color(0xFF2E96B2) : Colors.grey[600],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 24),
      content: SizedBox(
        width: MediaQuery.of(context).size.width * 0.9,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
                // NEW Toggle UI
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Row(
                        children: [
                          _buildModeToggle(
                            title: widget.unit.length < 8 ? widget.unit : AppLocalizations.of(context)!.translate('unit'),
                            isSelected: !showCalculator,
                            onTap: () {
                              setState(() {
                                showCalculator = false;
                                // clear calculator values? optional
                              });
                            },
                          ),
                          _buildModeToggle(
                            title: _getContainerLabel(),
                            isSelected: showCalculator,
                            onTap: () {
                              setState(() {
                                showCalculator = true;
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                if (!showCalculator) ...[
                   // BY UNIT MODE
                   TextField(
                      controller: controller,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                      // Allow typing decimals to show error message
                      autofocus: true,
                      decoration: InputDecoration(
                        labelText: widget.label,
                        errorText: _hasFormatError 
                            ? AppLocalizations.of(context)!.translate('numbers_only') 
                            : (errorText ?? (_isDecimalError ? AppLocalizations.of(context)!.translate('whole_numbers_only') : null)),
                        helperText: ' ',
                        helperStyle: const TextStyle(fontSize: 10),
                        errorStyle: const TextStyle(fontSize: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        prefixIcon: Icon(Icons.inventory_2_outlined, color: Colors.grey),
                      ),
                      onChanged: (val) {
                        _validateMainInput(val);
                        if (errorText != null) {
                          setState(() => errorText = null);
                        }
                      },
                    ),
                ] else ...[
                   // BY PACK MODE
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
                                 "${AppLocalizations.of(context)!.translate('size_per_pack')} (${widget.unit})",
                                 style: TextStyle(fontSize: 12, color: Colors.grey[700], fontWeight: FontWeight.w500),
                               ),
                             ),
                             const SizedBox(width: 48), // Space for '×'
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
                                 containerSizeCtrl,
                                 "e.g. 30",
                                 Icons.fullscreen,
                                 errorText: _sizeError,
                                 onChanged: (val) => _validateAndCalculate(val, true),
                               ),
                             ),
                             Padding(
                               padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                               child: Text('×', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: const Color(0xFF2E96B2))),
                             ),
                             Expanded(
                               child: _buildCompactTextField(
                                 containerCountCtrl,
                                 "e.g. 2",
                                 Icons.numbers,
                                 errorText: _qtyError,
                                 isInteger: true,
                                 onChanged: (val) => _validateAndCalculate(val, false),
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
                                "${controller.text.isEmpty ? '0' : controller.text} ${widget.unit}",
                                style: const TextStyle(
                                  color: Color(0xFF2E96B2),
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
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
    ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context), 
          child: Text(AppLocalizations.of(context)!.translate('cancel'))
        ),
        TextButton(
          onPressed: (_hasFormatError || _isDecimalError || controller.text.isEmpty || (showCalculator && (_sizeError != null || _qtyError != null))) ? null : () {
            final double? val = double.tryParse(controller.text);
            if (val == null || val < 0) {
              setState(() {
                   errorText = AppLocalizations.of(context)!.translate('invalid_stock_error') ?? 'Invalid stock';
              });
              return;
            }
            
            double? packSize;
            if (showCalculator) {
               // If calculator was active, we pass back the size used
               packSize = double.tryParse(containerSizeCtrl.text);
            }
            
            widget.onSaveWithSize(val, packSize);
            Navigator.pop(context);
          },
          child: Text(AppLocalizations.of(context)!.translate('update')),
        ),
      ],
    );
  }
}
