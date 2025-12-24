import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/app_localizations.dart';
import '../home.dart';

class AcceptInvitationScreen extends StatefulWidget {
  final String invitationId;
  final bool autoAccept;

  const AcceptInvitationScreen({super.key, required this.invitationId, this.autoAccept = false});

  @override
  State<AcceptInvitationScreen> createState() => _AcceptInvitationScreenState();
}

class _AcceptInvitationScreenState extends State<AcceptInvitationScreen> {
  Map<String, dynamic>? _invitationData;
  Map<String, dynamic>? _inviterData;
  DocumentSnapshot? currentUserDoc; // Cache current user doc to avoid refetching
  bool _isLoading = true;
  bool _isProcessing = false;
  final Color primaryColor = const Color(0xFF2E96B2);

  @override
  void initState() {
    super.initState();
    _fetchInvitationData();
  }

  Future<void> _fetchInvitationData() async {
    try {
      // Fetch invitation document first with timeout
      DocumentSnapshot invitationDoc = await FirebaseFirestore.instance
          .collection('invitations')
          .doc(widget.invitationId)
          .get()
          .timeout(
            const Duration(seconds: 10),
            onTimeout: () {
              throw TimeoutException('Invitation fetch timed out');
            },
          );

      if (!invitationDoc.exists) {
        setState(() {
          _isLoading = false;
        });
        _showError(AppLocalizations.of(context)!.translate('invitation_not_found_or_expired'));
        return;
      }

      _invitationData = invitationDoc.data() as Map<String, dynamic>;
      
      // Prepare parallel queries - only add real queries, skip null futures
      final User? currentUser = FirebaseAuth.instance.currentUser;
      final List<Future<DocumentSnapshot?>> futures = [];
      bool hasInviterQuery = false;
      bool hasCurrentUserQuery = false;
      
      // Fetch inviter's data if available
      if (_invitationData!['fromUserId'] != null) {
        futures.add(
          FirebaseFirestore.instance
              .collection('users')
              .doc(_invitationData!['fromUserId'])
              .get()
        );
        hasInviterQuery = true;
      }
      
      // Fetch current user's data if logged in
      if (currentUser != null) {
        futures.add(
          FirebaseFirestore.instance
              .collection('users')
              .doc(currentUser.uid)
              .get()
        );
        hasCurrentUserQuery = true;
      }
      
      // Execute all queries in parallel
      DocumentSnapshot? inviterDoc;
      
      if (futures.isNotEmpty) {
        final results = await Future.wait(futures);
        int index = 0;
        if (hasInviterQuery) {
          inviterDoc = results[index++];
        }
        if (hasCurrentUserQuery) {
          currentUserDoc = results[index];
        }
      }
      
      // Process inviter data
      if (inviterDoc != null && inviterDoc.exists) {
        _inviterData = inviterDoc.data() as Map<String, dynamic>;
      }
      
      // Validate current user matches invitation target (if logged in)
      // Always validate, even during auto-accept, to prevent wrong users from accepting
      if (currentUser != null && currentUserDoc != null && currentUserDoc!.exists) {
        final currentData = currentUserDoc!.data() as Map<String, dynamic>? ?? {};
        final currentEmail = (currentData['UserEmail']?.toString() ?? currentUser.email ?? '').toLowerCase();
        final currentPhone = currentData['UserContact']?.toString() ?? currentData['phone']?.toString() ?? '';

        final invitationEmail = (_invitationData!['toEmail']?.toString() ?? '').toLowerCase();
        final invitationPhone = _invitationData!['targetPhone']?.toString() ?? '';

        bool emailMatches = invitationEmail.isEmpty || invitationEmail == currentEmail;
        bool phoneMatches = invitationPhone.isEmpty || _phoneNumbersMatch(invitationPhone, currentPhone);

        if (!emailMatches || !phoneMatches) {
          setState(() {
            _isLoading = false;
          });
          
          // Show dialog instead of error message
          _showWrongUserDialog();
          return;
        }
      }

      setState(() {
        _isLoading = false;
      });
      
      // Auto-accept if flag is set and data is loaded (no delay needed)
      if (widget.autoAccept && _invitationData != null && _inviterData != null) {
        // Set loading state to show progress during auto-accept
        setState(() {
          _isLoading = true; // Keep loading indicator visible during auto-accept
        });
        
        // Use microtask to ensure state is updated first, but don't add artificial delay
        Future.microtask(() {
          if (mounted && !_isProcessing) {
            _acceptInvitation();
          }
        });
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      _showError(AppLocalizations.of(context)!.translate('error_loading_invitation'));
    }
  }

  // Normalize phone number for comparison
  String _normalizePhoneNumber(String phone) {
    String normalized = phone.replaceAll(RegExp(r'[^\d+]'), '');
    if (normalized.startsWith('+')) {
      return normalized;
    }
    return '+$normalized';
  }

  // Check if phone numbers match
  bool _phoneNumbersMatch(String phone1, String phone2) {
    String normalized1 = _normalizePhoneNumber(phone1);
    String normalized2 = _normalizePhoneNumber(phone2);
    return normalized1 == normalized2;
  }

  // Check if users are already connected (as elderly or caregiver)
  // Optimized with parallel queries for faster execution
  Future<String?> _checkExistingConnection(String currentUserId, String otherUserId) async {
    try {
      // Execute all connection checks in parallel for faster response
      final futures = [
        // Check if current user already has the inviter as elderly
        FirebaseFirestore.instance
            .collection('users')
            .doc(currentUserId)
            .collection('elderlyConnections')
            .doc(otherUserId)
            .get(),
        // Check if current user already has the inviter as caregiver
        FirebaseFirestore.instance
            .collection('users')
            .doc(currentUserId)
            .collection('caregiverConnections')
            .doc(otherUserId)
            .get(),
        // Check if inviter already has current user as elderly
        FirebaseFirestore.instance
            .collection('users')
            .doc(otherUserId)
            .collection('elderlyConnections')
            .doc(currentUserId)
            .get(),
        // Check if inviter already has current user as caregiver
        FirebaseFirestore.instance
            .collection('users')
            .doc(otherUserId)
            .collection('caregiverConnections')
            .doc(currentUserId)
            .get(),
      ];

      final results = await Future.wait(futures);

      // Check results in order
      if (results[0].exists) return 'elderly';
      if (results[1].exists) return 'caregiver';
      if (results[2].exists) return 'elderly';
      if (results[3].exists) return 'caregiver';

      // Skip phone number check for auto-accept to speed up (fail open)
      // Phone check is expensive and can cause delays
      if (widget.autoAccept) {
        return null; // Allow connection during auto-accept
      }

      // Also check by phone number in case phone numbers match but user IDs differ
      if (_invitationData != null && _inviterData != null) {
        final invitationPhone = _invitationData!['targetPhone']?.toString() ?? '';
        final inviterPhone = _inviterData!['phone']?.toString() ?? '';
        final currentUserDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(currentUserId)
            .get();
        final currentUserPhone = currentUserDoc.data()?['phone']?.toString() ?? '';

        // Check if invitation phone matches inviter's phone (same person)
        if (invitationPhone.isNotEmpty && inviterPhone.isNotEmpty &&
            _phoneNumbersMatch(invitationPhone, inviterPhone)) {
          return 'caregiver'; // Same phone number
        }

        // Check connections by phone number (only if not auto-accept)
        String? phoneConnection = await _checkExistingConnectionByPhone(
          currentUserId, 
          otherUserId, 
          invitationPhone, 
          currentUserPhone
        );
        if (phoneConnection != null) {
          return phoneConnection;
        }
      }

      return null; // No existing connection
    } catch (e) {
      print("Error checking existing connection: $e");
      return null; // If error, allow connection (fail open)
    }
  }

  // Check existing connections by phone number
  Future<String?> _checkExistingConnectionByPhone(
    String currentUserId, 
    String otherUserId,
    String invitationPhone,
    String currentUserPhone
  ) async {
    try {
      // Check if invitation phone matches any existing connection phone
      final elderlyConnections = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUserId)
          .collection('elderlyConnections')
          .get();

      for (var doc in elderlyConnections.docs) {
        final data = doc.data();
        final elderlyPhone = data['elderlyPhone']?.toString() ?? '';
        if (elderlyPhone.isNotEmpty && _phoneNumbersMatch(elderlyPhone, invitationPhone)) {
          return 'elderly';
        }
      }

      final caregiverConnections = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUserId)
          .collection('caregiverConnections')
          .get();

      for (var doc in caregiverConnections.docs) {
        final data = doc.data();
        final caregiverPhone = data['caregiverPhone']?.toString() ?? '';
        if (caregiverPhone.isNotEmpty && _phoneNumbersMatch(caregiverPhone, invitationPhone)) {
          return 'caregiver';
        }
      }

      return null;
    } catch (e) {
      print("Error checking connection by phone: $e");
      return null;
    }
  }

  Future<void> _acceptInvitation() async {
    if (_invitationData == null || _inviterData == null) return;

    setState(() => _isProcessing = true);

    try {
      User? currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) {
        setState(() {
          _isLoading = false;
          _isProcessing = false;
        });
        // Navigate to home page instead of login page
        // Home page will handle authentication check
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => HomePage()),
          (route) => false,
        );
        return;
      }

      final String targetUserType = _invitationData!['targetUserType'] ?? 'elderly';
      final String fromUserId = _invitationData!['fromUserId'];
      final String currentUserId = currentUser.uid;

      // Get current user data from users collection (reuse if already fetched)
      Map<String, dynamic> currentUserData;
      if (currentUserDoc != null && currentUserDoc!.exists) {
        // Reuse the document we already fetched
        currentUserData = currentUserDoc!.data() as Map<String, dynamic>;
      } else {
        // Fetch if not already available
        DocumentSnapshot currentUserDocSnapshot = await FirebaseFirestore.instance
            .collection('users')
            .doc(currentUserId)
            .get();

        if (!currentUserDocSnapshot.exists) {
          setState(() {
            _isLoading = false;
            _isProcessing = false;
          });
          _showError(AppLocalizations.of(context)!.translate('profile_not_found'));
          return;
        }

        currentUserData = currentUserDocSnapshot.data() as Map<String, dynamic>;
      }

      // Verify current user matches invitation email (more lenient check)
      final invitationEmail = (_invitationData!['toEmail']?.toString() ?? '').toLowerCase();
      final currentEmail = (currentUser.email ?? '').toLowerCase();
      final currentUserEmail = (currentUserData['UserEmail']?.toString() ?? currentEmail).toLowerCase();
      
      // Allow if either email matches (Firebase email or Firestore UserEmail)
      bool emailMatches = invitationEmail.isEmpty || 
                          invitationEmail == currentEmail || 
                          invitationEmail == currentUserEmail;
      
      if (!emailMatches && invitationEmail.isNotEmpty) {
        setState(() {
          _isLoading = false;
          _isProcessing = false;
        });
        // Show dialog instead of error message
        _showWrongUserDialog();
        return;
      }
      
      // Also check phone number match
      final invitationPhone = _invitationData!['targetPhone']?.toString() ?? '';
      final currentPhone = currentUserData['UserContact']?.toString() ?? currentUserData['phone']?.toString() ?? '';
      bool phoneMatches = invitationPhone.isEmpty || _phoneNumbersMatch(invitationPhone, currentPhone);
      
      if (!phoneMatches && invitationPhone.isNotEmpty) {
        setState(() {
          _isLoading = false;
          _isProcessing = false;
        });
        // Show dialog instead of error message
        _showWrongUserDialog();
        return;
      }

      // Check if invitation is still pending
      if (_invitationData!['status'] != 'pending') {
        setState(() {
          _isLoading = false;
          _isProcessing = false;
        });
        _showError(AppLocalizations.of(context)!.translate('invitation_status_error')
            .replaceAll('{status}', _invitationData!['status']));
        return;
      }

      // Check if users are already connected
      String? existingConnectionType = await _checkExistingConnection(currentUserId, fromUserId);
      if (existingConnectionType != null) {
        String connectionType = existingConnectionType == 'elderly' 
            ? AppLocalizations.of(context)!.translate('elderly_role')
            : AppLocalizations.of(context)!.translate('caregiver_role');
        _showError(AppLocalizations.of(context)!.translate('already_connected_error')
            .replaceAll('{name}', _inviterData!['UserName'] ?? 'this user')
            .replaceAll('{type}', connectionType));
        setState(() {
          _isLoading = false;
          _isProcessing = false;
        });
        return;
      }

      // Update invitation status
      await FirebaseFirestore.instance
          .collection('invitations')
          .doc(widget.invitationId)
          .update({
        'status': 'accepted',
        'acceptedAt': FieldValue.serverTimestamp(),
        'acceptedUserId': currentUserId,
      });

      if (targetUserType == 'elderly') {
        // U00001 invites U00003 as elderly
        // Current user becomes elderly for the inviter
        await _createElderlyConnection(currentUserId, fromUserId, currentUserData);
      } else {
        // U00001 invites U00002 as caregiver
        // Both users are caregivers - they connect as fellow caregivers
        await _createCaregiverConnection(currentUserId, fromUserId, currentUserData);
      }

      // Get sender name and role for success message
      final senderName = _inviterData!['UserName'] ?? 'User';
      final role = targetUserType == 'elderly'
          ? AppLocalizations.of(context)!.translate('elderly_role')
          : AppLocalizations.of(context)!.translate('caregiver_role');

      // Show success dialog
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.check_circle, color: Colors.green, size: 28),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  AppLocalizations.of(context)!.translate('connection_success') ?? 'Connection Successful',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: Text(
            AppLocalizations.of(context)!.translate('successfully_connected_to')
                .replaceAll('{sender}', senderName)
                .replaceAll('{role}', role),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop(); // Close dialog
                // Navigate to home page and clear navigation stack
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (_) => HomePage()),
                  (route) => false, // Remove all previous routes
                );
              },
              child: Text(
                AppLocalizations.of(context)!.translate('ok') ?? 'OK',
                style: TextStyle(color: primaryColor, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      );

    } catch (e) {
      print("Error accepting invitation: $e");
      setState(() {
        _isLoading = false;
        _isProcessing = false;
      });
      _showError(AppLocalizations.of(context)!.translate('invitation_accept_failed'));
    }
  }

  Future<void> _createElderlyConnection(
      String elderlyUserId,
      String caregiverUserId,
      Map<String, dynamic> elderlyUserData
      ) async {
    // Current user becomes elderly for the inviter (who is caregiver)

    // 1. Add elderly (current user) to inviter's elderlyConnections
    await FirebaseFirestore.instance
        .collection('users')
        .doc(caregiverUserId)
        .collection('elderlyConnections')
        .doc(elderlyUserId)
        .set({
      'elderlyUserId': elderlyUserId,
      'elderlyName': _invitationData!['targetName'] ?? elderlyUserData['UserName'] ?? 'Elderly',
      'elderlyEmail': elderlyUserData['UserEmail'] ?? '',
      'elderlyPhone': _invitationData!['targetPhone'] ?? elderlyUserData['phone'] ?? '',
      'userType': 'elderly',
      'status': 'connected',
      'connectedAt': FieldValue.serverTimestamp(),
      'invitationId': widget.invitationId,
    });

    // 2. Add inviter (caregiver) to elderly's caregiverConnections
    await FirebaseFirestore.instance
        .collection('users')
        .doc(elderlyUserId)
        .collection('caregiverConnections')
        .doc(caregiverUserId)
        .set({
      'caregiverUserId': caregiverUserId,
      'caregiverName': _inviterData!['UserName'] ?? 'Caregiver',
      'caregiverEmail': _inviterData!['UserEmail'] ?? '',
      'userType': 'caregiver',
      'accessLevel': 'manage', // Elderly's caregiver gets manage access
      'status': 'connected',
      'connectedAt': FieldValue.serverTimestamp(),
      'invitationId': widget.invitationId,
    });
  }

  Future<void> _createCaregiverConnection(
      String caregiverUserId,
      String inviterUserId,
      Map<String, dynamic> caregiverUserData
      ) async {
    final String accessLevel = _invitationData!['accessLevel'] ?? 'view';
    final String inviterName = _inviterData!['UserName'] ?? 'Caregiver';

    // Both users are caregivers - creating peer-to-peer caregiver connection

    // 1. Add current user (caregiver) to inviter's caregiverConnections
    await FirebaseFirestore.instance
        .collection('users')
        .doc(inviterUserId)
        .collection('caregiverConnections')
        .doc(caregiverUserId)
        .set({
      'caregiverUserId': caregiverUserId,
      'caregiverName': _invitationData!['targetName'] ?? caregiverUserData['UserName'] ?? 'Caregiver',
      'caregiverEmail': caregiverUserData['UserEmail'] ?? '',
      'caregiverPhone': _invitationData!['targetPhone'] ?? caregiverUserData['phone'] ?? '',
      'userType': 'caregiver',
      'accessLevel': accessLevel,
      'status': 'connected',
      'connectedAt': FieldValue.serverTimestamp(),
      'invitationId': widget.invitationId,
      'connectionType': 'peer_caregiver', // To identify this is a caregiver-to-caregiver connection
    });

    // 2. Add inviter (caregiver) to current user's caregiverConnections
    // For symmetry and easier querying
    await FirebaseFirestore.instance
        .collection('users')
        .doc(caregiverUserId)
        .collection('caregiverConnections')
        .doc(inviterUserId)
        .set({
      'caregiverUserId': inviterUserId,
      'caregiverName': inviterName,
      'caregiverEmail': _inviterData!['UserEmail'] ?? '',
      'userType': 'caregiver',
      'accessLevel': 'manage', // Give reciprocal manage access by default
      'status': 'connected',
      'connectedAt': FieldValue.serverTimestamp(),
      'invitationId': widget.invitationId,
      'connectionType': 'peer_caregiver',
      'isReciprocal': true, // Mark this as the reciprocal connection
    });

    // 3. Share existing elderly connections between caregivers
    await _shareElderlyConnections(inviterUserId, caregiverUserId, inviterName);
  }

  Future<void> _shareElderlyConnections(
      String inviterUserId,
      String newCaregiverUserId,
      String inviterName
      ) async {
    try {
      // Get all elderly that the inviter is caring for
      final elderlyConnectionsSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(inviterUserId)
          .collection('elderlyConnections')
          .get();

      // Batch write operations for better performance
      final batch = FirebaseFirestore.instance.batch();
      
      // For each elderly that the inviter cares for, add the new caregiver
      for (var doc in elderlyConnectionsSnapshot.docs) {
        final elderlyData = doc.data();
        final elderlyUserId = doc.id;

        // Add new caregiver to elderly's caregiverConnections (with view access by default)
        final caregiverRef = FirebaseFirestore.instance
            .collection('users')
            .doc(elderlyUserId)
            .collection('caregiverConnections')
            .doc(newCaregiverUserId);
        
        batch.set(caregiverRef, {
          'caregiverUserId': newCaregiverUserId,
          'caregiverName': _invitationData!['targetName'] ?? 'Caregiver',
          'caregiverEmail': _invitationData!['toEmail'] ?? '',
          'userType': 'caregiver',
          'accessLevel': 'view', // New caregivers get view access by default for shared elderly
          'status': 'connected',
          'connectedAt': FieldValue.serverTimestamp(),
          'sharedBy': inviterUserId,
          'invitationId': widget.invitationId,
        });

        // Add elderly to new caregiver's elderlyConnections
        final elderlyRef = FirebaseFirestore.instance
            .collection('users')
            .doc(newCaregiverUserId)
            .collection('elderlyConnections')
            .doc(elderlyUserId);
        
        batch.set(elderlyRef, {
          'elderlyUserId': elderlyUserId,
          'elderlyName': elderlyData['elderlyName'] ?? 'Elderly',
          'elderlyEmail': elderlyData['elderlyEmail'] ?? '',
          'userType': 'elderly',
          'status': 'connected',
          'connectedAt': FieldValue.serverTimestamp(),
          'sharedBy': inviterUserId,
          'invitationId': widget.invitationId,
        });
      }
      
      // Commit all writes in a single batch operation (much faster)
      if (elderlyConnectionsSnapshot.docs.isNotEmpty) {
        await batch.commit();
      }
    } catch (e) {
      print("Error sharing elderly connections: $e");
      // Don't fail the whole process if sharing fails
    }
  }

  void _showWrongUserDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                AppLocalizations.of(context)!.translate('invitation_not_for_you_title') ?? 
                'Invitation Not For You',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          AppLocalizations.of(context)!.translate('invitation_not_for_you_message') ?? 
          'This invitation was not sent to your account. Please ask the sender to send you a new invitation.',
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(context).pop(); // Close dialog
              // Navigate back to home page
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => HomePage()),
                (route) => false,
              );
            },
            child: Text(
              AppLocalizations.of(context)!.translate('ok') ?? 'OK',
              style: TextStyle(
                color: primaryColor,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 3),
      ),
    );
    // Don't auto-pop - let user press back button manually
  }

  Widget _buildInvitationDetails() {
    if (_invitationData == null || _inviterData == null) {
      return Container();
    }

    final isElderlyInvitation = _invitationData!['targetUserType'] == 'elderly';
    final role = isElderlyInvitation 
        ? AppLocalizations.of(context)!.translate('elderly_role')
        : AppLocalizations.of(context)!.translate('caregiver_role');
    final inviterName = _inviterData!['UserName'] ?? 'Inviter';

    String description;
    if (isElderlyInvitation) {
      description = AppLocalizations.of(context)!.translate('invited_as_elderly').replaceAll('{inviterName}', inviterName);
    } else {
      description = '${AppLocalizations.of(context)!.translate('invited_as_caregiver').replaceAll('{inviterName}', inviterName)}\n\n'
          '${AppLocalizations.of(context)!.translate('caregiver_capabilities')}\n'
          '• ${AppLocalizations.of(context)!.translate('capability_collaborate')}\n'
          '• ${AppLocalizations.of(context)!.translate('capability_view_profiles')}\n'
          '• ${(_invitationData!['accessLevel'] == 'manage' ? AppLocalizations.of(context)!.translate('capability_manage_meds') : AppLocalizations.of(context)!.translate('capability_view_meds'))}\n'
          '• ${AppLocalizations.of(context)!.translate('capability_coordinate')}';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header
        Center(
          child: Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: primaryColor.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isElderlyInvitation ? Icons.elderly : Icons.people,
              size: 40,
              color: primaryColor,
            ),
          ),
        ),
        const SizedBox(height: 20),

        Text(
          AppLocalizations.of(context)!.translate('accept_invitation'),
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.grey[800]),
        ),
        const SizedBox(height: 8),

        Text(
          isElderlyInvitation
              ? AppLocalizations.of(context)!.translate('invited_as_elderly').replaceAll('{inviterName}', inviterName)
              : AppLocalizations.of(context)!.translate('invited_as_caregiver').replaceAll('{inviterName}', inviterName),
          style: TextStyle(fontSize: 16, color: Colors.grey[600]),
        ),
        const SizedBox(height: 30),

        // Invitation Details Card
        Card(
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocalizations.of(context)!.translate('invitation_details') + ':',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: primaryColor),
                ),
                const SizedBox(height: 16),

                _buildDetailRow(AppLocalizations.of(context)!.translate('invited_by') + ':', inviterName),
                _buildDetailRow(AppLocalizations.of(context)!.translate('your_role') + ':', role),
                _buildDetailRow(AppLocalizations.of(context)!.translate('name') + ':', _invitationData!['targetName'] ?? AppLocalizations.of(context)!.translate('not_set')),
                _buildDetailRow(AppLocalizations.of(context)!.translate('email') + ':', _invitationData!['toEmail'] ?? AppLocalizations.of(context)!.translate('not_set')),
                if (_invitationData!['targetPhone'] != null)
                  _buildDetailRow(AppLocalizations.of(context)!.translate('contact') + ':', _invitationData!['targetPhone']),

                if (!isElderlyInvitation) ...[
                  const SizedBox(height: 8),
                  _buildDetailRow(AppLocalizations.of(context)!.translate('access_level') + ':',
                      _invitationData!['accessLevel'] == 'manage' 
                          ? AppLocalizations.of(context)!.translate('manage_access') 
                          : AppLocalizations.of(context)!.translate('view_only')),
                ],

                const SizedBox(height: 12),
                Divider(),
                const SizedBox(height: 8),

                Text(
                  description,
                  style: TextStyle(fontSize: 14, color: Colors.grey[700], height: 1.5),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: TextStyle(fontWeight: FontWeight.w600, color: Colors.grey[700]),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(color: Colors.grey[800]),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isLoading && !_isProcessing, // Allow pop if not loading/processing
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          title: Text(AppLocalizations.of(context)!.translate('accept_invitation')),
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(
            icon: Icon(Icons.arrow_back),
            onPressed: _isLoading || _isProcessing
                ? null
                : () {
                    if (Navigator.canPop(context)) {
                      Navigator.pop(context, false); // Return false to indicate error/cancellation
                    }
                  },
          ),
        ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _invitationData == null
          ? Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              AppLocalizations.of(context)!.translate('invitation_not_found_title'),
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.grey[600]),
            ),
            const SizedBox(height: 8),
            Text(
              AppLocalizations.of(context)!.translate('invitation_expired_msg'),
              style: TextStyle(color: Colors.grey[500]),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      )
          : LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.maxHeight),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildInvitationDetails(),
                          const Spacer(),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _isProcessing ? null : _acceptInvitation,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryColor,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                elevation: 2,
                              ),
                              child: _isProcessing
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(color: Colors.white),
                                    )
                                  : Text(
                                      AppLocalizations.of(context)!.translate('accept_invitation'),
                                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: TextButton(
                              onPressed: _isProcessing ? null : () {
                                if (Navigator.canPop(context)) {
                                  Navigator.pop(context, false);
                                }
                              },
                              child: Text(
                                AppLocalizations.of(context)!.translate('cancel'),
                                style: TextStyle(fontSize: 16),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
      ),
    );
  }
}