import 'package:flutter/material.dart';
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



  @override
  void initState() {
    super.initState();
    // Listen to text changes in both fields
    remainingCtrl.addListener(_checkFields);
    alertCtrl.addListener(_checkFields);
  }

  @override
  void dispose() {
    remainingCtrl.removeListener(_checkFields);
    alertCtrl.removeListener(_checkFields);
    remainingCtrl.dispose();
    alertCtrl.dispose();
    super.dispose();
  }

  // Validate that text contains only valid numbers
  bool _isValidNumber(String text) {
    if (text.isEmpty) return true; // Empty is valid for validation purposes
    return int.tryParse(text) != null;
  }

  bool _isNegative(String text) {
      if (text.isEmpty) return false;
      final val = num.tryParse(text);
      return val != null && val < 0;
  }

  void _checkFields() {
    final remainingText = remainingCtrl.text.trim();
    final alertText = alertCtrl.text.trim();

    // Check for alphabetic characters
    setState(() {
      _remainingHasError = !_isValidNumber(remainingText);
      _alertHasError = !_isValidNumber(alertText);
      _remainingIsNegative = _isNegative(remainingText);
      _alertIsNegative = _isNegative(alertText);
    });

    // Enable button only if both fields have text and contain no alphabets
    final isEnabled = remainingText.isNotEmpty &&
        alertText.isNotEmpty &&
        !_remainingHasError &&
        !_remainingHasError &&
        !_alertHasError &&
        !_remainingIsNegative &&
        !_alertIsNegative;

    if (_isButtonEnabled != isEnabled) {
      setState(() {
        _isButtonEnabled = isEnabled;
      });
    }
  }

  void saveRefillData() {
    widget.medication.stock = int.tryParse(remainingCtrl.text) ?? 0;
    widget.medication.refillThreshold = int.tryParse(alertCtrl.text) ?? 0;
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

  Widget inputLabel(String title, bool hasError, bool isNegative) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: (hasError || isNegative) ? Colors.red : Colors.black87,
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
                                    inputLabel(AppLocalizations.of(context)!.translate('remaining_dose'), _remainingHasError, _remainingIsNegative),
                                    const SizedBox(height: 8),
                                    _buildTextField(
                                      remainingCtrl,
                                      AppLocalizations.of(context)!.translate('enter_remaining_dose'),
                                      Icons.medical_services_outlined,
                                      hasError: _remainingHasError || _remainingIsNegative,
                                    ),
                                    const SizedBox(height: 30),
                                    inputLabel(AppLocalizations.of(context)!.translate('remind_when_left'), _alertHasError, _alertIsNegative),
                                    _buildTextField(
                                      alertCtrl,
                                      AppLocalizations.of(context)!.translate('refill_when'),
                                      Icons.notifications_outlined,
                                      hasError: _alertHasError || _alertIsNegative,
                                    ),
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

  Widget _buildTextField(TextEditingController ctrl, String hint, IconData icon, {bool hasError = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: hasError ? Colors.red : Colors.grey.shade300,
          width: hasError ? 2.0 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: hasError ? Colors.red.withOpacity(0.1) : Colors.black.withOpacity(0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(
            icon,
            color: hasError ? Colors.red : Colors.grey,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                hintText: hint,
                border: InputBorder.none,
                hintStyle: TextStyle(
                  color: hasError ? Colors.red.shade300 : null,
                ),
              ),
              style: TextStyle(
                color: hasError ? Colors.red : Colors.black,
              ),
            ),
          ),
          if (hasError)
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
    );
  }
}