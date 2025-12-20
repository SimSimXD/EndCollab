import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/app_localizations.dart';

class ViewProfilePage extends StatefulWidget {
  final String userId;
  final String userName;
  final String? accessLevel; // Only for caregivers
  final String? connectionType; // 'elderly' or 'caregiver'

  const ViewProfilePage({
    super.key,
    required this.userId,
    required this.userName,
    this.accessLevel,
    this.connectionType,
  });

  @override
  State<ViewProfilePage> createState() => _ViewProfilePageState();
}

class _ViewProfilePageState extends State<ViewProfilePage> {
  Map<String, dynamic>? userData;
  bool isLoading = true;
  String? currentAccessLevel;
  bool isUpdatingAccessLevel = false;

  @override
  void initState() {
    super.initState();
    currentAccessLevel = widget.accessLevel;
    _fetchUserData();
  }

  Future<void> _fetchUserData() async {
    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .get();

      if (userDoc.exists) {
        setState(() {
          userData = userDoc.data() as Map<String, dynamic>;
          isLoading = false;
        });
      } else {
        setState(() => isLoading = false);
      }
    } catch (e) {
      print('Error fetching user data: $e');
      setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = const Color(0xFF2E96B2);
    
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFB),
      appBar: AppBar(
        backgroundColor: primaryColor,
        elevation: 0,
        leading: IconButton(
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
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF2E96B2)))
          : userData == null
              ? Center(
                  child: Text(
                    AppLocalizations.of(context)!.translate('user_profile_not_found') ?? 'User profile not found',
                    style: const TextStyle(fontSize: 16, color: Colors.grey),
                  ),
                )
              : SingleChildScrollView(
                  child: Column(
                    children: [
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
                              userData!['UserName']?.toString() ?? widget.userName,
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
                                widget.connectionType == 'caregiver' 
                                    ? 'Caregiver' 
                                    : (userData!['UserType']?.toString() ?? 'User'),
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
                                _buildModernProfileItem(
                                  icon: Icons.person_outline_rounded,
                                  label: AppLocalizations.of(context)!.translate('name'),
                                  value: userData!['UserName']?.toString() ?? widget.userName,
                                ),
                                const SizedBox(height: 20),
                                _buildModernProfileItem(
                                  icon: Icons.cake_outlined,
                                  label: AppLocalizations.of(context)!.translate('age'),
                                  value: userData!['UserAge']?.toString() ?? 
                                      (AppLocalizations.of(context)!.translate('not_set') ?? 'Not set'),
                                ),
                                const SizedBox(height: 20),
                                _buildModernProfileItem(
                                  icon: Icons.email_outlined,
                                  label: AppLocalizations.of(context)!.translate('email'),
                                  value: userData!['UserEmail']?.toString() ?? 
                                      (AppLocalizations.of(context)!.translate('not_set') ?? 'Not set'),
                                ),
                              ],
                            ),

                            const SizedBox(height: 16),

                            // Contact Information Card
                            _buildModernCard(
                              title: AppLocalizations.of(context)!.translate('contact_information') ?? 'Contact Information',
                              icon: Icons.phone_outlined,
                              children: [
                                _buildModernProfileItem(
                                  icon: Icons.phone_outlined,
                                  label: AppLocalizations.of(context)!.translate('contact'),
                                  value: userData!['UserContact']?.toString() ?? 
                                      (AppLocalizations.of(context)!.translate('not_set') ?? 'Not set'),
                                ),
                                // Access Level (only for caregivers) - Editable
                                if (currentAccessLevel != null) ...[
                                  const SizedBox(height: 20),
                                  _buildModernEditableAccessLevel(),
                                ],
                              ],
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

  Widget _buildModernEditableAccessLevel() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF2E96B2),
          width: 2,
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
            child: const Icon(Icons.security, color: Color(0xFF2E96B2), size: 22),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocalizations.of(context)!.translate('access_level'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[600],
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFB),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF2E96B2), width: 1.5),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: DropdownButton<String>(
                    value: currentAccessLevel,
                    isExpanded: true,
                    underline: Container(),
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    icon: Icon(Icons.arrow_drop_down_rounded, color: const Color(0xFF2E96B2)),
                    items: [
                      DropdownMenuItem(
                        value: 'view',
                        child: Text(
                          AppLocalizations.of(context)!.translate('view_only'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1A1A1A),
                          ),
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'manage',
                        child: Text(
                          AppLocalizations.of(context)!.translate('manage_access'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1A1A1A),
                          ),
                        ),
                      ),
                    ],
                    onChanged: isUpdatingAccessLevel
                        ? null
                        : (String? newValue) {
                            if (newValue != null && newValue != currentAccessLevel) {
                              _updateAccessLevel(newValue);
                            }
                          },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileItem({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return _buildModernProfileItem(icon: icon, label: label, value: value);
  }

  Widget _buildEditableAccessLevel() {
    return _buildModernEditableAccessLevel();
  }

  Future<void> _updateAccessLevel(String newAccessLevel) async {
    setState(() {
      isUpdatingAccessLevel = true;
    });

    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) {
        throw Exception('User not logged in');
      }

      // Determine the correct path based on connection type
      // If viewing a caregiver from an elderly's perspective:
      // users/{elderlyId}/caregiverConnections/{caregiverId}
      // If viewing a caregiver from another caregiver's perspective:
      // users/{currentUserId}/caregiverConnections/{caregiverId}
      
      String collectionPath;
      String documentId;
      
      if (widget.connectionType == 'elderly') {
        // Current user is elderly, viewing caregiver
        collectionPath = 'users/${currentUser.uid}/caregiverConnections';
        documentId = widget.userId;
      } else {
        // Current user is caregiver, viewing another caregiver
        collectionPath = 'users/${currentUser.uid}/caregiverConnections';
        documentId = widget.userId;
      }

      await FirebaseFirestore.instance
          .collection(collectionPath)
          .doc(documentId)
          .update({'accessLevel': newAccessLevel});

      setState(() {
        currentAccessLevel = newAccessLevel;
        isUpdatingAccessLevel = false;
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.translate('access_level_updated') ?? 
            'Access level updated successfully',
          ),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      print('Error updating access level: $e');
      setState(() {
        isUpdatingAccessLevel = false;
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.translate('error_updating_access_level') ?? 
            'Failed to update access level',
          ),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }
}

