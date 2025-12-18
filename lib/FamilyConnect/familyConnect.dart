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
import 'ManageConnections.dart';
import 'ElderlyMedicationDashboard.dart';
import 'SOSService.dart';
import 'NotificationsScreen.dart';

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

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  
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
        setState(() {
          userName = data['UserName'] ?? user.email ?? "User";
        });
      }

      // Fetch connections data for drawer
      await _fetchConnections(user.uid);

    } catch (e) {
      print("Error fetching user data: $e");
      setState(() {
        userName = "User";
        _isLoading = false;
      });
    }
  }

  Future<void> _fetchConnections(String userId) async {
    try {
      // Fetch elderly connections
      final elderlySnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('elderlyConnections')
          .get();

      // Fetch caregiver connections
      final caregiverSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('caregiverConnections')
          .get();

      setState(() {
        _elderlyConnections = elderlySnapshot.docs.map((doc) => doc.data()).toList();
        _caregiverConnections = caregiverSnapshot.docs.map((doc) => doc.data()).toList();
        _isLoading = false;
      });
    } catch (e) {
      print("Error fetching connections: $e");
      setState(() => _isLoading = false);
    }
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
              "Emergency SOS",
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
              "Are you sure you want to activate emergency SOS?",
              style: TextStyle(fontSize: 16),
            ),
            SizedBox(height: 16),
            Text(
              "This will:",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8),
            Text("• Share your live location with all your caregivers and elderly"),
            Text("• Send emergency notifications to all connections"),
            Text("• Create an SOS alert in the system"),
            SizedBox(height: 12),
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red.withOpacity(0.3)),
              ),
              child: Text(
                "Your location will be continuously shared until you cancel the SOS",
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
            child: Text("Cancel", style: TextStyle(color: Colors.grey[600])),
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
            child: Text("ACTIVATE SOS", style: TextStyle(fontWeight: FontWeight.bold)),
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
              "SOS Active",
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
              "Emergency SOS is currently active.",
              style: TextStyle(fontSize: 16),
            ),
            SizedBox(height: 16),
            Text(
              "Your location is being shared with:",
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

                return Text("• All your connections");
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
                "Tap 'CANCEL SOS' to stop sharing your location",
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
            child: Text("Keep Active", style: TextStyle(color: Colors.grey[600])),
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
            child: Text("CANCEL SOS", style: TextStyle(fontWeight: FontWeight.bold)),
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
          _showError('Location permission denied. Please enable location in settings.');
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        _showError('Location permission permanently denied. Please enable location in app settings.');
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
          content: Text("SOS Alert activated! Location shared with all connections."),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 5),
          action: SnackBarAction(
            label: "Cancel SOS",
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
        _showError('Location permission denied. Please enable location access.');
      } else if (e.toString().contains('SERVICE_DISABLED')) {
        _showError('Location services are disabled. Please enable location services.');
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
        title: Text("Enable Location Services"),
        content: Text("Location services are disabled. Please enable location services to use SOS feature."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              // Open location settings
              await Geolocator.openLocationSettings();
              // Try again after user enables location
              _activateSOS();
            },
            child: Text("Open Settings"),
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
        content: Text("SOS Alert cancelled. Location sharing stopped."),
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
              "SOS ACTIVE",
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
              "Your location is being shared",
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
            SizedBox(height: 8),
            Text(
              "with all your connections",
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
              "OK",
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
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: Color(0xFFF8FAFB),
      drawer: _buildDrawer(),
      body: _familyConnectContent(),
    );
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
              physics: BouncingScrollPhysics(),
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
            _scaffoldKey.currentState?.openDrawer();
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
                    color: Color(0xFF1A1A1A),
                  ),
                ),
                SizedBox(height: 2),
              ],
            ),
          ),
        ),

        // Notifications icon with SOS alert badge
        _buildNotificationBell(),
      ],
    );
  }

  // ---------------- NOTIFICATION BELL WITH BADGE ----------------
  Widget _buildNotificationBell() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return IconButton(
        icon: Icon(Icons.notifications_none_outlined, color: Color(0xFF2E96B2), size: 35),
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => NotificationsScreen()),
          );
        },
      );
    }

    // Query notifications with active SOS alerts
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('notifications')
          .where('type', isEqualTo: 'sos_alert')
          .snapshots(),
      builder: (context, snapshot) {
        int activeSOSCount = 0;
        
        if (snapshot.hasData && snapshot.data != null) {
          // Count notifications where sosData.status is 'active'
          activeSOSCount = snapshot.data!.docs.where((doc) {
            final data = doc.data() as Map<String, dynamic>;
            final sosData = data['sosData'] as Map<String, dynamic>?;
            final status = sosData?['status'] as String?;
            return status == 'active';
          }).length;
        }
        
        // Control animation based on notification count
        if (activeSOSCount > 0 && !_shakeController.isAnimating) {
          _shakeController.repeat(reverse: true);
        } else if (activeSOSCount == 0 && _shakeController.isAnimating) {
          _shakeController.stop();
          _shakeController.reset();
        }
        
        return AnimatedBuilder(
          animation: _shakeController,
          builder: (context, child) {
            return Transform.scale(
              scale: activeSOSCount > 0 ? _scaleAnimation.value : 1.0,
              child: Transform.rotate(
                angle: activeSOSCount > 0 ? _shakeAnimation.value : 0.0,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    IconButton(
                      icon: Icon(
                        Icons.notifications_none_outlined,
                        color: Color(0xFF2E96B2),
                        size: 42,
                      ),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => NotificationsScreen()),
                        );
                      },
                    ),
                    if (activeSOSCount > 0)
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
                              activeSOSCount > 99 ? '99+' : '$activeSOSCount',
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
    return Drawer(
      backgroundColor: Colors.white,
      child: SafeArea(
        child: Column(
          children: [
            // User Info Section - Fixed height
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(30),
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
                      width: 80,
                      height: 80,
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
                          size: 40,
                          color: const Color(0xFF2E96B2),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // User Name
                  Text(
                    userName,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),

                  // User Type Badge - FIXED: Check if field exists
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
                            "Loading...",
                            style: TextStyle(
                              fontSize: 14,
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
                              fontSize: 14,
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
                            fontSize: 14,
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
                        title: "Elderly Connections",
                        icon: Icons.elderly,
                        items: _elderlyConnections
                            .map((elderly) => elderly['elderlyName']?.toString() ?? 'Unknown')
                            .toList(),
                      ),

                    // Caregiver Connections Section
                    if (_caregiverConnections.isNotEmpty)
                      _buildDrawerSection(
                        title: "Care Team",
                        icon: Icons.medical_services,
                        items: _caregiverConnections
                            .map((caregiver) => caregiver['caregiverName']?.toString() ?? 'Unknown')
                            .toList(),
                      ),
                    const SizedBox(height: 20),
                  ],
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
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.logout, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Logout',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyDrawerState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.people_outline, size: 60, color: Colors.grey[400]),
            SizedBox(height: 16),
            Text(
              "No connections yet",
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey[600],
                fontWeight: FontWeight.w500,
              ),
            ),
            SizedBox(height: 8),
            Text(
              "Add elderly or invite caregivers to get started",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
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
  }) {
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
                  size: 22,
                ),
                const SizedBox(width: 12),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Colors.black,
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
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: Color(0xFF2E96B2),
                  shape: BoxShape.circle,
                ),
              ),
              title: Text(
                item,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              trailing: const Icon(
                Icons.chevron_right,
                color: Colors.grey,
                size: 20,
              ),
              onTap: () {
                Navigator.pop(context);
                // Find the elderly ID from the connections list
                final elderlyConnection = _elderlyConnections.firstWhere(
                      (elderly) => elderly['elderlyName'] == item,
                  orElse: () => {},
                );

                if (elderlyConnection.isNotEmpty) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => ElderlyMedicationDashboard(
                        elderlyId: elderlyConnection['elderlyId'] ?? '',
                        elderlyName: item,
                      ),
                    ),
                  );
                }
              },
            ),
          )).toList(),

          // Show "more" indicator if there are more items
          if (items.length > 5)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                "+ ${items.length - 5} more...",
                style: TextStyle(
                  fontSize: 12,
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
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Logout'),
          content: const Text('Are you sure you want to logout?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                FirebaseAuth.instance.signOut();
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (context) => StartPage()),
                );
              },
              child: const Text(
                'Logout',
                style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
              ),
            ),
          ],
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
            title: "Manage Connections",
            subtitle: "Elderly & Caregivers",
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
                border: Border.all(color: Color(0xFFE5E5E5), width: 1),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 10,
                    offset: Offset(0, 4),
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
                          "I HAVE AN INVITATION CODE",
                          style: TextStyle(
                            fontSize: 15, // Reduced from 16 to 15
                            fontWeight: FontWeight.w700,
                            color: Colors.black,
                            height: 1.2, // Adjusted line height
                          ),
                          maxLines: 2, // Allow wrapping to 2 lines
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        // Subtitle
                        Text(
                          "Join as caregiver using a code",
                          style: TextStyle(
                            fontSize: 13, // Reduced from 14 to 13
                            color: Colors.grey,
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
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _isSOSActive ? Icons.check_circle : Icons.emergency,
                          color: Colors.white,
                          size: 40,
                        ),
                        SizedBox(height: 8),
                        Text(
                          _isSOSActive ? 'SOS ACTIVE' : 'SOS',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: _isSOSActive ? 18 : 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (_isSOSActive)
                          Text(
                            'Tap to cancel',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.9),
                              fontSize: 12,
                            ),
                          ),
                      ],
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
                ? 'Activating SOS...'
                : _isSOSActive
                ? 'SOS is active - Location is being shared'
                : 'Tap to activate emergency alert',
            style: TextStyle(
              color: _isSOSLoading ? Colors.orange : (_isSOSActive ? Colors.green : Colors.black54),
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
        height: 80,
        padding: const EdgeInsets.symmetric(horizontal: 20),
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
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: Colors.black,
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