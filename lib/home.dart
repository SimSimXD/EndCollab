
import 'dart:async';
import 'dart:io';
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
import 'package:care_companion/ReminderModule/reminderModel.dart';
import 'package:care_companion/ReminderModule/reminderRepository.dart';
import 'AccountManagement/profile.dart';
import 'AccountManagement/StartPage.dart';
import 'AccountManagement/settings.dart';
import 'FamilyConnect/ManageConnections.dart';
import 'FamilyConnect/ElderlyMedicationDashboard.dart';
import 'FamilyConnect/CaregiverMedicationDashboard.dart';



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
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _elderlySub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _caregiverSub;
  final Color primaryColor = const Color(0xFF2E96B2);

  // Reminders Data
  final ReminderRepository _reminderRepo = ReminderRepository();
  List<Reminder> _allReminders = [];
  StreamSubscription<List<Reminder>>? _reminderSubscription;
  bool _loadingReminders = true;

   // Log Data
   List<AdherenceLog> _dailyLogs = [];
   StreamSubscription<List<AdherenceLog>>? _adherenceSubscription;
   bool _loadingLogs = true;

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
    _listenToConnections(); // live updates
    _fetchReminders();
    _setupReminderListener();
    _setupAdherenceListener(); // Real-time adherence log updates
    _ensureFCMTokenSaved(); // Ensure FCM token is saved after login
  }

  void _setupAdherenceListener() {
    // Cancel existing subscription if any
    _adherenceSubscription?.cancel();
    
    final start = DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day);
    final end = start.add(Duration(days: 1)).subtract(Duration(milliseconds: 1));

    _adherenceSubscription = _reminderRepo.getAdherenceLogsStream(
      startDate: start,
      endDate: end,
      userId: widget.targetUserId,
    ).listen((logs) {
      if (mounted) {
        setState(() {
          _dailyLogs = logs;
          _loadingLogs = false;
        });
      }
    }, onError: (e) {
      print("Error in adherence logs stream: $e");
      if (mounted) setState(() => _loadingLogs = false);
    });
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
    _elderlySub?.cancel();
    _caregiverSub?.cancel();
    _reminderSubscription?.cancel();
    _adherenceSubscription?.cancel();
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

    if (mounted) {
      setState(() {
        userName = doc.data()?["userName"] ?? doc.data()?['UserName'] ?? "User";
      });
    }
  }

  // Live connection updates for drawer
  void _listenToConnections() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() {
        _elderlyConnections = [];
        _caregiverConnections = [];
        _isLoading = false;
      });
      return;
    }

    final uid = user.uid;

    _elderlySub?.cancel();
    _caregiverSub?.cancel();

    setState(() {
      _isLoading = true;
    });

    _elderlySub = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('elderlyConnections')
        .snapshots()
        .listen((snapshot) {
      if (!mounted) return;
      setState(() {
        _elderlyConnections = snapshot.docs.map((doc) => doc.data()).toList();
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
        .doc(uid)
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

  void _setupReminderListener() {
    _reminderSubscription = _reminderRepo.getRemindersStream(
      activeOnly: true,
      userId: widget.targetUserId,
    ).listen((reminders) async {
      // Hydrate with Medication Images
      final effectiveUserId = widget.targetUserId ?? FirebaseAuth.instance.currentUser?.uid;
      if (effectiveUserId != null) {
        try {
          // Fetch all medications to map images
          final medsSnapshot = await FirebaseFirestore.instance
              .collection('users')
              .doc(effectiveUserId)
              .collection('medications')
              .get();

          final Map<String, String> medImages = {};
          final Map<String, String> medNamesToImages = {};

          for (var doc in medsSnapshot.docs) {
            final data = doc.data();
            final path = data['imagePath']?.toString();
            if (path != null && path.isNotEmpty) {
              medImages[doc.id] = path;
              if (data['name'] != null) {
                medNamesToImages[data['name'].toString().toLowerCase()] = path;
              }
            }
          }

          for (var r in reminders) {
            if (r.medicationId != null && medImages.containsKey(r.medicationId)) {
              r.imagePath = medImages[r.medicationId];
            } else if ((r.imagePath == null || r.imagePath!.isEmpty)) {
              final lowerName = r.name.toLowerCase();
              if (medNamesToImages.containsKey(lowerName)) {
                r.imagePath = medNamesToImages[lowerName];
              }
            }
          }
        } catch (e) {
          print("Error hydrating images in stream: $e");
        }
      }

      if (mounted) {
        setState(() {
          _allReminders = reminders;
          _loadingReminders = false;
        });
      }
    });
  }

  Future<void> _fetchReminders() async {
    try {
      final reminders = await _reminderRepo.getReminders(
        activeOnly: true,
        userId: widget.targetUserId,
      );

      // Hydrate with Medication Images
      final effectiveUserId = widget.targetUserId ?? FirebaseAuth.instance.currentUser?.uid;
      if (effectiveUserId != null) {
        try {
          // Fetch all medications to map images
          final medsSnapshot = await FirebaseFirestore.instance
              .collection('users')
              .doc(effectiveUserId)
              .collection('medications')
              .get();

          final Map<String, String> medImages = {};
          final Map<String, String> medNamesToImages = {}; // Map names to images as fallback

          for (var doc in medsSnapshot.docs) {
            final data = doc.data();
            final path = data['imagePath']?.toString();
            if (path != null && path.isNotEmpty) {
              medImages[doc.id] = path;
              if (data['name'] != null) {
                medNamesToImages[data['name'].toString().toLowerCase()] = path;
              }
            }
          }

          // Update reminders with found images
          for (var r in reminders) {
            // 1. Try to match by Medication ID
            if (r.medicationId != null && medImages.containsKey(r.medicationId)) {
              r.imagePath = medImages[r.medicationId];
            }
            // 2. Fallback: Match by Name if image is still missing
            else if ((r.imagePath == null || r.imagePath!.isEmpty)) {
              final lowerName = r.name.toLowerCase();
              if (medNamesToImages.containsKey(lowerName)) {
                r.imagePath = medNamesToImages[lowerName];
              }
            }
          }
        } catch (e) {
          print("Error hydrating images: $e");
        }
      }

      if (mounted) {
        setState(() {
          _allReminders = reminders;
          _loadingReminders = false;
        });
      }
    } catch (e) {
      print("Error fetching reminders: $e");
      if (mounted) setState(() => _loadingReminders = false);
    }
  }

  DateTime _parseTimeString(String timeStr) {
    try {
      // Remove extra spaces and normalize spaces between time and AM/PM
      timeStr = timeStr.trim().replaceAll(RegExp(r'\s+'), ' ');
      return DateFormat.jm().parse(timeStr);
    } catch (e) {
      // Fallback for potential parsing errors
      print("Error parsing time '$timeStr': $e");
      return DateTime(1970, 1, 1, 0, 0);
    }
  }

  // Get ordered schedule for the selected date
  Map<String, List<Reminder>> _getDailySchedule() {
    // 1. Filter active
    final activeOnDate = _allReminders.where((r) {
      // Date Range Check
      final start = DateTime(r.startDate.year, r.startDate.month, r.startDate.day);
      final check = DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day);

      if (check.isBefore(start)) return false;
      if (r.endDate != null) {
        final end = DateTime(r.endDate!.year, r.endDate!.month, r.endDate!.day);
        if (check.isAfter(end)) return false;
      }

      // Frequency Check
      switch (r.frequency) {
        case 'Daily':
          return true;
        case 'Weekly':
          return check.weekday == start.weekday;
        case 'Monthly':
          return check.day == start.day;
        case 'Specific Days':
          if (r.specificDays == null || r.specificDays!.isEmpty) return false;
          final dayIndex = _selectedDate.weekday % 7; // 0=Sun, ..., 6=Sat
          return r.specificDays!.contains(dayIndex);
        default:
          return true; // Default to daily for others
      }
    }).toList();

    // 2. Expand to Time-Reminder pairs
    List<Map<String, dynamic>> flatList = [];
    for (var r in activeOnDate) {
      for (var time in r.times) {
        flatList.add({
          'time': time,
          'reminder': r,
          'parsedTime': _parseTimeString(time),
        });
      }
    }

    // 3. Sort by Time
    flatList.sort((a, b) => (a['parsedTime'] as DateTime).compareTo(b['parsedTime'] as DateTime));

    // 4. Group by Time String
    Map<String, List<Reminder>> grouped = {};
    for (var item in flatList) {
      final t = item['time'] as String;
      final r = item['reminder'] as Reminder;
      if (!grouped.containsKey(t)) {
        grouped[t] = [];
      }
      grouped[t]!.add(r);
    }
    return grouped;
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
      NutritionMealPage(userName: userName),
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
                  AppLocalizations.of(context)!.translate('returning'),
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
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: (widget.accessLevel == 'view'
                            ? const Color(0xFFF59E0B)
                            : const Color(0xFF2E96B2)).withOpacity(0.15),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        widget.accessLevel == 'view'
                            ? AppLocalizations.of(context)!.translate('access_view')
                            : AppLocalizations.of(context)!.translate('access_manage'),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: widget.accessLevel == 'view'
                              ? const Color(0xFFD97706) // Darker amber for better contrast on light bg
                              : const Color(0xFF2E96B2),
                          letterSpacing: 0.3,
                        ),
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
                MaterialPageRoute(builder: (context) => ReminderModulePage(
                  targetUserId: widget.targetUserId,
                  targetUserName: widget.targetUserName,
                  accessLevel: widget.accessLevel ?? 'manage',
                )),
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

  // ---------------- MODERN CALENDAR (Elderly Friendly) ----------------
  Widget _modernCalendar() {
    final bool isTodaySelected = DateUtils.isSameDay(_selectedDate, DateTime.now());

    return Column(
      children: [
        // Header with "Schedule" and "Back to Today" button
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                AppLocalizations.of(context)!.translate('schedule'),
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1A1A1A),
                ),
              ),
              if (!isTodaySelected)
                GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedDate = DateTime.now();
                      _weekController.animateToPage(
                        1000,
                        duration: Duration(milliseconds: 300),
                        curve: Curves.easeInOut,
                      );
                    });
                  },
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: Color(0xFF2E96B2).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Color(0xFF2E96B2),
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.undo_rounded, size: 18, color: Color(0xFF2E96B2)),
                        SizedBox(width: 6),
                        Text(
                          AppLocalizations.of(context)!.translate('today'), // Localized "Today"
                          style: TextStyle(
                            color: Color(0xFF2E96B2),
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Accessible Calendar PageView with Swipe Indicators
        Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: 160,
                maxHeight: 190,
              ),
              child: PageView.builder(
                controller: _weekController,
                scrollDirection: Axis.horizontal,
                onPageChanged: (page) {
                  setState(() {
                    _selectedDate = _today.add(Duration(days: (page - 1000) * 7));
                  });
                  _setupAdherenceListener();
                },
                itemBuilder: (context, pageIndex) {
                  final referenceDate = _today.add(
                    Duration(days: (pageIndex - 1000) * 7),
                  );
                  final weekDates = _generateWeek(referenceDate);

                  return Container(
                    margin: const EdgeInsets.symmetric(horizontal: 10),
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
                                onTap: () {
                                  setState(() => _selectedDate = date);
                                    _setupAdherenceListener();
                                },
                                child: Column(
                                  children: [
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Builder(
                                          builder: (context) {
                                            String dayStr = DateFormat("E", Provider.of<LanguageProvider>(context).currentLocale.toString()).format(date);
                                            if (Provider.of<LanguageProvider>(context).currentLocale.toString().startsWith('zh')) {
                                              dayStr = dayStr.replaceAll('周', '').replaceAll('星期', '').replaceAll('禮拜', '');
                                            }
                                            return Text(
                                              dayStr,
                                              style: TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w600,
                                                color: isSelected
                                                    ? Color(0xFF2E96B2)
                                                    : Colors.grey[600],
                                              ),
                                            );
                                          }
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    AnimatedContainer(
                                      duration: const Duration(milliseconds: 300),
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: isSelected
                                            ? LinearGradient(
                                          colors: [Color(0xFF2E96B2), Color(0xFF3AA8C6)],
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                        )
                                            : null,
                                        color: isSelected
                                            ? null
                                            : (isToday ? Colors.white : Colors.grey[50]),
                                        border: isToday && !isSelected
                                            ? Border.all(color: Color(0xFF2E96B2), width: 2)
                                            : null,
                                        boxShadow: isSelected
                                            ? [
                                          BoxShadow(
                                            color: Color(0xFF2E96B2).withOpacity(0.4),
                                            blurRadius: 8,
                                            offset: const Offset(0, 4),
                                          ),
                                        ]
                                            : null,
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        date.day.toString(),
                                        style: TextStyle(
                                          color: isSelected
                                              ? Colors.white
                                              : (isToday
                                              ? Color(0xFF2E96B2)
                                              : Colors.grey[700]),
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
            // Left Arrow
            Positioned(
              left: -20,
              child: IconButton(
                icon: Icon(Icons.chevron_left_rounded, color: Color(0xFF2E96B2), size: 30),
                onPressed: () {
                  _weekController.previousPage(
                    duration: Duration(milliseconds: 400),
                    curve: Curves.easeInOut,
                  );
                },
              ),
            ),
            // Right Arrow
            Positioned(
              right: -20,
              child: IconButton(
                icon: Icon(Icons.chevron_right_rounded, color: Color(0xFF2E96B2), size: 30),
                onPressed: () {
                  _weekController.nextPage(
                    duration: Duration(milliseconds: 400),
                    curve: Curves.easeInOut,
                  );
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // Swipe Instruction
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.swipe, size: 14, color: Colors.grey[400]),
            const SizedBox(width: 6),
            Text(
              AppLocalizations.of(context)!.translate('swipe_to_change_week'),
              style: TextStyle(
                color: Colors.grey[400],
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ---------------- MEDICATION SCHEDULE ----------------
  Widget _medicationSchedule() {
    final schedule = _getDailySchedule();

    // Calculate remaining (simple logic: time > now)
    int remaining = 0;
    bool isTodayWithRemaining = false;

    if (DateUtils.isSameDay(_selectedDate, DateTime.now())) {
      schedule.forEach((timeStr, reminders) {
        final t = _parseTimeString(timeStr);
        final scheduleTime = DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day, t.hour, t.minute);
        
        // Only count medications that haven't been marked as Taken or Skipped
        final notTakenCount = reminders.where((r) {
          final hasLog = _dailyLogs.any((l) => 
            l.reminderId == r.id && 
            l.scheduledTime.hour == scheduleTime.hour &&
            l.scheduledTime.minute == scheduleTime.minute &&
            (l.status.toLowerCase() == 'taken' || l.status.toLowerCase() == 'skipped')
          );
          return !hasLog;
        }).length;
        
        remaining += notTakenCount;
      });
      if(remaining > 0) isTodayWithRemaining = true;
    }

    // Dynamic Title
    String scheduleTitle;
    if (DateUtils.isSameDay(_selectedDate, DateTime.now())) {
      scheduleTitle = AppLocalizations.of(context)!.translate('todays_medications');
    } else {
      scheduleTitle = DateFormat('MMM d, EEEE', Provider.of<LanguageProvider>(context).currentLocale.toString()).format(_selectedDate);
    }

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
                  scheduleTitle,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (isTodayWithRemaining)
                Flexible(
                  flex: 0,
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Color(0xFF2E96B2).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      "${AppLocalizations.of(context)!.translate('remaining')} $remaining",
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
        _timelineSection(schedule),
      ],
    );
  }

  // ---------------- VERTICAL TIMELINE SECTION ----------------
  Widget _timelineSection(Map<String, List<Reminder>> schedule) {
    if (_loadingReminders || _loadingLogs) {
      return Center(child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: CircularProgressIndicator(color: Color(0xFF2E96B2)),
      ));
    }

    if (schedule.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Column(
            children: [
              Icon(Icons.event_available_rounded, size: 48, color: Colors.grey[300]),
              SizedBox(height: 16),
              Text(
                AppLocalizations.of(context)!.translate('no_medications_scheduled'),
                style: TextStyle(color: Colors.grey[500], fontSize: 16),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: schedule.entries.map((entry) {
        final isPast = _isTimeInPast(entry.key);
        final parsedTime = _parseTimeString(entry.key);
        final dateBase = DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day);
        final exactTime = DateTime(dateBase.year, dateBase.month, dateBase.day, parsedTime.hour, parsedTime.minute);

        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: _timelineGroup(
            time: entry.key,
            isPast: isPast,
            meds: entry.value.map((r) {
              // Localize type
              String typeKey = r.type.toLowerCase();
              String localizedType = AppLocalizations.of(context)!.translate(typeKey);
              if (localizedType.startsWith('Key not found')) localizedType = r.type;

              // Localize dosage unit if present in the string (e.g. "500 mg", "2 tablets")
              String displayDosage = r.dosage;
              try {
                // Attempt to split number and text
                final match = RegExp(r'^(\d+(?:\.\d+)?)\s*(.*)$').firstMatch(r.dosage.trim());
                if (match != null && match.groupCount >= 2) {
                  String amount = match.group(1)!;
                  String rawUnit = match.group(2)!.trim();

                  if (rawUnit.isNotEmpty) {
                    String unitKey = rawUnit.toLowerCase();
                    String singularKey = unitKey;

                    // Normalize to singular (basic heuristic)
                    if (unitKey.endsWith('(s)')) {
                      singularKey = unitKey.replaceAll('(s)', '');
                    } else if (unitKey.endsWith('s') && !unitKey.endsWith('ss')) {
                      singularKey = unitKey.substring(0, unitKey.length - 1);
                    }

                    String? finalLocalizedUnit;

                    // Priority 1: Canonical "unit_" + singular key (e.g. "unit_tablet")
                    // This is the most reliable as it matches the AppLocalizations structure
                    String candidate1Key = 'unit_$singularKey';
                    String candidate1Val = AppLocalizations.of(context)!.translate(candidate1Key);
                    if (candidate1Val != candidate1Key) {
                      finalLocalizedUnit = candidate1Val;
                    }

                    // Priority 2: Direct singular key (e.g. "tablet")
                    if (finalLocalizedUnit == null) {
                      String candidate2Val = AppLocalizations.of(context)!.translate(singularKey);
                      // Exception: in some languages word might be same as key, but usually 'en' maps it.
                      // If mapping returns same as key, it fails this check.
                      // But we added 'tablet': 'tablet' for MS, so it maps to same.
                      // However, Priority 1 'unit_tablet' -> 'tablet' matches. 'tablet' != 'unit_tablet'.
                      // So Priority 1 should catch 'tablet' case for MS.
                      if (candidate2Val != singularKey) {
                        finalLocalizedUnit = candidate2Val;
                      }
                    }

                    // Priority 3: Original key (e.g. "tablets")
                    if (finalLocalizedUnit == null) {
                      String candidate3Val = AppLocalizations.of(context)!.translate(unitKey);
                      if (candidate3Val != unitKey) {
                        finalLocalizedUnit = candidate3Val;
                      }
                    }

                    displayDosage = "$amount ${finalLocalizedUnit ?? singularKey}"; // Use localized or fallback to singular
                  }
                }
              } catch (e) {
                // Parsing failed, keep original string
              }

              // Find Adherence Log Status
              // We compare reminderId and a lenient time check (within a minute is usually safe, or matching hours/minutes)
              // Since we constructed exactTime from the schedule, we look for a log with matching scheduledTime.
              // Note: Firestore Timestamp might have slightly different precision or seconds, usually 00 seconds for schedule.

              String? status;
              try {
                final log = _dailyLogs.firstWhere((l) =>
                l.reminderId == r.id &&
                    l.scheduledTime.year == exactTime.year &&
                    l.scheduledTime.month == exactTime.month &&
                    l.scheduledTime.day == exactTime.day &&
                    l.scheduledTime.hour == exactTime.hour &&
                    l.scheduledTime.minute == exactTime.minute
                );
                status = log.status;
              } catch (e) {
                // No log found
                status = null;
              }

              return _modernMedCard(
                r.name,
                displayDosage,
                Icons.medication_rounded,
                _getColorForType(r.type),
                isPast,
                imagePath: r.imagePath,
                status: status ?? (isPast ? 'Missed' : null),
              );
            }).toList(),
          ),
        );
      }).toList(),
    );
  }

  // Helper to check if time string is in the past for the selected day
  bool _isTimeInPast(String timeStr) {
    // If not today, logic is simple
    final now = DateTime.now();
    if (_selectedDate.isBefore(DateTime(now.year, now.month, now.day))) return true; // Past day
    if (_selectedDate.isAfter(DateTime(now.year, now.month, now.day))) return false; // Future day

    // If today, check clock time
    final t = _parseTimeString(timeStr);
    final scheduleTime = DateTime(now.year, now.month, now.day, t.hour, t.minute);
    return scheduleTime.isBefore(now);
  }

  Color _getColorForType(String type) {
    switch (type.toLowerCase()) {
      case 'pill': return Color(0xFF2E96B2);
      case 'liquid': return Color(0xFF4ECDC4);
      case 'injection': return Color(0xFFFFA726);
      default: return Color(0xFF5E35B1);
    }
  }

  Widget _timelineGroup({
    required String time,
    required List<Widget> meds,
    bool isPast = false,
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
                  color: isPast ? Colors.grey[400] : null, // Grey if past
                  gradient: isPast ? null : LinearGradient(
                    colors: [Color(0xFF2E96B2), Color(0xFF3AA8C6)],
                  ),
                  boxShadow: isPast ? [] : [ // No shadow if past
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
                  color: (isPast ? Colors.grey[300] : Color(0xFF2E96B2).withOpacity(0.3)), // Grey if past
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
                    color: (isPast ? Colors.grey[200] : Color(0xFF2E96B2).withOpacity(0.1)),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      time,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: (isPast ? Colors.grey[600] : Color(0xFF2E96B2)), // Grey text if past
                        // decoration: isPast ? TextDecoration.lineThrough : null, // Removed strikethrough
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

// Modern medication card
  Widget _modernMedCard(String title, String dosage, IconData icon, Color color, bool isPast, {String? imagePath, String? status}) {
    // If past, override color to grey
    final displayColor = isPast ? Colors.grey : color;
    final textColor = isPast ? Colors.grey[600] : Color(0xFF1A1A1A);
    final bgColor = isPast ? Colors.grey[50] : Colors.white;

    return Opacity(
      opacity: isPast ? 0.7 : 1.0, // Fade out entire card if past
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(16),
          boxShadow: isPast ? [] : [ // Remove shadow if past to look "flat"
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
          ],
          border: isPast ? Border.all(color: Colors.grey[300]!) : null, // Add border for definition
        ),
        child: Row(
          children: [
            Flexible(
              flex: 0,
              child: Container(
                width: 60,
                height: 60,
                clipBehavior: Clip.antiAlias,
                padding: (imagePath != null && imagePath.isNotEmpty) ? EdgeInsets.zero : EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: displayColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: (imagePath != null && imagePath.isNotEmpty)
                    ? (imagePath.startsWith('http')
                    ? Image.network(imagePath, fit: BoxFit.cover)
                    : Image.file(File(imagePath), fit: BoxFit.cover, errorBuilder: (c, o, s) => Icon(icon, color: displayColor, size: 30)))
                    : Icon(icon, color: displayColor, size: 30),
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
                      color: textColor,
                      // decoration: isPast ? TextDecoration.lineThrough : null, // Removed strikethrough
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
            // Status Badge
            if (status != null && status.isNotEmpty) ...[
              Container(
                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: (status.toLowerCase() == 'taken' ? Colors.green :
                  (status.toLowerCase() == 'missed' ? Colors.red : Colors.orange)).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: (status.toLowerCase() == 'taken' ? Colors.green :
                    (status.toLowerCase() == 'missed' ? Colors.red : Colors.orange)).withOpacity(0.5),
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      status.toLowerCase() == 'taken' ? Icons.check_circle_rounded :
                      (status.toLowerCase() == 'missed' ? Icons.cancel_rounded : Icons.info_outline_rounded),
                      size: 14,
                      color: (status.toLowerCase() == 'taken' ? Colors.green :
                      (status.toLowerCase() == 'missed' ? Colors.red : Colors.orange)),
                    ),
                    SizedBox(width: 4),
                    Text(
                      status.toLowerCase() == 'taken' ? AppLocalizations.of(context)!.translate('taken') :
                      (status.toLowerCase() == 'missed' ? AppLocalizations.of(context)!.translate('missed') :
                      (status.toLowerCase() == 'skipped' ? AppLocalizations.of(context)!.translate('skipped') : status)),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: (status.toLowerCase() == 'taken' ? Colors.green :
                        (status.toLowerCase() == 'missed' ? Colors.red : Colors.orange)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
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
                          for (var caregiver in _caregiverConnections) {
                            final name = caregiver['caregiverName'] ?? caregiver['CaregiverName'] ?? caregiver['name'] ?? caregiver['Name'] ?? 'Unknown';
                            if (name.toString().trim() == item.trim()) {
                              foundConnection = caregiver;
                              break;
                            }
                          }
                          
                          final caregiverConnection = foundConnection ?? <String, dynamic>{};

                          if (caregiverConnection.isNotEmpty) {
                            // Robust ID check - prioritize caregiverUserId (stored in document) over document ID
                            final id = caregiverConnection['caregiverUserId'] ?? // Explicitly stored in document
                                caregiverConnection['id'] ?? // Document ID (caregiver's user ID)
                                caregiverConnection['caregiverId'] ??
                                caregiverConnection['uid'] ??
                                '';

                            // Close loading dialog
                            if (context.mounted) Navigator.of(context, rootNavigator: true).pop();

                            if (id.toString().isNotEmpty) {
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
}
