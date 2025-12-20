import 'dart:async';
import 'package:care_companion/NutritionTracking/NutritionTrackingAndMealLogging.dart';
import 'package:care_companion/services/language_provider.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'services/text_size_provider.dart';
import 'package:care_companion/services/app_localizations.dart';
import 'FamilyConnect/familyConnect.dart';
import 'FamilyConnect/NotificationsScreen.dart';
import 'FamilyConnect/firebase_messaging_service.dart';
import 'package:care_companion/NutritionTracking/HydrationTracker.dart';
import 'Medication/medicationHome.dart';
import '../ReminderModule/notificationEntry.dart';
import 'package:care_companion/ReminderModule/reminderHome.dart';
import 'AccountManagement/profile.dart';
import 'AccountManagement/StartPage.dart';
import 'AccountManagement/settings.dart';
import 'FamilyConnect/ManageConnections.dart';
import 'FamilyConnect/ElderlyMedicationDashboard.dart';



class HomePage extends StatefulWidget {
  final String? targetUserId;
  final String? targetUserName;
  final String? accessLevel;

  const HomePage({
    Key? key,
    this.targetUserId,
    this.targetUserName,
    this.accessLevel,
  }) : super(key: key);

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with SingleTickerProviderStateMixin {
  DateTime _selectedDate = DateTime.now();
  DateTime _today = DateTime.now();
  PageController _weekController = PageController(initialPage: 1000);
  late AnimationController _shakeController;
  late Animation<double> _shakeAnimation;
  late Animation<double> _scaleAnimation;

  String userName = "";
  int _selectedIndex = 0;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>(); // Added

  // Drawer data
  bool _isLoading = true;
  List<Map<String, dynamic>> _elderlyConnections = [];
  List<Map<String, dynamic>> _caregiverConnections = [];
  final Color primaryColor = const Color(0xFF2E96B2);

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
    fetchUserName();
    _fetchConnections(); // Added
    _ensureFCMTokenSaved(); // Ensure FCM token is saved after login
  }

  // Ensure FCM token is saved when user lands on home page
  // This is a backup - the auth state listener in FirebaseMessagingService should handle it automatically
  void _ensureFCMTokenSaved() async {
    try {
      // The token will be automatically saved via auth state listener
      // This is just a backup to ensure it happens immediately
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        // Token saving is handled by FirebaseMessagingService auth state listener
        // No action needed here - it's automatic
        print('✅ [HomePage] User logged in, FCM token will be saved automatically');
      }
    } catch (e) {
      print('Error in FCM token check: $e');
    }
  }

  @override
  void dispose() {
    _shakeController.dispose();
    super.dispose();
  }

  Future<void> fetchUserName() async {
    if (widget.targetUserName != null) {
      if (mounted) {
        setState(() {
          userName = widget.targetUserName!;
        });
      }
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final doc = await FirebaseFirestore.instance
        .collection("users")
        .doc(user.uid)
        .get();

    setState(() {
      userName = doc.data()?["userName"] ?? doc.data()?['UserName'] ?? "User"; // Updated to check both cases
    });
  }

  // Added fetch connections logic
  Future<void> _fetchConnections() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      // Fetch elderly connections
      final elderlySnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('elderlyConnections')
          .get();

      // Fetch caregiver connections
      final caregiverSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('caregiverConnections')
          .get();

      if (mounted) {
        setState(() {
          _elderlyConnections = elderlySnapshot.docs.map((doc) => doc.data()).toList();
          _caregiverConnections = caregiverSnapshot.docs.map((doc) => doc.data()).toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      print("Error fetching connections: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // Generate 7 days (Mon–Sun)
  List<DateTime> _generateWeek(DateTime reference) {
    final monday = reference.subtract(Duration(days: reference.weekday - 1));
    return List.generate(7, (i) => monday.add(Duration(days: i)));
  }

  // ---------------- MAIN BUILD ----------------
  @override
  Widget build(BuildContext context) {
    final pages = [
      _homeContent(),
      NutritionMealPage(),
      HydrationTrackerPage(),
      FamilyConnectScreen(),
    ];

    return Scaffold(
      key: _scaffoldKey, // Added key
      backgroundColor: Color(0xFFF8FAFB),
      drawer: _buildDrawer(), // Added drawer
      body: IndexedStack(index: _selectedIndex, children: pages),
      bottomNavigationBar: widget.targetUserId != null ? null : _modernBottomNav(),
    );
  }

  // ---------------- HOME CONTENT ----------------
  Widget _homeContent() {
    return SafeArea(
      child: SingleChildScrollView(
        physics: BouncingScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _modernHeader(),
              const SizedBox(height: 24),
              _welcomeCard(),
              const SizedBox(height: 24),
              _modernCalendar(),
              const SizedBox(height: 28),
              _medicationSchedule(),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------- RETURN NAVIGATION ----------------
  Future<void> _handleReturnToMainProfile() async {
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
              boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 10)],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(color: Color(0xFF2E96B2)),
                const SizedBox(height: 16),
                const Text(
                  "Returning...",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // Small delay to ensure UI updates and feels responsive/deliberate
    await Future.delayed(const Duration(milliseconds: 800));

    if (mounted) {
      Navigator.pop(context); // Pop the dialog
      Navigator.pop(context); // Pop the current dashboard page
    }
  }

  // ---------------- MODERN HEADER ----------------
  Widget _modernHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          flex: 0,
          child: GestureDetector(
            onTap: widget.targetUserId != null
                ? _handleReturnToMainProfile
                : () => _scaffoldKey.currentState?.openDrawer(),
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
                  widget.targetUserId != null ? Icons.arrow_back_rounded : Icons.person,
                  color: Colors.white,
                  size: 28,
                ),
              ),
            ),
          ),
        ),
        // Spacer
        const SizedBox(width: 12),
        // Greeting in the middle (flexible)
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
                    if (widget.targetUserId != null) ...[
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: widget.accessLevel == 'view' 
                              ? const Color(0xFFF59E0B) // Amber/Orange for View Only
                              : const Color(0xFF2E96B2), // Primary Blue for Manage
                          borderRadius: BorderRadius.circular(30), // Larger pill shape
                          boxShadow: [
                            BoxShadow(
                              color: (widget.accessLevel == 'view' ? const Color(0xFFF59E0B) : const Color(0xFF2E96B2)).withOpacity(0.4),
                              blurRadius: 6,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              widget.accessLevel == 'view' ? Icons.visibility_rounded : Icons.edit_rounded,
                              size: 20,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              widget.accessLevel == 'view'
                                  ? AppLocalizations.of(context)!.translate('access_view')
                                  : AppLocalizations.of(context)!.translate('access_manage'),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
            ],
          ),
        ),

        // Bell icon with SOS alert badge on the RIGHT
        _buildNotificationBell(),
      ],
    );
  }

  // ---------------- NOTIFICATION BELL WITH BADGE ----------------
  Widget _buildNotificationBell() {
    // Disable/Hide bell icon if we are viewing another user's dashboard
    if (widget.targetUserId != null) {
      return const SizedBox(width: 35, height: 35); // Placeholder to maintain spacing if needed, or just SizedBox.shrink()
    }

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

        return _buildBellIcon(activeSOSCount);
      },
    );
  }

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
                      MaterialPageRoute(builder: (_) => NotificationsScreen()),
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

  // ---------------- WELCOME CARD ----------------
  Widget _welcomeCard() {
    return Row(
      children: [
        // Medication Box
        Expanded(
          child: _buildDashboardBox(
            title: AppLocalizations.of(context)!.translate('medication_box_title'),
            icon: Icons.medication_rounded,
            gradientColors: [Color(0xFF2E96B2), Color(0xFF3AA8C6)],
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => MedicationHomePage(
                  targetUserId: widget.targetUserId,
                  targetUserName: widget.targetUserName,
                  accessLevel: widget.accessLevel ?? 'manage',
                )),
              );
            },
          ),
        ),
        const SizedBox(width: 16),
        // Reminders Box
        Expanded(
          child: _buildDashboardBox(
            title: AppLocalizations.of(context)!.translate('reminders_box_title'),
            icon: Icons.alarm_rounded,
            gradientColors: [Color(0xFF5E35B1), Color(0xFF7E57C2)], // Deep Purple theme
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const ReminderModulePage()),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildDashboardBox({
    required String title,
    required IconData icon,
    required List<Color> gradientColors,
    required VoidCallback onTap,
  }) {
    final textScale = Provider.of<TextSizeProvider>(context).textScaleFactor;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 150, // Fixed height for consistency
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: gradientColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: gradientColors.first.withOpacity(0.3),
              blurRadius: 12,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                color: Colors.white,
                size: 28 * textScale,
              ),
            ),
            Text(
              title,
              style: TextStyle(
                fontSize: 14 * textScale,
                fontWeight: FontWeight.bold,
                color: Colors.white,
                letterSpacing: 0.5,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  // ---------------- MODERN CALENDAR ----------------
  Widget _modernCalendar() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 8, bottom: 12),
          child: Text(
            AppLocalizations.of(context)!.translate('schedule'),
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1A1A1A),
            ),
          ),
        ),
        ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: 150,
            maxHeight: 180,
          ),
          child: PageView.builder(
            controller: _weekController,
            scrollDirection: Axis.horizontal,
            onPageChanged: (page) {
              setState(() {
                _selectedDate = _today.add(Duration(days: (page - 1000) * 7));
              });
            },
            itemBuilder: (context, pageIndex) {
              final referenceDate = _today.add(
                Duration(days: (pageIndex - 1000) * 7),
              );
              final weekDates = _generateWeek(referenceDate);

              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                padding: const EdgeInsets.fromLTRB(10, 16, 10, 0),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 15,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    // Week days header
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: List.generate(7, (i) {
                        final date = weekDates[i];
                        final isToday = DateUtils.isSameDay(date, _today);
                        final isSelected = DateUtils.isSameDay(
                          date,
                          _selectedDate,
                        );

                        return Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() => _selectedDate = date),
                            child: Column(
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    DateFormat("E", Provider.of<LanguageProvider>(context).currentLocale.toString()).format(date),
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: isSelected
                                          ? Color(0xFF2E96B2)
                                          : Colors.grey[600],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 300),
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: isToday || isSelected
                                        ? LinearGradient(
                                      colors: isToday
                                          ? [
                                        Color(0xFF2E96B2),
                                        Color(0xFF3AA8C6),
                                      ]
                                          : [
                                        Color(
                                          0xFF2E96B2,
                                        ).withOpacity(0.1),
                                        Color(
                                          0xFF3AA8C6,
                                        ).withOpacity(0.1),
                                      ],
                                    )
                                        : null,
                                    color: !isToday && !isSelected
                                        ? Colors.grey[50]
                                        : null,
                                    border: isSelected && !isToday
                                        ? Border.all(
                                      color: Color(0xFF2E96B2),
                                      width: 2,
                                    )
                                        : null,
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    date.day.toString(),
                                    style: TextStyle(
                                      color: isToday
                                          ? Colors.white
                                          : isSelected
                                          ? Color(0xFF2E96B2)
                                          : Colors.grey[700],
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 13),
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: Color(0xFF2E96B2).withOpacity(0.05),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            DateFormat("EEEE, MMMM d", Provider.of<LanguageProvider>(context).currentLocale.toString()).format(_selectedDate),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF2E96B2),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ---------------- MEDICATION SCHEDULE ----------------
  Widget _medicationSchedule() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 8, bottom: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  AppLocalizations.of(context)!.translate('todays_medications'),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                flex: 0,
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Color(0xFF2E96B2).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    "${AppLocalizations.of(context)!.translate('remaining')} 2",
                    style: TextStyle(
                      color: Color(0xFF2E96B2),
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // Vertical timeline
        _timelineSection(),
      ],
    );
  }

// ---------------- VERTICAL TIMELINE SECTION ----------------
  Widget _timelineSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _timelineGroup(
          time: "8:00 AM",
          meds: [
            _modernMedCard("Biomega", "1 pill", Icons.medication_liquid_rounded, Color(0xFF2E96B2)),
            _modernMedCard("Adrenaline", "0.5 ml", Icons.vaccines_rounded, Color(0xFF4ECDC4)),
          ],
        ),
        const SizedBox(height: 24),
        _timelineGroup(
          time: "9:00 PM",
          meds: [
            _modernMedCard("Vitamin D", "1 pill", Icons.energy_savings_leaf_rounded, Color(0xFFFFA726)),
          ],
        ),
      ],
    );
  }

  Widget _timelineGroup({
    required String time,
    required List<Widget> meds,
  }) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Timeline line and dot
          Column(
            children: [
              SizedBox(height: 10),
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [Color(0xFF2E96B2), Color(0xFF3AA8C6)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Color(0xFF2E96B2).withOpacity(0.3),
                      blurRadius: 4,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Container(
                  width: 2,
                  color: Color(0xFF2E96B2).withOpacity(0.3), // Solid color, no gradient fade
                ),
              ),
            ],
          ),
          const SizedBox(width: 16),

          // Time & Medicine Cards
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Color(0xFF2E96B2).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      time,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF2E96B2),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ...meds,
              ],
            ),
          ),
        ],
      ),
    );
  }

// Modern medication card (keep your existing one)
  Widget _modernMedCard(String title, String dosage, IconData icon, Color color) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Flexible(
            flex: 0,
            child: Container(
              padding: EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 2,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  dosage,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            flex: 0,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Color(0xFF10B981).withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                "Take",
                style: TextStyle(
                  color: Color(0xFF10B981),
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------- MODERN BOTTOM NAV ----------------
  Widget _modernBottomNav() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 20,
            offset: Offset(0, -5),
          ),
        ],
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _navItem(Icons.home_rounded, AppLocalizations.of(context)!.translate('nav_home'), 0),
              _navItem(Icons.restaurant_rounded, AppLocalizations.of(context)!.translate('nav_meal'), 1),
              _navItem(Icons.water_drop_rounded, AppLocalizations.of(context)!.translate('nav_hydration'), 2),
              _navItem(Icons.group_rounded, AppLocalizations.of(context)!.translate('nav_family'), 3),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem(IconData icon, String label, int index) {
    final isSelected = _selectedIndex == index;

    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedIndex = index),
        child: AnimatedContainer(
          duration: Duration(milliseconds: 300),
          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          decoration: BoxDecoration(
            color: isSelected
                ? Color(0xFF2E96B2).withOpacity(0.1)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: isSelected ? 32 : 28,
                color: isSelected ? Color(0xFF2E96B2) : Colors.grey[500],
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected ? Color(0xFF2E96B2) : Colors.grey[500],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------- DRAWER METHODS ----------------
  Widget _buildDrawer() {
    final textScale = Provider.of<TextSizeProvider>(context).textScaleFactor;

    return Drawer(
      backgroundColor: Colors.white,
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
                        userType.isNotEmpty ? userType.replaceFirst(userType[0], userType[0].toUpperCase()) : "User",
                        style: TextStyle(
                          fontSize: 12 * textScale,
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
                                      "Opening ${item}...",
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black),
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
                          final elderlyConnection = _elderlyConnections.firstWhere(
                                (elderly) {
                              final name = elderly['elderlyName'] ?? elderly['ElderlyName'] ?? elderly['name'] ?? elderly['Name'] ?? 'Unknown';
                              return name.toString().trim() == item.trim();
                            },
                            orElse: () => {},
                          );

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
                      onTapItem: (item) {
                        // Placeholder for caregiver navigation
                        print("Tapped caregiver: $item");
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
    required Function(String) onTapItem,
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
                  size: 24 * textScale,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 16 * textScale,
                        fontWeight: FontWeight.w600,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Section Items - Limited to show only a few items
          ...items.take(5).map((item) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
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
                    fontSize: 14 * textScale,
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
                  onTapItem(item);
                },
              ),
            ),
          )),

          // Show "more" indicator if there are more items
          if (items.length > 5)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                "+ ${items.length - 5} more...",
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
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(AppLocalizations.of(context)!.translate('logout')),
          content: Text(AppLocalizations.of(context)!.translate('logout_confirmation')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(AppLocalizations.of(context)!.translate('cancel')),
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
              child: Text(
                AppLocalizations.of(context)!.translate('logout'),
                style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }
}
