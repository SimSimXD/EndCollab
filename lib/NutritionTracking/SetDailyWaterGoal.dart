import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class SetDailyWaterGoal extends StatefulWidget {
  final int currentGoal;
  final Function(int) onGoalUpdated;

  const SetDailyWaterGoal({
    super.key,
    required this.currentGoal,
    required this.onGoalUpdated,
  });

  @override
  State<SetDailyWaterGoal> createState() => _SetDailyWaterGoalState();
}

class _SetDailyWaterGoalState extends State<SetDailyWaterGoal> {
  final int glassSize = 250;
  late int selectedGoal;
  bool isCustom = false;
  final TextEditingController _customController = TextEditingController();

  // Firebase instances
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  @override
  void initState() {
    super.initState();
    selectedGoal = widget.currentGoal;

    // Check if current goal matches predefined options
    final predefinedOptions = [6, 8, 10];
    isCustom = !predefinedOptions.any((option) => option * glassSize == widget.currentGoal);

    if (isCustom) {
      _customController.text = (widget.currentGoal ~/ glassSize).toString();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(0xFFF8F9FA),
      appBar: AppBar(
        title: Text(
          "Set Daily Water Goal",
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Color(0xFF2E96B2),
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.only(
            bottomLeft: Radius.circular(20),
            bottomRight: Radius.circular(20),
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Current Goal Display
              Container(
                width: double.infinity,
                padding: EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 15,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Text(
                      "Current Goal",
                      style: TextStyle(
                        fontSize: 15,
                        color: Colors.grey[600],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      "${widget.currentGoal ~/ glassSize} glasses • ${widget.currentGoal} ml",
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF2E96B2),
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(height: 25),

              // Predefined Options
              Text(
                "Choose Goal",
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[800],
                ),
              ),
              SizedBox(height: 14),

              // Predefined goal buttons
              Row(
                children: [
                  _buildGoalOption(6, "6 Glasses", "1500 ml"),
                  SizedBox(width: 12),
                  _buildGoalOption(8, "8 Glasses", "2000 ml"),
                  SizedBox(width: 12),
                  _buildGoalOption(10, "10 Glasses", "2500 ml"),
                ],
              ),

              SizedBox(height: 18),

              // Custom Option
              GestureDetector(
                onTap: () {
                  setState(() {
                    isCustom = true;
                  });
                  // Close keyboard if it's open
                  FocusScope.of(context).unfocus();
                  // Delay focus to prevent immediate keyboard popup
                  Future.delayed(Duration(milliseconds: 100), () {
                    FocusScope.of(context).requestFocus(FocusNode());
                  });
                },
                child: Container(
                  padding: EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: isCustom ? Color(0xFF2E96B2).withOpacity(0.1) : Colors.white,
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(
                      color: isCustom ? Color(0xFF2E96B2) : Colors.grey.shade300,
                      width: isCustom ? 2 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isCustom ? Color(0xFF2E96B2) : Colors.grey.shade400,
                            width: 2,
                          ),
                          color: isCustom ? Color(0xFF2E96B2) : Colors.transparent,
                        ),
                        child: isCustom
                            ? Icon(Icons.check, size: 14, color: Colors.white)
                            : SizedBox(),
                      ),
                      SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Custom",
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: Colors.grey[800],
                              ),
                            ),
                            SizedBox(height: 3),
                            Text(
                              "Set your own daily goal",
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.grey[600],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Custom Input Field
              if (isCustom) ...[
                SizedBox(height: 18),
                TextField(
                  controller: _customController,
                  keyboardType: TextInputType.number,
                  style: TextStyle(
                    fontSize: 16,
                  ),
                  decoration: InputDecoration(
                    labelText: "Number of Glasses",
                    labelStyle: TextStyle(
                      fontSize: 15,
                    ),
                    hintText: "Enter number of glasses...",
                    hintStyle: TextStyle(
                      fontSize: 15,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: Color(0xFF2E96B2)),
                    ),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    suffixText: "glasses",
                    suffixStyle: TextStyle(
                      color: Colors.grey[600],
                      fontSize: 14,
                    ),
                  ),
                  onChanged: (value) {
                    if (value.isNotEmpty) {
                      final glasses = int.tryParse(value) ?? 0;
                      if (glasses >= 1 && glasses <= 20) {
                        setState(() {
                          selectedGoal = glasses * glassSize;
                        });
                      }
                    }
                  },
                ),
                SizedBox(height: 6),
                if (_customController.text.isNotEmpty)
                  Text(
                    "Equivalent to ${selectedGoal} ml per day",
                    style: TextStyle(
                      color: Color(0xFF2E96B2),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],

              SizedBox(height: 30), // Reduced space before button

              // Save Button
              Container(
                width: double.infinity,
                margin: EdgeInsets.only(bottom: 20), // Add bottom margin for safety
                child: ElevatedButton(
                  onPressed: _saveGoal,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Color(0xFF2E96B2),
                    padding: EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    "Save Goal",
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGoalOption(int glasses, String title, String subtitle) {
    final goalValue = glasses * glassSize;
    final isSelected = !isCustom && selectedGoal == goalValue;

    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            selectedGoal = goalValue;
            isCustom = false;
            _customController.clear();
          });
        },
        child: Container(
          padding: EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isSelected ? Color(0xFF2E96B2).withOpacity(0.1) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected ? Color(0xFF2E96B2) : Colors.grey.shade300,
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected ? Color(0xFF2E96B2) : Colors.grey.shade400,
                    width: 2,
                  ),
                  color: isSelected ? Color(0xFF2E96B2) : Colors.transparent,
                ),
                child: isSelected
                    ? Icon(Icons.check, size: 20, color: Colors.white)
                    : SizedBox(),
              ),
              SizedBox(height: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey[800],
                ),
              ),
              SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey[600],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _saveGoal() async {
    // Validate custom input
    if (isCustom && _customController.text.isEmpty) {
      _showErrorDialog("Please enter a number of glasses");
      return;
    }

    if (isCustom) {
      final glasses = int.tryParse(_customController.text);
      if (glasses == null || glasses < 1) {
        _showErrorDialog("Please enter a valid number of glasses (minimum 1)");
        return;
      }

      if (glasses > 20) {
        _showErrorDialog("Please enter a reasonable number of glasses (maximum 20)");
        return;
      }
    }

    try {
      // Get current user
      final User? user = _auth.currentUser;
      if (user == null) {
        _showErrorDialog("No user logged in. Please log in to save your goal.");
        return;
      }

      // Show loading indicator
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => Center(
          child: CircularProgressIndicator(
            color: Color(0xFF2E96B2),
          ),
        ),
      );

      // Save to Firebase
      await _firestore.collection('users').doc(user.uid).set({
        'dailyWaterGoal': selectedGoal,
        'lastUpdated': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      print("Daily goal saved to Firebase: $selectedGoal ml");

      // Close loading dialog
      Navigator.pop(context);

      // Update the parent widget
      widget.onGoalUpdated(selectedGoal);

      // Show success message
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "✅ Daily goal updated to ${selectedGoal ~/ glassSize} glasses",
            style: TextStyle(fontSize: 16),
          ),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          duration: Duration(seconds: 3),
        ),
      );

      // Navigate back
      Navigator.pop(context);

    } catch (e) {
      // Close loading dialog if it's still showing
      if (Navigator.canPop(context)) {
        Navigator.pop(context);
      }

      print('Error saving goal to Firebase: $e');
      _showErrorDialog("Failed to save goal. Please try again.");
    }
  }

  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: Row(
          children: [
            Container(
              padding: EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.error_outline_rounded, color: Colors.red),
            ),
            SizedBox(width: 12),
            Text(
              "Invalid Input",
              style: TextStyle(fontSize: 18),
            ),
          ],
        ),
        content: Text(
          message,
          style: TextStyle(color: Colors.grey[600]),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Color(0xFF2E96B2),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(context),
            child: Text("OK"),
          ),
        ],
      ),
    );
  }
}