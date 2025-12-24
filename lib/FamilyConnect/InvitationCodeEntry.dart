import 'package:flutter/material.dart';
import 'AcceptInvitationScreen.dart';
import '../services/app_localizations.dart';

class InvitationCodeEntry extends StatefulWidget {
  const InvitationCodeEntry({super.key});

  @override
  State<InvitationCodeEntry> createState() => _InvitationCodeEntryState();
}

class _InvitationCodeEntryState extends State<InvitationCodeEntry> {
  final List<TextEditingController> _controllers = List.generate(6, (index) => TextEditingController());
  final List<FocusNode> _focusNodes = List.generate(6, (index) => FocusNode());
  final Color primaryColor = const Color(0xFF2E96B2);
  String _enteredCode = '';

  @override
  void initState() {
    super.initState();
    // Initialize focus nodes
    for (int i = 0; i < 6; i++) {
      _controllers[i].addListener(() {
        _updateEnteredCode();
      });
    }
  }

  void _updateEnteredCode() {
    String code = '';
    for (int i = 0; i < 6; i++) {
      code += _controllers[i].text;
    }
    setState(() {
      _enteredCode = code;
    });
  }

  void _onDigitChanged(String value, int index) {
    // Only allow single character
    if (value.length > 1) {
      _controllers[index].text = value[value.length - 1];
    }

    // Auto move to next field
    if (value.isNotEmpty && index < 5) {
      Future.delayed(Duration(milliseconds: 50), () {
        _focusNodes[index + 1].requestFocus();
      });
    }

    // Auto move to previous field on backspace
    if (value.isEmpty && index > 0) {
      Future.delayed(Duration(milliseconds: 50), () {
        _focusNodes[index - 1].requestFocus();
      });
    }
  }

  void _validateInvitationCode() {
    if (_enteredCode.length == 6) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => AcceptInvitationScreen(invitationId: _enteredCode),
        ),
      );
    } else {
      _showError(AppLocalizations.of(context)!.translate('enter_all_chars'));
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  void dispose() {
    for (var controller in _controllers) {
      controller.dispose();
    }
    for (var focusNode in _focusNodes) {
      focusNode.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(AppLocalizations.of(context)!.translate('enter_invitation_code')),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView( // Wrap with SingleChildScrollView
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 40),
              Text(
                AppLocalizations.of(context)!.translate('enter_invitation_code'),
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[800],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                AppLocalizations.of(context)!.translate('enter_code_subtitle'),
                style: TextStyle(
                  color: Colors.grey[600],
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 40),

              // 6 horizontal lines for code input - FIXED WIDTH
              Container(
                width: double.infinity, // Take full width
                padding: const EdgeInsets.symmetric(horizontal: 16), // Reduced padding
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: List.generate(6, (index) {
                    return _buildDigitField(index);
                  }),
                ),
              ),

              const SizedBox(height: 50),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _enteredCode.length == 6 ? _validateInvitationCode : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _enteredCode.length == 6 ? primaryColor : Colors.grey,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 2,
                  ),
                  child: Text(
                    AppLocalizations.of(context)!.translate('continue_btn'),
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),

              const SizedBox(height: 20),

              Center(
                child: TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                  },
                  child: Text(
                    AppLocalizations.of(context)!.translate('no_code_btn'),
                    style: TextStyle(fontSize: 16, color: primaryColor),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDigitField(int index) {
    return SizedBox(
      width: 40, // Reduced from 48 to 40
      child: Column(
        children: [
          // Text field
          Container(
            height: 50,
            child: TextField(
              controller: _controllers[index],
              focusNode: _focusNodes[index],
              keyboardType: TextInputType.text,
              textAlign: TextAlign.center,
              maxLength: 1,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: primaryColor,
                letterSpacing: 0,
              ),
              decoration: InputDecoration(
                counterText: '',
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
              onChanged: (value) => _onDigitChanged(value, index),
              onTap: () {
                // Select all text when tapped
                _controllers[index].selection = TextSelection(
                  baseOffset: 0,
                  extentOffset: _controllers[index].text.length,
                );
              },
            ),
          ),

          // Bottom horizontal line (fixed color)
          Container(
            height: 3,
            width: 40, // Match the width
            color: primaryColor,
          ),
        ],
      ),
    );
  }
}