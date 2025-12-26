import 'dart:async';

import 'package:care_companion/FamilyConnect/InvitationCodeEntry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';

// Import your other pages
import '../AccountManagement/StartPage.dart';
import '../AccountManagement/login.dart';
import '../home.dart';
import '../NutritionTracking/NutritionTrackingAndMealLogging.dart';
import '../AccountManagement/profile.dart';
import '../AccountManagement/settings.dart';
import 'ManageConnections.dart';
import 'ElderlyMedicationDashboard.dart';
import 'CaregiverMedicationDashboard.dart';
import 'SOSService.dart';
import 'NotificationsScreen.dart';
import '../services/app_localizations.dart';
import 'package:provider/provider.dart';
import '../services/text_size_provider.dart';
import '../services/accessibility_provider.dart';

class FamilyConnectScreen extends StatefulWidget {
  const FamilyConnectScreen({super.key});

  @override
  State<FamilyConnectScreen> createState() => _FamilyConnectScreenState();
}

class _FamilyConnectScreenState extends State<FamilyConnectScreen> with SingleTickerProviderStateMixin {
  String userName = "User";
  final Color primaryColor = const Color(0xFF2E96B2);
  final Color sosColor = const Color(0xFFC60505);

  // Add SOS service
  final SOSService _sosService = SOSService();
  bool _isSOSActive = false;
  bool _isSOSLoading = false;
  String? _activeSOSId;

  // Data from Firestore
  List<Map<String, dynamic>> _elderlyConnections = [];
  List<Map<String, dynamic>> _caregiverConnections = [];
  bool _isLoading = true;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _elderlySub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _caregiverSub;


  // Animation for bell shake
  late AnimationController _shakeController;
  late Animation<double> _shakeAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    )..repeat(reverse: true);
    // Rotation animation: -0.15 to 0.15 radians (approximately -8.6 to 8.6 degrees)
    _shakeAnimation = Tween<double>(begin: -0.15, end: 0.15).animate(
      CurvedAnimation(parent: _shakeController, curve: Curves.easeInOut),
    );
    // Scale animation: 1.0 to 1.15 (grows 15% bigger)
    _scaleAnimation = Tween<double>(begin: 1.0, end: 1.15).animate(
      CurvedAnimation(parent: _shakeController, curve: Curves.easeInOut),
    );
    _fetchUserData();
    _checkActiveSOS(); // Check for active SOS
    _initializeSOSService();
    _resumeLocationTrackingIfNeeded(); // Resume location tracking if SOS is active
  }

  @override
  void dispose() {
    _shakeController.dispose();
    _elderlySub?.cancel();
    _caregiverSub?.cancel();
    super.dispose();
  }

  // Resume location tracking when app reopens if there's an active SOS
  void _resumeLocationTrackingIfNeeded() async {
    try {
      // Wait a bit for auth to be ready
      await Future.delayed(const Duration(milliseconds: 500));
      await _sosService.resumeLocationTrackingIfActive();
    } catch (e) {
      print("Error resuming location tracking: $e");
    }
  }

  void _fetchUserData() async {
    try {
      User? user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        _redirectToLogin();
        return;
      }

      // Fetch user name
      DocumentSnapshot userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      if (userDoc.exists) {
        Map<String, dynamic> data = userDoc.data() as Map<String, dynamic>;
        if (mounted) {
          setState(() {
            userName = data['UserName'] ?? user.email ?? "User";
          });
        }
      }

      // Start live connection updates for drawer
      _listenToConnections(user.uid);

    } catch (e) {
      print("Error fetching user data: $e");
      if (mounted) {
        setState(() {
          userName = "User";
          _isLoading = false;
        });
      }
    }
  }

  void _listenToConnections(String userId) {
    _elderlySub?.cancel();
    _caregiverSub?.cancel();

    setState(() {
      _isLoading = true;
    });

    _elderlySub = FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .collection('elderlyConnections')
        .snapshots()
        .listen((snapshot) {
      if (!mounted) return;
      setState(() {
        // Store both document ID and data - document ID is the elderly's user ID
        _elderlyConnections = snapshot.docs.map((doc) => {
          ...doc.data(),
          'id': doc.id, // Document ID is the elderly's user ID
        }).toList();
        _isLoading = false;
      });
    }, onError: (e) {
      print("Error listening to elderlyConnections: $e");
      if (mounted) {
        setState(() => _isLoading = false);
      }
    });

    _caregiverSub = FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .collection('caregiverConnections')
        .snapshots()
        .listen((snapshot) {
      if (!mounted) return;
      setState(() {
        // Store both document ID and data - document ID is the caregiver's user ID
        _caregiverConnections = snapshot.docs.map((doc) => {
          ...doc.data(),
          'id': doc.id, // Document ID is the caregiver's user ID
        }).toList();
        _isLoading = false;
      });
    }, onError: (e) {
      print("Error listening to caregiverConnections: $e");
      if (mounted) {
        setState(() => _isLoading = false);
      }
    });
  }

  void _redirectToLogin() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => LoginPage()),
        );
      }
    });
  }

  // Check if user has active SOS
  void _checkActiveSOS() async {
    bool hasActiveSOS = await _sosService.hasActiveSOS();
    if (mounted) {
      setState(() {
        _isSOSActive = hasActiveSOS;
      });
    }

    // Listen for SOS status changes
    _sosService.getActiveSOSAlerts().listen((snapshot) {
      if (mounted) {
        setState(() {
          _isSOSActive = snapshot.docs.isNotEmpty;
          if (snapshot.docs.isNotEmpty) {
            _activeSOSId = snapshot.docs.first.id;
          }
        });
      }
    });
  }

  void _initializeSOSService() async {
    try {
      // FCM is already initialized in main.dart, just ensure token is saved
      // This is redundant but harmless - it will just update the token if needed
      await _sosService.initializeFCM();
      print("SOS Service initialized with FCM");
    } catch (e) {
      print("Error initializing SOS Service: $e");
    }
  }

  void _showSOSDialog() {
    if (_isSOSActive) {
      _showCancelSOSDialog();
    } else {
      _showActivateSOSDialog();
    }
  }

  void _showActivateSOSDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.warning, color: Colors.red, size: 28),
            SizedBox(width: 12),
            Text(
              AppLocalizations.of(context)!.translate('emergency_sos'),
              style: TextStyle(
                color: Colors.red,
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
              AppLocalizations.of(context)!.translate('activate_sos_confirmation'),
              style: TextStyle(fontSize: 16),
            ),
            SizedBox(height: 16),
            Text(
              AppLocalizations.of(context)!.translate('activate_sos_warning_intro'),
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8),
            Text(AppLocalizations.of(context)!.translate('activate_sos_warning_1')),
            Text(AppLocalizations.of(context)!.translate('activate_sos_warning_2')),
            Text(AppLocalizations.of(context)!.translate('activate_sos_warning_3')),
            SizedBox(height: 12),
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red.withOpacity(0.3)),
              ),
              child: Text(
                AppLocalizations.of(context)!.translate('location_shared_warning'),
                style: TextStyle(
                  color: Colors.red,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context)!.translate('cancel'), style: TextStyle(color: Colors.grey[600])),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
            onPressed: () {
              Navigator.pop(context);
              _activateSOS();
            },
            child: Text(AppLocalizations.of(context)!.translate('activate_sos_btn'), style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showCancelSOSDialog() {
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
              AppLocalizations.of(context)!.translate('sos_active'),
              style: TextStyle(
                color: Colors.green,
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
              AppLocalizations.of(context)!.translate('sos_active_dialog_content'),
              style: TextStyle(fontSize: 16),
            ),
            SizedBox(height: 16),
            Text(
              AppLocalizations.of(context)!.translate('location_shared_active'),
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8),
            FutureBuilder<List<String>>(
              future: _getSOSRecipients(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Center(child: CircularProgressIndicator(value: 20));
                }

                if (snapshot.hasData && snapshot.data!.isNotEmpty) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ...snapshot.data!.take(3).map((name) => Text("• $name")),
                      if (snapshot.data!.length > 3)
                        Text("• and ${snapshot.data!.length - 3} more..."),
                    ],
                  );
                }

                return Text("• ${AppLocalizations.of(context)!.translate('with_all_connections')}");
              },
            ),
            SizedBox(height: 12),
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.green.withOpacity(0.3)),
              ),
              child: Text(
                AppLocalizations.of(context)!.translate('tap_cancel_sos_msg'),
                style: TextStyle(
                  color: Colors.green,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context)!.translate('keep_active'), style: TextStyle(color: Colors.grey[600])),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
            onPressed: () {
              Navigator.pop(context);
              _cancelSOS();
            },
            child: Text(AppLocalizations.of(context)!.translate('cancel_sos_btn'), style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<List<String>> _getSOSRecipients() async {
    try {
      User? user = FirebaseAuth.instance.currentUser;
      if (user == null) return [];

      List<String> recipients = [];

      // Get elderly connections
      final elderlySnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('elderlyConnections')
          .get();

      for (var doc in elderlySnapshot.docs) {
        recipients.add(doc.data()['elderlyName'] ?? 'Elderly');
      }

      // Get caregiver connections
      final caregiverSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('caregiverConnections')
          .get();

      for (var doc in caregiverSnapshot.docs) {
        recipients.add(doc.data()['caregiverName'] ?? 'Caregiver');
      }

      return recipients;
    } catch (e) {
      print("Error getting SOS recipients: $e");
      return [];
    }
  }

  void _activateSOS() async {
    setState(() => _isSOSLoading = true);

    try {
      // First check if location services are enabled
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        // Show dialog to enable location services
        _showEnableLocationDialog();
        return;
      }

      // Check permission again after user grants it
      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        // Request permission again
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          _showError(AppLocalizations.of(context)!.translate('location_permission_denied'));
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        _showError(AppLocalizations.of(context)!.translate('location_permission_denied'));
        return;
      }

      // Now send SOS alert
      await _sosService.sendSOSAlert();

      // Immediately update state to show green button
      if (mounted) {
        setState(() {
          _isSOSActive = true;
        });
        // Refresh to get the actual SOS ID
        _checkActiveSOS();
      }

      // Show success message
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.translate('sos_activated_msg')),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 5),
          action: SnackBarAction(
            label: AppLocalizations.of(context)!.translate('cancel_sos_btn'),
            textColor: Colors.white,
            onPressed: () {
              _cancelSOS();
            },
          ),
        ),
      );

      // Show SOS active indicator
      _showSOSActiveIndicator();

    } catch (e) {
      print("Error activating SOS: $e");

      // Show more specific error message
      if (e.toString().contains('PERMISSION_DENIED')) {
        _showError(AppLocalizations.of(context)!.translate('location_permission_denied'));
      } else if (e.toString().contains('SERVICE_DISABLED')) {
        _showError(AppLocalizations.of(context)!.translate('location_services_disabled'));
      } else {
        _showError('Failed to activate SOS. Error: ${e.toString()}');
      }
    } finally {
      if (mounted) {
        setState(() => _isSOSLoading = false);
      }
    }
  }

  void _showEnableLocationDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.translate('enable_location_title')),
        content: Text(AppLocalizations.of(context)!.translate('enable_location_content')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context)!.translate('cancel')),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              // Open location settings
              await Geolocator.openLocationSettings();
              // Try again after user enables location
              _activateSOS();
            },
            child: Text(AppLocalizations.of(context)!.translate('open_settings')),
          ),
        ],
      ),
    );
  }

  void _cancelSOS() async {
    if (_activeSOSId != null) {
      await _sosService.cancelSOSAlert(_activeSOSId!);
    }

    setState(() {
      _isSOSActive = false;
      _activeSOSId = null;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(AppLocalizations.of(context)!.translate('sos_cancelled_msg')),
        backgroundColor: Colors.green,
        duration: Duration(seconds: 3),
      ),
    );
  }

  void _showSOSActiveIndicator() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: Colors.red,
        title: Row(
          children: [
            Icon(Icons.emergency, color: Colors.white, size: 30),
            SizedBox(width: 12),
            Text(
              AppLocalizations.of(context)!.translate('sos_active'),
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 22,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.location_on, color: Colors.white, size: 50),
            SizedBox(height: 16),
            Text(
              AppLocalizations.of(context)!.translate('location_shared_active'),
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
            SizedBox(height: 8),
            Text(
              AppLocalizations.of(context)!.translate('with_all_connections'),
              style: TextStyle(
                color: Colors.white.withOpacity(0.9),
                fontSize: 14,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              AppLocalizations.of(context)!.translate('ok'),
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ),
        ],
      ),
    );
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
  Widget build(BuildContext context) {
    // Remove Scaffold to use parent Scaffold's drawer (from home.dart)
    // This ensures the drawer covers the bottom navigation bar
    return _familyConnectContent();
  }

  // ---------------- FAMILY CONNECT CONTENT ----------------
  Widget _familyConnectContent() {
    return SafeArea(
      child: Column(
        children: [
          // Fixed height header section
          Container(
            padding: const EdgeInsets.all(20),
            child: _modernHeader(),
          ),
          // Scrollable content section
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Column(
                  children: [
                    _buildSOSSection(),
                    const SizedBox(height: 40),
                    _buildMenuOptionsContent(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------- MODERN HEADER ----------------
  Widget _modernHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // User Icon - Opens drawer
        GestureDetector(
          onTap: () {
            Scaffold.of(context).openDrawer();
          },
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [Color(0xFF2E96B2), Color(0xFF3AA8C6)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: Color(0xFF2E96B2).withOpacity(0.3),
                  blurRadius: 8,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: CircleAvatar(
              radius: 24,
              backgroundColor: Colors.transparent,
              child: Icon(Icons.person, color: Colors.white, size: 28),
            ),
          ),
        ),

        // User Name in the middle
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  userName,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF1A1A1A),
                  ),
                ),
                SizedBox(height: 2),
              ],
            ),
          ),
        ),

        // Notifications icon with SOS alert badge
        _buildNotificationIcons(),
      ],
    );
  }

  // ---------------- NOTIFICATION ICONS (BELL + HISTORY) ----------------
  Widget _buildNotificationIcons() {
    final Color iconColor = const Color(0xFF2E96B2);

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return IconButton(
        icon: Icon(Icons.notifications_none_outlined, color: iconColor, size: 35),
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => NotificationsScreen(showActiveOnly: true)),
          );
        },
      );
    }

    // Query all notifications to count active SOS alerts + unread notifications
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('notifications')
          .orderBy('timestamp', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        int activeSOSCount = 0;
        int unreadCount = 0;

        if (snapshot.hasData && snapshot.data != null) {
          snapshot.data!.docs.forEach((doc) {
            final data = doc.data() as Map<String, dynamic>;
            final isRead = data['read'] ?? false;
            final type = data['type'] ?? 'general';
            final sosData = data['sosData'] as Map<String, dynamic>?;
            final sosStatus = sosData?['status'] as String?;
            final status = data['status'] ?? 'active';
            
            // Count active SOS alerts
            if (type == 'sos_alert' && sosStatus == 'active') {
              activeSOSCount++;
            }
            
            // Count unread notifications from other modules (excluding inactive SOS)
            if (type != 'sos_alert' && !isRead) {
              unreadCount++;
            }
            // Also count active medication alerts even if read
            if (type == 'medication_missed' && status == 'active' && !isRead) {
              unreadCount++;
            }
          });
        }

        final totalCount = activeSOSCount + unreadCount;
        
        // Control animation based on notification count
        if (totalCount > 0 && !_shakeController.isAnimating) {
          _shakeController.repeat(reverse: true);
        } else if (totalCount == 0 && _shakeController.isAnimating) {
          _shakeController.stop();
          _shakeController.reset();
        }

        return AnimatedBuilder(
          animation: _shakeController,
          builder: (context, child) {
            return Transform.scale(
              scale: totalCount > 0 ? _scaleAnimation.value : 1.0,
              child: Transform.rotate(
                angle: totalCount > 0 ? _shakeAnimation.value : 0.0,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    IconButton(
                      icon: Icon(
                        Icons.notifications_none_outlined,
                        color: iconColor,
                        size: 42,
                      ),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => NotificationsScreen(showActiveOnly: true)),
                        );
                      },
                    ),
                    if (totalCount > 0)
                      Positioned(
                        right: 4,
                        top: 4,
                        child: Container(
                          padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.red,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.5),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.red.withOpacity(0.5),
                                blurRadius: 8,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          constraints: BoxConstraints(
                            minWidth: 24,
                            minHeight: 24,
                          ),
                          child: Center(
                            child: Text(
                              totalCount > 99 ? '99+' : '$totalCount',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ---------------- DRAWER ----------------
  Widget _buildDrawer() {
    final textScale = Provider.of<TextSizeProvider>(context).textScaleFactor;

    return Drawer(
      backgroundColor: Colors.white,
      elevation: 16.0,
      child: Column(
        children: [
          // User Info Section - Fixed height
          Container(
            width: double.infinity,
            padding: EdgeInsets.only(
              top: MediaQuery.of(context).padding.top + 20, // Reduced padding
              bottom: 20, // Reduced padding
              left: 20,
              right: 20,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFF2E96B2),
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(20),
                bottomRight: Radius.circular(20),
              ),
            ),
            child: Column(
              children: [
                // User Icon
                GestureDetector(
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => ProfilePage()));
                  },
                  child: Container(
                    width: 70 * textScale, // Reduced avatar size
                    height: 70 * textScale,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.2),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Icon(
                        Icons.person,
                        size: 35 * textScale, // Reduced icon size
                        color: const Color(0xFF2E96B2),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // User Name
                Text(
                  userName,
                  style: TextStyle(
                    fontSize: 20 * textScale,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),

                // User Type Badge
                FutureBuilder<DocumentSnapshot>(
                  future: FirebaseFirestore.instance
                      .collection('users')
                      .doc(FirebaseAuth.instance.currentUser?.uid)
                      .get(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          AppLocalizations.of(context)!.translate('loading'),
                          style: TextStyle(
                            fontSize: 12 * textScale,
                            color: Colors.white.withOpacity(0.9),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      );
                    }

                    if (snapshot.hasError || !snapshot.hasData || !snapshot.data!.exists) {
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          "User",
                          style: TextStyle(
                            fontSize: 14 * textScale,
                            color: Colors.white.withOpacity(0.9),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      );
                    }

                    final data = snapshot.data!.data() as Map<String, dynamic>?;
                    String userType = "User";

                    // Safe check for UserType field
                    if (data != null && data.containsKey('UserType')) {
                      userType = data['UserType'] ?? "User";
                    }

                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        userType.replaceFirst(userType[0], userType[0].toUpperCase()),
                        style: TextStyle(
                          fontSize: 14 * textScale,
                          color: Colors.white.withOpacity(0.9),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),

          // Scrollable connections section
          Expanded(
            child: _isLoading
                ? Center(child: CircularProgressIndicator(color: primaryColor))
                : (_elderlyConnections.isEmpty && _caregiverConnections.isEmpty)
                ? _buildEmptyDrawerState()
                : SingleChildScrollView(
              physics: BouncingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 20),
                  // Elderly Connections Section
                  if (_elderlyConnections.isNotEmpty)
                    _buildDrawerSection(
                      title: AppLocalizations.of(context)!.translate('elderly_connections'),
                      icon: Icons.elderly,
                      items: _elderlyConnections
                          .map((elderly) => elderly['elderlyName']?.toString() ?? 'Unknown')
                          .toList(),
                      onTapItem: (item) async {
                        Navigator.pop(context); // Close drawer

                        // Show clear loading indicator
                        showDialog(
                          context: context,
                          barrierDismissible: false,
                          builder: (context) => Center(
                            child: Material(
                              type: MaterialType.transparency,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 30),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(20),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withOpacity(0.05),
                                        blurRadius: 15,
                                        offset: const Offset(0, 5),
                                      )
                                    ],
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const CircularProgressIndicator(color: Color(0xFF2E96B2)),
                                      const SizedBox(height: 16),
                                      Text(
                                        AppLocalizations.of(context)!.translate('opening_item').replaceAll('{item}', item),
                                        style: const TextStyle(
                                          fontSize: 16,
                                          color: Color(0xFF2E96B2),
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ),
                          ),
                        );

                        // Small delay to ensure UI updates and feels responsive/deliberate
                        await Future.delayed(const Duration(milliseconds: 800));

                        try {
                          // Robust finding logic: Case insensitive key check for name
                          Map<String, dynamic>? foundConnection;
                          for (var elderly in _elderlyConnections) {
                            final name = elderly['elderlyName'] ?? elderly['ElderlyName'] ?? elderly['name'] ?? elderly['Name'] ?? 'Unknown';
                            if (name.toString().trim() == item.trim()) {
                              foundConnection = elderly;
                              break;
                            }
                          }
                          
                          final elderlyConnection = foundConnection ?? <String, dynamic>{};

                          if (elderlyConnection.isNotEmpty) {
                            // Robust ID check
                            final id = elderlyConnection['elderlyId'] ??
                                elderlyConnection['elderlyUserId'] ??
                                elderlyConnection['uid'] ??
                                elderlyConnection['id'] ??
                                '';

                            // Fetch the access level from the elderly's caregiverConnections collection
                            String fetchedAccessLevel = 'view';
                            final currentUser = FirebaseAuth.instance.currentUser;

                            if (currentUser != null && id.toString().isNotEmpty) {
                              try {
                                // Path: users/{elderlyId}/caregiverConnections/{caregiverId}
                                final accessDoc = await FirebaseFirestore.instance
                                    .collection('users')
                                    .doc(id.toString())
                                    .collection('caregiverConnections')
                                    .doc(currentUser.uid)
                                    .get();

                                if (accessDoc.exists) {
                                  final data = accessDoc.data();
                                  if (data != null && data.containsKey('accessLevel')) {
                                    fetchedAccessLevel = data['accessLevel'] ?? 'view';
                                  }
                                }
                              } catch (e) {
                                print("Error fetching access level: $e");
                                // Fallback to 'view' if fetch fails
                              }
                            }

                            // Close loading dialog
                            if (context.mounted) Navigator.of(context, rootNavigator: true).pop();

                            if (id.toString().isNotEmpty) {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  settings: const RouteSettings(name: 'ElderlyDashboard'),
                                  builder: (context) => ElderlyMedicationDashboard(
                                    elderlyId: id.toString(),
                                    elderlyName: item,
                                    accessLevel: fetchedAccessLevel,
                                  ),
                                ),
                              );
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text("Error: connection ID is missing for $item"), backgroundColor: Colors.red),
                              );
                            }
                          } else {
                            // Close loading dialog if connection not found
                            if (context.mounted) Navigator.of(context, rootNavigator: true).pop();

                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text("Error: Could not find data for $item"), backgroundColor: Colors.red),
                            );
                          }
                        } catch (e) {
                          // Close loading dialog if open
                          try {
                            Navigator.of(context, rootNavigator: true).pop();
                          } catch (_) {}

                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text("Navigation Error: $e"), backgroundColor: Colors.red),
                          );
                        }
                      },
                    ),

                  // Caregiver Connections Section
                  if (_caregiverConnections.isNotEmpty)
                    _buildDrawerSection(
                      title: AppLocalizations.of(context)!.translate('care_team'),
                      icon: Icons.medical_services,
                      items: _caregiverConnections
                          .map((caregiver) => caregiver['caregiverName']?.toString() ?? 'Unknown')
                          .toList(),
                      onTapItem: (item) async {
                        print("═══════════════════════════════════════");
                        print("DEBUG: Caregiver tapped: $item");
                        print("DEBUG: Total caregiver connections: ${_caregiverConnections.length}");
                        if (_caregiverConnections.isEmpty) {
                          print("DEBUG: WARNING - No caregiver connections found!");
                        } else {
                          print("DEBUG: First connection: ${_caregiverConnections.first}");
                        }
                        print("═══════════════════════════════════════");
                        
                        Navigator.pop(context); // Close drawer

                        // Show clear loading indicator
                        showDialog(
                          context: context,
                          barrierDismissible: false,
                          builder: (context) => Center(
                            child: Material(
                              type: MaterialType.transparency,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 30),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(20),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withOpacity(0.05),
                                        blurRadius: 15,
                                        offset: const Offset(0, 5),
                                      )
                                    ],
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const CircularProgressIndicator(color: Color(0xFF2E96B2)),
                                      const SizedBox(height: 16),
                                      Text(
                                        AppLocalizations.of(context)!.translate('opening_item').replaceAll('{item}', item),
                                        style: const TextStyle(
                                          fontSize: 16,
                                          color: Color(0xFF2E96B2),
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ),
                          ),
                        );

                        // Small delay to ensure UI updates and feels responsive/deliberate
                        await Future.delayed(const Duration(milliseconds: 800));

                        try {
                          // Robust finding logic: Case insensitive key check for name
                          Map<String, dynamic>? foundConnection;
                          for (var caregiver in _caregiverConnections) {
                            final name = caregiver['caregiverName'] ?? caregiver['CaregiverName'] ?? caregiver['name'] ?? caregiver['Name'] ?? 'Unknown';
                            print("DEBUG: Comparing '$name' with '$item'");
                            if (name.toString().trim() == item.trim()) {
                              foundConnection = caregiver;
                              print("DEBUG: Found match!");
                              break;
                            }
                          }
                          
                          final caregiverConnection = foundConnection ?? <String, dynamic>{};
                          print("DEBUG: Connection found: ${caregiverConnection.isNotEmpty}");
                          print("DEBUG: Connection data: $caregiverConnection");

                          if (caregiverConnection.isNotEmpty) {
                            // Robust ID check - prioritize caregiverUserId (stored in document) over document ID
                            final id = caregiverConnection['caregiverUserId'] ?? // Explicitly stored in document
                                caregiverConnection['id'] ?? // Document ID (caregiver's user ID)
                                caregiverConnection['caregiverId'] ??
                                caregiverConnection['uid'] ??
                                '';
                            
                            print("DEBUG: Extracted ID: $id");

                            // Close loading dialog
                            if (context.mounted) Navigator.of(context, rootNavigator: true).pop();

                            if (id.toString().isNotEmpty) {
                              print("DEBUG: Navigating to CaregiverMedicationDashboard");
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  settings: const RouteSettings(name: 'CaregiverDashboard'),
                                  builder: (context) => CaregiverMedicationDashboard(
                                    caregiverId: id.toString(),
                                    caregiverName: item,
                                  ),
                                ),
                              );
                            } else {
                              print("DEBUG: ID is empty!");
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text("Error: connection ID is missing for $item"), backgroundColor: Colors.red),
                              );
                            }
                          } else {
                            print("DEBUG: Connection not found!");
                            // Close loading dialog if connection not found
                            if (context.mounted) Navigator.of(context, rootNavigator: true).pop();

                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text("Error: Could not find data for $item"), backgroundColor: Colors.red),
                            );
                          }
                        } catch (e, stackTrace) {
                          print("DEBUG: Exception: $e");
                          print("DEBUG: Stack trace: $stackTrace");
                          // Close loading dialog if open
                          try {
                            Navigator.of(context, rootNavigator: true).pop();
                          } catch (_) {}

                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text("Navigation Error: $e"), backgroundColor: Colors.red),
                          );
                        }
                      },
                    ),

                  // Settings Option - Moved to Bottom
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.1),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: ListTile(
                        leading: Icon(Icons.settings, color: Color(0xFF2E96B2), size: 24 * textScale),
                        title: Text(
                          AppLocalizations.of(context)!.translate('settings'),
                          style: TextStyle(fontSize: 14 * textScale, fontWeight: FontWeight.w600),
                        ),
                        trailing: Icon(Icons.chevron_right, color: Colors.grey, size: 24 * textScale),
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => const SettingsPage()),
                          );
                        },
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),

          // Settings Option - Always visible
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: ListTile(
                  leading: Icon(Icons.settings, color: Color(0xFF2E96B2), size: 24 * textScale),
                  title: Text(
                    AppLocalizations.of(context)!.translate('settings'),
                    style: TextStyle(fontSize: 14 * textScale, fontWeight: FontWeight.w600),
                  ),
                  trailing: Icon(Icons.chevron_right, color: Colors.grey, size: 24 * textScale),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const SettingsPage()),
                    );
                  },
                ),
              ),
          ),

          // Fixed height logout button
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            child: ElevatedButton(
              onPressed: () => _logout(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 2,
                shadowColor: Colors.red.withOpacity(0.3),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.logout, size: 20 * textScale),
                  const SizedBox(width: 8),
                  Text(
                    AppLocalizations.of(context)!.translate('logout'),
                    style: TextStyle(
                      fontSize: 14 * textScale,
                      fontWeight: FontWeight.w600,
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

  Widget _buildEmptyDrawerState() {
    final textScale = Provider.of<TextSizeProvider>(context).textScaleFactor;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.people_outline, size: 60 * textScale, color: Colors.grey[400]),
            SizedBox(height: 16),
            Text(
              AppLocalizations.of(context)!.translate('no_connections'),
              style: TextStyle(
                fontSize: 16 * textScale,
                color: Colors.grey[600],
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 8),
            Text(
              AppLocalizations.of(context)!.translate('add_connections_prompt'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14 * textScale,
                color: Colors.grey[500],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawerSection({
    required String title,
    required IconData icon,
    required List<String> items,
    Function(String)? onTapItem,
  }) {
    final textScale = Provider.of<TextSizeProvider>(context).textScaleFactor;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Header
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            child: Row(
              children: [
                Icon(
                  icon,
                  color: const Color(0xFF2E96B2),
                  size: 22 * textScale,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 18 * textScale,
                      fontWeight: FontWeight.w600,
                      color: Colors.black,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),

          // Section Items - Limited to show only a few items
          ...items.take(5).map((item) => Container(
            margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              leading: Container(
                width: 8 * textScale,
                height: 8 * textScale,
                decoration: const BoxDecoration(
                  color: Color(0xFF2E96B2),
                  shape: BoxShape.circle,
                ),
              ),
              title: Text(
                item,
                style: TextStyle(
                  fontSize: 16 * textScale,
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Icon(
                Icons.chevron_right,
                color: Colors.grey,
                size: 20 * textScale,
              ),
              onTap: () {
                if (onTapItem != null) {
                  onTapItem(item);
                } else {
                  Navigator.pop(context);
                }
              },
            ),
          )).toList(),

          // Show "more" indicator if there are more items
          if (items.length > 5)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                AppLocalizations.of(context)!.translate('more_items').replaceAll('{count}', (items.length - 5).toString()),
                style: TextStyle(
                  fontSize: 14 * textScale,
                  color: Colors.grey[600],
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),

          const SizedBox(height: 8),
        ],
      ),
    );
  }

  void _logout(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext context) {
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Icon
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: Color(0xFF2E96B2).withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.logout_rounded,
                    size: 32,
                    color: Color(0xFF2E96B2),
                  ),
                ),
                SizedBox(height: 20),
                
                // Title
                Text(
                  AppLocalizations.of(context)!.translate('logout'),
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey[900],
                  ),
                ),
                SizedBox(height: 12),
                
                // Message
                Text(
                  AppLocalizations.of(context)!.translate('logout_confirmation'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    color: Colors.grey[600],
                    height: 1.4,
                  ),
                ),
                SizedBox(height: 24),
                
                // Buttons
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.symmetric(vertical: 14),
                          side: BorderSide(color: Colors.grey[300]!),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          AppLocalizations.of(context)!.translate('cancel'),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey[700],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.pop(context);
                          FirebaseAuth.instance.signOut();
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(builder: (context) => StartPage()),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.symmetric(vertical: 14),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          AppLocalizations.of(context)!.translate('logout'),
                          style: TextStyle(
                            fontSize: 16,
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
        );
      },
    );
  }

  Widget _buildMenuOptionsContent() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 0),
      child: Column(
        children: [
          _buildMenuOption(
            iconPath: 'assets/icons/ManageElderly.svg',
            title: AppLocalizations.of(context)!.translate('manage_connections_title'),
            subtitle: AppLocalizations.of(context)!.translate('manage_connections_desc'),
            iconWidth: 51,
            iconHeight: 51,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => ManageConnections()),
              );
            },
          ),

          const SizedBox(height: 20),

          // Invitation Code Button - FIXED VERSION (no overflow)
          GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => InvitationCodeEntry()),
              );
            },
            child: Container(
              // Let the height be dynamic to avoid RenderFlex overflow,
              // but keep a comfortable minimum height.
              constraints: const BoxConstraints(minHeight: 80),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: const Color(0xFFE5E5E5), width: 1),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  // Icon
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: primaryColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: Icon(
                        Icons.qr_code,
                        color: primaryColor,
                        size: 28,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),

                  // Text with overflow handling
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Title with overflow handling
                        Text(
                          AppLocalizations.of(context)!.translate('i_have_code_btn'),
                          style: TextStyle(
                            fontSize: 15, // Reduced from 16 to 15
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF1A1A1A),
                            height: 1.2, // Adjusted line height
                          ),
                          maxLines: 2, // Allow wrapping to 2 lines
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        // Subtitle
                        Text(
                          AppLocalizations.of(context)!.translate('join_as_caregiver_btn'),
                          style: TextStyle(
                            fontSize: 13, // Reduced from 14 to 13
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  ),

                  Icon(Icons.chevron_right, color: Colors.grey, size: 24),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  // ---------------- SOS SECTION ----------------
  Widget _buildSOSSection() {
    return Column(
      children: [
        // SOS Circle Button
        Center(
          child: GestureDetector(
            onTap: _isSOSLoading ? null : _showSOSDialog,
            child: Stack(
              children: [
                Container(
                  width: 140,
                  height: 140,
                  decoration: BoxDecoration(
                    color: _isSOSActive ? Colors.green : sosColor,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: (_isSOSActive ? Colors.green : sosColor).withOpacity(0.4),
                        blurRadius: 20,
                        offset: Offset(0, 10),
                      ),
                      if (_isSOSActive)
                        BoxShadow(
                          color: Colors.green.withOpacity(0.6),
                          blurRadius: 30,
                          spreadRadius: 2,
                        ),
                    ],
                  ),
                  child: _isSOSLoading
                      ? Center(
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 3,
                    ),
                  )
                      : Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _isSOSActive ? Icons.check_circle : Icons.emergency,
                            color: Colors.white,
                            size: _isSOSActive ? 36 : 40,
                          ),
                          SizedBox(height: _isSOSActive ? 4 : 8),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _isSOSActive ? AppLocalizations.of(context)!.translate('sos_active') : AppLocalizations.of(context)!.translate('sos_btn'),
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: _isSOSActive ? 16 : 24,
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                          if (_isSOSActive)
                            Padding(
                              padding: EdgeInsets.only(top: 2),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  AppLocalizations.of(context)!.translate('tap_to_cancel'),
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.9),
                                    fontSize: 10,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_isSOSActive)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Instruction Text
        Center(
          child: Text(
            _isSOSLoading
                ? AppLocalizations.of(context)!.translate('loading')
                : _isSOSActive
                ? AppLocalizations.of(context)!.translate('location_sharing_active')
                : AppLocalizations.of(context)!.translate('tap_to_activate_sos'),
            style: TextStyle(
              color: _isSOSLoading ? Colors.orange : (_isSOSActive ? Colors.green : const Color(0xFF1A1A1A).withOpacity(0.7)),
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMenuOption({
    required String iconPath,
    required String title,
    required VoidCallback onTap,
    String? subtitle,
    double iconWidth = 51,
    double iconHeight = 51,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 80),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: const Color(0xFFE5E5E5),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            // Icon
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: primaryColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: SvgPicture.asset(
                  iconPath,
                  width: iconWidth * 0.6,
                  height: iconHeight * 0.6,
                  color: primaryColor,
                ),
              ),
            ),
            const SizedBox(width: 16),

            // Text Content
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF1A1A1A),
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Chevron icon
            Icon(Icons.chevron_right, color: Colors.grey[400], size: 24),
          ],
        ),
      ),
    );
  }
}