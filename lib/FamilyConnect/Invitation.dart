import 'dart:math';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/app_localizations.dart';

// In Invitation.dart
class InvitationScreen extends StatefulWidget {
  final String targetUserType; // 'elderly' or 'caregiver'

  const InvitationScreen({super.key, this.targetUserType = 'elderly'});

  @override
  State<InvitationScreen> createState() => _InvitationScreenState();
}

class _InvitationScreenState extends State<InvitationScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _messageController = TextEditingController();

  String? _currentUserId;
  bool _isLoading = false;
  String _accessLevel = 'view'; // 'view' or 'manage' - for caregivers
  
  // Error messages for each field
  String? _nameError;
  String? _phoneError;
  String? _emailError;

  // Country code dropdown
  String _selectedCountryCode = '60'; // Default: Malaysia (+60)
  final List<Map<String, String>> _countryCodes = [
    {'code': '60', 'name': 'Malaysia (+60)'},
    {'code': '65', 'name': 'Singapore (+65)'},
    {'code': '62', 'name': 'Indonesia (+62)'},
    {'code': '63', 'name': 'Philippines (+63)'},
    {'code': '66', 'name': 'Thailand (+66)'},
    {'code': '84', 'name': 'Vietnam (+84)'},
    {'code': '91', 'name': 'India (+91)'},
    {'code': '86', 'name': 'China (+86)'},
    {'code': '1', 'name': 'USA/Canada (+1)'},
    {'code': '44', 'name': 'UK (+44)'},
    {'code': '61', 'name': 'Australia (+61)'},
    {'code': '64', 'name': 'New Zealand (+64)'},
  ];

  // Form validation
  final _formKey = GlobalKey<FormState>();

  // Rate limiting variables
  DateTime? _lastInvitationTime;
  int _invitationCount = 0;

  // Test mode flag (set based on your environment)
  final bool _isTestMode = false;

  static const Color primaryColor = Color(0xFF2E96B2);

  @override
  void initState() {
    super.initState();
    _getCurrentUser();
    _cleanupExpiredInvitations();
  }

  void _getCurrentUser() {
    User? user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      setState(() {
        _currentUserId = user.uid;
      });
    }
  }

  // Normalize phone number for comparison (remove spaces, dashes, etc.)
  String _normalizePhoneNumber(String phone) {
    // Remove all non-digit characters except +
    String normalized = phone.replaceAll(RegExp(r'[^\d+]'), '');
    // Ensure + is at the start if present
    if (normalized.startsWith('+')) {
      return normalized;
    }
    return '+$normalized';
  }

  // Check if phone numbers match (handles different formats)
  bool _phoneNumbersMatch(String phone1, String phone2) {
    String normalized1 = _normalizePhoneNumber(phone1);
    String normalized2 = _normalizePhoneNumber(phone2);
    return normalized1 == normalized2;
  }

  // Enhanced phone validation with country-specific rules
  bool _isValidPhone(String phone, String countryCode) {
    // Remove any non-digit characters for validation
    final digitsOnly = phone.replaceAll(RegExp(r'[^0-9]'), '');

    // Country-specific validation rules
    final Map<String, int> minLengths = {
      '60': 8,  // Malaysia: 8-9 digits without country code
      '65': 8,  // Singapore: 8 digits
      '62': 9,  // Indonesia: 9-13 digits
      '63': 9,  // Philippines: 9-10 digits
      '66': 8,  // Thailand: 8-9 digits
      '84': 9,  // Vietnam: 9-10 digits
      '91': 10, // India: 10 digits
      '86': 11, // China: 11 digits
      '1': 10,  // USA/Canada: 10 digits
      '44': 10, // UK: 10-11 digits
      '61': 9,  // Australia: 9 digits
      '64': 9,  // New Zealand: 9-10 digits
    };

    final minLength = minLengths[countryCode] ?? 7;
    final maxLength = 15; // Global maximum

    if (digitsOnly.length < minLength || digitsOnly.length > maxLength) {
      return false;
    }

    // Additional validation: check if it's all zeros or repeated digits
    if (RegExp(r'^0+$').hasMatch(digitsOnly) ||
        RegExp(r'^(\d)\1+$').hasMatch(digitsOnly)) {
      return false;
    }

    return true;
  }

  // Find target user by exact email & phone and check if already connected
  Future<Map<String, dynamic>?> _findTargetUserAndConnectionStatus(String email, String phone) async {
    try {
      if (_currentUserId == null) return null;

      // Normalize phone number for comparison
      final String normalizedPhone = _normalizePhoneNumber(phone);

      // 1) Find user by EXACT email
      QuerySnapshot emailQuery = await FirebaseFirestore.instance
          .collection('users')
          .where('UserEmail', isEqualTo: email)
          .limit(1)
          .get();

      String? targetUserId;
      if (emailQuery.docs.isNotEmpty) {
        targetUserId = emailQuery.docs.first.id;
      }

      if (targetUserId == null || targetUserId == _currentUserId) {
        return null; // User not found or same user
      }

      // 2) Verify phone also matches the same Firestore user
      final targetUserDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(targetUserId)
          .get();

      if (!targetUserDoc.exists) {
        return null;
      }

      final targetData = targetUserDoc.data() as Map<String, dynamic>;
      final storedPhone = targetData['UserContact']?.toString() ?? targetData['phone']?.toString() ?? '';
      if (storedPhone.isEmpty || !_phoneNumbersMatch(storedPhone, normalizedPhone)) {
        // Email matched but phone did not match this user
        return {
          'targetUserId': targetUserId,
          'phoneMismatch': true,
        };
      }

      // 3) Check if already connected
      // Check if target user is already in current user's connections
      final elderlyConnection = await FirebaseFirestore.instance
          .collection('users')
          .doc(_currentUserId)
          .collection('elderlyConnections')
          .doc(targetUserId)
          .get();

      if (elderlyConnection.exists) {
        return {
          'targetUserId': targetUserId,
          'connectionType': 'elderly',
        };
      }

      final caregiverConnection = await FirebaseFirestore.instance
          .collection('users')
          .doc(_currentUserId)
          .collection('caregiverConnections')
          .doc(targetUserId)
          .get();

      if (caregiverConnection.exists) {
        return {
          'targetUserId': targetUserId,
          'connectionType': 'caregiver',
        };
      }

      // Check if current user is already in target user's connections
      final targetElderlyConnection = await FirebaseFirestore.instance
          .collection('users')
          .doc(targetUserId)
          .collection('elderlyConnections')
          .doc(_currentUserId)
          .get();

      if (targetElderlyConnection.exists) {
        return {
          'targetUserId': targetUserId,
          'connectionType': 'elderly',
        };
      }

      final targetCaregiverConnection = await FirebaseFirestore.instance
          .collection('users')
          .doc(targetUserId)
          .collection('caregiverConnections')
          .doc(_currentUserId)
          .get();

      if (targetCaregiverConnection.exists) {
        return {
          'targetUserId': targetUserId,
          'connectionType': 'caregiver',
        };
      }

      return {
        'targetUserId': targetUserId,
        'connectionType': null,
        'phoneMismatch': false,
      };
    } catch (e) {
      print("Error checking existing connection: $e");
      return null; // If error, allow invitation (fail open)
    }
  }

  // Optimized method to check existing connections by phone
  Future<String?> _checkExistingConnectionByPhoneInConnections(String normalizedPhone) async {
    try {
      if (_currentUserId == null) return null;

      // Check both connection types using collectionGroup queries
      final elderlyConnectionsQuery = await FirebaseFirestore.instance
          .collectionGroup('elderlyConnections')
          .where('elderlyPhone', isEqualTo: normalizedPhone)
          .limit(1)
          .get();

      if (elderlyConnectionsQuery.docs.isNotEmpty) {
        return 'elderly';
      }

      final caregiverConnectionsQuery = await FirebaseFirestore.instance
          .collectionGroup('caregiverConnections')
          .where('caregiverPhone', isEqualTo: normalizedPhone)
          .limit(1)
          .get();

      if (caregiverConnectionsQuery.docs.isNotEmpty) {
        return 'caregiver';
      }

      return null; // No existing connection found
    } catch (e) {
      print("Error checking connections by phone: $e");
      return null;
    }
  }

  // Cleanup expired invitations
  Future<void> _cleanupExpiredInvitations() async {
    if (_isTestMode) return;

    try {
      final now = DateTime.now();
      final expiredInvitations = await FirebaseFirestore.instance
          .collection('invitations')
          .where('expiresAt', isLessThan: now)
          .where('status', isEqualTo: 'pending')
          .get();

      for (var doc in expiredInvitations.docs) {
        await doc.reference.update({'status': 'expired'});
      }
    } catch (e) {
      print("Error cleaning up expired invitations: $e");
    }
  }

  // Generate 6-digit alphanumeric code
  String _generateInvitationCode() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final random = Random();
    return String.fromCharCodes(
      Iterable.generate(
        6,
            (_) => chars.codeUnitAt(random.nextInt(chars.length)),
      ),
    );
  }

  // Format phone number as user types
  void _formatPhoneNumber() {
    String digits = _phoneController.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return;

    // Different formatting based on country code
    if (_selectedCountryCode == '1') {
      // US/Canada format: (XXX) XXX-XXXX
      if (digits.length <= 3) {
        _phoneController.text = digits;
      } else if (digits.length <= 6) {
        _phoneController.text = '(${digits.substring(0, 3)}) ${digits.substring(3)}';
      } else if (digits.length <= 10) {
        _phoneController.text = '(${digits.substring(0, 3)}) ${digits.substring(3, 6)}-${digits.substring(6)}';
      } else {
        _phoneController.text = '(${digits.substring(0, 3)}) ${digits.substring(3, 6)}-${digits.substring(6, 10)}';
      }
    } else {
      // Generic international format
      if (digits.length <= 3) {
        _phoneController.text = digits;
      } else if (digits.length <= 6) {
        _phoneController.text = '${digits.substring(0, 3)} ${digits.substring(3)}';
      } else {
        _phoneController.text = '${digits.substring(0, 3)} ${digits.substring(3, 6)} ${digits.substring(6)}';
      }
    }

    _phoneController.selection = TextSelection.fromPosition(
      TextPosition(offset: _phoneController.text.length),
    );
  }

  // Log invitation for analytics
  Future<void> _logInvitationSent(String invitationCode) async {
    if (_isTestMode) return;

    try {
      await FirebaseFirestore.instance
          .collection('analytics')
          .doc('invitations')
          .collection('sent')
          .add({
        'invitationCode': invitationCode,
        'senderId': _currentUserId,
        'targetType': widget.targetUserType,
        'timestamp': FieldValue.serverTimestamp(),
        'accessLevel': _accessLevel,
        'countryCode': _selectedCountryCode,
      });
    } catch (e) {
      print("Error logging invitation: $e");
      // Non-critical, so don't throw
    }
  }

  Future<void> _sendInvitation() async {
    // Rate limiting check
    if (!_checkRateLimit()) {
      return;
    }

    // Manual validation since validators always return null to prevent layout shifts
    bool isValid = true;
    
    // Validate name
    if (_nameController.text.trim().isEmpty) {
      setState(() {
        _nameError = AppLocalizations.of(context)!.translate('name_required');
      });
      isValid = false;
    } else if (_nameController.text.trim().length < 2) {
      setState(() {
        _nameError = AppLocalizations.of(context)!.translate('name_length_error');
      });
      isValid = false;
    } else {
      setState(() {
        _nameError = null;
      });
    }
    
    // Validate phone
    if (_phoneController.text.trim().isEmpty) {
      setState(() {
        _phoneError = AppLocalizations.of(context)!.translate('phone_required');
      });
      isValid = false;
    } else {
      final digitsOnly = _phoneController.text.replaceAll(RegExp(r'[^0-9]'), '');
      if (!_isValidPhone(digitsOnly, _selectedCountryCode)) {
        setState(() {
          _phoneError = 'Please enter a valid phone number';
        });
        isValid = false;
      } else {
        setState(() {
          _phoneError = null;
        });
      }
    }
    
    // Validate email
    if (_emailController.text.trim().isEmpty) {
      setState(() {
        _emailError = AppLocalizations.of(context)!.translate('email_required');
      });
      isValid = false;
    } else if (!_isValidEmail(_emailController.text.trim())) {
      setState(() {
        _emailError = AppLocalizations.of(context)!.translate('email_invalid_format') ??
            'Please enter a valid email address';
      });
      isValid = false;
    } else {
      setState(() {
        _emailError = null;
      });
    }
    
    if (!isValid) {
      return;
    }

    if (_currentUserId == null) {
      _showError(AppLocalizations.of(context)!.translate('login_required'));
      return;
    }

    setState(() => _isLoading = true);

    try {
      // Test mode: skip all Firestore operations
      if (_isTestMode) {
        await Future.delayed(Duration(seconds: 1)); // Simulate network delay
        final String testCode = _generateInvitationCode();
        _logInvitationSent(testCode); // Still log in test mode if needed
        if (!mounted) return;
        _showSuccessDialog(testCode);
        _invitationCount++;
        _lastInvitationTime = DateTime.now();
        return;
      }

      // Combine country code with phone number
      final String fullPhoneNumber = '+$_selectedCountryCode${_phoneController.text.trim().replaceAll(RegExp(r'[^0-9]'), '')}';
      final String targetEmail = _emailController.text.trim().toLowerCase();

      // Find the exact target user and see if already connected
      final targetInfo = await _findTargetUserAndConnectionStatus(targetEmail, fullPhoneNumber);
      if (targetInfo == null) {
        _showError(AppLocalizations.of(context)!.translate('invitation_target_not_found'));
        setState(() => _isLoading = false);
        return;
      }

      if (targetInfo['phoneMismatch'] == true) {
        _showError(AppLocalizations.of(context)!.translate('invitation_email_phone_mismatch'));
        setState(() => _isLoading = false);
        return;
      }

      if (targetInfo['connectionType'] != null) {
        final String existingConnectionType = targetInfo['connectionType'] as String;
        String connectionTypeLabel = existingConnectionType == 'elderly'
            ? AppLocalizations.of(context)!.translate('elderly_role')
            : AppLocalizations.of(context)!.translate('caregiver_role');
        _showError(
          AppLocalizations.of(context)!.translate('already_connected_error')
              .replaceAll('{name}', 'this user')
              .replaceAll('{type}', connectionTypeLabel),
        );
        setState(() => _isLoading = false);
        return;
      }

      // Generate 6-digit invitation code
      final String invitationCode = _generateInvitationCode();

      // Create invitation data matching your Firestore structure
      final Map<String, dynamic> invitationData = {
        'fromUserId': _currentUserId,
        'toEmail': targetEmail,
        'targetUserType': widget.targetUserType,
        'targetName': _nameController.text.trim(),
        'targetPhone': fullPhoneNumber,
        'accessLevel': _accessLevel,
        'status': 'pending',
        'invitationCode': invitationCode, // Store the 6-digit code
        'sentAt': FieldValue.serverTimestamp(),
        'expiresAt': DateTime.now().add(Duration(days: 7)),
        'countryCode': _selectedCountryCode,
      };

      // Store in global invitations collection
      await FirebaseFirestore.instance
          .collection('invitations')
          .doc(invitationCode) // Use invitation code as document ID
          .set(invitationData);

      // Store in user's sentInvitations subcollection
      await FirebaseFirestore.instance
          .collection('users')
          .doc(_currentUserId)
          .collection('sentInvitations')
          .doc(invitationCode)
          .set(invitationData);

      // Log the invitation for analytics
      await _logInvitationSent(invitationCode);

      // Send WhatsApp invitation
      await _sendWhatsAppInvitation(
        fullPhoneNumber,
        invitationCode,
      );

      // Update rate limiting counters
      _invitationCount++;
      _lastInvitationTime = DateTime.now();

      if (!mounted) return;
      _showSuccessDialog(invitationCode);
    } catch (e) {
      print("Error sending invitation: $e");
      _showError(AppLocalizations.of(context)!.translate('send_invitation_failed'));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // Check rate limiting
  bool _checkRateLimit() {
    final now = DateTime.now();

    // Reset counter if more than 1 hour has passed
    if (_lastInvitationTime != null) {
      final diff = now.difference(_lastInvitationTime!);
      if (diff.inHours >= 1) {
        _invitationCount = 0;
      }
    }

    // Check if user has exceeded limit (5 invitations per hour)
    if (_invitationCount >= 5) {
      _showError(AppLocalizations.of(context)!.translate('rate_limit_error') ??
          'Too many invitations sent. Please try again later.');
      return false;
    }

    return true;
  }

  Future<void> _sendWhatsAppInvitation(String phone, String invitationCode) async {
    try {
      final String role = widget.targetUserType == 'elderly'
          ? AppLocalizations.of(context)!.translate('elderly_role')
          : AppLocalizations.of(context)!.translate('caregiver_role');

      // Generate deep link
      final String deepLink = _generateDeepLink(invitationCode);

      // Format message with clickable HTTPS link
      // WhatsApp only makes HTTPS links clickable, not custom schemes
      String message = AppLocalizations.of(context)!.translate('whatsapp_invite_msg')
          .replaceAll('{role}', role)
          .replaceAll('{code}', invitationCode);

      // Replace the last occurrence of "Invitation Code: {code}" with the clickable HTTPS link
      // The template has: "...Invitation Code: {code}" at the end
      final codePattern = RegExp(r'Invitation Code:\s*' + RegExp.escape(invitationCode) + r'$');
      if (codePattern.hasMatch(message)) {
        // Replace the code with the clickable HTTPS link
        message = message.replaceFirst(codePattern, 'Invitation Code:\n$deepLink');
      } else {
        // Fallback: if pattern doesn't match, append the link
        message += "\n\n${AppLocalizations.of(context)!.translate('invitation_code_label')}:";
        message += "\n$deepLink";
      }
      
      // Add instruction that clicking the code/link will auto-connect
      message += "\n\n${AppLocalizations.of(context)!.translate('click_code_to_connect') ?? 'Click the link above to automatically connect!'}";

      // Remove + from phone number for wa.me
      final formattedPhone = phone.replaceAll('+', '');

      final url = "https://wa.me/$formattedPhone?text=${Uri.encodeComponent(message)}";

      // Use launchUrl for newer versions
      if (await canLaunchUrl(Uri.parse(url))) {
        await launchUrl(
          Uri.parse(url),
          mode: LaunchMode.externalApplication,
        );
      } else {
        // Try alternative format
        final altUrl = "https://wa.me/+$formattedPhone?text=${Uri.encodeComponent(message)}";
        await launchUrl(
          Uri.parse(altUrl),
          mode: LaunchMode.externalApplication,
        );
      }
    } catch (e) {
      print("WhatsApp launch error: $e");
      _showError(AppLocalizations.of(context)!.translate('whatsapp_error'));
    }
  }

  // Generate deep link
  String _generateDeepLink(String invitationCode) {
    // Use HTTPS link (clickable in WhatsApp)
    // Format: https://carecompanion-6417b.web.app/invitation/<code>
    // This will be clickable in WhatsApp and redirect to the app via invitation.html
    return "https://carecompanion-6417b.web.app/invitation/$invitationCode";
  }
  
  void _showSuccessDialog(String invitationCode) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green, size: 28),
            SizedBox(width: 12),
            Text(
              AppLocalizations.of(context)!.translate('invitation_sent_title'),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 20,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppLocalizations.of(context)!.translate('invitation_sent_msg').replaceAll('{name}', _nameController.text),
              style: TextStyle(fontSize: 16),
            ),
            SizedBox(height: 12),
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: primaryColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: primaryColor),
              ),
              child: Column(
                children: [
                  Text(
                    AppLocalizations.of(context)!.translate('invitation_code_label'),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: primaryColor,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    invitationCode,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                      color: Colors.black,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    AppLocalizations.of(context)!.translate('share_code_msg'),
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 12),
            Text(
              AppLocalizations.of(context)!.translate('invitation_delivery_msg'),
              style: TextStyle(fontSize: 14, color: Colors.grey[600]),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context)!.translate('ok'), style: TextStyle(color: primaryColor, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    ).then((_) => Navigator.pop(context));
  }

  bool _isValidEmail(String email) {
    final emailRegex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
    return emailRegex.hasMatch(email);
  }

  void _showError(String message) {
    if (!mounted) return;

    // Check if it's a rate limit error to show in dialog
    if (message.contains('Too many invitations')) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            AppLocalizations.of(context)!.translate('error') ?? 'Error',
            style: TextStyle(color: Colors.red),
          ),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('OK', style: TextStyle(color: primaryColor)),
            ),
          ],
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 3),
        ),
      );
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isElderly = widget.targetUserType == 'elderly';
    final title = isElderly
        ? AppLocalizations.of(context)!.translate('invite_elderly_title')
        : AppLocalizations.of(context)!.translate('invite_caregiver_title');
    final description = isElderly
        ? AppLocalizations.of(context)!.translate('invite_elderly_desc')
        : AppLocalizations.of(context)!.translate('invite_caregiver_desc');

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          Column(
            children: [
              // Header with background color
              Container(
                color: primaryColor,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                    child: Column(
                      children: [
                        // Back button and title row
                        Row(
                          children: [
                            GestureDetector(
                              onTap: () => Navigator.pop(context),
                              child: Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Center(
                                  child: Icon(Icons.arrow_back, color: primaryColor),
                                ),
                              ),
                            ),
                            SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(height: 6),
                                  Text(
                                    title,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  SizedBox(height: 8),
                                  Text(
                                    description,
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        // Icon in the header
                        SizedBox(height: 16),
                        Center(
                          child: Container(
                            width: 76,
                            height: 76,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                    color: Colors.black.withOpacity(0.12),
                                    blurRadius: 8,
                                    offset: Offset(0, 4)
                                ),
                              ],
                            ),
                            child: Center(
                              child: Icon(
                                isElderly ? Icons.elderly : Icons.health_and_safety,
                                size: 36,
                                color: primaryColor,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // Form content
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                  ),
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(20, 20, 20, 24),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Name Field
                          _buildNameField(),
                          SizedBox(height: 28),

                          // Phone Number Field with Country Code
                          _buildPhoneField(),
                          SizedBox(height: 28),

                          // Email Field
                          _buildEmailField(),
                          SizedBox(height: 28),

                          // Access Level Section (for caregivers only)
                          if (!isElderly) ...[
                            _buildAccessLevelSection(),
                            SizedBox(height: 28),
                          ],

                          // Send Button
                          _buildSendButton(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),

          // Loading overlay
          if (_isLoading)
            Container(
              color: Colors.black.withOpacity(0.5),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(color: primaryColor),
                          SizedBox(height: 16),
                          Text(
                            AppLocalizations.of(context)!.translate('sending_invitation') ?? 'Sending invitation...',
                            style: TextStyle(
                              color: Colors.grey[700],
                              fontSize: 16,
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

  Widget _buildNameField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.targetUserType == 'elderly'
              ? AppLocalizations.of(context)!.translate('elderly_name_label')
              : AppLocalizations.of(context)!.translate('caregiver_name_label'),
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.grey[700],
          ),
        ),
        SizedBox(height: 8),
        Container(
          height: 56,
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              SizedBox(width: 16),
              Icon(Icons.person, color: primaryColor, size: 22),
              SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 56,
                  child: TextFormField(
                    controller: _nameController,
                    decoration: InputDecoration(
                      hintText: AppLocalizations.of(context)!.translate('enter_full_name'),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: 16),
                      errorStyle: TextStyle(height: 0, fontSize: 0),
                      errorText: null,
                      contentPadding: EdgeInsets.symmetric(vertical: 15, horizontal: 0),
                      isDense: false,
                      filled: false,
                    ),
                  style: TextStyle(fontSize: 16),
                  textAlignVertical: TextAlignVertical.center,
                  validator: (value) {
                    // Always return null - we handle validation and error display manually
                    // This prevents TextFormField from changing its internal layout
                    String? error;
                    if (value == null || value.trim().isEmpty) {
                      error = AppLocalizations.of(context)!.translate('name_required');
                    } else if (value.trim().length < 2) {
                      error = AppLocalizations.of(context)!.translate('name_length_error');
                    }
                    
                    setState(() {
                      _nameError = error;
                    });
                    
                    // Always return null to prevent any layout changes
                    return null;
                  },
                  autofillHints: [AutofillHints.name],
                  onChanged: (value) {
                    if (_nameError != null) {
                      setState(() {
                        _nameError = null;
                      });
                    }
                  },
                  ),
                ),
              ),
              SizedBox(width: 16),
            ],
          ),
        ),
        SizedBox(height: 6),
        SizedBox(
          height: 18,
          child: _nameError != null
              ? Padding(
                  padding: const EdgeInsets.only(left: 4.0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _nameError!,
                      style: TextStyle(
                        color: Colors.red,
                        fontSize: 12,
                      ),
                    ),
                  ),
                )
              : SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _buildPhoneField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppLocalizations.of(context)!.translate('phone_number_label'),
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.grey[700],
          ),
        ),
        SizedBox(height: 8),
        Row(
          children: [
            // Country Code Dropdown
            Container(
              height: 56,
              width: 120,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedCountryCode,
                    isExpanded: true,
                    icon: Icon(Icons.arrow_drop_down, color: primaryColor, size: 24),
                    style: TextStyle(fontSize: 16, color: Colors.black87),
                    items: _countryCodes.map((country) {
                      return DropdownMenuItem<String>(
                        value: country['code'],
                        child: Text(
                          '+${country['code']}',
                          style: TextStyle(fontWeight: FontWeight.w500),
                        ),
                      );
                    }).toList(),
                    onChanged: (value) {
                      setState(() {
                        _selectedCountryCode = value!;
                      });
                    },
                  ),
                ),
              ),
            ),
            SizedBox(width: 12),
            // Phone Number Input
            Expanded(
              child: Container(
                height: 56,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    SizedBox(width: 16),
                    Icon(Icons.phone, color: primaryColor, size: 22),
                    SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 56,
                        child: TextFormField(
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          decoration: InputDecoration(
                            hintText: AppLocalizations.of(context)!.translate('phone_number_hint'),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: 16),
                            errorStyle: TextStyle(height: 0, fontSize: 0),
                            errorText: null,
                            contentPadding: EdgeInsets.symmetric(vertical: 15, horizontal: 0),
                            isDense: false,
                            filled: false,
                          ),
                        style: TextStyle(fontSize: 16),
                        textAlignVertical: TextAlignVertical.center,
                        onChanged: (value) {
                          _formatPhoneNumber();
                          if (_phoneError != null) {
                            setState(() {
                              _phoneError = null;
                            });
                          }
                        },
                        validator: (value) {
                          // Always return null - we handle validation and error display manually
                          // This prevents TextFormField from changing its internal layout
                          String? error;
                          if (value == null || value.trim().isEmpty) {
                            error = AppLocalizations.of(context)!.translate('phone_required');
                          } else {
                            // Get digits only for validation
                            final digitsOnly = value.replaceAll(RegExp(r'[^0-9]'), '');
                            if (!_isValidPhone(digitsOnly, _selectedCountryCode)) {
                              error = 'Please enter a valid phone number';
                            }
                          }
                          
                          setState(() {
                            _phoneError = error;
                          });
                          
                          // Always return null to prevent any layout changes
                          return null;
                        },
                        autofillHints: [AutofillHints.telephoneNumber],
                        ),
                      ),
                    ),
                    SizedBox(width: 16),
                  ],
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: 8),
        SizedBox(
          height: 18,
          child: _phoneError != null
              ? Padding(
                  padding: const EdgeInsets.only(left: 4.0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _phoneError!,
                      style: TextStyle(
                        color: Colors.red,
                        fontSize: 12,
                      ),
                    ),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.only(left: 4.0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _getCountryPhoneHint(),
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600],
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  String _getCountryPhoneHint() {
    final Map<String, String> hints = {
      '60': 'Example: 123456789 (9 digits)',
      '65': 'Example: 91234567 (8 digits)',
      '1': 'Example: (123) 456-7890 (10 digits)',
      '44': 'Example: 7123456789 (10-11 digits)',
      '91': 'Example: 9876543210 (10 digits)',
    };
    return hints[_selectedCountryCode] ?? 'Enter phone number without country code';
  }

  Widget _buildEmailField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppLocalizations.of(context)!.translate('email_address_label'),
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.grey[700],
          ),
        ),
        SizedBox(height: 8),
        Container(
          height: 56,
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              SizedBox(width: 16),
              Icon(Icons.email, color: primaryColor, size: 22),
              SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 56,
                  child: TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      hintText: AppLocalizations.of(context)!.translate('caregiver_email_hint'),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: 16),
                      errorStyle: TextStyle(height: 0, fontSize: 0),
                      errorText: null,
                      contentPadding: EdgeInsets.symmetric(vertical: 15, horizontal: 0),
                      isDense: false,
                      filled: false,
                    ),
                    style: TextStyle(fontSize: 16),
                    textAlignVertical: TextAlignVertical.center,
                    validator: (value) {
                    // Always return null - we handle validation and error display manually
                    // This prevents TextFormField from changing its internal layout
                    String? error;
                    if (value == null || value.trim().isEmpty) {
                      error = AppLocalizations.of(context)!.translate('email_required');
                    } else if (!_isValidEmail(value.trim())) {
                      error = AppLocalizations.of(context)!.translate('email_invalid_format') ??
                          'Please enter a valid email address';
                    }
                    
                    setState(() {
                      _emailError = error;
                    });
                    
                    // Always return null to prevent any layout changes
                    return null;
                  },
                  autofillHints: [AutofillHints.email],
                  onChanged: (value) {
                    if (_emailError != null) {
                      setState(() {
                        _emailError = null;
                      });
                    }
                  },
                  ),
                ),
              ),
              SizedBox(width: 16),
            ],
          ),
        ),
        SizedBox(height: 6),
        SizedBox(
          height: 18,
          child: _emailError != null
              ? Padding(
                  padding: const EdgeInsets.only(left: 4.0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _emailError!,
                      style: TextStyle(
                        color: Colors.red,
                        fontSize: 12,
                      ),
                    ),
                  ),
                )
              : SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _buildAccessLevelSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppLocalizations.of(context)!.translate('access_level'),
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.grey[700],
          ),
        ),
        SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _accessLevel,
                isExpanded: true,
                icon: Icon(Icons.arrow_drop_down, color: primaryColor, size: 28),
                style: TextStyle(fontSize: 16, color: Colors.black87),
                items: [
                  DropdownMenuItem(
                    value: 'view',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(AppLocalizations.of(context)!.translate('view_only_label'), style: TextStyle(fontWeight: FontWeight.w600)),
                        SizedBox(height: 2),
                        Text(
                          AppLocalizations.of(context)!.translate('view_only_desc'),
                          style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                        ),
                      ],
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'manage',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(AppLocalizations.of(context)!.translate('manage_access'), style: TextStyle(fontWeight: FontWeight.w600)),
                        SizedBox(height: 2),
                        Text(
                          AppLocalizations.of(context)!.translate('manage_medications_desc'),
                          style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                        ),
                      ],
                    ),
                  ),
                ],
                onChanged: (value) => setState(() => _accessLevel = value!),
              ),
            ),
          ),
        ),
        SizedBox(height: 8),
        Container(
          padding: EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: primaryColor.withOpacity(0.05),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: primaryColor.withOpacity(0.2)),
          ),
          child: Row(
            children: [
              Icon(
                _accessLevel == 'view' ? Icons.visibility : Icons.edit,
                color: primaryColor,
                size: 16,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  _accessLevel == 'view'
                      ? AppLocalizations.of(context)!.translate('access_level_hint_view')
                      : AppLocalizations.of(context)!.translate('access_level_hint_manage'),
                  style: TextStyle(
                    color: Colors.grey[700],
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSendButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: _isLoading ? null : _sendInvitation,
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
          padding: EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: 2,
          shadowColor: primaryColor.withOpacity(0.3),
        ),
        child: _isLoading
            ? SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            color: Colors.white,
            strokeWidth: 2,
          ),
        )
            : Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.send, size: 20),
            SizedBox(width: 8),
            Text(
              AppLocalizations.of(context)!.translate('send_invitation_btn'),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ],
        ),
      ),
    );
  }
}