import 'package:care_companion/NutritionTracking/SetDailyWaterGoal.dart';
import 'package:care_companion/NutritionTracking/HydrationBadge.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:care_companion/services/app_localizations.dart';
import '../ReminderModule/hydrationReminderService.dart';

class HydrationTrackerPage extends StatefulWidget {
  const HydrationTrackerPage({super.key});

  @override
  State<HydrationTrackerPage> createState() => _HydrationTrackerPageState();
}

class _HydrationTrackerPageState extends State<HydrationTrackerPage> with WidgetsBindingObserver {
  int dailyGoal = 2000; // ml
  int currentIntake = 0;
  final int glassSize = 250; // standard glass size in ml
  bool _showCelebration = false;
  bool _hasUsedCustomAmount = false;
  int _hydrationStreak = 0;
  bool _goalMetToday = false;

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final HydrationReminderService _hydrationService = HydrationReminderService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadHydrationData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // App came back to foreground, check if day changed
      print("App resumed - checking for day change");
      _checkForDayChange();
    }
  }

  // Load hydration data from Firebase
  Future<void> _loadHydrationData() async {
    try {
      final User? user = _auth.currentUser;
      if (user == null) {
        print("No user logged in");
        return;
      }

      // Get user's daily goal and current intake from users collection
      final userDoc = await _firestore.collection('users').doc(user.uid).get();
      if (userDoc.exists) {
        final data = userDoc.data()!;
        if (mounted) {
          setState(() {
            dailyGoal = data['dailyWaterGoal'] as int? ?? 2000;
            currentIntake = data['currentIntake'] as int? ?? 0;
            _hydrationStreak = data['currentStreak'] as int? ?? 0;
            _goalMetToday = data['goalMetToday'] as bool? ?? false;
          });
        }
      }

      // Check if we need to reset for new day
      await _checkAndResetForNewDay(user.uid);

      // Check if user has used custom amount before
      final customUsageDoc = await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('userStats')
          .doc('customUsage')
          .get();

      if (customUsageDoc.exists) {
        if (mounted) {
          setState(() {
            _hasUsedCustomAmount =
                customUsageDoc.data()!['usedCustom'] as bool? ?? false;
          });
        }
      }

      // Also load from hydrationLogs for backward compatibility
      final now = DateTime.now();
      final todayStr = DateFormat('yyyy-MM-dd').format(now);

      final hydrationDoc = await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('hydrationLogs')
          .doc(todayStr)
          .get();

      if (hydrationDoc.exists) {
        final data = hydrationDoc.data()!;
        final logDateStr = data['date'] as String? ?? todayStr;

        // Parse the log date
        DateTime logDate;
        try {
          logDate = DateFormat('yyyy-MM-dd').parse(logDateStr);
        } catch (e) {
          logDate = now;
        }

        // Check if the log is for today
        final today = DateTime(now.year, now.month, now.day);
        final loggedDay = DateTime(logDate.year, logDate.month, logDate.day);

        if (loggedDay.isAtSameMomentAs(today)) {
          // Log is for today
          final logIntake = data['intake'] as int? ?? 0;
          if (logIntake != currentIntake) {
            // Update current intake if different
            if (mounted) {
              setState(() {
                currentIntake = logIntake;
              });
            }
            // Save to users collection
            await _saveToUsersCollection(user.uid);
          }
        }
      }

      await _hydrationService.updateReminder(currentIntake, dailyGoal);
    } catch (e) {
      print('Error loading hydration data: $e');
    }
  }

  // Check and reset for new day
  Future<void> _checkAndResetForNewDay(String userId) async {
    try {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      final userDoc = await _firestore.collection('users').doc(userId).get();
      if (!userDoc.exists) return;

      final data = userDoc.data()!;
      final lastReset = data['lastDailyReset'] as Timestamp?;

      bool shouldReset = false;

      if (lastReset == null) {
        shouldReset = true;
      } else {
        final lastResetDate = lastReset.toDate();
        final lastResetDay = DateTime(
            lastResetDate.year, lastResetDate.month, lastResetDate.day);
        shouldReset = !_isSameDay(today, lastResetDay);
      }

      if (shouldReset) {
        // Check if user met goal yesterday
        final yesterday = now.subtract(Duration(days: 1));
        final yesterdayStr = DateFormat('yyyy-MM-dd').format(yesterday);

        final lastGoalMet = data['lastGoalMet'] as String?;
        final goalMetToday = data['goalMetToday'] as bool? ?? false;
        final currentStreak = data['currentStreak'] as int? ?? 0;

        print("🔍 Streak check:");
        print("  - yesterdayStr: $yesterdayStr");
        print("  - lastGoalMet: $lastGoalMet");
        print("  - goalMetToday: $goalMetToday");
        print("  - currentStreak: $currentStreak");

        // If user didn't meet goal yesterday, reset streak to 0
        if (lastGoalMet != yesterdayStr && !goalMetToday && currentStreak > 0) {
          await _firestore.collection('users').doc(userId).update({
            'currentStreak': 0,
            'lastGoalMet': null,
          });

          if (mounted) {
            setState(() {
              _hydrationStreak = 0;
            });
          }
          print("🔄 Streak reset to 0 - goal not met yesterday");
        } else if (lastGoalMet == yesterdayStr) {
          print("✅ Streak maintained - goal met yesterday");
        } else if (goalMetToday) {
          print("✅ Streak maintained - goal met today");
        }

        // Reset daily intake regardless
        await _firestore.collection('users').doc(userId).update({
          'currentIntake': 0,
          'goalMetToday': false,
          'lastDailyReset': FieldValue.serverTimestamp(),
        });

        // Also reset in hydrationLogs
        final todayStr = DateFormat('yyyy-MM-dd').format(now);
        await _firestore
            .collection('users')
            .doc(userId)
            .collection('hydrationLogs')
            .doc(todayStr)
            .set({
          'userId': userId,
          'date': todayStr,
          'intake': 0,
          'dailyGoal': dailyGoal,
          'goalReached': false,
          'lastUpdated': Timestamp.now(),
          'createdAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        if (mounted) {
          setState(() {
            currentIntake = 0;
            _showCelebration = false;
            _goalMetToday = false;
          });
        }

        print("🔄 Daily progress reset for new day");
      }
    } catch (e) {
      print('Error checking/resetting for new day: $e');
    }
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  // Check if day has changed
  Future<void> _checkForDayChange() async {
    try {
      final User? user = _auth.currentUser;
      if (user == null) return;

      await _checkAndResetForNewDay(user.uid);
    } catch (e) {
      print('Error checking day change: $e');
    }
  }

  // Save to users collection
  Future<void> _saveToUsersCollection(String userId,
      {bool goalReached = false}) async {
    try {
      final now = DateTime.now();
      final goalMet = currentIntake >= dailyGoal;

      // Prepare update data for users collection
      Map<String, dynamic> updateData = {
        'currentIntake': currentIntake,
        'goalMetToday': goalMet,
        'lastUpdated': FieldValue.serverTimestamp(),
      };

      // Update streak if goal was met
      if (goalMet && !_goalMetToday) {
        final userDoc = await _firestore.collection('users').doc(userId).get();
        final data = userDoc.data() ?? {};
        final lastGoalMet = data['lastGoalMet'] as String?;
        final currentStreak = data['currentStreak'] as int? ?? 0;
        final maxStreak = data['maxStreak'] as int? ?? 0;

        final todayStr = DateFormat('yyyy-MM-dd').format(now);

        if (lastGoalMet == null) {
          // First time meeting goal
          updateData['currentStreak'] = 1;
          updateData['lastGoalMet'] = todayStr;
          print("✨ First goal met - streak started");
        } else {
          final lastGoalDate = DateFormat('yyyy-MM-dd').parse(lastGoalMet);
          final yesterday = now.subtract(Duration(days: 1));
          final yesterdayStr = DateFormat('yyyy-MM-dd').format(yesterday);

          if (lastGoalMet == yesterdayStr) {
            // Consecutive day
            final newStreak = currentStreak + 1;
            final newMaxStreak = newStreak > maxStreak ? newStreak : maxStreak;

            updateData['currentStreak'] = newStreak;
            updateData['maxStreak'] = newMaxStreak;
            updateData['lastGoalMet'] = todayStr;
            print("✅ Streak increased to $newStreak days");
          } else if (lastGoalMet != todayStr) {
            // New streak (gap or broken)
            updateData['currentStreak'] = 1;
            updateData['lastGoalMet'] = todayStr;
            print("✨ New streak started");
          }
        }

        if (mounted) {
          setState(() {
            _goalMetToday = true;
          });
        }
      }

      // Save to users collection
      await _firestore.collection('users').doc(userId).update(updateData);

      print(
          "✅ Saved to users collection: $currentIntake ml, goal met: $goalMet");
    } catch (e) {
      print('Error saving to users collection: $e');
    }
  }

  // Save hydration data to Firebase (both collections)
  Future<void> _saveHydrationToFirebase({bool goalReached = false}) async {
    try {
      final User? user = _auth.currentUser;
      if (user == null) {
        throw Exception("No user logged in");
      }

      final now = DateTime.now();
      final todayStr = DateFormat('yyyy-MM-dd').format(now);

      final goalMet = currentIntake >= dailyGoal;

      // 1. Save to users collection (for badge page)
      await _saveToUsersCollection(user.uid, goalReached: goalMet);

      // 2. Save to hydrationLogs (for backward compatibility)
      final hydrationData = {
        'userId': user.uid,
        'date': todayStr,
        'intake': currentIntake,
        'dailyGoal': dailyGoal,
        'goalReached': goalMet,
        'lastUpdated': Timestamp.now(),
        'createdAt': FieldValue.serverTimestamp(),
      };

      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('hydrationLogs')
          .doc(todayStr)
          .set(hydrationData, SetOptions(merge: true));

      print("✅ Hydration saved to both collections: $currentIntake ml");

      await _hydrationService.updateReminder(currentIntake, dailyGoal);

      // Check for permanent badges
      await _checkForPermanentBadgeUnlocks(user.uid);
    } catch (e) {
      print('Error saving hydration to Firebase: $e');
      rethrow;
    }
  }

  // Save daily goal to Firebase
  Future<void> _saveDailyGoalToFirebase(int newGoal) async {
    try {
      final User? user = _auth.currentUser;
      if (user == null) {
        throw Exception("No user logged in");
      }

      await _firestore
          .collection('users')
          .doc(user.uid)
          .update({
        'dailyWaterGoal': newGoal,
        'lastUpdated': FieldValue.serverTimestamp(),
      });

      print("✅ Daily goal saved to Firebase: $newGoal ml");

      // Also update today's hydration log
      await _saveHydrationToFirebase();
    } catch (e) {
      print('Error saving daily goal to Firebase: $e');
      rethrow;
    }
  }

  // Mark custom amount as used
  Future<void> _markCustomAmountUsed() async {
    try {
      final User? user = _auth.currentUser;
      if (user == null) return;

      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('userStats')
          .doc('customUsage')
          .set({
        'usedCustom': true,
        'lastUsed': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (mounted) {
        setState(() {
          _hasUsedCustomAmount = true;
        });
      }

      print("✅ Custom amount marked as used");

      // Check for custom-related badges
      await _checkForPermanentBadgeUnlocks(user.uid);
    } catch (e) {
      print('Error marking custom amount: $e');
    }
  }

  // permanent badge method
  Future<void> _checkForPermanentBadgeUnlocks(String userId) async {
    try {
      // existing permanent badges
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

      for (var badge in permanentBadges) {
        final badgeId = badge['id'] as String;

        // Check if user already has this permanent badge
        final userBadgeDoc = await _firestore
            .collection('users')
            .doc(userId)
            .collection('permanentBadges')
            .doc(badgeId)
            .get();

        if (userBadgeDoc.exists) continue; // Already unlocked

        bool shouldUnlock = false;

        // Define conditions for your existing permanent badges
        switch (badgeId) {
          case 'first_drop':
            shouldUnlock = currentIntake > 0;
            break;
          case 'custom_pour':
            shouldUnlock = _hasUsedCustomAmount;
            break;
          case 'goal_setter':
            shouldUnlock = dailyGoal >= 2500;
            break;
        }

        if (shouldUnlock) {
          // Unlock the permanent badge
          await _firestore
              .collection('users')
              .doc(userId)
              .collection('permanentBadges')
              .doc(badgeId)
              .set({
            'badgeId': badgeId,
            'badgeName': badge['name'],
            'badgeIcon': badge['icon'],
            'badgeColor': badge['color'],
            'description': badge['description'],
            'unlockedAt': FieldValue.serverTimestamp(),
            'unlockedInTracker': true,
          });

          // Show special notification for permanent badge
          _showPermanentBadgeUnlockedNotification(
            badge['name'] as String,
            badge['icon'] as String,
          );
        }
      }
    } catch (e) {
      print('Error checking permanent badge unlocks: $e');
    }
  }

  // Special notification for permanent badges
  void _showPermanentBadgeUnlockedNotification(String badgeName,
      String badgeIcon) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Container(
              padding: EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.amber.withOpacity(0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(badgeIcon, style: TextStyle(fontSize: 20)),
            ),
            SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    "🌟 ${AppLocalizations.of(context)!.translate(
                        'badge_earned')} 🌟",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.amber,
                      fontSize: 12,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: 2),
                  Text(
                    badgeName,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: 2),
                  Text(
                    AppLocalizations.of(context)!.translate('badge_forever'),
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.8),
                      fontSize: 9,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        backgroundColor: Colors.purple,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        duration: Duration(seconds: 4),
        action: SnackBarAction(
          label: AppLocalizations.of(context)!.translate('view'),
          textColor: Colors.white,
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => HydrationBadgePage(),
              ),
            );
          },
        ),
      ),
    );
  }

  void _addWater(int amount, {bool isCustom = false}) async {
    final User? user = _auth.currentUser;
    if (user == null) return;

    final newIntake = currentIntake + amount;
    final reachedGoal = newIntake >= dailyGoal && currentIntake < dailyGoal;

    setState(() {
      currentIntake = newIntake;
    });

    // Mark custom amount as used if it's custom
    if (isCustom) {
      await _markCustomAmountUsed();
    }

    // Save to Firebase
    await _saveHydrationToFirebase(goalReached: reachedGoal);

    if (reachedGoal) {
      if (mounted) {
        setState(() {
          _showCelebration = true;
        });
      }

      // Auto-hide celebration after 5 seconds
      Future.delayed(Duration(seconds: 5), () {
        if (mounted) {
          setState(() {
            _showCelebration = false;
          });
        }
      });
    }

    // Show success feedback
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          "✅ ${AppLocalizations.of(context)!.translate(
              'added_water')} ${amount}ml",
          style: TextStyle(fontSize: 16),
        ),
        backgroundColor: Colors.green,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    double progress = currentIntake / dailyGoal;
    if (progress > 1) progress = 1;

    int remaining = dailyGoal - currentIntake;
    int glassesLeft = (remaining / glassSize).ceil();
    if (glassesLeft < 0) glassesLeft = 0;

    final goalReached = currentIntake >= dailyGoal;

    return Scaffold(
      backgroundColor: Color(0xFFF8F9FA),
      body: Stack(
        children: [
          Column(
            children: [
              //header
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF2E96B2), Color(0xFF3AA8C6)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.only(
                    bottomLeft: Radius.circular(40),
                    bottomRight: Radius.circular(40),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Color(0xFF2E96B2).withOpacity(0.3),
                      blurRadius: 20,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                            ),
                            Spacer(),
                            Text(
                              AppLocalizations.of(context)!.translate(
                                  'hydration_tracker'),
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 19,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.3,
                              ),
                            ),
                            Spacer(),
                            // Badges Icon Button - MANUAL BUTTON
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: IconButton(
                                icon: Icon(
                                  Icons.emoji_events_outlined,
                                  color: Colors.white,
                                  size: 25,
                                ),
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) =>
                                          HydrationBadgePage(),
                                    ),
                                  );
                                },
                              ),
                            ),
                            SizedBox(width: 8),
                            // Goal Settings Icon
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: IconButton(
                                icon: Icon(
                                  Icons.settings_outlined,
                                  color: Colors.white,
                                  size: 25,
                                ),
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) =>
                                          SetDailyWaterGoal(
                                            currentGoal: dailyGoal,
                                            onGoalUpdated: (newGoal) async {
                                              setState(() {
                                                dailyGoal = newGoal;
                                                _showCelebration = false;
                                              });
                                              // Save new goal to Firebase
                                              await _saveDailyGoalToFirebase(
                                                  newGoal);
                                              // Update current hydration log with new goal
                                              await _saveHydrationToFirebase();
                                            },
                                          ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 20),

                        // Statistics Cards
                        Row(
                          children: [
                            Expanded(
                              child: _buildStatCard(
                                icon: Icons.water_drop_rounded,
                                count: "${(currentIntake / glassSize).round()}",
                                label: AppLocalizations.of(context)!.translate(
                                    'glasses_today'),
                                color: Colors.white,
                              ),
                            ),
                            SizedBox(width: 10),
                            Expanded(
                              child: _buildStatCard(
                                icon: goalReached
                                    ? Icons.celebration_rounded
                                    : Icons.flag_rounded,
                                count: goalReached ? "🎉" : "$glassesLeft",
                                label: goalReached
                                    ? AppLocalizations.of(context)!.translate(
                                    'goal_achieved')
                                    : AppLocalizations.of(context)!.translate(
                                    'glasses_left'),
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // main content
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    children: [
                      // Progress Circle with Celebration Badge
                      Container(
                        padding: EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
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
                            Stack(
                              alignment: Alignment.center,
                              children: [
                                SizedBox(
                                  width: 285,
                                  height: 285,
                                  child: CircularProgressIndicator(
                                    value: progress,
                                    strokeWidth: 14,
                                    backgroundColor: Colors.grey.shade200,
                                    color: goalReached ? Colors.green : Color(
                                        0xFF2E96B2),
                                  ),
                                ),
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (goalReached) ...[
                                      Container(
                                        margin: EdgeInsets.only(bottom: 4),
                                        child: Icon(
                                          Icons.celebration_rounded,
                                          color: Colors.amber,
                                          size: 50,
                                        ),
                                      ),
                                    ],
                                    Text(
                                      "$currentIntake ml",
                                      style: TextStyle(
                                        fontSize: goalReached ? 24 : 26,
                                        // Larger font
                                        fontWeight: FontWeight.bold,
                                        color: goalReached
                                            ? Colors.green
                                            : Color(0xFF2E96B2),
                                      ),
                                    ),
                                    SizedBox(height: 6),
                                    Text(
                                      "${AppLocalizations.of(context)!
                                          .translate('of')} $dailyGoal ml",
                                      style: TextStyle(
                                        fontSize: 18,
                                        color: Colors.grey.shade600,
                                      ),
                                    ),
                                    SizedBox(height: 14),
                                    Container(
                                      padding: EdgeInsets.symmetric(
                                          horizontal: 16, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: goalReached ? Colors.green
                                            .withOpacity(0.1) : Color(
                                            0xFF2E96B2).withOpacity(0.1),
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (goalReached)
                                            Icon(Icons.check_circle_rounded,
                                                color: Colors.green, size: 18),
                                          SizedBox(width: goalReached ? 6 : 0),
                                          Text(
                                            goalReached
                                                ? "${AppLocalizations.of(
                                                context)!.translate(
                                                'goal_completed')} 🎉"
                                                : "${(progress * 100)
                                                .toStringAsFixed(
                                                1)}% ${AppLocalizations.of(
                                                context)!.translate(
                                                'complete')}",
                                            style: TextStyle(
                                              color: goalReached
                                                  ? Colors.green
                                                  : Color(0xFF2E96B2),
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            SizedBox(height: 20),

                            // Glasses Left Info
                            Container(
                              padding: EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: goalReached ? Color(0xFFE8F5E8) : Color(
                                    0xFFFFF9E7),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: goalReached
                                      ? Colors.green.shade200
                                      : Colors.amber.shade200,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    goalReached
                                        ? Icons.celebration_rounded
                                        : Icons.info_rounded,
                                    color: goalReached ? Colors.green : Colors
                                        .amber,
                                    size: 20,
                                  ),
                                  SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment
                                          .start,
                                      children: [
                                        Text(
                                          goalReached
                                              ? AppLocalizations.of(context)!
                                              .translate('congratulations')
                                              : AppLocalizations.of(context)!
                                              .translate('goal_progress'),
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: goalReached ? Colors.green
                                                .shade800 : Colors.amber
                                                .shade800,
                                            fontSize: 16,
                                          ),
                                        ),
                                        SizedBox(height: 4),
                                        Text(
                                          goalReached
                                              ? "${AppLocalizations.of(context)!
                                              .translate('goal_crushed')} 💪"
                                              : "$glassesLeft ${AppLocalizations
                                              .of(context)!.translate(
                                              'glasses_left_msg')}",
                                          style: TextStyle(
                                            color: goalReached ? Colors.green
                                                .shade800 : Colors.amber
                                                .shade800,
                                            fontSize: 14,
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
                      ),

                      SizedBox(height: 20),

                      // Achievement Badge Section
                      if (goalReached)
                        Container(
                          padding: EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.amber.shade100,
                                Colors.orange.shade100
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.amber.shade300),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 55,
                                height: 55,
                                decoration: BoxDecoration(
                                  color: Colors.amber,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.amber.withOpacity(0.3),
                                      blurRadius: 8,
                                      offset: Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Icon(
                                  Icons.emoji_events_rounded,
                                  color: Colors.white,
                                  size: 28,
                                ),
                              ),
                              SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      AppLocalizations.of(context)!.translate(
                                          'hydration_champion'),
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.orange.shade900,
                                      ),
                                    ),
                                    SizedBox(height: 4),
                                    Text(
                                      AppLocalizations.of(context)!.translate(
                                          'reached_daily_goal'),
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: Colors.orange.shade800,
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                      if (goalReached) SizedBox(height: 16),

                      // add water
                      Container(
                        padding: EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.05),
                              blurRadius: 12,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppLocalizations.of(context)!.translate(
                                  'add_water_intake'),
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.grey[800],
                              ),
                            ),
                            SizedBox(height: 16),

                            // Single Row with smaller buttons
                            Row(
                              children: [
                                Expanded(
                                  child: _buildCompactWaterButton(
                                    amount: glassSize,
                                    label: AppLocalizations.of(context)!
                                        .translate('one_glass'),
                                    subtitle: "250ml",
                                    icon: Icons.water_drop_rounded,
                                    color: Color(0xFF2E96B2),
                                  ),
                                ),
                                SizedBox(width: 10),
                                Expanded(
                                  child: _buildCompactWaterButton(
                                    amount: 500,
                                    label: AppLocalizations.of(context)!
                                        .translate('bottle'),
                                    subtitle: "500ml",
                                    icon: Icons.local_drink_rounded,
                                    color: Color(0xFF4ECDC4),
                                  ),
                                ),
                                SizedBox(width: 10),
                                Expanded(
                                  child: _buildCustomWaterButton(),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      SizedBox(height: 16),

                      // Reset Button
                      Container(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () {
                            _showResetConfirmation();
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.red,
                            padding: EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(color: Colors.red.shade300),
                            ),
                            elevation: 0,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.refresh_rounded, size: 16),
                              SizedBox(width: 5),
                              Text(
                                AppLocalizations.of(context)!.translate('reset_todays_intake'),
                                style: TextStyle(
                                  fontSize: 13,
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
              ),
            ],
          ),

          // Celebration Overlay
          if (_showCelebration)
            _buildCelebrationOverlay(),
        ],
      ),
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required String count,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: Color(0xFF2E96B2).withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: Color(0xFF2E96B2), size: 18),
          ),
          SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                count,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[800],
                ),
              ),
              SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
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

  // Compact water button
  Widget _buildCompactWaterButton({
    required int amount,
    required String label,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            _addWater(amount);
          },
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(
                    child: Icon(
                      icon,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  label,
                  style: TextStyle(
                    color: Colors.grey[800],
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: 1),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontSize: 9,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Custom water button with dropdown
  Widget _buildCustomWaterButton() {
    return Container(
      decoration: BoxDecoration(
        color: Color(0xFFFF6B6B).withOpacity(0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Color(0xFFFF6B6B).withOpacity(0.3)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            _showCustomWaterDialog();
          },
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: Color(0xFFFF6B6B),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(
                    child: Icon(
                      Icons.add_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  AppLocalizations.of(context)!.translate('custom'),
                  style: TextStyle(
                    color: Colors.grey[800],
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: 1),
                Text(
                  AppLocalizations.of(context)!.translate('other_amount'),
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontSize: 9,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Celebration Overlay
  Widget _buildCelebrationOverlay() {
    return Container(
      color: Colors.black.withOpacity(0.7),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                color: Colors.amber,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.amber.withOpacity(0.5),
                    blurRadius: 15,
                    spreadRadius: 4,
                  ),
                ],
              ),
              child: Icon(
                Icons.emoji_events_rounded,
                color: Colors.white,
                size: 50,
              ),
            ),
            SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                "🎉 Goal Achieved! 🎉",
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                "You've reached your daily hydration goal!",
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.white,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            SizedBox(height: 24),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  _showCelebration = false;
                });
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.amber,
                padding: EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: Text(
                "Continue",
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCustomWaterDialog() {
    final TextEditingController _customController = TextEditingController();
    String? _errorText;

    void _validateInput(String value) {
      if (value.isEmpty) {
        _errorText = null;
      } else {
        final amount = int.tryParse(value);
        if (amount == null) {
          _errorText = "Please enter a valid number";
        } else if (amount <= 0) {
          _errorText = "Amount must be greater than 0";
        } else if (amount > 10000) {
          _errorText = "Amount is too large (max: 10,000ml)";
        } else {
          _errorText = null;
        }
      }
    }

    showDialog(
      context: context,
      builder: (context) =>
          StatefulBuilder(
            builder: (context, setStateDialog) {
              return Dialog(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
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
                              Icons.water_drop_rounded,
                              color: Color(0xFF2E96B2),
                              size: 22,
                            ),
                          ),
                          SizedBox(width: 10),
                          Text(
                            "Add Custom Amount",
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.grey[800],
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 16),
                      TextField(
                        controller: _customController,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: "Water Amount (ml)",
                          hintText: "Enter amount in ml...",
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: Color(0xFF2E96B2)),
                          ),
                          errorText: _errorText,
                          errorStyle: TextStyle(
                            color: Colors.red,
                            fontSize: 11,
                          ),
                          suffixText: "ml",
                        ),
                        onChanged: (value) {
                          setStateDialog(() {
                            _validateInput(value);
                          });
                        },
                      ),
                      SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: Text(
                              "Cancel",
                              style: TextStyle(fontSize: 13),
                            ),
                          ),
                          SizedBox(width: 6),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Color(0xFF2E96B2),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              padding: EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 8),
                            ),
                            onPressed: _errorText == null &&
                                _customController.text.isNotEmpty
                                ? () {
                              final amount = int.tryParse(
                                  _customController.text) ?? 0;
                              if (amount > 0 && amount <= 10000) {
                                _addWater(amount, isCustom: true);
                                Navigator.pop(context);
                              } else {
                                setStateDialog(() {
                                  _validateInput(_customController.text);
                                });
                              }
                            }
                                : null,
                            child: Text(
                              "Add Water",
                              style: TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
    );
  }

  void _showResetConfirmation() {
    showDialog(
      context: context,
      builder: (context) =>
          AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                Container(
                  padding: EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                      Icons.refresh_rounded, color: Colors.red, size: 20),
                ),
                SizedBox(width: 10),
                Text(
                  "Reset Intake",
                  style: TextStyle(fontSize: 16),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Are you sure you want to reset today's water intake?",
                  style: TextStyle(color: Colors.grey[600], fontSize: 13),
                ),
                SizedBox(height: 8),
                Container(
                  padding: EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.orange.shade200),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline_rounded, color: Colors.orange,
                          size: 16),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          "This will not affect your streak.",
                          style: TextStyle(
                            color: Colors.orange.shade800,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  "Cancel",
                  style: TextStyle(color: Colors.grey[600], fontSize: 13),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                ),
                onPressed: () async {
                  // First close the dialog
                  Navigator.pop(context);

                  try {
                    final User? user = _auth.currentUser;
                    if (user == null) return;

                    // Update local state immediately
                    setState(() {
                      currentIntake = 0;
                      _showCelebration = false;
                    });

                    final now = DateTime.now();
                    final todayStr = DateFormat('yyyy-MM-dd').format(now);

                    // Important: Do NOT modify streak when resetting intake
                    // The streak has already been recorded for today if goal was met
                    // and should not be undone

                    // Update users collection - set intake to 0 and goalMetToday to false
                    // but don't touch streak-related fields
                    await _firestore.collection('users').doc(user.uid).update({
                      'currentIntake': 0,
                      'goalMetToday': false,
                      'lastUpdated': FieldValue.serverTimestamp(),
                    });

                    // Update today's hydration log
                    await _firestore
                        .collection('users')
                        .doc(user.uid)
                        .collection('hydrationLogs')
                        .doc(todayStr)
                        .set({
                      'userId': user.uid,
                      'date': todayStr,
                      'intake': 0,
                      'dailyGoal': dailyGoal,
                      'goalReached': false,
                      'lastUpdated': Timestamp.now(),
                      'createdAt': FieldValue.serverTimestamp(),
                    }, SetOptions(merge: true));

                    setState(() {
                      _goalMetToday = false;
                    });

                    await _hydrationService.updateReminder(0, dailyGoal);

                    // Show success message
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Row(
                          children: [
                            Icon(
                                Icons.check_circle_rounded, color: Colors.white,
                                size: 18),
                            SizedBox(width: 8),
                            Text(
                              "Today's intake has been reset to 0ml",
                              style: TextStyle(fontSize: 13),
                            ),
                          ],
                        ),
                        backgroundColor: Colors.green,
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        duration: Duration(seconds: 3),
                      ),
                    );
                  } catch (e) {
                    print('Error resetting intake: $e');
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          "Error resetting intake. Please try again.",
                          style: TextStyle(fontSize: 13),
                        ),
                        backgroundColor: Colors.red,
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        duration: Duration(seconds: 2),
                      ),
                    );

                    // Revert local state on error
                    if (mounted) {
                      await _loadHydrationData();
                    }
                  }
                },
                child: Text(
                  "Reset",
                  style: TextStyle(fontSize: 13),
                ),
              ),
            ],
          ),
    );
  }
}