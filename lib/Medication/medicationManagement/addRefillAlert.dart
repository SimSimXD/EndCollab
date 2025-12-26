import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/app_localizations.dart';
import '../../services/firebase_service.dart';
import '../medicationHome.dart';
import '../medicationModel.dart';
import 'confirmAdd.dart';

class MedRefillPage extends StatefulWidget {
  final Medication medication;
  final String? targetUserId;

  const MedRefillPage({super.key, required this.medication, this.targetUserId});

  @override
  State<MedRefillPage> createState() => _MedRefillPageState();
}

class _MedRefillPageState extends State<MedRefillPage> {
  final TextEditingController remainingCtrl = TextEditingController();
  final TextEditingController alertCtrl = TextEditingController();
  bool _isButtonEnabled = false; // Track if button should be enabled
  bool _remainingHasError = false;
  bool _alertHasError = false;
  bool _remainingIsNegative = false;
  bool _alertIsNegative = false;
  bool _remainingIsDecimalError = false;
  bool _alertIsDecimalError = false;

  // Calculator State
  bool _showCalculator = false;
  final TextEditingController containerSizeCtrl = TextEditingController();
  final TextEditingController containerCountCtrl = TextEditingController();

  bool _showCalculatorAlert = false;
  final TextEditingController containerSizeAlertCtrl = TextEditingController();
  final TextEditingController containerCountAlertCtrl = TextEditingController();
  String? _sizeAlertError;
  String? _qtyAlertError;



  @override
  void initState() {
    super.initState();
    // Listen to text changes in both fields
    remainingCtrl.addListener(_checkFields);
    alertCtrl.addListener(_checkFields);

    // Pre-fill calculator fields if a package size already exists from previous steps
    if (widget.medication.packageSize != null && widget.medication.packageSize! > 0) {
      final formattedSize = _formatNumber(widget.medication.packageSize!);
      containerSizeCtrl.text = formattedSize;
      containerSizeAlertCtrl.text = formattedSize;
      // Auto-expand calculators if size is known
      _showCalculator = true;
      _showCalculatorAlert = true;
    }
  }

  @override
  void dispose() {
    remainingCtrl.removeListener(_checkFields);
    alertCtrl.removeListener(_checkFields);
    
    remainingCtrl.dispose();
    alertCtrl.dispose();
    
    containerSizeCtrl.dispose();
    containerCountCtrl.dispose();
    containerSizeAlertCtrl.dispose();
    containerCountAlertCtrl.dispose();
    
    super.dispose();
  }

  void _updateTotalFromCalculator() {
    if (!_showCalculator) return;

    final sizeStr = containerSizeCtrl.text.trim();
    final countStr = containerCountCtrl.text.trim();
    
    if (sizeStr.isEmpty || countStr.isEmpty) return;

    final size = double.tryParse(sizeStr);
    final count = double.tryParse(countStr);

    if (size != null && count != null) {
      final total = size * count;
      if (total % 1 == 0) {
        remainingCtrl.text = total.toInt().toString();
      } else {
        // Use up to 2 decimal places, trimming trailing zeros
        String formatted = total.toStringAsFixed(2);
        if (formatted.endsWith('.00')) {
          remainingCtrl.text = formatted.substring(0, formatted.length - 3);
        } else if (formatted.endsWith('0')) {
          remainingCtrl.text = formatted.substring(0, formatted.length - 1);
        } else {
          remainingCtrl.text = formatted;
        }
      }
      _checkFields();
    }
  }

  void _updateAlertFromCalculator() {
    if (!_showCalculatorAlert) return;

    final sizeStr = containerSizeAlertCtrl.text.trim();
    final countStr = containerCountAlertCtrl.text.trim();
    
    if (sizeStr.isEmpty || countStr.isEmpty) return;

    final size = double.tryParse(sizeStr);
    final count = double.tryParse(countStr);

    if (size != null && count != null) {
      final total = size * count;
      if (total % 1 == 0) {
        alertCtrl.text = total.toInt().toString();
      } else {
        // Use up to 2 decimal places, trimming trailing zeros
        String formatted = total.toStringAsFixed(2);
        if (formatted.endsWith('.00')) {
          alertCtrl.text = formatted.substring(0, formatted.length - 3);
        } else if (formatted.endsWith('0')) {
          alertCtrl.text = formatted.substring(0, formatted.length - 1);
        } else {
          alertCtrl.text = formatted;
        }
      }
      _checkFields();
    }
  }

  // Validate that text contains only valid numbers
  bool _isValidNumber(String text) {
    if (text.isEmpty) return true; // Empty is valid for validation purposes
    return double.tryParse(text) != null;
  }

  bool get isIntegerUnit {
    final form = widget.medication.form?.toLowerCase() ?? '';
    if (form.contains('injection')) return false;

    final u = widget.medication.dosageUnit.toLowerCase();
    // Removed 'patch', 'piece' to be more permissive if users cut them
    return ['tablet', 'capsule', 'pill', 'suppository', 'unit_tablet', 'unit_capsule'].any((k) => u.contains(k));
  }

  String _formatNumber(double num) {
    if (num % 1 == 0) return num.toInt().toString();
    String formatted = num.toStringAsFixed(2);
    if (formatted.endsWith('.00')) {
      return formatted.substring(0, formatted.length - 3);
    } else if (formatted.endsWith('0')) {
      return formatted.substring(0, formatted.length - 1);
    } else {
      return formatted;
    }
  }

  bool _isNegative(String text) {
      if (text.isEmpty) return false;
      final val = num.tryParse(text);
      return val != null && val < 0;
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
           _updateTotalFromCalculator();
        }
     });
  }

  void _validateAndCalculateAlert(String val, bool isSize) {
     if (val.isEmpty) {
       setState(() {
         if (isSize) _sizeAlertError = null;
         else _qtyAlertError = null;
       });
       return;
     }

     final isInt = isSize ? isIntegerUnit : true; 
     final isValidNum = double.tryParse(val) != null;
     
     setState(() {
        if (!isValidNum) {
          if (isSize) _sizeAlertError = AppLocalizations.of(context)!.translate('numbers_only');
          else _qtyAlertError = AppLocalizations.of(context)!.translate('numbers_only');
        } else {
          final d = double.parse(val);
          if (isInt && (d % 1 != 0)) {
            if (isSize) _sizeAlertError = AppLocalizations.of(context)!.translate('whole_numbers_only');
            else _qtyAlertError = AppLocalizations.of(context)!.translate('whole_numbers_only');
          } else {
            if (isSize) _sizeAlertError = null;
            else _qtyAlertError = null;
          }
        }
        
        if (_sizeAlertError == null && _qtyAlertError == null) {
           _updateAlertFromCalculator();
        }
     });
  }

  String? _sizeError;
  String? _qtyError;

  void _checkFields() {
    final remainingText = remainingCtrl.text.trim();
    final alertText = alertCtrl.text.trim();

    // Check for alphabetic characters
    setState(() {
      _remainingHasError = !_isValidNumber(remainingText);
      _alertHasError = !_isValidNumber(alertText);
      _remainingIsNegative = _isNegative(remainingText);
      _alertIsNegative = _isNegative(alertText);

      _remainingIsDecimalError = false;
      _alertIsDecimalError = false;
      
      if (isIntegerUnit) {
        if (remainingText.isNotEmpty && !_remainingHasError && !_remainingIsNegative) {
             final val = double.tryParse(remainingText);
             if (val != null && val % 1 != 0) {
               _remainingIsDecimalError = true;
             }
        }
        if (alertText.isNotEmpty && !_alertHasError && !_alertIsNegative) {
             final val = double.tryParse(alertText);
             if (val != null && val % 1 != 0) {
               _alertIsDecimalError = true;
             }
        }
      }
    });

    // Enable button only if both fields have text and contain no alphabets
    final isEnabled = remainingText.isNotEmpty &&
        alertText.isNotEmpty &&
        !_remainingHasError &&
        !_alertHasError &&
        !_remainingIsNegative &&
        !_alertIsNegative &&
        !_remainingIsDecimalError &&
        !_alertIsDecimalError &&
        (!_showCalculator || (_sizeError == null && _qtyError == null)) &&
        (!_showCalculatorAlert || (_sizeAlertError == null && _qtyAlertError == null));

    if (_isButtonEnabled != isEnabled) {
      setState(() {
        _isButtonEnabled = isEnabled;
      });
    }
  }

  void saveRefillData() {
    widget.medication.stock = double.tryParse(remainingCtrl.text) ?? 0.0;
    widget.medication.refillThreshold = double.tryParse(alertCtrl.text) ?? 0.0;

    // Save package size if calculator was used or size is entered
    // Check both, allowing the alert settings to update the package size if specified
    if (containerSizeCtrl.text.isNotEmpty) {
        final size = double.tryParse(containerSizeCtrl.text);
        if (size != null && size > 0) {
            widget.medication.packageSize = size;
        }
    }
    
    if (containerSizeAlertCtrl.text.isNotEmpty) {
        final size = double.tryParse(containerSizeAlertCtrl.text);
        if (size != null && size > 0) {
            widget.medication.packageSize = size;
        }
    }
  }

  void _showValidationMessage() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(AppLocalizations.of(context)!.translate('fill_both_fields_numeric')),
        duration: Duration(seconds: 2),
        backgroundColor: Colors.orange,
      ),
    );
  }

  void _showAlphabeticErrorDialog(String fieldName) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.translate('invalid_input')),
        content: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: 200),
          child: SingleChildScrollView(
            child: Text(AppLocalizations.of(context)!.translate('numeric_only_error').replaceAll('{field}', fieldName)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context)!.translate('ok')),
          ),
        ],
      ),
    );
  }

  String _getContainerLabel() {
    final form = widget.medication.form?.toLowerCase() ?? '';
    // Customize label based on form
    if (form.contains('liquid') || form.contains('syrup') || form.contains('solu')) {
      return AppLocalizations.of(context)!.translate('bottle');
    } else if (form.contains('cream') || form.contains('gel') || form.contains('ointment')) {
      return AppLocalizations.of(context)!.translate('tube');
    } else if (form.contains('spray') || form.contains('inhaler')) {
      return AppLocalizations.of(context)!.translate('canister');
    } else if (form.contains('injection')) {
       return AppLocalizations.of(context)!.translate('vial');
    }
    
    // Default fallback
    return AppLocalizations.of(context)!.translate('pack_bottle');
  }

  void _saveAndNavigate() {
    // Check if either field contains alphabets
    if (_remainingHasError || _alertHasError) {
      String errorField = "";
      if (_remainingHasError) errorField = AppLocalizations.of(context)!.translate('remaining_dose');
      if (_alertHasError) errorField = AppLocalizations.of(context)!.translate('remind_when_left').replaceAll(':', '').trim();

      _showAlphabeticErrorDialog(errorField);
      _showAlphabeticErrorDialog(errorField);
      return;
    }

    if (_remainingIsNegative || _alertIsNegative) {
       ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.translate('negative_number_error')),
          duration: Duration(seconds: 2),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    if (!_isButtonEnabled) {
      _showValidationMessage();
      return;
    }

    // Consistency Check: If both are using calculator (By Pack), sizes must match
    if (_showCalculator && _showCalculatorAlert) {
      final stockSize = double.tryParse(containerSizeCtrl.text);
      final refillSize = double.tryParse(containerSizeAlertCtrl.text);
      if (stockSize != null && refillSize != null && stockSize != refillSize) {
         ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.translate('package_size_mismatch')
                  .replaceAll('{size1}', _formatNumber(stockSize))
                  .replaceAll('{size2}', _formatNumber(refillSize))
            ),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 4),
          ),
        );
        return;
      }
    }

    saveRefillData();
    
    // Navigate to Review Page
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MedReviewPage(
          medication: widget.medication,
          targetUserId: widget.targetUserId,
        ),
      ),
    );
  }

  String _getLocalizedUnit() {
    final unit = widget.medication.dosageUnit;
    final loc = AppLocalizations.of(context);
    if (loc == null) return unit;

    final Map<String, String> unitKeyMap = {
      'tablet(s)': 'unit_tablet',
      'capsule(s)': 'unit_capsule',
      'ml': 'unit_ml',
      'mg': 'unit_mg',
      'drops': 'unit_drops',
      'puff(s)': 'unit_puff',
      'spray(s)': 'unit_spray',
      'g': 'unit_g',
      'tsp': 'unit_tsp',
      'tbsp': 'unit_tbsp',
      'units': 'unit_units',
      'inhalation(s)': 'unit_inhalation',
      'application(s)': 'unit_application',
      'suppository': 'unit_suppository',
      'piece(s)': 'unit_piece',
      'patch': 'unit_patch',
      'sachet(s)': 'unit_sachet',
    };

    final key = unitKeyMap[unit] ?? unitKeyMap[unit.toLowerCase()];
    if (key != null) {
      return loc.translate(key);
    }
    
    // Fallback: try to translate directly if no mapping found (e.g. if unit is already a key)
    final directTrans = loc.translate(unit.toLowerCase());
    if (!directTrans.startsWith('Key not found')) return directTrans;

    return unit;
  }

  Widget inputLabel(String title, bool hasError, bool isNegative, bool isDecimalError) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: (hasError || isNegative || isDecimalError) ? Colors.red : Colors.black87,
          ),
        ),
        if (hasError)
          Padding(
            padding: EdgeInsets.only(top: 4.0),
            child: Text(
              AppLocalizations.of(context)!.translate('numbers_only'),
              style: TextStyle(
                fontSize: 12,
                color: Colors.red,
                fontStyle: FontStyle.italic,
              ),
              overflow: TextOverflow.visible,
            ),
          ),
        if (isDecimalError)
          Padding(
            padding: EdgeInsets.only(top: 4.0),
            child: Text(
              AppLocalizations.of(context)!.translate('whole_numbers_only'),
              style: TextStyle(
                fontSize: 12,
                color: Colors.red,
                fontStyle: FontStyle.italic,
              ),
              overflow: TextOverflow.visible,
            ),
          ),
         if (isNegative)
           Padding(
            padding: EdgeInsets.only(top: 4.0),
            child: Text(
              AppLocalizations.of(context)!.translate('negative_number_error'),
              style: TextStyle(
                fontSize: 12,
                color: Colors.red,
                fontStyle: FontStyle.italic,
              ),
              overflow: TextOverflow.visible,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF2E96B2),
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                          widget.medication.name ?? AppLocalizations.of(context)!.translate('medicine_fallback_name'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 2,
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
                    AppLocalizations.of(context)!.translate('set_refill_reminder'),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  // Simple hint
                  const SizedBox(height: 5),
                  Text(AppLocalizations.of(context)!.translate('fill_both_fields_numeric_hint'),
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.8),
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ),

              Expanded(
                child: ClipRRect(
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(30),
                    topRight: Radius.circular(30),
                  ),
                  child: Container(
                    decoration: const BoxDecoration(color: Colors.white),
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            Expanded(
                              child: SingleChildScrollView(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Stock Input Section
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        // Label
                                        Expanded(
                                          child: inputLabel(
                                            "${AppLocalizations.of(context)!.translate('stock')}",
                                            _remainingHasError,
                                            _remainingIsNegative,
                                            _remainingIsDecimalError,
                                          ),
                                        ),
                                        // Toggle
                                        Container(
                                          decoration: BoxDecoration(
                                            color: Colors.grey.shade100,
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(color: Colors.grey.shade300),
                                          ),
                                          child: Row(
                                            children: [
                                              _buildModeToggle(
                                                title: _getLocalizedUnit().length < 8 ? _getLocalizedUnit() : AppLocalizations.of(context)!.translate('unit'),
                                                isSelected: !_showCalculator,
                                                onTap: () {
                                                  setState(() {
                                                    _showCalculator = false;
                                                  });
                                                },
                                              ),
                                              _buildModeToggle(
                                                title: _getContainerLabel(),
                                                isSelected: _showCalculator,
                                                onTap: () {
                                                  setState(() {
                                                    _showCalculator = true;
                                                  });
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),

                                    // Content based on mode
                                    if (!_showCalculator) ...[
                                      // BY UNIT MODE
                                      _buildTextField(
                                        remainingCtrl,
                                        "${AppLocalizations.of(context)!.translate('enter_remaining_dose')} (e.g. 20)",
                                        Icons.inventory_2_outlined,
                                        hasError: _remainingHasError || _remainingIsNegative,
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
                                                    "${AppLocalizations.of(context)!.translate('size_per_pack')} (${_getLocalizedUnit()})",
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
                                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                                  child: Text('×', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: const Color(0xFF2E96B2))),
                                                ),
                                                Expanded(
                                                  child: _buildCompactTextField(
                                                    containerCountCtrl,
                                                    "e.g. 2",
                                                    Icons.numbers,
                                                    isInteger: true,
                                                    errorText: _qtyError,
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
                                                    "${remainingCtrl.text.isEmpty ? '0' : remainingCtrl.text} ${_getLocalizedUnit()}",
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

                                    const SizedBox(height: 30),
                                    
                                    // Refill Alert Input Section
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: inputLabel(
                                              AppLocalizations.of(context)!.translate('refill_threshold_label'), 
                                              _alertHasError, 
                                              _alertIsNegative,
                                              _alertIsDecimalError,
                                          ),
                                        ),
                                        // Toggle
                                        Container(
                                          decoration: BoxDecoration(
                                            color: Colors.grey.shade100,
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(color: Colors.grey.shade300),
                                          ),
                                          child: Row(
                                            children: [
                                              _buildModeToggle(
                                                title: _getLocalizedUnit().length < 8 ? _getLocalizedUnit() : AppLocalizations.of(context)!.translate('unit'),
                                                isSelected: !_showCalculatorAlert,
                                                onTap: () {
                                                  setState(() {
                                                    _showCalculatorAlert = false;
                                                  });
                                                },
                                              ),
                                              _buildModeToggle(
                                                title: _getContainerLabel(),
                                                isSelected: _showCalculatorAlert,
                                                onTap: () {
                                                  setState(() {
                                                    _showCalculatorAlert = true;
                                                  });
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    
                                    if (!_showCalculatorAlert) ...[
                                      // BY UNIT MODE
                                      _buildTextField(
                                        alertCtrl,
                                        AppLocalizations.of(context)!.translate('refill_when'),
                                        Icons.notifications_outlined,
                                        hasError: _alertHasError || _alertIsNegative,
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
                                                    "${AppLocalizations.of(context)!.translate('size_per_pack')} (${_getLocalizedUnit()})",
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
                                                    containerSizeAlertCtrl,
                                                    "e.g. 30",
                                                    Icons.fullscreen,
                                                    errorText: _sizeAlertError,
                                                    onChanged: (val) => _validateAndCalculateAlert(val, true),
                                                  ),
                                                ),
                                                Padding(
                                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                                  child: Text('×', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: const Color(0xFF2E96B2))),
                                                ),
                                                Expanded(
                                                  child: _buildCompactTextField(
                                                    containerCountAlertCtrl,
                                                    "e.g. 1",
                                                    Icons.numbers,
                                                    isInteger: true,
                                                    errorText: _qtyAlertError,
                                                    onChanged: (val) => _validateAndCalculateAlert(val, false),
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
                                                    "${alertCtrl.text.isEmpty ? '0' : alertCtrl.text} ${_getLocalizedUnit()}",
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

                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton(
                                    onPressed: _isButtonEnabled ? _saveAndNavigate : () {
                                      // When disabled, check if error is due to alphabets
                                      if (_remainingHasError || _alertHasError) {
                                        String errorField = "";
                                        if (_remainingHasError) errorField = AppLocalizations.of(context)!.translate('remaining_dose');
                                        if (_alertHasError) errorField = AppLocalizations.of(context)!.translate('remind_when_left').replaceAll(':', '').trim();
                                        _showAlphabeticErrorDialog(errorField);
                                      } else if (_remainingIsNegative || _alertIsNegative) {
                                         ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(AppLocalizations.of(context)!.translate('negative_number_error')),
                                            duration: Duration(seconds: 2),
                                            backgroundColor: Colors.orange,
                                          ),
                                        );
                                      } else {
                                        _showValidationMessage();
                                      }
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: _isButtonEnabled
                                          ? const Color(0xFF2E96B2)
                                          : Colors.grey.shade400, // Gray when disabled
                                      padding: const EdgeInsets.symmetric(vertical: 14),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    child: Text(
                                      AppLocalizations.of(context)!.translate('save_medication_btn'),
                                      style: TextStyle(
                                        fontSize: 18,
                                        color: _isButtonEnabled ? Colors.white : Colors.grey.shade700,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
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
              ),
            ],
          ),

    );
  }

  Widget _buildTextField(TextEditingController ctrl, String hint, IconData icon, {bool hasError = false, String? errorText, Function(String)? onChanged}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          margin: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: (hasError || errorText != null) ? Colors.red : Colors.grey.shade300,
              width: (hasError || errorText != null) ? 2.0 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: (hasError || errorText != null) ? Colors.red.withOpacity(0.1) : Colors.black.withOpacity(0.05),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Icon(icon, color: (hasError || errorText != null) ? Colors.red : const Color(0xFF2E96B2)),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: ctrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                  onChanged: onChanged,
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: hint,
                    hintStyle: TextStyle(color: Colors.grey.shade400),
                  ),
                ),
              ),
              if (hasError || errorText != null)
                const Padding(
                  padding: EdgeInsets.only(left: 8.0),
                  child: Icon(
                    Icons.error_outline,
                    color: Colors.red,
                    size: 18,
                  ),
                ),
            ],
          ),
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(left: 4, top: 4),
            child: Text(
              errorText,
              style: TextStyle(
                color: Colors.red,
                fontSize: 12,
              ),
            ),
          ),
      ],
    );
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
                    contentPadding: const EdgeInsets.only(bottom: 2), // Adjust alignment
                  ),
                ),
              ),
            ],
          ),
        ),
        if (errorText != null)
           Padding(
            padding: const EdgeInsets.only(left: 4, top: 4),
            child: Text(errorText, style: const TextStyle(color: Colors.red, fontSize: 10)),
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
}