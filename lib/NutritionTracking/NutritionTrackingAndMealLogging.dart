import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../services/firebase_service.dart';
import '../database/food_database.dart';
import '../ReminderModule/notificationEntry.dart';
import '../FamilyConnect/NotificationsScreen.dart';
import '../../services/app_localizations.dart';
import '../NutritionTracking/NutritionAnalytics.dart';
import '../../services/text_size_provider.dart';
import '../../AccountManagement/profile.dart';
import '../../AccountManagement/settings.dart';
import '../../AccountManagement/StartPage.dart';
import '../../FamilyConnect/ElderlyMedicationDashboard.dart';
import '../../FamilyConnect/ManageConnections.dart';
import '../../FamilyConnect/InvitationCodeEntry.dart';
import '../../FamilyConnect/SOSService.dart';

// Export this class to be used by HomePage
class NutritionMealPage extends StatefulWidget {
  final String? userName;
  const NutritionMealPage({super.key, this.userName,});

  @override
  State<NutritionMealPage> createState() => _NutritionMealPageState();
}

class _NutritionMealPageState extends State<NutritionMealPage>
    with SingleTickerProviderStateMixin {
  Map<String, List<MealLog>> mealLogs = {
    "Breakfast": [],
    "Lunch": [],
    "Dinner": [],
    "Snacks": [],
  };

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  String userName = "";

  // Animation controllers for notification bell
  late AnimationController _shakeController;
  late Animation<double> _shakeAnimation;
  late Animation<double> _scaleAnimation;

  // Data from Firestore for drawer
  List<Map<String, dynamic>> _elderlyConnections = [];
  List<Map<String, dynamic>> _caregiverConnections = [];
  bool _isLoadingConnections = true;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _elderlySub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _caregiverSub;

  // SOS service
  final SOSService _sosService = SOSService();
  bool _isSOSActive = false;
  String? _activeSOSId;

  @override
  void initState() {
    super.initState();

    // Initialize animations
    _shakeController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    )..repeat(reverse: true);
    _shakeAnimation = Tween<double>(begin: -0.15, end: 0.15).animate(
      CurvedAnimation(parent: _shakeController, curve: Curves.easeInOut),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 1.15).animate(
      CurvedAnimation(parent: _shakeController, curve: Curves.easeInOut),
    );

    _loadMealLogsFromFirebase();
    _loadCustomFoodsFromFirebase();

    // Use the passed userName from HomePage
    if (widget.userName != null && widget.userName!.isNotEmpty) {
      setState(() {
        userName = widget.userName!;
      });
    } else {
      // Fallback: fetch from Firebase if not passed
      _fetchUserName();
    }

    // Check active SOS and listen for connections
    _checkActiveSOS();
    _initializeSOSService();
    _listenToConnections();
  }

  @override
  void dispose() {
    _shakeController.dispose();
    _elderlySub?.cancel();
    _caregiverSub?.cancel();
    super.dispose();
  }

  // Fetch user name from Firebase
  Future<void> _fetchUserName() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final doc = await FirebaseFirestore.instance
        .collection("users")
        .doc(user.uid)
        .get();

    if (mounted) {
      setState(() {
        userName = doc.data()?["userName"] ??
            doc.data()?["UserName"] ??
            "User";
      });
    }
  }

  // Listen to connections for drawer
  void _listenToConnections() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() => _isLoadingConnections = false);
      return;
    }

    _elderlySub?.cancel();
    _caregiverSub?.cancel();

    _elderlySub = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('elderlyConnections')
        .snapshots()
        .listen((snapshot) {
      if (!mounted) return;
      setState(() {
        _elderlyConnections = snapshot.docs.map((doc) => doc.data()).toList();
        _isLoadingConnections = false;
      });
    }, onError: (e) {
      print("Error listening to elderlyConnections: $e");
      if (mounted) {
        setState(() => _isLoadingConnections = false);
      }
    });

    _caregiverSub = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('caregiverConnections')
        .snapshots()
        .listen((snapshot) {
      if (!mounted) return;
      setState(() {
        _caregiverConnections = snapshot.docs.map((doc) => doc.data()).toList();
        _isLoadingConnections = false;
      });
    }, onError: (e) {
      print("Error listening to caregiverConnections: $e");
      if (mounted) {
        setState(() => _isLoadingConnections = false);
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
      await _sosService.initializeFCM();
      print("SOS Service initialized with FCM");
    } catch (e) {
      print("Error initializing SOS Service: $e");
    }
  }

  // modern header
  Widget _modernHeader() {
    return Container(
      padding: EdgeInsets.only(top: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          SizedBox(width: 4),

          // User Icon
          Flexible(
            flex: 0,
            child: GestureDetector(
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
                  child: Icon(
                    Icons.person,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        userName,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1A1A1A),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          _buildNotificationBell(),

          SizedBox(width: 4),
        ],
      ),
    );
  }

  Widget _buildNotificationBell() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return IconButton(
        icon: Icon(Icons.notifications_none_outlined, color: Color(0xFF2E96B2), size: 35),
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => NotificationsScreen(showActiveOnly: true)),
          );
        },
      );
    }

    // Query all notifications to count active SOS alerts + unread notifications (including reminders)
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
            
            // Count unread notifications from all modules (including reminders, excluding inactive SOS)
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
        return _buildBellIcon(totalCount);
      },
    );
  }

  // Helper method for the animated bell icon
  Widget _buildBellIcon(int count) {
    // Control animation based on notification count
    if (count > 0 && !_shakeController.isAnimating) {
      _shakeController.repeat(reverse: true);
    } else if (count == 0 && _shakeController.isAnimating) {
      _shakeController.stop();
      _shakeController.reset();
    }

    return AnimatedBuilder(
      animation: _shakeController,
      builder: (context, child) {
        return Transform.scale(
          scale: count > 0 ? _scaleAnimation.value : 1.0,
          child: Transform.rotate(
            angle: count > 0 ? _shakeAnimation.value : 0.0,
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
                      MaterialPageRoute(builder: (_) => NotificationsScreen(showActiveOnly: true)),
                    );
                  },
                ),
                if (count > 0)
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
                          count > 99 ? '99+' : '$count',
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
  }

  // drawer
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
              top: MediaQuery.of(context).padding.top + 20,
              bottom: 20,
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
                    width: 70 * textScale,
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
                        size: 35 * textScale,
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
            child: _isLoadingConnections
                ? Center(child: CircularProgressIndicator(color: Color(0xFF2E96B2)))
                : (_elderlyConnections.isEmpty && _caregiverConnections.isEmpty)
                ? _buildEmptyDrawerState(textScale)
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
                      textScale: textScale,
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
                                padding: const EdgeInsets.all(24),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 10)],
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const CircularProgressIndicator(color: Color(0xFF2E96B2)),
                                    const SizedBox(height: 16),
                                    Text(
                                      AppLocalizations.of(context)!.translate('opening_item').replaceAll('{item}', item),
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );

                        await Future.delayed(const Duration(milliseconds: 800));

                        try {
                          final elderlyConnection = _elderlyConnections.firstWhere(
                                (elderly) {
                              final name = elderly['elderlyName'] ?? elderly['ElderlyName'] ?? elderly['name'] ?? elderly['Name'] ?? 'Unknown';
                              return name.toString().trim() == item.trim();
                            },
                            orElse: () => {},
                          );

                          if (elderlyConnection.isNotEmpty) {
                            final id = elderlyConnection['elderlyId'] ??
                                elderlyConnection['elderlyUserId'] ??
                                elderlyConnection['uid'] ??
                                elderlyConnection['id'] ??
                                '';

                            String fetchedAccessLevel = 'view';
                            final currentUser = FirebaseAuth.instance.currentUser;

                            if (currentUser != null && id.toString().isNotEmpty) {
                              try {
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
                              }
                            }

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
                            if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text("Error: Could not find data for $item"), backgroundColor: Colors.red),
                            );
                          }
                        } catch (e) {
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
                      textScale: textScale,
                      onTapItem: (item) {
                        print("Tapped caregiver: $item");
                      },
                    ),

                  // Manage Connections Option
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
                        leading: Icon(Icons.people_rounded, color: Color(0xFF2E96B2), size: 24 * textScale),
                        title: Text(
                          AppLocalizations.of(context)!.translate('manage_connections_title'),
                          style: TextStyle(fontSize: 14 * textScale, fontWeight: FontWeight.w600),
                        ),
                        trailing: Icon(Icons.chevron_right, color: Colors.grey, size: 24 * textScale),
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => ManageConnections()),
                          );
                        },
                      ),
                    ),
                  ),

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
                        leading: Icon(Icons.qr_code, color: Color(0xFF2E96B2), size: 24 * textScale),
                        title: Text(
                          AppLocalizations.of(context)!.translate('i_have_code_btn'),
                          style: TextStyle(fontSize: 14 * textScale, fontWeight: FontWeight.w600),
                        ),
                        trailing: Icon(Icons.chevron_right, color: Colors.grey, size: 24 * textScale),
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => InvitationCodeEntry()),
                          );
                        },
                      ),
                    ),
                  ),

                  // Settings Option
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

  Widget _buildEmptyDrawerState(double textScale) {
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
    required double textScale,
    Function(String)? onTapItem,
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

          // Section Items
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


  @override
  Widget build(BuildContext context) {
    // Calculate statistics
    final totalMeals = mealLogs.values.fold(0, (sum, meals) => sum + meals.length);
    final today = DateTime.now();
    final todayMeals = mealLogs.values.expand((meals) => meals).where((meal) {
      return meal.date.year == today.year &&
          meal.date.month == today.month &&
          meal.date.day == today.day;
    }).length;

    return Scaffold(
      backgroundColor: Color(0xFFF8FAFB),
      drawer: _buildDrawer(), // Add drawer here
      body: SafeArea(
        child: Column(
          children: [
            // Modern Header
            Padding(
              padding: const EdgeInsets.all(16),
              child: _modernHeader(),
            ),

            // Statistics Cards
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: _buildStatCard(
                      icon: Icons.today_rounded,
                      count: todayMeals.toString(),
                      label: AppLocalizations.of(context)!.translate('todays_meals'),
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: _buildStatCard(
                      icon: Icons.history_rounded,
                      count: totalMeals.toString(),
                      label: AppLocalizations.of(context)!.translate('total_logged'),
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),

            // Title
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    AppLocalizations.of(context)!.translate('track_meals'),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1A1A1A),
                    ),
                  ),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Color(0xFF2E96B2).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      AppLocalizations.of(context)!.translate('categories').replaceFirst('4 ', '4 '),
                      style: TextStyle(
                        color: Color(0xFF2E96B2),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // meal button grid
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: GridView.count(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  children: [
                    _buildMealCard(
                      mealType: AppLocalizations.of(context)!.translate('breakfast'),
                      iconPath: "assets/icons/breakfast.png",
                      color: Color(0xFFFF6B6B),
                      gradient: LinearGradient(
                        colors: [Color(0xFFC00404), Color(0xFFFF8E8E)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    _buildMealCard(
                      mealType: AppLocalizations.of(context)!.translate('lunch'),
                      iconPath: "assets/icons/lunch.png",
                      color: Color(0xFF4EAFA4),
                      gradient: LinearGradient(
                        colors: [Color(0xFF02978C), Color(0xFF55E0D5)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    _buildMealCard(
                      mealType: AppLocalizations.of(context)!.translate('dinner'),
                      iconPath: "assets/icons/dinner.png",
                      color: Color(0xFFFF6B9D),
                      gradient: LinearGradient(
                        colors: [Color(0xFFC91858), Color(0xFFFF8FB3)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    _buildMealCard(
                      mealType: AppLocalizations.of(context)!.translate('snacks'),
                      iconPath: "assets/icons/snacks.png",
                      color: Color(0xFF5AC8FF),
                      gradient: LinearGradient(
                        colors: [Color(0xFF0175A8), Color(0xFF6ABAE3)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),

      // floating action button for Summary
      floatingActionButton: Container(
        width: 75,
        height: 75,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF2E96B2), Color(0xFF3AA8C6)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(23),
          boxShadow: [
            BoxShadow(
              color: Color(0xFF2E96B2).withOpacity(0.3),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(30),
            onTap: () {
              _navigateToSummaryPage();
            },
            child: Center(
              child: Image.asset(
                "assets/icons/summary.png",
                width: 60,
                height: 60,
              ),
            ),
          ),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.miniEndFloat,
    );
  }

  // Load meal logs from Firebase
  Future<void> _loadMealLogsFromFirebase() async {
    try {
      final User? user = _auth.currentUser;
      if (user == null) {
        print("No user logged in");
        return;
      }

      final mealsCollection = _firestore
          .collection('users')
          .doc(user.uid)
          .collection('mealLogs');

      final snapshot = await mealsCollection.get();

      if (snapshot.docs.isNotEmpty && mounted) {
        setState(() {
          // Reset meal logs
          mealLogs = {
            "Breakfast": [],
            "Lunch": [],
            "Dinner": [],
            "Snacks": [],
          };

          for (var doc in snapshot.docs) {
            final data = doc.data();
            final mealType = data['mealType'] as String;
            final meal = MealLog(
              date: (data['date'] as Timestamp).toDate(),
              mealType: mealType,
              foodName: data['foodName'] as String,
              portion: (data['portion'] as num).toDouble(),
              calories: data['calories'] as int,
              protein: (data['protein'] as num).toDouble(),
              carbs: (data['carbs'] as num).toDouble(),
              fat: (data['fat'] as num).toDouble(),
              id: doc.id, // Store the Firestore document ID
            );

            if (mealLogs.containsKey(mealType)) {
              mealLogs[mealType]!.add(meal);
            }
          }
        });
      }
    } catch (e) {
      print('Error loading meal logs from Firebase: $e');
    }
  }

  // Load custom foods from Firebase
  Future<void> _loadCustomFoodsFromFirebase() async {
    try {
      final User? user = _auth.currentUser;
      if (user == null) {
        print("No user logged in");
        return;
      }

      final customFoodsCollection = _firestore
          .collection('users')
          .doc(user.uid)
          .collection('customFoods');

      final snapshot = await customFoodsCollection.get();

      if (snapshot.docs.isNotEmpty) {
        for (var doc in snapshot.docs) {
          final data = doc.data();
          final foodName = data['name'] as String;
          final foodData = {
            "calories": data['calories'] as int,
            "protein": (data['protein'] as num).toDouble(),
            "carbs": (data['carbs'] as num).toDouble(),
            "fat": (data['fat'] as num).toDouble(),
          };

          // Add to local FoodDatabase
          FoodDatabase.foods[foodName.toLowerCase()] = foodData;
        }
        print("Loaded ${snapshot.docs.length} custom foods from Firebase");
      }
    } catch (e) {
      print('Error loading custom foods from Firebase: $e');
    }
  }

  // Save custom food to Firebase
  Future<void> _saveCustomFoodToFirebase({
    required String name,
    required int calories,
    required double protein,
    required double carbs,
    required double fat,
  }) async {
    try {
      final User? user = _auth.currentUser;
      if (user == null) {
        throw Exception("No user logged in");
      }

      final customFoodsCollection = _firestore
          .collection('users')
          .doc(user.uid)
          .collection('customFoods');

      final foodData = {
        'name': name,
        'calories': calories,
        'protein': protein,
        'carbs': carbs,
        'fat': fat,
        'createdAt': FieldValue.serverTimestamp(),
      };

      // Use food name as document ID for easy lookup
      await customFoodsCollection.doc(name.toLowerCase()).set(foodData);

      // Also add to local FoodDatabase
      FoodDatabase.foods[name.toLowerCase()] = {
        "calories": calories,
        "protein": protein,
        "carbs": carbs,
        "fat": fat,
      };

      print("Custom food saved to Firebase: $name");
    } catch (e) {
      print('Error saving custom food to Firebase: $e');
      rethrow;
    }
  }

  // Save meal logs to Firebase
  Future<void> _saveMealToFirebase(MealLog meal) async {
    try {
      final User? user = _auth.currentUser;
      if (user == null) {
        throw Exception("No user logged in");
      }

      final mealsCollection = _firestore
          .collection('users')
          .doc(user.uid)
          .collection('mealLogs');

      final mealData = {
        'date': Timestamp.fromDate(meal.date),
        'mealType': meal.mealType,
        'foodName': meal.foodName,
        'portion': meal.portion,
        'calories': meal.calories,
        'protein': meal.protein,
        'carbs': meal.carbs,
        'fat': meal.fat,
        'createdAt': FieldValue.serverTimestamp(),
      };

      if (meal.id == null) {
        // New meal - add to Firestore
        final docRef = await mealsCollection.add(mealData);
        meal.id = docRef.id; // Update the meal object with Firestore ID
      } else {
        // Existing meal - update in Firestore
        await mealsCollection.doc(meal.id).update(mealData);
      }

      print("Meal saved to Firebase for user ${user.uid}");
    } catch (e) {
      print('Error saving meal to Firebase: $e');
      rethrow;
    }
  }

  // Delete meal from Firebase
  Future<void> _deleteMealFromFirebase(MealLog meal) async {
    try {
      final User? user = _auth.currentUser;
      if (user == null) {
        throw Exception("No user logged in");
      }

      if (meal.id == null) {
        throw Exception("Meal has no Firestore ID");
      }

      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('mealLogs')
          .doc(meal.id)
          .delete();

      print("Meal deleted from Firebase: ${meal.id}");
    } catch (e) {
      print('Error deleting meal from Firebase: $e');
      rethrow;
    }
  }

  // Add a meal and save to Firebase
  Future<void> _addMeal(String mealType, MealLog meal) async {
    setState(() {
      mealLogs[mealType]!.add(meal);
    });
    await _saveMealToFirebase(meal); // Save to Firebase after adding
  }

  // Update a meal and save to Firebase
  Future<void> _updateMeal(MealLog existingMeal, MealLog updatedMeal) async {
    setState(() {
      final index = mealLogs[existingMeal.mealType]!.indexWhere((m) => m.id == existingMeal.id);
      if (index != -1) {
        updatedMeal.id = existingMeal.id; // Keep the same Firestore ID
        mealLogs[existingMeal.mealType]![index] = updatedMeal;
      }
    });
    await _saveMealToFirebase(updatedMeal); // Save to Firebase after updating
  }

  // Delete a meal and save to Firebase
  Future<void> _deleteMeal(MealLog meal) async {
    setState(() {
      mealLogs[meal.mealType]!.removeWhere((m) => m.id == meal.id);
    });
    await _deleteMealFromFirebase(meal); // Delete from Firebase
  }

  // Method to navigate to summary page
  void _navigateToSummaryPage() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DailySummaryPage(
          mealLogs: mealLogs,
          showEditDialog: _showAddMealDialog,
          onDeleteMeal: _deleteMeal,
        ),
      ),
    ).then((_) {
      // When returning from summary page, refresh the main page
      setState(() {});
    });
  }

  Widget _buildStatCard({
    required IconData icon,
    required String count,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Color(0xFF2E96B2).withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: Color(0xFF2E96B2), size: 20),
          ),
          SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                count,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[800],
                ),
              ),
              SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMealCard({
    required String mealType,
    required String iconPath,
    required Color color,
    required Gradient gradient,
  }) {
    final mealCount = mealLogs[mealType]?.length ?? 0;
    final today = DateTime.now();
    final todayMealCount = mealLogs[mealType]?.where((meal) =>
    meal.date.year == today.year &&
        meal.date.month == today.month &&
        meal.date.day == today.day
    ).length ?? 0;

    return Container(
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.3),
            blurRadius: 12,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            _showAddMealDialog(mealType, redirectToSummary: true);
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(16), // Smaller radius
                  ),
                  child: Center(
                    child: Image.asset(
                      iconPath,
                      width: 28,
                      height: 28,
                    ),
                  ),
                ),
                SizedBox(height: 10),
                Text(
                  mealType,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 6),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    "$todayMealCount ${AppLocalizations.of(context)!.translate('today')} • $mealCount ${AppLocalizations.of(context)!.translate('total')}",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showAddMealDialog(String mealType, {MealLog? existingMeal, bool redirectToSummary = false}) {
    final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
    final TextEditingController foodController =
    TextEditingController(text: existingMeal?.foodName ?? "");

    String portionSize = existingMeal == null
        ? "Medium"
        : existingMeal.portion == 0.5
        ? "Small"
        : existingMeal.portion == 1.0
        ? "Medium"
        : "Large";

    double portionMultiplier = existingMeal?.portion ?? 1.0;

    int calories = existingMeal?.calories ?? 0;
    double protein = existingMeal?.protein ?? 0;
    double carbs = existingMeal?.carbs ?? 0;
    double fat = existingMeal?.fat ?? 0;

    List<String> suggestions = [];

    void updateNutrition() {
      final data =
      FoodDatabase.foods[foodController.text.trim().toLowerCase()];
      if (data != null) {
        calories = (data["calories"] * portionMultiplier).toInt();
        protein = data["protein"] * portionMultiplier;
        carbs = data["carbs"] * portionMultiplier;
        fat = data["fat"] * portionMultiplier;
      } else {
        calories = 0;
        protein = 0;
        carbs = 0;
        fat = 0;
      }
    }

    // Initialize form state if there's an existing meal
    if (existingMeal != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_formKey.currentState != null) {
          _formKey.currentState!.validate();
        }
      });
    }

    return showDialog<void>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return Dialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20), // Smaller radius
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.75, // Slightly smaller
                ),
                child: Form(
                  key: _formKey,
                  autovalidateMode: existingMeal != null ? AutovalidateMode.always : AutovalidateMode.disabled,
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Color(0xFF2E96B2).withOpacity(0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.restaurant_menu_rounded,
                                color: Color(0xFF2E96B2),
                                size: 20, // Smaller icon
                              ),
                            ),
                            SizedBox(width: 10),
                            Text(
                              existingMeal == null
                                  ? "${AppLocalizations.of(context)!.translate('add')} $mealType"
                                  : "${AppLocalizations.of(context)!.translate('edit')} $mealType",
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Expanded(
                          child: SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // Food Name Field with validation
                                TextFormField(
                                  controller: foodController,
                                  decoration: InputDecoration(
                                    labelText: "${AppLocalizations.of(context)!.translate('food_name')} *",
                                    hintText: AppLocalizations.of(context)!.translate('type_food_name'),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: Colors.grey[300]!),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: Color(0xFF2E96B2)),
                                    ),
                                    errorBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: Colors.red),
                                    ),
                                    prefixIcon: Icon(Icons.search_rounded, color: Colors.grey[500], size: 20), // Smaller icon
                                  ),
                                  style: TextStyle(fontSize: 14),
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return AppLocalizations.of(context)!.translate('enter_food_name');
                                    }
                                    return null;
                                  },
                                  onChanged: (value) {
                                    setStateDialog(() {
                                      final query = value.trim().toLowerCase();
                                      if (query.isEmpty) {
                                        suggestions = [];
                                      } else {
                                        suggestions = FoodDatabase.foods.keys
                                            .where((item) => item
                                            .toLowerCase()
                                            .contains(query))
                                            .take(6)
                                            .toList();
                                      }
                                      updateNutrition();

                                      // Re-validate the form when text changes
                                      if (_formKey.currentState != null) {
                                        _formKey.currentState!.validate();
                                      }
                                    });
                                  },
                                ),

                                const SizedBox(height: 10),

                                // Suggestions list with fixed height
                                if (suggestions.isNotEmpty && foodController.text.isNotEmpty)
                                  Container(
                                    height: 120, // Smaller height
                                    decoration: BoxDecoration(
                                      border: Border.all(color: Colors.grey.shade300),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: ListView.builder(
                                      shrinkWrap: true,
                                      itemCount: suggestions.length,
                                      itemBuilder: (context, index) {
                                        final item = suggestions[index];
                                        return ListTile(
                                          dense: true,
                                          leading: Icon(Icons.fastfood_rounded, color: Color(0xFF2E96B2), size: 18),
                                          title: Text(
                                            item,
                                            style: TextStyle(fontSize: 14), // Smaller font
                                          ),
                                          onTap: () {
                                            setStateDialog(() {
                                              foodController.text =
                                                  item[0].toUpperCase() + item.substring(1);
                                              suggestions.clear();
                                              updateNutrition();

                                              // Re-validate the form when a suggestion is selected
                                              if (_formKey.currentState != null) {
                                                _formKey.currentState!.validate();
                                              }
                                            });
                                          },
                                        );
                                      },
                                    ),
                                  ),

                                const SizedBox(height: 12),

                                // Portion Size Dropdown with validation
                                DropdownButtonFormField<String>(
                                  value: portionSize,
                                  decoration: InputDecoration(
                                    labelText: "Portion Size *",
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: Color(0xFF2E96B2)),
                                    ),
                                    errorBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: Colors.red),
                                    ),
                                    filled: true,
                                    fillColor: Colors.white,
                                  ),
                                  dropdownColor: Colors.white,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Colors.grey[800],
                                  ),
                                  items: ["Small", "Medium", "Large"]
                                      .map((portion) => DropdownMenuItem(
                                    value: portion,
                                    child: Text(
                                      portion,
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: Colors.grey[800],
                                      ),
                                    ),
                                  ))
                                      .toList(),
                                  onChanged: (value) {
                                    setStateDialog(() {
                                      portionSize = value!;
                                      portionMultiplier = portionSize == "Small"
                                          ? 0.5
                                          : portionSize == "Medium"
                                          ? 1.0
                                          : 1.5;
                                      updateNutrition();
                                    });
                                  },
                                  validator: (value) {
                                    if (value == null || value.isEmpty) {
                                      return 'Please select a portion size';
                                    }
                                    return null;
                                  },
                                ),

                                const SizedBox(height: 12),

                                // Nutrition information card with error state
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: calories > 0 ? Color(0xFFE8F5E8) : Color(0xFFFFF0F0),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: calories > 0 ? Colors.green.shade200 : Colors.red.shade200,
                                    ),
                                  ),
                                  child: Column(
                                    children: [
                                      Row(
                                        children: [
                                          Icon(
                                            calories > 0 ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                                            color: calories > 0 ? Colors.green : Colors.red,
                                            size: 18,
                                          ),
                                          SizedBox(width: 6),
                                          Text(
                                            calories > 0 ? "Nutrition Information" : "Food Not Found",
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 14,
                                              color: calories > 0 ? Colors.green : Colors.red,
                                            ),
                                          ),
                                        ],
                                      ),
                                      SizedBox(height: 6),
                                      Text(
                                        calories > 0
                                            ? "🔥 $calories kcal • 🥩 ${protein.toStringAsFixed(1)}g • 🍚 ${carbs.toStringAsFixed(1)}g • 🥑 ${fat.toStringAsFixed(1)}g"
                                            : "Please select a food from suggestions or add as custom food",
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: calories > 0 ? Colors.green.shade800 : Colors.red.shade800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),


                                // only show the custom-add card if user typed something and food not found
                                if (foodController.text.trim().isNotEmpty && calories == 0)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 10.0),
                                    child: Card(
                                      elevation: 1,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(12),
                                        child: Row(
                                          crossAxisAlignment: CrossAxisAlignment.center,
                                          children: [
                                            Icon(Icons.info_outline_rounded, color: Colors.orange, size: 24),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    "Add Custom Food",
                                                    style: TextStyle(
                                                        fontWeight: FontWeight.bold,
                                                        fontSize: 14
                                                    ),
                                                  ),
                                                  SizedBox(height: 2),
                                                  Text(
                                                    "Add this food manually to save it for later",
                                                    style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            ElevatedButton(
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: Color(0xFF2E96B2),
                                                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius: BorderRadius.circular(10),
                                                ),
                                              ),
                                              onPressed: () {
                                                Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (context) => AddCustomFoodPage(
                                                      mealType: mealType,
                                                      initialFoodName: foodController.text.trim(),
                                                      onSave:
                                                          (name, cal, protein, carbs, fat, portion) async {
                                                        // Save custom food to Firebase
                                                        await _saveCustomFoodToFirebase(
                                                          name: name,
                                                          calories: cal,
                                                          protein: protein,
                                                          carbs: carbs,
                                                          fat: fat,
                                                        );

                                                        // Create and add the meal
                                                        final newMeal = MealLog(
                                                          date: DateTime.now(),
                                                          mealType: mealType,
                                                          foodName: name,
                                                          portion: portion,
                                                          calories: cal,
                                                          protein: protein,
                                                          carbs: carbs,
                                                          fat: fat,
                                                        );
                                                        await _addMeal(mealType, newMeal);

                                                        // Close the add food page
                                                        Navigator.pop(context);

                                                        // Close the meal dialog
                                                        Navigator.pop(context);

                                                        // Navigate to summary page if redirectToSummary is true
                                                        if (redirectToSummary) {
                                                          _navigateToSummaryPage();
                                                        }
                                                      },
                                                    ),
                                                  ),
                                                );
                                              },
                                              child: const Text(
                                                "Add",
                                                style: TextStyle(fontSize: 12),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 16),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.grey[600],
                                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                              ),
                              onPressed: () => Navigator.of(context).pop(),
                              child: const Text(
                                "Cancel",
                                style: TextStyle(fontSize: 14), // Smaller font
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Color(0xFF2E96B2),
                                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              onPressed: () async {
                                // Validate form
                                if (!_formKey.currentState!.validate()) {
                                  return;
                                }

                                String foodName = foodController.text.trim();

                                // Validate that food is in database or has nutrition info
                                if (calories <= 0) {
                                  // Show inline error in the dialog
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Row(
                                        children: [
                                          Icon(Icons.error_outline, color: Colors.white, size: 18),
                                          SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              "Food not found. Please select from suggestions or add as custom food",
                                              style: TextStyle(fontSize: 13),
                                            ),
                                          ),
                                        ],
                                      ),
                                      backgroundColor: Colors.red,
                                      behavior: SnackBarBehavior.floating,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      duration: Duration(seconds: 3),
                                    ),
                                  );
                                  return;
                                }

                                if (existingMeal != null) {
                                  // Update existing meal
                                  final updatedMeal = MealLog(
                                    date: existingMeal.date,
                                    mealType: existingMeal.mealType,
                                    foodName: foodName,
                                    portion: portionMultiplier,
                                    calories: calories,
                                    protein: protein,
                                    carbs: carbs,
                                    fat: fat,
                                    id: existingMeal.id, // Keep the same ID
                                  );
                                  await _updateMeal(existingMeal, updatedMeal);
                                } else {
                                  // Add new meal
                                  final newMeal = MealLog(
                                    date: DateTime.now(),
                                    mealType: mealType,
                                    foodName: foodName,
                                    portion: portionMultiplier,
                                    calories: calories,
                                    protein: protein,
                                    carbs: carbs,
                                    fat: fat,
                                  );
                                  await _addMeal(mealType, newMeal);
                                }

                                Navigator.of(context).pop();

                                if (existingMeal == null) {
                                  // Show success message on the main page
                                  WidgetsBinding.instance.addPostFrameCallback((_) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text("✅ Added $foodName to $mealType"),
                                        backgroundColor: Colors.green,
                                        behavior: SnackBarBehavior.floating,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                      ),
                                    );
                                  });
                                }

                                // Navigate to summary page if redirectToSummary is true
                                if (redirectToSummary) {
                                  WidgetsBinding.instance.addPostFrameCallback((_) {
                                    _navigateToSummaryPage();
                                  });
                                }
                              },
                              child: Text(
                                existingMeal == null ? "Add Meal" : "Save Changes",
                                style: TextStyle(fontSize: 14),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}


//Meal log
class MealLog {
  DateTime date;
  String mealType;
  String foodName;
  double portion;
  int calories;
  double protein;
  double carbs;
  double fat;
  String? id; // Firestore document ID

  MealLog({
    required this.date,
    required this.mealType,
    required this.foodName,
    required this.portion,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
    this.id,
  });

  // Add a toMap method for Firebase
  Map<String, dynamic> toMap() {
    return {
      'date': Timestamp.fromDate(date),
      'mealType': mealType,
      'foodName': foodName,
      'portion': portion,
      'calories': calories,
      'protein': protein,
      'carbs': carbs,
      'fat': fat,
    };
  }
}

//Daily Summary Page
class DailySummaryPage extends StatefulWidget {
  final Map<String, List<MealLog>> mealLogs;
  final Future<void> Function(String mealType, {MealLog? existingMeal}) showEditDialog;
  final Future<void> Function(MealLog meal) onDeleteMeal;

  const DailySummaryPage({
    super.key,
    required this.mealLogs,
    required this.showEditDialog,
    required this.onDeleteMeal,
  });

  @override
  State<DailySummaryPage> createState() => _DailySummaryPageState();
}

class _DailySummaryPageState extends State<DailySummaryPage> {
  // Filter options
  String _selectedFilter = 'Today'; // Default filter
  DateTime? _selectedDate;

  // Filter options list
  final List<String> _filterOptions = [
    'Today',
    'Yesterday',
    'Last 7 Days',
    'This Month',
    'Custom Date',
    'All Time'
  ];

  // User data from profile
  int? _userAge;
  String? _userName;
  bool _isLoadingUserData = true;

  @override
  void initState() {
    super.initState();
    _fetchUserData();
  }

  Future<void> _fetchUserData() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        setState(() {
          _isLoadingUserData = false;
        });
        return;
      }

      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      if (userDoc.exists) {
        final userData = userDoc.data() as Map<String, dynamic>;

        setState(() {
          _userName = userData['UserName'] ?? 'User';

          // Parse age from string
          final ageString = userData['UserAge']?.toString() ?? '';
          _userAge = int.tryParse(ageString);

          _isLoadingUserData = false;
        });
      } else {
        setState(() {
          _isLoadingUserData = false;
        });
      }
    } catch (e) {
      print('Error fetching user data: $e');
      setState(() {
        _isLoadingUserData = false;
      });
    }
  }

  double _calculateAgeBasedCalorieGoal(int? age) {
    if (age == null) return 2000.0; // Default if age not set

    // Age-based calorie recommendations
    if (age <= 2) return 1000.0; // Toddlers
    if (age <= 8) return 1400.0; // Children
    if (age <= 13) return 2000.0; // Pre-teens
    if (age <= 18) return 2400.0; // Teenagers
    if (age <= 30) return 2200.0; // Young adults
    if (age <= 50) return 2000.0; // Middle-aged adults
    if (age <= 65) return 1800.0; // Older adults
    return 1600.0; // Elderly (65+)
  }

  String _getAgeGroupDescription(int? age) {
    if (age == null) return "adult";

    if (age <= 2) return "toddler";
    if (age <= 8) return "child";
    if (age <= 13) return "pre-teen";
    if (age <= 18) return "teenager";
    if (age <= 30) return "young adult";
    if (age <= 50) return "middle-aged adult";
    if (age <= 65) return "older adult";
    return "elderly";
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingUserData) {
      return Scaffold(
        backgroundColor: Color(0xFFF8FAFB),
        appBar: AppBar(
          title: const Text(
            "Nutrition Summary",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          backgroundColor: Color(0xFF2E96B2),
          foregroundColor: Colors.white,
          elevation: 0,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.only(
              bottomLeft: Radius.circular(16),
              bottomRight: Radius.circular(16),
            ),
          ),
        ),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF2E96B2)),
        ),
      );
    }

    final allMeals = widget.mealLogs.entries.expand((entry) => entry.value).toList();

    // Apply filter based on selection
    List<MealLog> filteredMeals = _applyFilter(allMeals);

    // Group filtered meals by date
    Map<String, List<MealLog>> mealsByDate = {};
    for (var meal in filteredMeals) {
      String dateStr = "${meal.date.year}-${meal.date.month}-${meal.date.day}";
      mealsByDate[dateStr] = mealsByDate[dateStr] ?? [];
      mealsByDate[dateStr]!.add(meal);
    }

    // Sort dates in descending order
    final sortedDates = mealsByDate.keys.toList()
      ..sort((a, b) => b.compareTo(a));

    return Scaffold(
      backgroundColor: Color(0xFFF8FAFB),
      appBar: AppBar(
        title: const Text(
          "Nutrition Summary",
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        backgroundColor: Color(0xFF2E96B2),
        foregroundColor: Colors.white,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.only(
            bottomLeft: Radius.circular(16),
            bottomRight: Radius.circular(16),
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.analytics_rounded, size: 35),
            onPressed: () {
              _navigateToAnalyticsPage(
                context,
                mealLogs: widget.mealLogs,
                filterType: _selectedFilter,
                selectedDate: _selectedDate,
              );
            },
            tooltip: "Nutrition Analytics",
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // Personalized Header
            if (_userName != null || _userAge != null)
              _buildPersonalizedHeader(),

            // Filter Section
            _buildFilterSection(),

            // Summary Content
            sortedDates.isEmpty
                ? _buildEmptyState()
                : _buildSummaryList(sortedDates, mealsByDate),
          ],
        ),
      ),
    );
  }

  Widget _buildPersonalizedHeader() {
    String ageInfo = "";
    if (_userAge != null) {
      final ageGroup = _getAgeGroupDescription(_userAge);
      ageInfo = " • ${_userAge} years old ($ageGroup)";
    }

    return Container(
      padding: const EdgeInsets.all(12),
      color: Colors.white,
      child: Row(
        children: [
          Icon(Icons.person_rounded, color: Color(0xFF2E96B2), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Personalized Analysis${_userName != null ? ' for $_userName' : ''}",
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[800],
                  ),
                ),
                if (ageInfo.isNotEmpty)
                  Text(
                    "Age-based recommendations$ageInfo",
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey[600],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _navigateToAnalyticsPage(BuildContext context, {
    required Map<String, List<MealLog>> mealLogs,
    required String filterType,
    DateTime? selectedDate,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => NutritionAnalyticsPage(
          mealLogs: mealLogs,
          filterType: filterType,
          selectedDate: selectedDate,
        ),
      ),
    );
  }

  Widget _buildFilterSection() {
    return Container(
      padding: const EdgeInsets.all(12),
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Filter by Date",
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[800],
                ),
              ),
              if (_selectedDate != null && _selectedFilter == 'Custom Date')
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Color(0xFF2E96B2).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.calendar_today,
                        size: 12,
                        color: Color(0xFF2E96B2),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _formatCustomDate(_selectedDate!),
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFF2E96B2),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),

          // Filter Chips
          SizedBox(
            height: 70,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _filterOptions.map((filter) {
                  bool isSelected = _selectedFilter == filter;
                  return Container(
                    margin: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: Text(
                        filter,
                        style: TextStyle(fontSize: 12),
                      ),
                      selected: isSelected,
                      onSelected: (selected) {
                        if (filter == 'Custom Date') {
                          _selectCustomDate();
                        } else {
                          setState(() {
                            _selectedFilter = filter;
                            _selectedDate = null;
                          });
                        }
                      },
                      backgroundColor: Colors.grey[100],
                      selectedColor: Color(0xFF2E96B2),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        color: isSelected ? Colors.white : Colors.grey[700],
                      ),
                      checkmarkColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(
                          color: isSelected ? Color(0xFF2E96B2) : Colors.grey[300]!,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Method to apply filters
  List<MealLog> _applyFilter(List<MealLog> allMeals) {
    final now = DateTime.now();

    switch (_selectedFilter) {
      case 'Today':
        return allMeals.where((meal) {
          return meal.date.year == now.year &&
              meal.date.month == now.month &&
              meal.date.day == now.day;
        }).toList();

      case 'Yesterday':
        final yesterday = now.subtract(Duration(days: 1));
        return allMeals.where((meal) {
          return meal.date.year == yesterday.year &&
              meal.date.month == yesterday.month &&
              meal.date.day == yesterday.day;
        }).toList();

      case 'Last 7 Days':
        final sevenDaysAgo = now.subtract(Duration(days: 7));
        return allMeals.where((meal) {
          return meal.date.isAfter(sevenDaysAgo) ||
              meal.date.isAtSameMomentAs(sevenDaysAgo);
        }).toList();

      case 'This Month':
        return allMeals.where((meal) {
          return meal.date.year == now.year &&
              meal.date.month == now.month;
        }).toList();

      case 'Custom Date':
        if (_selectedDate == null) {
          return [];
        }
        return allMeals.where((meal) {
          return meal.date.year == _selectedDate!.year &&
              meal.date.month == _selectedDate!.month &&
              meal.date.day == _selectedDate!.day;
        }).toList();

      case 'All Time':
      default:
        return allMeals;
    }
  }

  // Method to select custom date
  Future<void> _selectCustomDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            primaryColor: Color(0xFF2E96B2),
            colorScheme: ColorScheme.light(
              primary: Color(0xFF2E96B2),
              onPrimary: Colors.white,
            ),
            buttonTheme: ButtonThemeData(
              textTheme: ButtonTextTheme.primary,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _selectedDate = picked;
        _selectedFilter = 'Custom Date';
      });
    }
  }

  // Format custom date for display
  String _formatCustomDate(DateTime date) {
    return "${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}";
  }

  Widget _buildEmptyState() {
    String message = _getEmptyStateMessage();

    return Padding(
      padding: const EdgeInsets.only(top: 60.0),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                color: Color(0xFF2E96B2).withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.restaurant_menu_outlined,
                size: 50,
                color: Color(0xFF2E96B2).withOpacity(0.5),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              "No meals found",
              style: TextStyle(
                fontSize: 20,
                color: Colors.grey[700],
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32.0), // More horizontal padding
              child: Text(
                message,
                style: TextStyle(
                  color: Colors.grey[600],
                  fontSize: 14,
                  height: 1.4,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getEmptyStateMessage() {
    switch (_selectedFilter) {
      case 'Today':
        return "No meals logged for today. Add a meal to start tracking your nutrition!";
      case 'Yesterday':
        return "No meals logged for yesterday.";
      case 'Last 7 Days':
        return "No meals logged in the last 7 days.";
      case 'This Month':
        return "No meals logged this month.";
      case 'Custom Date':
        if (_selectedDate != null) {
          return "No meals logged on ${_formatCustomDate(_selectedDate!)}";
        }
        return "Please select a date to view meals.";
      case 'All Time':
        return "No meals logged yet. Add your first meal to see your nutrition summary!";
      default:
        return "No meals found for the selected filter.";
    }
  }

  Widget _buildSummaryList(List<String> sortedDates, Map<String, List<MealLog>> mealsByDate) {
    // Calculate nutrition totals for the selected period
    double totalCalories = 0;
    double totalProtein = 0;
    double totalCarbs = 0;
    double totalFat = 0;
    int totalMeals = 0;

    mealsByDate.values.forEach((meals) {
      for (var meal in meals) {
        totalCalories += meal.calories;
        totalProtein += meal.protein;
        totalCarbs += meal.carbs;
        totalFat += meal.fat;
        totalMeals++;
      }
    });

    // Calculate percentages for macronutrients
    double totalMacroCalories = (totalProtein * 4) + (totalCarbs * 4) + (totalFat * 9);
    double proteinPercentage = totalMacroCalories > 0 ? ((totalProtein * 4) / totalMacroCalories) * 100 : 0;
    double carbsPercentage = totalMacroCalories > 0 ? ((totalCarbs * 4) / totalMacroCalories) * 100 : 0;
    double fatPercentage = totalMacroCalories > 0 ? ((totalFat * 9) / totalMacroCalories) * 100 : 0;

    // Age-adjusted daily goals
    final double dailyCalorieGoal = _calculateAgeBasedCalorieGoal(_userAge);
    final double dailyProteinGoal = _userAge != null && _userAge! >= 65 ? 60.0 : 50.0; // Higher for elderly
    final double dailyCarbsGoal = 250.0;
    final double dailyFatGoal = 65.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Summary Statistics Card
        _buildSummaryStatsCard(mealsByDate, dailyCalorieGoal),
        const SizedBox(height: 12),

        // simple analytics section
        if (totalMeals > 0) ...[
          _buildSimpleAnalyticsCard(
            totalCalories: totalCalories,
            totalProtein: totalProtein,
            totalCarbs: totalCarbs,
            totalFat: totalFat,
            proteinPercentage: proteinPercentage,
            carbsPercentage: carbsPercentage,
            fatPercentage: fatPercentage,
            dailyCalorieGoal: dailyCalorieGoal,
            dailyProteinGoal: dailyProteinGoal,
            dailyCarbsGoal: dailyCarbsGoal,
            dailyFatGoal: dailyFatGoal,
          ),
          const SizedBox(height: 12),
        ],

        // Date-wise meal entries
        ...sortedDates.map((dateStr) {
          final meals = mealsByDate[dateStr]!;

          // Calculate totals for this date
          double dateTotalCalories = 0;
          double dateTotalProtein = 0;
          double dateTotalCarbs = 0;
          double dateTotalFat = 0;

          for (var meal in meals) {
            dateTotalCalories += meal.calories;
            dateTotalProtein += meal.protein;
            dateTotalCarbs += meal.carbs;
            dateTotalFat += meal.fat;
          }

          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _formatDate(dateStr),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF2E96B2),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildNutritionRow(
                    calories: dateTotalCalories.toInt(),
                    protein: dateTotalProtein,
                    carbs: dateTotalCarbs,
                    fat: dateTotalFat,
                  ),
                ],
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Column(
                    children: [
                      // Meal type sections
                      for (final mealType in ["Breakfast", "Lunch", "Dinner", "Snacks"])
                        if (meals.where((meal) => meal.mealType == mealType).isNotEmpty)
                          _buildMealTypeSection(mealType, meals.where((meal) => meal.mealType == mealType).toList()),
                    ],
                  ),
                ),
              ],
            ),
          );
        }).toList(),

        // Nutrition Legend Card
        const SizedBox(height: 12),
        _buildNutritionLegend(),
        const SizedBox(height: 16),
      ],
    );
  }

  // simple analytics card  - Designed for elderly users
  Widget _buildSimpleAnalyticsCard({
    required double totalCalories,
    required double totalProtein,
    required double totalCarbs,
    required double totalFat,
    required double proteinPercentage,
    required double carbsPercentage,
    required double fatPercentage,
    required double dailyCalorieGoal,
    required double dailyProteinGoal,
    required double dailyCarbsGoal,
    required double dailyFatGoal,
  }) {
    // Calculate the number of days in the selected filter
    int filterDays = _calculateFilterDays();

    // Calculate average daily values for multi-day filters
    double averageDailyCalories = totalCalories / filterDays;
    double averageDailyProtein = totalProtein / filterDays;
    double averageDailyCarbs = totalCarbs / filterDays;
    double averageDailyFat = totalFat / filterDays;

    // Determine which values to use for display
    bool useAverage = _shouldUseAverageValues();
    double displayCalories = useAverage ? averageDailyCalories : totalCalories;
    double displayProtein = useAverage ? averageDailyProtein : totalProtein;
    double displayCarbs = useAverage ? averageDailyCarbs : totalCarbs;
    double displayFat = useAverage ? averageDailyFat : totalFat;

    // Calculate goal percentages
    final calorieGoalPercentage = (displayCalories / dailyCalorieGoal) * 100;
    final proteinGoalPercentage = (displayProtein / dailyProteinGoal) * 100;
    final carbsGoalPercentage = (displayCarbs / dailyCarbsGoal) * 100;
    final fatGoalPercentage = (displayFat / dailyFatGoal) * 100;

    // Get age group for personalized messages
    final ageGroup = _getAgeGroupDescription(_userAge);

    // Get calorie status
    Color calorieStatusColor;
    String calorieStatusText = "";

    if (calorieGoalPercentage < 50) {
      calorieStatusColor = Colors.red;
      calorieStatusText = "Very Low Calories";
    } else if (calorieGoalPercentage > 150) {
      calorieStatusColor = Colors.red;
      calorieStatusText = "Very High Calories";
    } else if (calorieGoalPercentage > 120) {
      calorieStatusColor = Colors.orange;
      calorieStatusText = "Slightly High Calories";
    } else if (calorieGoalPercentage < 80) {
      calorieStatusColor = Colors.green;
      calorieStatusText = "Slightly Low Calories";
    } else {
      calorieStatusColor = Colors.green;
      calorieStatusText = "Good Calorie Balance";
    }

    // Get age-specific calorie advice
    final (title, message, recommendations) = _getAgeSpecificCalorieAdvice(
      calorieGoalPercentage,
      displayCalories,
      ageGroup,
      _userAge,
      useAverage,
      [], // Empty risks since we're removing the alert section
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with age info
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Color(0xFF2E96B2).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.insights_rounded, color: Color(0xFF2E96B2), size: 20), // Smaller icon
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _userAge != null && _userAge! >= 65
                          ? "Age-Healthy Nutrition Check"
                          : "Simple Nutrition Check",
                      style: TextStyle(
                        fontSize: 16, // Smaller font
                        fontWeight: FontWeight.bold,
                        color: Colors.grey[800],
                      ),
                    ),
                    if (_userAge != null)
                      Text(
                        useAverage
                            ? "Daily average: ${displayCalories.toInt()} / ${dailyCalorieGoal.toInt()} kcal"
                            : "Daily goal: ${dailyCalorieGoal.toInt()} kcal (age-adjusted)",
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey[600],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Calorie Summary
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _getCalorieColor(calorieGoalPercentage),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      useAverage ? "🔥 AVERAGE CALORIES" : "🔥 TODAY'S CALORIES",
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      "${displayCalories.toInt()} / ${dailyCalorieGoal.toInt()} kcal",
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: calorieGoalPercentage > 100 ? 1.0 : calorieGoalPercentage / 100,
                  backgroundColor: Colors.white.withOpacity(0.3),
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  minHeight: 8,
                ),
                const SizedBox(height: 8),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withOpacity(0.9),
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Macronutrient Summary
          Text(
            useAverage ? "Your Daily Average Food Balance:" : "Your Food Balance Today:",
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Colors.grey[700],
            ),
          ),
          const SizedBox(height: 8),

          // Simple macronutrient bars
          Column(
            children: [
              _buildSimpleMacroBar(
                label: "Protein 🥩",
                value: displayProtein,
                goal: dailyProteinGoal,
                percentage: proteinGoalPercentage,
                color: Colors.blue,
                suggestion: _getProteinSuggestion(proteinPercentage),
                useAverage: useAverage,
              ),
              const SizedBox(height: 8),
              _buildSimpleMacroBar(
                label: "Carbs 🍚",
                value: displayCarbs,
                goal: dailyCarbsGoal,
                percentage: carbsGoalPercentage,
                color: Colors.green,
                suggestion: _getCarbsSuggestion(carbsPercentage),
                useAverage: useAverage,
              ),
              const SizedBox(height: 8),
              _buildSimpleMacroBar(
                label: "Fat 🥑",
                value: displayFat,
                goal: dailyFatGoal,
                percentage: fatGoalPercentage,
                color: Colors.amber,
                suggestion: _getFatSuggestion(fatPercentage),
                useAverage: useAverage,
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Simple Tip
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey[50],
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.lightbulb_rounded,
                  color: Color(0xFF2E96B2),
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _userAge != null && _userAge! >= 65
                            ? "Age-Healthy Tip:"
                            : "Simple Tip:",
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey[800],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _getSimpleTip(proteinPercentage, carbsPercentage, fatPercentage),
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Helper method to get age-specific calorie advice
  (String, String, List<String>) _getAgeSpecificCalorieAdvice(
      double caloriePercentage,
      double displayCalories,
      String ageGroup,
      int? age,
      bool isAverage,
      List<String> risks,
      ) {
    String title = "";
    String message = "";
    List<String> recommendations = [];

    final calorieText = isAverage
        ? "daily average of ${displayCalories.toInt()} kcal"
        : "${displayCalories.toInt()} kcal";
    final percentageText = "(${caloriePercentage.toInt()}% of recommended)";

    if (age == null || age < 18) {
      // For children and teenagers
      if (caloriePercentage < 50) {
        title = "Growing Bodies Need Energy";
        message = "As a $ageGroup, your $calorieText is $percentageText. Adequate calories are crucial for growth and development.";
        recommendations = [
          "Include energy-dense snacks like nut butter on whole grain toast",
          "Add healthy fats like avocado to meals",
          "Drink milk or fortified plant-based alternatives",
          "Include protein-rich foods for muscle development"
        ];
      } else if (caloriePercentage > 150) {
        title = "Monitor Energy Intake";
        message = "Your $calorieText is $percentageText. While active growth requires energy, balance is important.";
        recommendations = [
          "Focus on nutrient-dense rather than empty-calorie foods",
          "Include plenty of fruits and vegetables",
          "Stay active with age-appropriate exercise",
          "Limit sugary drinks and snacks"
        ];
      } else if (caloriePercentage >= 80 && caloriePercentage <= 120) {
        title = "Excellent Nutrition for Growth";
        message = "Perfect! Your $calorieText supports healthy growth and development for a $ageGroup.";
        recommendations = [
          "Maintain this balanced approach",
          "Continue with regular physical activity",
          "Include calcium-rich foods for bone health",
          "Eat a variety of colorful fruits and vegetables"
        ];
      }
    } else if (age >= 65) {
      // For elderly users
      if (caloriePercentage < 50) {
        title = "Important: Maintain Adequate Nutrition";
        message = "Your $calorieText is $percentageText. As an older adult, maintaining nutrition is crucial for health and vitality.";
        recommendations = [
          "Add nutrient-dense but easy-to-digest foods like eggs and yogurt",
          "Consider smaller, more frequent meals",
          "Include protein at every meal to maintain muscle mass",
          "Stay hydrated - drink water throughout the day"
        ];
      } else if (caloriePercentage > 150) {
        title = "High Calorie Intake";
        message = "Your $calorieText is $percentageText. Balance your meals for better health.";
        recommendations = [
          "Focus on nutrient density over quantity",
          "Include fiber-rich foods for digestive health and fullness",
          "Choose lean proteins and healthy fats",
          "Stay active with gentle, regular exercise",
          "Consider smaller portion sizes"
        ];
      } else if (caloriePercentage >= 80 && caloriePercentage <= 120) {
        title = "Perfect for Healthy Aging";
        message = "Excellent! Your $calorieText is ideal for maintaining health as an older adult.";
        recommendations = [
          "Continue with this balanced approach",
          "Include antioxidant-rich foods like berries",
          "Prioritize calcium and vitamin D for bone health",
          "Stay socially active during meals"
        ];
      }
    } else {
      // For adults (18-64)
      if (caloriePercentage < 50) {
        title = "Low Calorie Intake";
        message = "Your $calorieText is $percentageText. Consider increasing your intake with nutrient-rich foods.";
        recommendations = [
          "Add healthy snacks between meals",
          "Include more protein and healthy fats",
          "Choose whole, unprocessed foods",
          "Stay consistent with meal timing"
        ];
      } else if (caloriePercentage > 150) {
        title = "High Calorie Intake";
        message = "Your $calorieText is $percentageText. Balance is key for maintaining a healthy weight.";
        recommendations = [
          "Choose nutrient-dense foods over empty calories",
          "Increase physical activity",
          "Monitor portion sizes",
          "Stay hydrated with water"
        ];
      } else if (caloriePercentage > 120) {
        title = "Slightly High Calorie Intake";
        message = "Your $calorieText is $percentageText. Consider lighter options for your next meal.";
        recommendations = [
          "Balance with healthy carbs like whole grains",
          "Include more fruits and vegetables",
          "Ensure adequate fiber intake",
          "Stay well-hydrated"
        ];
      } else if (caloriePercentage < 80) {
        title = "Slightly Low Calorie Intake";
        message = "You have room for a healthy snack or meal to meet your daily nutrition goals.";
        recommendations = [
          "Add a nutritious snack like nuts or yogurt",
          "Include more healthy fats",
          "Don't skip meals",
          "Listen to your hunger cues"
        ];
      } else if (caloriePercentage >= 80 && caloriePercentage <= 120) {
        title = "Excellent Calorie Balance";
        message = "Great job! Your $calorieText is well-balanced for your daily needs.";
        recommendations = [
          "Maintain this balanced approach",
          "Continue with regular physical activity",
          "Include a variety of colorful fruits and vegetables",
          "Stay consistent with your healthy habits"
        ];
      }
    }

    return (title, message, recommendations);
  }

  // calculate number of days in the selected filter
  int _calculateFilterDays() {
    final now = DateTime.now();

    switch (_selectedFilter) {
      case 'Today':
        return 1;
      case 'Yesterday':
        return 1;
      case 'Last 7 Days':
        return 7;
      case 'This Month':
      // Get number of days in current month
        final firstDayOfMonth = DateTime(now.year, now.month, 1);
        final lastDayOfMonth = DateTime(now.year, now.month + 1, 0);
        return lastDayOfMonth.day - firstDayOfMonth.day + 1;
      case 'Custom Date':
        if (_selectedDate != null) {
          return 1;
        }
        return 1;
      case 'All Time':
      default:
      // For "All Time", calculate based on meal dates
        final allMeals = widget.mealLogs.entries.expand((entry) => entry.value).toList();
        if (allMeals.isEmpty) return 1;

        // Get earliest and latest meal dates
        final dates = allMeals.map((meal) => meal.date).toList();
        dates.sort();
        final earliestDate = dates.first;
        final latestDate = dates.last;

        // Calculate days between earliest and latest meal
        final daysDifference = latestDate.difference(earliestDate).inDays + 1;
        return daysDifference > 0 ? daysDifference : 1;
    }
  }

// Helper method to determine if we should use average values
  bool _shouldUseAverageValues() {
    return _selectedFilter == 'Last 7 Days' ||
        _selectedFilter == 'This Month' ||
        _selectedFilter == 'All Time';
  }

  String _getCarbsSuggestion(double carbsPercentage) {
    if (_userAge != null && _userAge! >= 65) {
      return carbsPercentage < 45 ? "Add fiber-rich carbs" : "Good carb balance";
    }
    return carbsPercentage < 45 ? "Add more whole grains" : "Good carbs balance";
  }

  String _getFatSuggestion(double fatPercentage) {
    if (_userAge != null && _userAge! >= 65) {
      return fatPercentage < 20 ? "Add healthy fats for aging" : "Good fat balance";
    }
    return fatPercentage < 20 ? "Add healthy fats" : "Good fat balance";
  }


  Color _getCalorieColor(double percentage) {
    if (percentage < 50) return Colors.red;
    if (percentage > 150) return Colors.red;
    if (percentage > 120) return Colors.orange;
    if (percentage < 80) return Colors.green;
    return Colors.green;
  }

  Widget _buildSimpleMacroBar({
    required String label,
    required double value,
    required double goal,
    required double percentage,
    required Color color,
    required String suggestion,
    required bool useAverage,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Colors.grey[700],
              ),
            ),
            Text(
              "${value.toStringAsFixed(1)}g",
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Container(
          height: 6,
          decoration: BoxDecoration(
            color: Colors.grey[200],
            borderRadius: BorderRadius.circular(3),
          ),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: percentage > 100 ? 1.0 : percentage / 100,
            child: Container(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          suggestion,
          style: TextStyle(
            fontSize: 14,
            color: Colors.grey[600],
          ),
        ),
      ],
    );
  }

  // Helper methods for macronutrient suggestions
  String _getProteinSuggestion(double proteinPercentage) {
    double minProteinPct = 15.0;
    double maxProteinPct = 25.0;

    if (_userAge != null && _userAge! >= 65) {
      minProteinPct = 20.0;
      maxProteinPct = 30.0;
    }

    if (proteinPercentage < minProteinPct) {
      return "Add more protein for ${_userAge != null && _userAge! >= 65 ? 'muscle maintenance' : 'health'}";
    } else if (proteinPercentage > maxProteinPct) {
      return "Consider balancing with other macros";
    }
    return "Good protein balance";
  }

  String _getSimpleTip(double proteinPct, double carbsPct, double fatPct) {
    if (_userAge != null && _userAge! >= 65) {
      // Elderly-specific tips
      if (proteinPct < 20) return "Include easy-to-chew proteins like eggs and yogurt.";
      if (carbsPct < 45) return "Add fiber-rich foods for digestive health.";
      if (fatPct < 20) return "Include healthy fats like olive oil and avocado.";
      return "Keep eating balanced meals for healthy aging!";
    } else if (_userAge != null && _userAge! < 18) {
      // Child/teen-specific tips
      if (proteinPct < 15) return "Add protein for growth and development.";
      if (carbsPct < 45) return "Include whole grains for energy.";
      if (fatPct < 20) return "Add healthy fats for brain development.";
      return "Great balance for growing bodies!";
    } else {
      // Adult tips
      if (proteinPct < 15) return "Try adding some chicken, fish, or beans to your meals.";
      if (carbsPct < 45) return "Include more whole grains like brown rice or whole wheat bread.";
      if (fatPct < 20) return "Add healthy fats like avocado, nuts, or olive oil.";
      return "Keep eating a variety of foods for good health!";
    }
  }

  // Summary Statistics Card
  Widget _buildSummaryStatsCard(Map<String, List<MealLog>> mealsByDate, double dailyCalorieGoal) {
    int totalDays = mealsByDate.length;
    int totalMeals = mealsByDate.values.fold(0, (sum, meals) => sum + meals.length);

    double totalCalories = 0;
    double totalProtein = 0;
    double totalCarbs = 0;
    double totalFat = 0;

    mealsByDate.values.forEach((meals) {
      for (var meal in meals) {
        totalCalories += meal.calories;
        totalProtein += meal.protein;
        totalCarbs += meal.carbs;
        totalFat += meal.fat;
      }
    });

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Clean Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Viewing:",
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey[600],
                    ),
                  ),
                  Text(
                    _selectedFilter,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF2E96B2),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Color(0xFF2E96B2).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  "$totalDays ${totalDays == 1 ? 'day' : 'days'}",
                  style: TextStyle(
                    fontSize: 14,
                    color: Color(0xFF2E96B2),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // meals section
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 6.0),
                child: Text(
                  "MEALS",
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey[500],
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              // Single stat item for Total Meals only
              _buildSimpleStatItem(
                value: totalMeals.toString(),
                label: "Total Meals",
                icon: Icons.restaurant_menu_rounded,
                color: Color(0xFF2E96B2),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // calories section
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 6.0),
                child: Text(
                  "CALORIES",
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey[500],
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              // Single stat item for Total Calories only
              _buildSimpleStatItem(
                value: "${totalCalories.toInt()} kcal",
                label: _userAge != null
                    ? "Total Calories (${dailyCalorieGoal.toInt()} kcal goal)"
                    : "Total Calories",
                icon: Icons.local_fire_department_rounded,
                color: Colors.orange,
              ),
            ],
          ),

          const SizedBox(height: 20),
          Divider(color: Colors.grey.shade300),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildSimpleStatItem({
    required String value,
    required String label,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 24,
                color: color,
              ),
              const SizedBox(width: 6),
              Text(
                value,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey[600],
              fontWeight: FontWeight.w500,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildNutritionLegend() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white60,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                color: Color(0xFF2E96B2),
                size: 18,
              ),
              const SizedBox(width: 6),
              Text(
                "Nutrition Legend",
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF2E96B2),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _buildLegendItem("🔥", "Calories", "Energy from food (kcal)"),
              _buildLegendItem("🥩", "Protein", "Builds & repairs tissues (g)"),
              _buildLegendItem("🍚", "Carbs", "Main energy source (g)"),
              _buildLegendItem("🥑", "Fats", "Stored energy & vitamins (g)"),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(String emoji, String title, String description) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                emoji,
                style: const TextStyle(fontSize: 16),
              ),
              const SizedBox(width: 4),
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            description,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey[600],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMealTypeSection(String mealType, List<MealLog> meals) {
    Color getMealColor(String type) {
      switch (type.toLowerCase()) {
        case "breakfast":
          return const Color(0xFFFF6B6B);
        case "lunch":
          return const Color(0xFF4ECDC4);
        case "dinner":
          return const Color(0xFFFF6B9D);
        case "snacks":
          return const Color(0xFF5AC8FF);
        default:
          return const Color(0xFF2E96B2);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: getMealColor(mealType),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  _getMealTypeIcon(mealType),
                  color: Colors.white,
                  size: 14,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                mealType.toUpperCase(),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: getMealColor(mealType),
                ),
              ),
            ],
          ),
        ),
        ...meals.map((meal) => _buildMealItem(meal)),
        const SizedBox(height: 6),
      ],
    );
  }

  Widget _buildMealItem(MealLog meal) {
    String portionText = meal.portion == 0.5
        ? "Small"
        : meal.portion == 1.0
        ? "Medium"
        : "Large";

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        dense: true, // More compact
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        title: Text(
          meal.foodName,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Portion: $portionText",
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[600],
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 6),
            _buildNutritionRow(
              calories: meal.calories,
              protein: meal.protein,
              carbs: meal.carbs,
              fat: meal.fat,
              compact: true,
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.edit_rounded, color: Color(0xFF2E96B2), size: 18), // Smaller icon
              onPressed: () async {
                await widget.showEditDialog(meal.mealType, existingMeal: meal);
                setState(() {});
              },
            ),
            IconButton(
              icon: Icon(Icons.delete_rounded, color: Colors.red.shade400, size: 18), // Smaller icon
              onPressed: () {
                _showDeleteConfirmation(meal);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNutritionRow({
    required int calories,
    required double protein,
    required double carbs,
    required double fat,
    bool compact = false,
  }) {
    if (compact) {
      // Use Wrap instead of Row to allow items to wrap
      return Wrap(
        spacing: 6,
        runSpacing: 6,
        alignment: WrapAlignment.start,
        children: [
          // Calories
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "🔥",
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(width: 2),
                Text(
                  "$calories kcal",
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.red.shade700,
                  ),
                ),
              ],
            ),
          ),

          // Protein
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "🥩",
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(width: 2),
                Text(
                  "${protein.toStringAsFixed(1)}g",
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: Colors.blue.shade700,
                  ),
                ),
              ],
            ),
          ),

          // Carbs
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "🍚",
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(width: 2),
                Text(
                  "${carbs.toStringAsFixed(1)}g",
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: Colors.green.shade700,
                  ),
                ),
              ],
            ),
          ),

          // Fat
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "🥑",
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(width: 2),
                Text(
                  "${fat.toStringAsFixed(1)}g",
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: Colors.amber.shade700,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    } else {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Calories
          Row(
            children: [
              Text(
                "🔥",
                style: TextStyle(fontSize: 18),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  "$calories KCAL",
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.red.shade700,
                    letterSpacing: 0.3,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          SizedBox(
            height: 90,
            child: GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 3,
              crossAxisSpacing: 4,
              mainAxisSpacing: 4,
              childAspectRatio: 1.1,
              padding: EdgeInsets.zero,
              children: [
                // Protein
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: Colors.blue.shade100),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        "🥩",
                        style: TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "PROTEIN",
                        style: TextStyle(
                          fontSize: 8,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue.shade600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "${protein.toStringAsFixed(1)}g",
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue.shade800,
                        ),
                      ),
                    ],
                  ),
                ),

                // Carbs
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: Colors.green.shade100),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        "🍚",
                        style: TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "CARBS",
                        style: TextStyle(
                          fontSize: 8,
                          fontWeight: FontWeight.bold,
                          color: Colors.green.shade600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "${carbs.toStringAsFixed(1)}g",
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.green.shade800,
                        ),
                      ),
                    ],
                  ),
                ),

                // Fat
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: Colors.amber.shade100),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        "🥑",
                        style: TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "FAT",
                        style: TextStyle(
                          fontSize: 8,
                          fontWeight: FontWeight.bold,
                          color: Colors.amber.shade600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "${fat.toStringAsFixed(1)}g",
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.amber.shade800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }
  }

  IconData _getMealTypeIcon(String mealType) {
    switch (mealType.toLowerCase()) {
      case "breakfast":
        return Icons.breakfast_dining_rounded;
      case "lunch":
        return Icons.lunch_dining_rounded;
      case "dinner":
        return Icons.dinner_dining_rounded;
      case "snacks":
        return Icons.local_cafe_rounded;
      default:
        return Icons.restaurant_rounded;
    }
  }

  String _formatDate(String dateStr) {
    try {
      final parts = dateStr.split('-');
      if (parts.length == 3) {
        final year = int.parse(parts[0]);
        final month = int.parse(parts[1]);
        final day = int.parse(parts[2]);
        final date = DateTime(year, month, day);
        return "${_getWeekday(date.weekday)}, ${day.toString().padLeft(2, '0')}/${month.toString().padLeft(2, '0')}/$year";
      }
    } catch (e) {
      // If parsing fails, return the original string
    }
    return dateStr;
  }

  String _getWeekday(int weekday) {
    switch (weekday) {
      case 1:
        return 'Monday';
      case 2:
        return 'Tuesday';
      case 3:
        return 'Wednesday';
      case 4:
        return 'Thursday';
      case 5:
        return 'Friday';
      case 6:
        return 'Saturday';
      case 7:
        return 'Sunday';
      default:
        return '';
    }
  }

  void _showDeleteConfirmation(MealLog meal) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.delete_rounded, color: Colors.red, size: 20), // Smaller icon
            ),
            const SizedBox(width: 10),
            const Text(
              "Delete Meal",
              style: TextStyle(fontSize: 16),
            ),
          ],
        ),
        content: Text(
          "Are you sure you want to delete ${meal.foodName} from ${meal.mealType}?",
          style: TextStyle(color: Colors.grey[600], fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              "Cancel",
              style: TextStyle(color: Colors.grey[600], fontSize: 14),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () async {
              Navigator.pop(context);
              await widget.onDeleteMeal(meal);
              setState(() {});
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text("Deleted ${meal.foodName}"),
                  backgroundColor: Colors.green,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              );
            },
            child: const Text(
              "Delete",
              style: TextStyle(fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }
}

/// ADD CUSTOM FOOD PAGE
class AddCustomFoodPage extends StatefulWidget {
  final String mealType;
  final String? initialFoodName;
  final Function(
      String name,
      int calories,
      double protein,
      double carbs,
      double fat,
      double portion,
      ) onSave;

  const AddCustomFoodPage({
    super.key,
    required this.mealType,
    this.initialFoodName,
    required this.onSave,
  });

  @override
  State<AddCustomFoodPage> createState() => _AddCustomFoodPageState();
}

class _AddCustomFoodPageState extends State<AddCustomFoodPage> {
  final TextEditingController nameController = TextEditingController();
  final TextEditingController caloriesController = TextEditingController();
  final TextEditingController proteinController = TextEditingController();
  final TextEditingController carbsController = TextEditingController();
  final TextEditingController fatController = TextEditingController();

  String portionSize = "Medium";

  // Form key for validation
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    // Pre-fill food name if provided
    if (widget.initialFoodName != null) {
      nameController.text = widget.initialFoodName!;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(0xFFF8FAFB),
      appBar: AppBar(
        title: Text(
          "Add Custom Food",
          style: TextStyle(color: Colors.white, fontSize: 16),
        ),
        backgroundColor: Color(0xFF2E96B2),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: Form(
        key: _formKey,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ListView(
            children: [
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 12,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    // Food Name Field with validation
                    TextFormField(
                      controller: nameController,
                      decoration: InputDecoration(
                        labelText: "Food Name *",
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Color(0xFF2E96B2)),
                        ),
                        errorBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.red),
                        ),
                      ),
                      style: TextStyle(fontSize: 14),
                      validator: (value) {
                        if (value == null || value
                            .trim()
                            .isEmpty) {
                          return 'Please enter a food name';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),

                    // Calories Field with validation
                    TextFormField(
                      controller: caloriesController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: "Calories (kcal) *",
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Color(0xFF2E96B2)),
                        ),
                        errorBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.red),
                        ),
                      ),
                      style: TextStyle(fontSize: 14),
                      validator: (value) {
                        if (value == null || value
                            .trim()
                            .isEmpty) {
                          return 'Please enter calories';
                        }
                        final calories = int.tryParse(value);
                        if (calories == null) {
                          return 'Please enter a valid number';
                        }
                        if (calories <= 0) {
                          return 'Calories must be greater than 0';
                        }
                        if (calories > 5000) {
                          return 'Calories seem too high';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),

                    // Protein Field with validation
                    TextFormField(
                      controller: proteinController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: "Protein (g) *",
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Color(0xFF2E96B2)),
                        ),
                        errorBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.red),
                        ),
                      ),
                      style: TextStyle(fontSize: 14),
                      validator: (value) {
                        if (value == null || value
                            .trim()
                            .isEmpty) {
                          return 'Please enter protein amount';
                        }
                        final protein = double.tryParse(value);
                        if (protein == null) {
                          return 'Please enter a valid number';
                        }
                        if (protein < 0) {
                          return 'Protein cannot be negative';
                        }
                        if (protein > 200) {
                          return 'Protein seems too high';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),

                    // Carbs Field with validation
                    TextFormField(
                      controller: carbsController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: "Carbs (g) *",
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Color(0xFF2E96B2)),
                        ),
                        errorBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.red),
                        ),
                      ),
                      style: TextStyle(fontSize: 14),
                      validator: (value) {
                        if (value == null || value
                            .trim()
                            .isEmpty) {
                          return 'Please enter carbs amount';
                        }
                        final carbs = double.tryParse(value);
                        if (carbs == null) {
                          return 'Please enter a valid number';
                        }
                        if (carbs < 0) {
                          return 'Carbs cannot be negative';
                        }
                        if (carbs > 500) {
                          return 'Carbs seem too high';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),

                    // Fat Field with validation
                    TextFormField(
                      controller: fatController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: "Fat (g) *",
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Color(0xFF2E96B2)),
                        ),
                        errorBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.red),
                        ),
                      ),
                      style: TextStyle(fontSize: 14),
                      validator: (value) {
                        if (value == null || value
                            .trim()
                            .isEmpty) {
                          return 'Please enter fat amount';
                        }
                        final fat = double.tryParse(value);
                        if (fat == null) {
                          return 'Please enter a valid number';
                        }
                        if (fat < 0) {
                          return 'Fat cannot be negative';
                        }
                        if (fat > 200) {
                          return 'Fat seems too high';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Portion Size Dropdown
                    DropdownButtonFormField(
                      value: portionSize,
                      items: ["Small", "Medium", "Large"]
                          .map((p) =>
                          DropdownMenuItem(
                            value: p,
                            child: Text(
                              p,
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.grey[800],
                              ),
                            ),
                          ))
                          .toList(),
                      onChanged: (v) => setState(() => portionSize = v!),
                      decoration: InputDecoration(
                        labelText: "Portion Size",
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Color(0xFF2E96B2)),
                        ),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                      dropdownColor: Colors.white,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey[800],
                      ),
                      validator: (value) {
                        if (value == null || value
                            .toString()
                            .isEmpty) {
                          return 'Please select a portion size';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 20),

                    // Required fields note
                    Container(
                      padding: EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.blue.shade100),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline, color: Colors.blue,
                              size: 18),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              "Fields marked with * are required",
                              style: TextStyle(
                                color: Colors.blue.shade800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Save Button
                    Container(
                      width: double.infinity, // Make button full width
                      height: 50, // Increased height for better touch target
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Color(0xFF2E96B2),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () {
                          // Validate form
                          if (!_formKey.currentState!.validate()) {
                            return;
                          }

                          String name = nameController.text.trim();
                          int calories = int.tryParse(
                              caloriesController.text) ?? 0;
                          double protein = double.tryParse(
                              proteinController.text) ?? 0;
                          double carbs = double.tryParse(
                              carbsController.text) ?? 0;
                          double fat = double.tryParse(fatController.text) ?? 0;

                          double portion = portionSize == "Small"
                              ? 0.5
                              : portionSize == "Medium"
                              ? 1.0
                              : 1.5;

                          widget.onSave(name, calories, protein, carbs, fat,
                              portion);
                        },
                        child: const Text(
                          "Save Food",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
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
      ),
    );
  }
}