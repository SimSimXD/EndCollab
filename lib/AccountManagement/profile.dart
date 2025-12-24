import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/app_localizations.dart';
import '../home.dart';

class ProfilePage extends StatefulWidget {
  final bool isFromSignup;
  
  const ProfilePage({super.key, this.isFromSignup = false});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final User? user = FirebaseAuth.instance.currentUser;
  Map<String, dynamic> userData = {};
  bool isLoading = true;

  bool isEditing = false;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _ageController = TextEditingController();
  final TextEditingController _contactController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();

  @override
  void initState() {
    super.initState();
    // If coming from signup, automatically enable editing mode
    if (widget.isFromSignup) {
      isEditing = true;
    }
    _fetchUserData();
    
    // Add listeners to update UI when fields change
    _nameController.addListener(() {
      if (mounted) setState(() {});
    });
    _emailController.addListener(() {
      if (mounted) setState(() {});
    });
    _contactController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  // Check if profile is complete (required fields filled)
  bool _isProfileComplete() {
    // When from signup, only contact (phone) is required since name and email are already set from signup
    if (widget.isFromSignup) {
      return _contactController.text.trim().isNotEmpty;
    }
    // For regular edits, all fields are required
    return _nameController.text.trim().isNotEmpty &&
           _emailController.text.trim().isNotEmpty &&
           _contactController.text.trim().isNotEmpty;
  }

  Future<void> _fetchUserData() async {
    if (user != null) {
      try {
        DocumentSnapshot userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user!.uid)
            .get();

        if (userDoc.exists) {
          setState(() {
            userData = userDoc.data() as Map<String, dynamic>;
            isLoading = false;
          });
        } else {
          setState(() {
            isLoading = false;
          });
        }
      } catch (e) {
        print('Error fetching user data: $e');
        setState(() {
          isLoading = false;
        });
      }
    }
    // Auto-fill email from signup (from Firestore UserEmail or Firebase Auth email)
    _emailController.text = userData['UserEmail'] ?? user?.email ?? '';
    _nameController.text = userData['UserName'] ?? '';
    _ageController.text = userData['UserAge'] ?? '';
    _contactController.text = userData['UserContact'] ?? '';
  }

  // Normalize phone number for comparison
  String _normalizePhoneNumber(String phone) {
    if (phone.isEmpty) return '';
    String normalized = phone.replaceAll(RegExp(r'[^\d+]'), '');
    if (normalized.startsWith('+')) {
      return normalized;
    }
    return '+$normalized';
  }

  // Check if phone numbers match (handles different formats)
  bool _phoneNumbersMatch(String phone1, String phone2) {
    if (phone1.isEmpty || phone2.isEmpty) return false;
    String normalized1 = _normalizePhoneNumber(phone1);
    String normalized2 = _normalizePhoneNumber(phone2);
    return normalized1 == normalized2;
  }

  // Check if email is already registered by another user in Firestore
  Future<bool> _isEmailAlreadyRegistered(String email) async {
    if (email.trim().isEmpty) return false;
    
    try {
      final normalizedEmail = email.trim().toLowerCase();
      
      // Search for users with this email
      final emailQuery = await FirebaseFirestore.instance
          .collection('users')
          .where('UserEmail', isEqualTo: normalizedEmail)
          .limit(1)
          .get();

      for (var doc in emailQuery.docs) {
        // Skip current user
        if (doc.id == user!.uid) continue;
        return true; // Email already registered by another user
      }
      
      return false; // Email is available
    } catch (e) {
      print('Error checking email: $e');
      return false; // On error, allow (fail open)
    }
  }

  // Check if phone number is already registered by another user
  Future<bool> _isPhoneNumberAlreadyRegistered(String phone) async {
    if (phone.trim().isEmpty) return false;
    
    try {
      final String normalizedPhone = _normalizePhoneNumber(phone);
      
      // Search all users for matching phone number
      final allUsersSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .get();

      for (var doc in allUsersSnapshot.docs) {
        // Skip current user
        if (doc.id == user!.uid) continue;
        
        final userData = doc.data();
        final storedPhone = userData['UserContact']?.toString() ?? userData['phone']?.toString() ?? '';
        
        if (storedPhone.isNotEmpty && _phoneNumbersMatch(storedPhone, normalizedPhone)) {
          return true; // Phone number already registered by another user
        }
      }
      
      return false; // Phone number is available
    } catch (e) {
      print('Error checking phone number: $e');
      return false; // On error, allow (fail open)
    }
  }

  Future<void> _saveProfile() async {
    // Validate required fields
    // When from signup, name and email are already set, so skip validation for them
    if (!widget.isFromSignup) {
      if (_nameController.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.translate('name_required') ?? 'Please enter your name'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      if (_emailController.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.translate('email_required') ?? 'Please enter your email'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      // Check if email is already registered by another user (when editing profile)
      final emailToCheck = _emailController.text.trim().toLowerCase();
      final currentEmail = (userData['UserEmail']?.toString() ?? user?.email ?? '').toLowerCase();
      
      // Only check if email has changed
      if (emailToCheck != currentEmail) {
        final isEmailTaken = await _isEmailAlreadyRegistered(emailToCheck);
        if (isEmailTaken) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AppLocalizations.of(context)!.translate('email_already_registered') ?? 'This email address is already registered by another user. Please use a different email.'),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 4),
            ),
          );
          return;
        }
      }
    }

    // Contact (phone) is always required
    if (_contactController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.translate('phone_required') ?? 'Please enter your phone number'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // Check if phone number is already registered by another user
    final phoneToCheck = _contactController.text.trim();
    final currentPhone = userData['UserContact']?.toString() ?? '';
    
    // Only check if phone has changed
    if (phoneToCheck.isNotEmpty && !_phoneNumbersMatch(phoneToCheck, currentPhone)) {
      final isPhoneTaken = await _isPhoneNumberAlreadyRegistered(phoneToCheck);
      if (isPhoneTaken) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.translate('phone_already_registered') ?? 'This phone number is already registered by another user. Please use a different phone number.'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 4),
          ),
        );
        return;
      }
    }

    try {
      await FirebaseFirestore.instance.collection('users').doc(user!.uid).update({
        'UserName': _nameController.text.trim(),
        'UserAge': _ageController.text.trim(),
        'UserContact': _contactController.text.trim(),
        'UserEmail': _emailController.text.trim(),
      });

      // Refresh user data
      await _fetchUserData();

      setState(() {
        isEditing = false;
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.translate('profile_updated') ?? 'Profile updated successfully'),
          backgroundColor: Colors.green,
        ),
      );

      // If coming from signup, redirect to home page after saving
      if (widget.isFromSignup) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const HomePage()),
          (route) => false,
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("${AppLocalizations.of(context)!.translate('error_profile') ?? 'Error updating profile'}: $e"),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Widget _buildProfileItem({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return _buildModernProfileItem(icon: icon, label: label, value: value);
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = const Color(0xFF2E96B2);
    
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFB),
      appBar: AppBar(
        backgroundColor: primaryColor,
        elevation: 0,
        leading: widget.isFromSignup
            ? null // Disable back button for new users completing profile
            : IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
        title: Text(
          AppLocalizations.of(context)!.translate('profile'),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
        actions: [
          if (!isEditing && !widget.isFromSignup)
            IconButton(
              icon: const Icon(Icons.edit_rounded, color: Colors.white, size: 24),
              onPressed: () {
                setState(() {
                  isEditing = true;
                });
              },
              tooltip: AppLocalizations.of(context)!.translate('edit') ?? 'Edit',
            ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF2E96B2)))
          : SingleChildScrollView(
              child: Column(
                children: [
                  // Show completion prompt for new users
                  if (widget.isFromSignup)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.all(16),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: primaryColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: primaryColor.withOpacity(0.3)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline, color: primaryColor, size: 24),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              AppLocalizations.of(context)!.translate('complete_profile_prompt') ?? 'Please complete your profile to continue. Email and phone number are required.',
                              style: TextStyle(
                                color: primaryColor,
                                fontWeight: FontWeight.w500,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  // Header Section with Gradient
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          primaryColor,
                          primaryColor.withOpacity(0.8),
                        ],
                      ),
                      borderRadius: const BorderRadius.only(
                        bottomLeft: Radius.circular(30),
                        bottomRight: Radius.circular(30),
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
                    child: Column(
                      children: [
                        // Profile Avatar
                        Container(
                          width: 100,
                          height: 100,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.2),
                                blurRadius: 20,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.person_rounded,
                            size: 50,
                            color: Color(0xFF2E96B2),
                          ),
                        ),
                        const SizedBox(height: 16),
                        // User Name
                        Text(
                          userData['UserName']?.toString() ?? 'User',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        // User Type Badge
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            userData['UserType']?.toString() ?? 'User',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Profile Information Cards
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        // Personal Information Card
                        _buildModernCard(
                          title: AppLocalizations.of(context)!.translate('personal_information') ?? 'Personal Information',
                          icon: Icons.person_outline_rounded,
                          children: [
                            // Name - read-only when from signup (already set)
                            _buildModernEditableItem(
                              icon: Icons.person_outline_rounded,
                              label: AppLocalizations.of(context)!.translate('name'),
                              controller: _nameController,
                              enabled: isEditing && !widget.isFromSignup,
                            ),
                            const SizedBox(height: 20),
                            // Age - editable when from signup
                            _buildModernEditableItem(
                              icon: Icons.cake_outlined,
                              label: AppLocalizations.of(context)!.translate('age'),
                              controller: _ageController,
                              enabled: isEditing || widget.isFromSignup,
                            ),
                            const SizedBox(height: 20),
                            // Email - read-only when from signup (already set)
                            _buildModernEditableItem(
                              icon: Icons.email_outlined,
                              label: AppLocalizations.of(context)!.translate('email'),
                              controller: _emailController,
                              enabled: isEditing && !widget.isFromSignup,
                            ),
                          ],
                        ),

                        const SizedBox(height: 16),

                        // Contact Information Card
                        _buildModernCard(
                          title: AppLocalizations.of(context)!.translate('contact_information') ?? 'Contact Information',
                          icon: Icons.phone_outlined,
                          children: [
                            _buildModernEditableItem(
                              icon: Icons.phone_outlined,
                              label: AppLocalizations.of(context)!.translate('contact'),
                              controller: _contactController,
                              enabled: isEditing || widget.isFromSignup,
                            ),
                          ],
                        ),

                        const SizedBox(height: 32),

                        // Action Buttons
                        if (isEditing || widget.isFromSignup)
                          Column(
                            children: [
                              // Continue/Save Button
                              SizedBox(
                                width: double.infinity,
                                height: 56,
                                child: ElevatedButton(
                                  onPressed: _isProfileComplete() ? () {
                                    _saveProfile();
                                  } : null,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _isProfileComplete() ? primaryColor : Colors.grey[400],
                                    foregroundColor: Colors.white,
                                    elevation: _isProfileComplete() ? 4 : 0,
                                    shadowColor: _isProfileComplete() ? primaryColor.withOpacity(0.4) : Colors.transparent,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        widget.isFromSignup ? Icons.arrow_forward : Icons.check_circle_outline,
                                        size: 22,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        widget.isFromSignup
                                            ? (AppLocalizations.of(context)!.translate('continue_btn') ?? 'Continue')
                                            : (AppLocalizations.of(context)!.translate('save') ?? 'Save'),
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              // Reset Button
                              SizedBox(
                                width: double.infinity,
                                height: 56,
                                child: OutlinedButton(
                                  onPressed: () {
                                    setState(() {
                                      if (!widget.isFromSignup) {
                                        isEditing = false;
                                      }
                                      _nameController.text = userData['UserName'] ?? '';
                                      _ageController.text = userData['UserAge'] ?? '';
                                      _contactController.text = userData['UserContact'] ?? '';
                                      _emailController.text = userData['UserEmail'] ?? user?.email ?? '';
                                    });
                                  },
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.grey[700],
                                    side: BorderSide(color: Colors.grey[300]!, width: 1.5),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.refresh_rounded, size: 22, color: Colors.grey[700]),
                                      const SizedBox(width: 8),
                                      Text(
                                        AppLocalizations.of(context)!.translate('reset') ?? 'Reset',
                                        style: TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.grey[700],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          )
                        else
                          SizedBox(
                            width: double.infinity,
                            height: 56,
                            child: ElevatedButton.icon(
                              onPressed: () {
                                setState(() {
                                  isEditing = true;
                                });
                              },
                              icon: const Icon(Icons.edit_rounded, size: 22),
                              label: Text(
                                AppLocalizations.of(context)!.translate('edit_profile') ?? 'Edit Profile',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryColor,
                                foregroundColor: Colors.white,
                                elevation: 4,
                                shadowColor: primaryColor.withOpacity(0.4),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildModernCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Card Header
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF2E96B2).withOpacity(0.05),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2E96B2).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon,
                    color: const Color(0xFF2E96B2),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
              ],
            ),
          ),
          // Card Content
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: children),
          ),
        ],
      ),
    );
  }

  Widget _buildModernProfileItem({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF2E96B2).withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: const Color(0xFF2E96B2), size: 22),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[600],
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModernEditableItem({
    required IconData icon,
    required String label,
    required TextEditingController controller,
    required bool enabled,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: enabled ? Colors.white : const Color(0xFFF8FAFB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: enabled ? const Color(0xFF2E96B2) : Colors.grey[200]!,
          width: enabled ? 2 : 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF2E96B2).withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: const Color(0xFF2E96B2), size: 22),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[600],
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: controller,
                  enabled: enabled,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1A1A1A),
                  ),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditableItem({
    required IconData icon,
    required String label,
    required TextEditingController controller,
    required bool enabled,
  }) {
    return _buildModernEditableItem(
      icon: icon,
      label: label,
      controller: controller,
      enabled: enabled,
    );
  }
}