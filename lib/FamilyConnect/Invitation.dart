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

  static const Color primaryColor = Color(0xFF2E96B2);

  @override
  void initState() {
    super.initState();
    _getCurrentUser();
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

  // Check if user with email/phone is already connected
  Future<String?> _checkExistingConnectionByEmailOrPhone(String email, String phone) async {
    try {
      if (_currentUserId == null) return null;

      // Normalize phone number for comparison
      final String normalizedPhone = _normalizePhoneNumber(phone);

      // Find user by email or phone
      QuerySnapshot emailQuery = await FirebaseFirestore.instance
          .collection('users')
          .where('UserEmail', isEqualTo: email)
          .limit(1)
          .get();

      String? targetUserId;
      if (emailQuery.docs.isNotEmpty) {
        targetUserId = emailQuery.docs.first.id;
      }

      // Check by phone number - search all users and compare normalized phone numbers
      if (targetUserId == null) {
        final allUsersSnapshot = await FirebaseFirestore.instance
            .collection('users')
            .get();
        
        for (var doc in allUsersSnapshot.docs) {
          final userData = doc.data();
          final userPhone = userData['phone']?.toString() ?? '';
          if (userPhone.isNotEmpty && _phoneNumbersMatch(userPhone, normalizedPhone)) {
            targetUserId = doc.id;
            break;
          }
        }
      }

      // Check existing connections by phone number stored in connection documents
      String? connectionByPhone = await _checkExistingConnectionByPhoneInConnections(normalizedPhone);
      if (connectionByPhone != null) {
        return connectionByPhone;
      }

      if (targetUserId == null || targetUserId == _currentUserId) {
        return null; // User not found or same user
      }

      // Check if target user is already in current user's connections
      final elderlyConnection = await FirebaseFirestore.instance
          .collection('users')
          .doc(_currentUserId)
          .collection('elderlyConnections')
          .doc(targetUserId)
          .get();

      if (elderlyConnection.exists) {
        return 'elderly';
      }

      final caregiverConnection = await FirebaseFirestore.instance
          .collection('users')
          .doc(_currentUserId)
          .collection('caregiverConnections')
          .doc(targetUserId)
          .get();

      if (caregiverConnection.exists) {
        return 'caregiver';
      }

      // Check if current user is already in target user's connections
      final targetElderlyConnection = await FirebaseFirestore.instance
          .collection('users')
          .doc(targetUserId)
          .collection('elderlyConnections')
          .doc(_currentUserId)
          .get();

      if (targetElderlyConnection.exists) {
        return 'elderly';
      }

      final targetCaregiverConnection = await FirebaseFirestore.instance
          .collection('users')
          .doc(targetUserId)
          .collection('caregiverConnections')
          .doc(_currentUserId)
          .get();

      if (targetCaregiverConnection.exists) {
        return 'caregiver';
      }

      return null; // No existing connection
    } catch (e) {
      print("Error checking existing connection: $e");
      return null; // If error, allow invitation (fail open)
    }
  }

  // Check existing connections by phone number stored in connection documents
  Future<String?> _checkExistingConnectionByPhoneInConnections(String normalizedPhone) async {
    try {
      if (_currentUserId == null) return null;

      // Check elderly connections for matching phone numbers
      final elderlyConnections = await FirebaseFirestore.instance
          .collection('users')
          .doc(_currentUserId)
          .collection('elderlyConnections')
          .get();

      for (var doc in elderlyConnections.docs) {
        final data = doc.data();
        final elderlyPhone = data['elderlyPhone']?.toString() ?? '';
        if (elderlyPhone.isNotEmpty && _phoneNumbersMatch(elderlyPhone, normalizedPhone)) {
          return 'elderly';
        }
      }

      // Check caregiver connections for matching phone numbers
      final caregiverConnections = await FirebaseFirestore.instance
          .collection('users')
          .doc(_currentUserId)
          .collection('caregiverConnections')
          .get();

      for (var doc in caregiverConnections.docs) {
        final data = doc.data();
        final caregiverPhone = data['caregiverPhone']?.toString() ?? '';
        if (caregiverPhone.isNotEmpty && _phoneNumbersMatch(caregiverPhone, normalizedPhone)) {
          return 'caregiver';
        }
      }

      // Check reverse connections (where current user is in other users' connections)
      // Get all users and check their connections
      final allUsersSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .get();

      for (var userDoc in allUsersSnapshot.docs) {
        if (userDoc.id == _currentUserId) continue;

        final userData = userDoc.data();
        final userPhone = userData['phone']?.toString() ?? '';
        
        // Only check if this user's phone matches
        if (userPhone.isEmpty || !_phoneNumbersMatch(userPhone, normalizedPhone)) {
          continue;
        }

        // Check if this user has current user as elderly
        final elderlyConn = await FirebaseFirestore.instance
            .collection('users')
            .doc(userDoc.id)
            .collection('elderlyConnections')
            .doc(_currentUserId)
            .get();

        if (elderlyConn.exists) {
          return 'elderly';
        }

        // Check if this user has current user as caregiver
        final caregiverConn = await FirebaseFirestore.instance
            .collection('users')
            .doc(userDoc.id)
            .collection('caregiverConnections')
            .doc(_currentUserId)
            .get();

        if (caregiverConn.exists) {
          return 'caregiver';
        }
      }

      return null; // No existing connection found
    } catch (e) {
      print("Error checking connections by phone: $e");
      return null;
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

  Future<void> _sendInvitation() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_currentUserId == null) {
      _showError(AppLocalizations.of(context)!.translate('login_required'));
      return;
    }

    setState(() => _isLoading = true);

    try {
      // Combine country code with phone number
      final String fullPhoneNumber = '+$_selectedCountryCode${_phoneController.text.trim().replaceAll(RegExp(r'[^0-9]'), '')}';
      final String targetEmail = _emailController.text.trim().toLowerCase();

      // Check if user with this email/phone is already connected
      String? existingConnectionType = await _checkExistingConnectionByEmailOrPhone(targetEmail, fullPhoneNumber);
      if (existingConnectionType != null) {
        String connectionType = existingConnectionType == 'elderly' 
            ? AppLocalizations.of(context)!.translate('elderly_role')
            : AppLocalizations.of(context)!.translate('caregiver_role');
        _showError(AppLocalizations.of(context)!.translate('already_connected_error')
            .replaceAll('{name}', 'this user') // 'this user' could also be localized if strictly needed
            .replaceAll('{type}', connectionType));
        setState(() => _isLoading = false);
        return;
      }

      // Generate 6-digit invitation code
      final String invitationCode = _generateInvitationCode();


      // Create invitation data matching your Firestore structure
      final Map<String, dynamic> invitationData = {
        'fromUserId': _currentUserId,
        'toEmail': _emailController.text.trim().toLowerCase(),
        'targetUserType': widget.targetUserType,
        'targetName': _nameController.text.trim(),
        'targetPhone': fullPhoneNumber,
        'accessLevel': _accessLevel,
        'status': 'pending',
        'invitationCode': invitationCode, // Store the 6-digit code
        'sentAt': FieldValue.serverTimestamp(),
        'expiresAt': DateTime.now().add(Duration(days: 7)),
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

      // Send WhatsApp invitation
      await _sendWhatsAppInvitation(
        fullPhoneNumber,
        invitationCode,
      );

      if (!mounted) return;
      _showSuccessDialog(invitationCode);
    } catch (e) {
      print("Error sending invitation: $e");
      _showError(AppLocalizations.of(context)!.translate('send_invitation_failed'));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _sendWhatsAppInvitation(String phone, String invitationCode) async {
    try {
      final String role = widget.targetUserType == 'elderly'
          ? AppLocalizations.of(context)!.translate('elderly_role')
          : AppLocalizations.of(context)!.translate('caregiver_role');
      
      String message = AppLocalizations.of(context)!.translate('whatsapp_invite_msg')
          .replaceAll('{role}', role)
          .replaceAll('{code}', invitationCode);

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

  bool _isValidPhone(String phone) {
    // Remove any non-digit characters for validation
    final digitsOnly = phone.replaceAll(RegExp(r'[^0-9]'), '');
    return digitsOnly.length >= 7; // At least 7 digits after country code
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: Duration(seconds: 3),
      ),
    );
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
      body: Column(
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
                      SizedBox(height: 16),

                      // Phone Number Field with Country Code
                      _buildPhoneField(),
                      SizedBox(height: 16),

                      // Email Field
                      _buildEmailField(),
                      SizedBox(height: 16),

                      // Access Level Section (for caregivers only)
                      if (!isElderly) ...[
                        _buildAccessLevelSection(),
                        SizedBox(height: 16),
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
                child: TextFormField(
                  controller: _nameController,
                  decoration: InputDecoration(
                    hintText: AppLocalizations.of(context)!.translate('enter_full_name'),
                    border: InputBorder.none,
                    hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: 16),
                  ),
                  style: TextStyle(fontSize: 16),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return AppLocalizations.of(context)!.translate('name_required');
                    }
                    if (value.trim().length < 2) {
                      return AppLocalizations.of(context)!.translate('name_length_error');
                    }
                    return null;
                  },
                ),
              ),
              SizedBox(width: 16),
            ],
          ),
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
                      child: TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          hintText: AppLocalizations.of(context)!.translate('phone_number_hint'),
                          border: InputBorder.none,
                          hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: 16),
                        ),
                        style: TextStyle(fontSize: 16),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return AppLocalizations.of(context)!.translate('phone_required');
                          }
                          if (!_isValidPhone(value.trim())) {
                            return AppLocalizations.of(context)!.translate('phone_required');
                          }
                          return null;
                        },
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
      ],
    );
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
                child: TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    hintText: AppLocalizations.of(context)!.translate('caregiver_email_hint'), // Reusing caregiver hint or just 'Enter email'
                    border: InputBorder.none,
                    hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: 16),
                  ),
                  style: TextStyle(fontSize: 16),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return AppLocalizations.of(context)!.translate('email_required');
                    }
                    if (!_isValidEmail(value.trim())) {
                      return AppLocalizations.of(context)!.translate('email_required');
                    }
                    return null;
                  },
                ),
              ),
              SizedBox(width: 16),
            ],
          ),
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