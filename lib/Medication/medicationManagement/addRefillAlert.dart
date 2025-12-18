import 'package:flutter/material.dart';
import '../../services/firebase_service.dart';
import '../medicationHome.dart';
import '../medicationModel.dart';
import 'confirmAdd.dart';

class MedRefillPage extends StatefulWidget {
  final Medication medication;
  const MedRefillPage({super.key, required this.medication});

  @override
  State<MedRefillPage> createState() => _MedRefillPageState();
}

class _MedRefillPageState extends State<MedRefillPage> {
  final TextEditingController remainingCtrl = TextEditingController();
  final TextEditingController alertCtrl = TextEditingController();
  bool _isButtonEnabled = false; // Track if button should be enabled
  bool _remainingHasError = false;
  bool _alertHasError = false;

  // Regular expression to check if string contains letters (alphabets)
  final RegExp _letterRegex = RegExp(r'[a-zA-Z]');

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

  // Validate that text contains only numbers (no alphabets)
  bool _isValidNumber(String text) {
    if (text.isEmpty) return true; // Empty is valid for validation purposes
    return !_letterRegex.hasMatch(text);
  }

  void _checkFields() {
    final remainingText = remainingCtrl.text.trim();
    final alertText = alertCtrl.text.trim();

    // Check for alphabetic characters
    setState(() {
      _remainingHasError = !_isValidNumber(remainingText);
      _alertHasError = !_isValidNumber(alertText);
    });

    // Enable button only if both fields have text and contain no alphabets
    final isEnabled = remainingText.isNotEmpty &&
        alertText.isNotEmpty &&
        !_remainingHasError &&
        !_alertHasError;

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
      const SnackBar(
        content: Text("Please fill in both fields with valid numbers only"),
        duration: Duration(seconds: 2),
        backgroundColor: Colors.orange,
      ),
    );
  }

  void _showAlphabeticErrorDialog(String fieldName) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Invalid Input"),
        content: Text("$fieldName should contain only numbers. Please remove any letters."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("OK"),
          ),
        ],
      ),
    );
  }

  void _saveAndNavigate() {
    // Check if either field contains alphabets
    if (_remainingHasError || _alertHasError) {
      String errorField = "";
      if (_remainingHasError) errorField = "Remaining Dose";
      if (_alertHasError) errorField = "Remind me when left";

      _showAlphabeticErrorDialog(errorField);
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
        builder: (context) => MedReviewPage(medication: widget.medication),
      ),
    );
  }

  Widget inputLabel(String title, bool hasError) {
    return Row(
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: hasError ? Colors.red : Colors.black87,
          ),
        ),
        if (hasError)
          const Padding(
            padding: EdgeInsets.only(left: 8.0),
            child: Text(
              "(Numbers only)",
              style: TextStyle(
                fontSize: 14,
                color: Colors.red,
                fontStyle: FontStyle.italic,
              ),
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
                          widget.medication.name ?? "Medicine",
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
                  const Text(
                    "Set a Refill Reminder",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  // Simple hint
                  const SizedBox(height: 5),
                  Text( "Fill both fields with numbers only",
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
                                    inputLabel("Remaining Dose", _remainingHasError),
                                    const SizedBox(height: 8),
                                    _buildTextField(
                                      remainingCtrl,
                                      "Enter remaining dose",
                                      Icons.medical_services_outlined,
                                      hasError: _remainingHasError,
                                    ),
                                    const SizedBox(height: 30),
                                    inputLabel("Remind me when left:", _alertHasError),
                                    _buildTextField(
                                      alertCtrl,
                                      "Refill When",
                                      Icons.notifications_outlined,
                                      hasError: _alertHasError,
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
                                        if (_remainingHasError) errorField = "Remaining Dose";
                                        if (_alertHasError) errorField = "Remind me when left";
                                        _showAlphabeticErrorDialog(errorField);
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
                                      "Save Medication",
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