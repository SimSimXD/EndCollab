import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

class HydrationBadgePage extends StatefulWidget {
  const HydrationBadgePage({super.key});

  @override
  State<HydrationBadgePage> createState() => _HydrationBadgePageState();
}

class _HydrationBadgePageState extends State<HydrationBadgePage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Data storage
  List<Map<String, dynamic>> _permanentBadges = [];
  List<Map<String, dynamic>> _dailyChallenges = [];
  List<Map<String, dynamic>> _todaysEarnedBadges = [];

  // UI state
  bool _isLoading = true;
  int _dailyGoal = 2000;
  int _currentIntake = 0;
  String _todayStr = '';
  int _hydrationStreak = 0;
  int _maxStreak = 0;
  bool _goalMetToday = false; // Add this flag

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    if (!mounted) return;

    setState(() => _isLoading = true);

    try {
      final User? user = _auth.currentUser;
      if (user == null) return;

      final today = DateTime.now();
      _todayStr = DateFormat('yyyy-MM-dd').format(today);

      // First load user data including streak
      final userDoc = await _firestore.collection('users').doc(user.uid).get();
      if (userDoc.exists) {
        final data = userDoc.data()!;
        _dailyGoal = data['dailyWaterGoal'] as int? ?? 2000;
        _currentIntake = data['currentIntake'] as int? ?? 0;
        _hydrationStreak = data['currentStreak'] as int? ?? 0;
        _maxStreak = data['maxStreak'] as int? ?? 0;
        _goalMetToday = data['goalMetToday'] as bool? ?? false; // Load this flag

        // Check if we need to update streak (for new day)
        await _checkAndUpdateStreak(user.uid, data);
      }

      // Load today's earned badges
      final todayBadgesSnapshot = await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('dailyBadges')
          .doc(_todayStr)
          .collection('earnedBadges')
          .get();

      _todaysEarnedBadges = todayBadgesSnapshot.docs.map((doc) {
        final data = doc.data();
        return {
          'id': doc.id,
          'name': data['badgeName'],
          'icon': data['badgeIcon'],
          'color': data['badgeColor'],
          'description': data['description'],
          'unlockedAt': data['unlockedAt'],
          'type': 'daily',
        };
      }).toList();

      // Generate daily challenges with current data
      await _generateDailyChallenges();

      // Check for new badge unlocks
      await _checkForDailyBadgeUnlocks(user.uid);

      // Load permanent badges
      await _loadPermanentBadges(user.uid);

    } catch (e) {
      print('Error loading badges: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadPermanentBadges(String userId) async {
    try {
      final permanentBadges = [
        {
          'id': 'first_drop',
          'name': 'First Drop',
          'icon': '💧',
          'color': '#2E96B2',
          'description': 'Log your first water intake',
        },
        {
          'id': 'custom_pour',
          'name': 'Custom Pour',
          'icon': '⚙️',
          'color': '#95A5A6',
          'description': 'Use custom water amount',
        },
        {
          'id': 'goal_setter',
          'name': 'Goal Setter',
          'icon': '🏁',
          'color': '#1ABC9C',
          'description': 'Set goal to 2.5L or more',
        },
      ];

      final userPermanentBadgesSnapshot = await _firestore
          .collection('users')
          .doc(userId)
          .collection('permanentBadges')
          .get();

      final userPermanentBadgeIds = userPermanentBadgesSnapshot.docs
          .map((doc) => doc.id)
          .toSet();

      _permanentBadges = permanentBadges.map((badge) {
        final badgeId = badge['id'] as String;
        final isUnlocked = userPermanentBadgeIds.contains(badgeId);

        return {
          'id': badgeId,
          'name': badge['name'],
          'icon': badge['icon'],
          'color': badge['color'],
          'description': badge['description'],
          'unlocked': isUnlocked,
          'type': 'permanent',
        };
      }).toList();
    } catch (e) {
      print('Error loading permanent badges: $e');
    }
  }

  Future<void> _checkAndUpdateStreak(String userId, Map<String, dynamic> userData) async {
    try {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final todayStr = _dateToString(today);

      final lastGoalMet = userData['lastGoalMet'] as String?;
      final currentStreak = userData['currentStreak'] as int? ?? 0;
      final goalMetToday = userData['goalMetToday'] as bool? ?? false;

      // Check if we need to reset for new day
      final lastReset = userData['lastDailyReset'] as Timestamp?;
      bool shouldReset = false;

      if (lastReset == null) {
        shouldReset = true;
      } else {
        final lastResetDate = lastReset.toDate();
        final lastResetDay = DateTime(lastResetDate.year, lastResetDate.month, lastResetDate.day);
        shouldReset = !_isSameDay(today, lastResetDay);
      }

      if (shouldReset) {
        // Only reset daily intake if it's a new day
        // Don't update streak here - it should only be updated when goal is met/missed
        print("🔄 New day detected in badge page");

        // Note: We don't reset intake or streak here because the HydrationTrackerPage
        // already handles this. We just update our local state to match
        if (mounted) {
          // Refresh data to get current state
          await _loadData();
        }
      }

      // Important: Streak should only be reset when:
      // 1. It's a new day AND
      // 2. The user didn't meet their goal yesterday AND
      // 3. They had a streak going
      // But this logic should be consistent with HydrationTrackerPage

    } catch (e) {
      print('Error checking streak: $e');
    }
  }

  Future<void> _generateDailyChallenges() async {
    try {
      final dailyChallenges = [
        {
          'id': 'daily_goal',
          'name': 'Daily Goal',
          'icon': '🎯',
          'color': '#FF6B6B',
          'description': 'Reach your daily water goal',
        },
        {
          'id': 'half_goal',
          'name': 'Halfway There',
          'icon': '🥛',
          'color': '#4ECDC4',
          'description': 'Reach 50% of your daily goal',
        },
        {
          'id': 'glass_collector',
          'name': 'Glass Collector',
          'icon': '🥤',
          'color': '#FF9F43',
          'description': 'Drink 4 glasses of water today',
        },
        {
          'id': 'morning_starter',
          'name': 'Morning Starter',
          'icon': '🌅',
          'color': '#F1C40F',
          'description': 'Drink water before 12 PM',
        },
        {
          'id': 'consistency_streak',
          'name': 'Consistency',
          'icon': '🔥',
          'color': '#E74C3C',
          'description': 'Track hydration for 3 days in a row',
        },
      ];

      _dailyChallenges = dailyChallenges.map((challenge) {
        final challengeId = challenge['id'] as String;

        // Check if already unlocked today
        final isUnlocked = _todaysEarnedBadges.any((b) => b['id'] == challengeId);

        // Calculate progress for each challenge
        double progress = 0;
        double target = 1;
        final now = DateTime.now();

        if (challengeId == 'daily_goal') {
          progress = _currentIntake.toDouble();
          target = _dailyGoal.toDouble();
          print("DEBUG daily_goal: progress=$progress, target=$target, unlocked=$isUnlocked");
        }
        else if (challengeId == 'half_goal') {
          progress = _currentIntake.toDouble();
          target = (_dailyGoal * 0.5).toDouble();
        }
        else if (challengeId == 'glass_collector') {
          progress = (_currentIntake / 250).toDouble(); // glasses
          target = 4.0;
        }
        else if (challengeId == 'morning_starter') {
          progress = (now.hour < 12 && _currentIntake > 0) ? 1.0 : 0.0;
          target = 1.0;
        }
        else if (challengeId == 'consistency_streak') {
          // Use the actual streak from database
          progress = _hydrationStreak.toDouble();
          target = 3.0;
          print("DEBUG consistency_streak: progress=$progress, target=$target, unlocked=$isUnlocked");
        }

        return {
          'id': challengeId,
          'name': challenge['name'],
          'icon': challenge['icon'],
          'color': challenge['color'],
          'description': challenge['description'],
          'progress': progress,
          'target': target,
          'unlocked': isUnlocked,
          'type': 'daily',
        };
      }).toList();

    } catch (e) {
      print('Error generating daily challenges: $e');
      _dailyChallenges = _getDefaultDailyChallenges();
    }
  }

  List<Map<String, dynamic>> _getDefaultDailyChallenges() {
    final now = DateTime.now();

    return [
      {
        'id': 'daily_goal',
        'name': 'Daily Goal',
        'icon': '🎯',
        'color': '#FF6B6B',
        'description': 'Reach your daily water goal',
        'progress': _currentIntake.toDouble(),
        'target': _dailyGoal.toDouble(),
        'unlocked': _todaysEarnedBadges.any((b) => b['id'] == 'daily_goal'),
      },
      {
        'id': 'half_goal',
        'name': 'Halfway There',
        'icon': '🥛',
        'color': '#4ECDC4',
        'description': 'Reach 50% of your daily goal',
        'progress': _currentIntake.toDouble(),
        'target': (_dailyGoal * 0.5).toDouble(),
        'unlocked': _todaysEarnedBadges.any((b) => b['id'] == 'half_goal'),
      },
      {
        'id': 'glass_collector',
        'name': 'Glass Collector',
        'icon': '🥤',
        'color': '#FF9F43',
        'description': 'Drink 4 glasses of water today',
        'progress': (_currentIntake / 250).toDouble(),
        'target': 4.0,
        'unlocked': _todaysEarnedBadges.any((b) => b['id'] == 'glass_collector'),
      },
      {
        'id': 'morning_starter',
        'name': 'Morning Starter',
        'icon': '🌅',
        'color': '#F1C40F',
        'description': 'Drink water before 12 PM',
        'progress': (now.hour < 12 && _currentIntake > 0) ? 1.0 : 0.0,
        'target': 1.0,
        'unlocked': _todaysEarnedBadges.any((b) => b['id'] == 'morning_starter'),
      },
      {
        'id': 'consistency_streak',
        'name': 'Consistency',
        'icon': '🔥',
        'color': '#E74C3C',
        'description': 'Track hydration for 3 days in a row',
        'progress': _hydrationStreak.toDouble(),
        'target': 3.0,
        'unlocked': _todaysEarnedBadges.any((b) => b['id'] == 'consistency_streak'),
      },
    ];
  }

  Future<void> _checkForDailyBadgeUnlocks(String userId) async {
    try {
      print("Checking daily badge unlocks...");
      print("Current intake: $_currentIntake ml");
      print("Daily goal: $_dailyGoal ml");
      print("Hydration streak: $_hydrationStreak days");
      print("Goal met today: $_goalMetToday");
      print("Progress: ${(_currentIntake / _dailyGoal * 100).toStringAsFixed(1)}%");

      // Create a copy to avoid modification during iteration
      final challengesToCheck = List<Map<String, dynamic>>.from(_dailyChallenges);

      for (var challenge in challengesToCheck) {
        final challengeId = challenge['id'] as String;
        final isAlreadyUnlocked = challenge['unlocked'] as bool;

        if (isAlreadyUnlocked) {
          print("$challengeId: Already unlocked, skipping...");
          continue;
        }

        bool shouldUnlock = false;
        final progress = challenge['progress'] as double;
        final target = challenge['target'] as double;

        print("$challengeId: progress=$progress, target=$target");

        if (challengeId == 'daily_goal') {
          if (progress >= target && target > 0) {
            shouldUnlock = true;
            print("✅ Daily goal badge should unlock! $progress >= $target");
          } else {
            print("❌ Daily goal not reached: $progress < $target");
          }
        }
        else if (challengeId == 'half_goal') {
          shouldUnlock = progress >= target && target > 0;
        }
        else if (challengeId == 'glass_collector') {
          shouldUnlock = progress >= target && target > 0;
        }
        else if (challengeId == 'morning_starter') {
          final now = DateTime.now();
          shouldUnlock = (now.hour < 12 && _currentIntake > 0) && progress >= target;
        }
        else if (challengeId == 'consistency_streak') {
          // Streak should be 3 or more to unlock
          shouldUnlock = _hydrationStreak >= 3;
          print("consistency_streak: streak=$_hydrationStreak, shouldUnlock=$shouldUnlock");
        }

        if (shouldUnlock) {
          print("🎉 Unlocking badge: $challengeId");

          // Create challenge details
          final challengeDetails = {
            'badgeId': challengeId,
            'badgeName': challenge['name'],
            'badgeIcon': challenge['icon'],
            'badgeColor': challenge['color'],
            'description': challenge['description'],
          };

          // Save the daily badge
          await _firestore
              .collection('users')
              .doc(userId)
              .collection('dailyBadges')
              .doc(_todayStr)
              .collection('earnedBadges')
              .doc(challengeId)
              .set({
            ...challengeDetails,
            'unlockedAt': FieldValue.serverTimestamp(),
          });

          // Update today's earned badges list
          _todaysEarnedBadges.add({
            'id': challengeId,
            'name': challengeDetails['badgeName'],
            'icon': challengeDetails['badgeIcon'],
            'color': challengeDetails['badgeColor'],
            'description': challengeDetails['description'],
            'type': 'daily',
          });

          // Update the challenge in the list
          final index = _dailyChallenges.indexWhere((c) => c['id'] == challengeId);
          if (index != -1) {
            _dailyChallenges[index]['unlocked'] = true;
          }

          // Show notification
          _showBadgeUnlockedNotification(
            challengeDetails['badgeName'] as String,
            challengeDetails['badgeIcon'] as String,
            isDaily: true,
          );
        }
      }

      // Force UI update
      if (mounted) {
        setState(() {});
      }

    } catch (e) {
      print('Error checking daily badge unlocks: $e');
    }
  }

  void _showBadgeUnlockedNotification(String badgeName, String badgeIcon, {bool isDaily = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Text(badgeIcon, style: TextStyle(fontSize: 24)),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isDaily ? "Daily Badge Earned!" : "Badge Unlocked!",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    badgeName,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        backgroundColor: isDaily ? Colors.orange : Colors.green,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        duration: Duration(seconds: 3),
      ),
    );
  }

  Color _parseColor(String colorString) {
    try {
      final hexCode = colorString.replaceAll('#', '');
      final hexInt = int.parse(hexCode, radix: 16);
      return Color(hexInt).withOpacity(1.0);
    } catch (e) {
      return Color(0xFF2E96B2);
    }
  }

  Widget _buildPermanentBadgeItem(Map<String, dynamic> badge) {
    final color = _parseColor(badge['color'] as String);
    final isUnlocked = badge['unlocked'] as bool;

    return Container(
      margin: EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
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
          // Badge Icon
          Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              color: isUnlocked ? color : Colors.grey.shade300,
              shape: BoxShape.circle,
              boxShadow: isUnlocked ? [
                BoxShadow(
                  color: color.withOpacity(0.3),
                  blurRadius: 8,
                  offset: Offset(0, 4),
                ),
              ] : null,
            ),
            child: Center(
              child: Text(
                badge['icon'] as String,
                style: TextStyle(fontSize: 32),
              ),
            ),
          ),
          SizedBox(width: 16),

          // Badge Info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        badge['name'] as String,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: isUnlocked ? Colors.grey[800] : Colors.grey.shade400,
                        ),
                      ),
                    ),
                    if (isUnlocked)
                      Icon(
                        Icons.verified_rounded,
                        color: Colors.green,
                        size: 20,
                      ),
                  ],
                ),
                SizedBox(height: 6),
                Text(
                  badge['description'] as String,
                  style: TextStyle(
                    fontSize: 14,
                    color: isUnlocked ? Colors.grey[600] : Colors.grey.shade400,
                  ),
                ),
                SizedBox(height: 8),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: isUnlocked ? Colors.green.withOpacity(0.1) : Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isUnlocked ? Icons.check_circle_rounded : Icons.lock_rounded,
                        color: isUnlocked ? Colors.green : Colors.grey.shade500,
                        size: 14,
                      ),
                      SizedBox(width: 6),
                      Text(
                        isUnlocked ? "UNLOCKED" : "LOCKED",
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isUnlocked ? Colors.green : Colors.grey.shade500,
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

  Widget _buildDailyChallengeItem(Map<String, dynamic> challenge) {
    final color = _parseColor(challenge['color'] as String);
    final isUnlocked = challenge['unlocked'] as bool;
    final progress = challenge['progress'] as double;
    final target = challenge['target'] as double;
    final percentage = (progress / target).clamp(0.0, 1.0);

    return Container(
      margin: EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              // Badge Icon
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: isUnlocked ? color : Colors.grey.shade300,
                  shape: BoxShape.circle,
                  boxShadow: isUnlocked ? [
                    BoxShadow(
                      color: color.withOpacity(0.3),
                      blurRadius: 8,
                      offset: Offset(0, 4),
                    ),
                  ] : null,
                ),
                child: Center(
                  child: Text(
                    challenge['icon'] as String,
                    style: TextStyle(fontSize: 28),
                  ),
                ),
              ),
              SizedBox(width: 16),

              // Challenge Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            challenge['name'] as String,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.grey[800],
                            ),
                          ),
                        ),
                        if (isUnlocked)
                          Icon(
                            Icons.check_circle_rounded,
                            color: Colors.green,
                            size: 20,
                          ),
                      ],
                    ),
                    SizedBox(height: 4),
                    Text(
                      challenge['description'] as String,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey[600],
                      ),
                    ),
                    SizedBox(height: 8),

                    // Progress Bar
                    LinearProgressIndicator(
                      value: percentage,
                      backgroundColor: Colors.grey.shade200,
                      color: isUnlocked ? Colors.green : color,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(3),
                    ),
                    SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          challenge['id'] == 'glass_collector'
                              ? "${progress.toInt()} glasses"
                              : challenge['id'] == 'consistency_streak'
                              ? "$_hydrationStreak days"
                              : "${progress.toInt()}ml",
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          isUnlocked ? "COMPLETED" : "${(percentage * 100).toInt()}%",
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: isUnlocked ? Colors.green : color,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Helper methods for date handling
  String _dateToString(DateTime date) {
    return "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";
  }

  DateTime _stringToDate(String dateStr) {
    final parts = dateStr.split('-');
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  @override
  Widget build(BuildContext context) {
    final today = DateFormat('EEEE, MMMM d').format(DateTime.now());
    final earnedToday = _todaysEarnedBadges.length;
    final totalPermanent = _permanentBadges.where((b) => b['unlocked'] as bool).length;
    final totalDaily = _dailyChallenges.length;

    return Scaffold(
      backgroundColor: Color(0xFFF8F9FA),
      body: Column(
        children: [
          // Header
          Container(
            decoration: BoxDecoration(
              color: Color(0xFF2E96B2),
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(30),
                bottomRight: Radius.circular(30),
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
                child: Column(
                  children: [
                    // Back Button and Title
                    Row(
                      children: [
                        IconButton(
                          icon: Icon(
                            Icons.arrow_back_ios_new,
                            color: Colors.white,
                            size: 24,
                          ),
                          onPressed: () {
                            Navigator.pop(context);
                          },
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            "Achievements",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),

                        // Refresh Button with loading state
                        _isLoading
                            ? Padding(
                          padding: const EdgeInsets.all(8.0),
                          child: SizedBox(
                            width: 26,
                            height: 26,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          ),
                        )
                            : IconButton(
                          icon: Icon(
                            Icons.refresh_rounded,
                            color: Colors.white,
                            size: 26,
                          ),
                          onPressed: _loadData,
                        ),
                      ],
                    ),
                    SizedBox(height: 20),

                    // Today's Date
                    Text(
                      today,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.9),
                        fontSize: 16,
                      ),
                    ),
                    SizedBox(height: 8),

                    // Debug Info (you can remove this after testing)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        "Current: $_currentIntake ml | Goal: $_dailyGoal ml | Streak: $_hydrationStreak days",
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.8),
                          fontSize: 13,
                        ),
                      ),
                    ),

                    // Stats
                    Container(
                      padding: EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          Column(
                            children: [
                              Text(
                                "$earnedToday/$totalDaily",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                "Today",
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.9),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                          Container(
                            height: 30,
                            width: 1,
                            color: Colors.white.withOpacity(0.3),
                          ),
                          Column(
                            children: [
                              Text(
                                "$totalPermanent/${_permanentBadges.length}",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                "Permanent",
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.9),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                          Container(
                            height: 30,
                            width: 1,
                            color: Colors.white.withOpacity(0.3),
                          ),
                          Column(
                            children: [
                              Text(
                                "$_hydrationStreak",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                "Day Streak",
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.9),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Content
          Expanded(
            child: _isLoading
                ? Center(
              child: CircularProgressIndicator(
                color: Color(0xFF2E96B2),
              ),
            )
                : RefreshIndicator(
              color: Color(0xFF2E96B2),
              onRefresh: _loadData,
              child: ListView(
                padding: EdgeInsets.only(top: 20, bottom: 20),
                children: [
                  // Daily Challenges Section
                  if (_dailyChallenges.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                      child: Row(
                        children: [
                          Icon(
                            Icons.today_rounded,
                            color: Color(0xFF2E96B2),
                            size: 20,
                          ),
                          SizedBox(width: 8),
                          Text(
                            "Today's Challenges",
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.grey[800],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      "Resets at midnight - Complete to earn badges!",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade500,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                    SizedBox(height: 10),
                    ..._dailyChallenges.map((challenge) => _buildDailyChallengeItem(challenge)),
                    SizedBox(height: 30),
                  ],

                  // Permanent Badges Section
                  if (_permanentBadges.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                      child: Row(
                        children: [
                          Icon(
                            Icons.verified_rounded,
                            color: Color(0xFF2E96B2),
                            size: 20,
                          ),
                          SizedBox(width: 8),
                          Text(
                            "Your Permanent Badges",
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.grey[800],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      "These badges stay with you forever!",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade500,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                    SizedBox(height: 10),
                    ..._permanentBadges.map((badge) => _buildPermanentBadgeItem(badge)),
                    SizedBox(height: 30),
                  ],

                  // Empty State
                  if (_permanentBadges.isEmpty && _dailyChallenges.isEmpty)
                    Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.emoji_events_outlined,
                            size: 80,
                            color: Colors.grey.shade300,
                          ),
                          SizedBox(height: 20),
                          Text(
                            "No Achievements Yet",
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          SizedBox(height: 10),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 40),
                            child: Text(
                              "Drink water and complete daily challenges to earn badges!",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 16,
                                color: Colors.grey.shade500,
                              ),
                            ),
                          ),
                          SizedBox(height: 30),
                          ElevatedButton(
                            onPressed: () {
                              Navigator.pop(context);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Color(0xFF2E96B2),
                              padding: EdgeInsets.symmetric(horizontal: 30, vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                            child: Text(
                              "Go Back to Tracker",
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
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
        ],
      ),
    );
  }
}