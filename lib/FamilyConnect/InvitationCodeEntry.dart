import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'AcceptInvitationScreen.dart';
import '../services/app_localizations.dart';

// Custom TextInputFormatter to handle paste operations
class CodeInputFormatter extends TextInputFormatter {
  final Function(String, int) onPaste;
  final int index;
  
  CodeInputFormatter(this.onPaste, this.index);
  
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // If the new value is longer than 1 character, it's a paste operation
    if (newValue.text.length > 1) {
      // Clean the text first
      final cleanedText = newValue.text.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toUpperCase();
      
      if (cleanedText.isEmpty) {
        return oldValue;
      }
      
      // Call the paste handler to fill all fields (including first field)
      // Use Future.microtask to ensure it runs after the formatter returns
      Future.microtask(() {
        onPaste(newValue.text, index);
      });
      
      // Return the first character for the current field so it shows immediately
      // The _handlePaste will fill all other fields
      return TextEditingValue(
        text: cleanedText[0],
        selection: TextSelection.collapsed(offset: 1),
      );
    }
    
    // For single character, filter to alphanumeric only
    if (newValue.text.isNotEmpty && !RegExp(r'^[a-zA-Z0-9]$').hasMatch(newValue.text)) {
      return oldValue;
    }
    
    // Convert to uppercase for single character
    if (newValue.text.isNotEmpty) {
      return TextEditingValue(
        text: newValue.text.toUpperCase(),
        selection: newValue.selection,
      );
    }
    
    return newValue;
  }
}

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
  bool _isReturningFromError = false; // Track if we're returning from an error
  bool _isNavigating = false; // Prevent multiple simultaneous navigations

  @override
  void initState() {
    super.initState();
    // Initialize focus nodes
    for (int i = 0; i < 6; i++) {
      _controllers[i].addListener(() {
        _updateEnteredCode();
      });
    }
    
    // Auto-focus on the first entry field when page opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNodes[0].requestFocus();
    });
  }

  void _updateEnteredCode() {
    String code = '';
    for (int i = 0; i < 6; i++) {
      code += _controllers[i].text;
    }
    setState(() {
      _enteredCode = code;
    });
    
    // Auto-continue when all 6 digits are entered
    // BUT: Don't auto-submit if we're returning from an error (user needs to review/edit)
    // AND: Don't auto-submit if we're already navigating (prevents multiple navigations)
    if (code.length == 6 && !_isReturningFromError && !_isNavigating) {
      Future.delayed(const Duration(milliseconds: 100), () {
        if (mounted && _enteredCode.length == 6 && !_isReturningFromError && !_isNavigating) {
          _validateInvitationCode();
        }
      });
    }
  }

  void _onDigitChanged(String value, int index) {
    // Handle paste: if value length > 1, it's a paste operation
    if (value.length > 1) {
      _handlePaste(value, index);
      return;
    }
    
    // For single character input, ensure only one character is stored
    if (value.length > 1) {
      // This shouldn't happen for normal typing, but handle it
      _controllers[index].text = value[value.length - 1];
      return;
    }
    
    // Filter out non-alphanumeric characters
    if (value.isNotEmpty && !RegExp(r'^[a-zA-Z0-9]$').hasMatch(value)) {
      _controllers[index].clear();
      return;
    }

    // Auto move to next field
    if (value.isNotEmpty && index < 5) {
      Future.delayed(Duration(milliseconds: 50), () {
        if (mounted) {
          _focusNodes[index + 1].requestFocus();
        }
      });
    }

    // Auto move to previous field on backspace
    if (value.isEmpty && index > 0) {
      Future.delayed(Duration(milliseconds: 50), () {
        if (mounted) {
          _focusNodes[index - 1].requestFocus();
        }
      });
    }
  }
  
  void _handlePaste(String pastedText, int startIndex) {
    // Prevent paste handling if already navigating
    if (_isNavigating) {
      return;
    }
    
    // Remove non-alphanumeric characters from pasted text
    final cleanedText = pastedText.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toUpperCase();
    
    if (cleanedText.isEmpty) {
      // If paste contains no valid characters, clear current field
      _controllers[startIndex].clear();
      return;
    }
    
    // Temporarily disable listeners to prevent multiple _updateEnteredCode calls during paste
    // This prevents multiple navigation attempts
    for (int i = 0; i < 6; i++) {
      _controllers[i].removeListener(_updateEnteredCode);
    }
    
    // Clear all fields from startIndex onwards first
    for (int i = startIndex; i < 6; i++) {
      _controllers[i].clear();
    }
    
    // Fill fields starting from current index synchronously
    // Use a loop that properly maps cleanedText characters to controller indices
    int textIndex = 0;
    int controllerIndex = startIndex;
    
    while (textIndex < cleanedText.length && controllerIndex < 6) {
      // Set the text directly - this ensures all fields including first get filled
      _controllers[controllerIndex].text = cleanedText[textIndex];
      textIndex++;
      controllerIndex++;
    }
    
    // Re-enable listeners after filling all fields
    for (int i = 0; i < 6; i++) {
      _controllers[i].addListener(_updateEnteredCode);
    }
    
    // Force update by rebuilding the code string (manually, without triggering listeners)
    String newCode = '';
    for (int i = 0; i < 6; i++) {
      newCode += _controllers[i].text;
    }
    
    // Update the entered code state immediately
    setState(() {
      _enteredCode = newCode;
    });
    
    // Focus on the next empty field or the last field if all filled
    final finalControllerIndex = controllerIndex;
    Future.microtask(() {
      if (mounted && !_isNavigating) {
        if (finalControllerIndex < 6) {
          _focusNodes[finalControllerIndex].requestFocus();
        } else {
          // All fields filled, focus on last field
          _focusNodes[5].requestFocus();
          // Auto-submit if all 6 characters are filled (but not if returning from error or already navigating)
          if (_enteredCode.length == 6 && !_isReturningFromError && !_isNavigating) {
            Future.delayed(Duration(milliseconds: 500), () {
              if (mounted && _enteredCode.length == 6 && !_isReturningFromError && !_isNavigating) {
                _validateInvitationCode();
              }
            });
          }
        }
      }
    });
  }

  void _validateInvitationCode() async {
    if (_enteredCode.length == 6) {
      // Prevent multiple simultaneous navigations
      if (_isNavigating) {
        return;
      }
      
      // Set navigating flag to prevent duplicate navigations
      setState(() {
        _isNavigating = true;
        _isReturningFromError = false;
      });
      
      // Navigate to AcceptInvitationScreen and wait for result
      final result = await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => AcceptInvitationScreen(invitationId: _enteredCode),
        ),
      );
      
      // Reset navigating flag after navigation completes
      if (mounted) {
        setState(() {
          _isNavigating = false;
        });
      }
      
      // If result is false or null, it means there was an error
      // Focus on last field so user can easily edit
      if (result == false || result == null) {
        // Set flag to prevent auto-submit
        _isReturningFromError = true;
        
        // Focus on last field (index 5) so user can easily delete and re-enter
        Future.microtask(() {
          if (mounted) {
            _focusNodes[5].requestFocus();
            // Select all text in last field for easy deletion
            _controllers[5].selection = TextSelection(
              baseOffset: 0,
              extentOffset: _controllers[5].text.length,
            );
          }
        });
        
        // Reset flag after a delay so normal auto-submit can work again
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) {
            _isReturningFromError = false;
          }
        });
      }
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
              // Remove maxLength to allow paste detection
              // We'll handle single character restriction in onChanged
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
              inputFormatters: [
                // Custom formatter to handle paste and single character input
                CodeInputFormatter(_handlePaste, index),
              ],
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