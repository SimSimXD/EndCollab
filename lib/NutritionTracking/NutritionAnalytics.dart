import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../NutritionTracking/NutritionTrackingAndMealLogging.dart';

// Nutrition Analytics and Suggestion Page
class NutritionAnalyticsPage extends StatefulWidget {
  final Map<String, List<MealLog>> mealLogs;
  final String filterType;
  final DateTime? selectedDate;

  const NutritionAnalyticsPage({
    super.key,
    required this.mealLogs,
    required this.filterType,
    this.selectedDate,
  });

  @override
  State<NutritionAnalyticsPage> createState() => _NutritionAnalyticsPageState();
}

class _NutritionAnalyticsPageState extends State<NutritionAnalyticsPage> {
  // Data for charts
  late List<NutritionData> _pieChartData;
  late List<CalorieTrendData> _trendData;

  // Summary statistics
  double _totalCalories = 0;
  double _totalProtein = 0;
  double _totalCarbs = 0;
  double _totalFat = 0;

  // User data from profile
  int? _userAge;
  String? _userName;
  bool _isLoadingUserData = true;

  // Age-based calorie goals
  late double _dailyCalorieGoal;
  final double _dailyProteinGoal = 50.0;
  final double _dailyCarbsGoal = 250.0;
  final double _dailyFatGoal = 65.0;

  // Check if user is elderly
  bool get _isElderly => _userAge != null && _userAge! >= 65;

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
          _dailyCalorieGoal = 2000.0; // Default goal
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

          // Set age-appropriate calorie goal
          _dailyCalorieGoal = _calculateAgeBasedCalorieGoal(_userAge);

          _isLoadingUserData = false;
        });
      } else {
        setState(() {
          _isLoadingUserData = false;
          _dailyCalorieGoal = 2000.0; // Default goal
        });
      }
    } catch (e) {
      print('Error fetching user data: $e');
      setState(() {
        _isLoadingUserData = false;
        _dailyCalorieGoal = 2000.0; // Default goal
      });
    }

    // Calculate statistics after getting user data
    _calculateStatistics();
    _prepareChartData();
  }

  double _calculateAgeBasedCalorieGoal(int? age) {
    if (age == null) return 2000.0; // Default if age not set

    // Age-based calorie recommendations (approximate daily needs for sedentary adults)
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

  void _calculateStatistics() {
    final filteredMeals = _getFilteredMeals();

    // Reset totals
    _totalCalories = 0;
    _totalProtein = 0;
    _totalCarbs = 0;
    _totalFat = 0;

    // Calculate totals
    for (var meal in filteredMeals) {
      _totalCalories += meal.calories;
      _totalProtein += meal.protein;
      _totalCarbs += meal.carbs;
      _totalFat += meal.fat;
    }
  }

  List<MealLog> _getFilteredMeals() {
    final now = DateTime.now();
    final allMeals = widget.mealLogs.entries.expand((entry) => entry.value).toList();

    switch (widget.filterType) {
      case 'Today':
        return allMeals.where((meal) {
          return meal.date.year == now.year &&
              meal.date.month == now.month &&
              meal.date.day == now.day;
        }).toList();

      case 'Yesterday':
        final yesterday = now.subtract(const Duration(days: 1));
        return allMeals.where((meal) {
          return meal.date.year == yesterday.year &&
              meal.date.month == yesterday.month &&
              meal.date.day == yesterday.day;
        }).toList();

      case 'Custom Date':
        if (widget.selectedDate != null) {
          return allMeals.where((meal) {
            return meal.date.year == widget.selectedDate!.year &&
                meal.date.month == widget.selectedDate!.month &&
                meal.date.day == widget.selectedDate!.day;
          }).toList();
        }
        return [];

      case 'Last 7 Days':
        final sevenDaysAgo = now.subtract(const Duration(days: 7));
        return allMeals.where((meal) {
          return meal.date.isAfter(sevenDaysAgo) ||
              meal.date.isAtSameMomentAs(sevenDaysAgo);
        }).toList();

      case 'This Month':
        return allMeals.where((meal) {
          return meal.date.year == now.year &&
              meal.date.month == now.month;
        }).toList();

      case 'All Time':
      default:
        return allMeals;
    }
  }

  void _prepareChartData() {
    // Pie chart data for macronutrients (only if there are calories)
    if (_totalCalories > 0) {
      _pieChartData = [
        NutritionData('Protein', _totalProtein * 4, Colors.blue),
        NutritionData('Carbs', _totalCarbs * 4, Colors.green),
        NutritionData('Fat', _totalFat * 9, Colors.amber),
      ];
    } else {
      _pieChartData = [];
    }

    // Prepare trend data only if there are meals
    final filteredMeals = _getFilteredMeals();
    if (filteredMeals.isNotEmpty) {
      if (widget.filterType == 'Last 7 Days') {
        _trendData = _prepareLast7DaysTrendData();
      } else if (widget.filterType == 'This Month') {
        _trendData = _prepareMonthlyTrendData();
      } else if (widget.filterType == 'All Time') {
        _trendData = _prepareAllTimeTrendData();
      } else {
        _trendData = [];
      }
    } else {
      _trendData = []; // Ensure empty trend data when no meals
    }
  }

  List<CalorieTrendData> _prepareLast7DaysTrendData() {
    final List<CalorieTrendData> trendData = [];
    final now = DateTime.now();

    for (int i = 6; i >= 0; i--) {
      final date = now.subtract(Duration(days: i));
      final formattedDate = DateFormat('MMM dd').format(date);

      // Calculate calories for this day
      double dailyCalories = 0;
      final allMeals = widget.mealLogs.entries.expand((entry) => entry.value).toList();

      for (var meal in allMeals) {
        if (meal.date.year == date.year &&
            meal.date.month == date.month &&
            meal.date.day == date.day) {
          dailyCalories += meal.calories;
        }
      }

      trendData.add(CalorieTrendData(formattedDate, dailyCalories));
    }

    return trendData;
  }

  List<CalorieTrendData> _prepareMonthlyTrendData() {
    final List<CalorieTrendData> trendData = [];
    final now = DateTime.now();
    final firstDayOfMonth = DateTime(now.year, now.month, 1);
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;

    for (int day = 1; day <= daysInMonth; day++) {
      final date = DateTime(now.year, now.month, day);

      // Skip future dates
      if (date.isAfter(now)) break;

      final formattedDate = DateFormat('MMM dd').format(date);

      // Calculate calories for this day
      double dailyCalories = 0;
      final allMeals = widget.mealLogs.entries.expand((entry) => entry.value).toList();

      for (var meal in allMeals) {
        if (meal.date.year == date.year &&
            meal.date.month == date.month &&
            meal.date.day == date.day) {
          dailyCalories += meal.calories;
        }
      }

      trendData.add(CalorieTrendData(formattedDate, dailyCalories));
    }

    return trendData;
  }

  List<CalorieTrendData> _prepareAllTimeTrendData() {
    final List<CalorieTrendData> trendData = [];
    final allMeals = widget.mealLogs.entries.expand((entry) => entry.value).toList();

    // Group by month
    final Map<String, double> monthlyCalories = {};

    for (var meal in allMeals) {
      final monthYear = DateFormat('MMM yyyy').format(meal.date);
      monthlyCalories[monthYear] = (monthlyCalories[monthYear] ?? 0) + meal.calories;
    }

    // Sort by date
    final sortedMonths = monthlyCalories.keys.toList()
      ..sort((a, b) => DateFormat('MMM yyyy').parse(a).compareTo(DateFormat('MMM yyyy').parse(b)));

    // Take last 12 months or all if less
    final displayMonths = sortedMonths.length > 12 ? sortedMonths.sublist(sortedMonths.length - 12) : sortedMonths;

    for (var month in displayMonths) {
      trendData.add(CalorieTrendData(month, monthlyCalories[month]!));
    }

    return trendData;
  }

  // Calculate number of days in the selected filter
  int _calculateFilterDays() {
    switch (widget.filterType) {
      case 'Today':
      case 'Yesterday':
      case 'Custom Date':
        return 1;
      case 'Last 7 Days':
        return 7;
      case 'This Month':
        final now = DateTime.now();
        final lastDayOfMonth = DateTime(now.year, now.month + 1, 0);
        return lastDayOfMonth.day;
      case 'All Time':
      // Calculate based on actual meal data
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
      default:
        return 1;
    }
  }

  // Check if we should use average values
  bool _shouldUseAverageValues() {
    return widget.filterType == 'Last 7 Days' ||
        widget.filterType == 'This Month' ||
        widget.filterType == 'All Time';
  }

  // Get calorie risk information
  List<String> _getCalorieRisks(double caloriePercentage) {
    final risks = <String>[];

    if (caloriePercentage < 50) {
      // Very low calories
      if (_isElderly) {
        risks.addAll([
          "Weakness and fatigue",
          "Muscle loss (sarcopenia)",
          "Weakened immune system",
          "Poor wound healing",
          "Nutrient deficiencies"
        ]);
      } else {
        risks.addAll([
          "Low energy and fatigue",
          "Nutrient deficiencies",
          "Metabolic slowdown",
          "Loss of muscle mass",
          "Weakened immune function"
        ]);
      }
    } else if (caloriePercentage > 150) {
      // Very high calories
      if (_isElderly) {
        risks.addAll([
          "Weight gain (harder to lose)",
          "Joint pain and stress",
          "Heart strain",
          "Blood sugar issues",
          "Digestive problems"
        ]);
      } else {
        risks.addAll([
          "Weight gain and obesity",
          "Increased risk of type 2 diabetes",
          "Cardiovascular disease risk",
          "Metabolic syndrome",
          "Liver problems"
        ]);
      }
    } else if (caloriePercentage > 120) {
      // Slightly high calories
      if (_isElderly) {
        risks.addAll([
          "Gradual weight gain",
          "Joint discomfort",
          "Digestive issues"
        ]);
      } else {
        risks.addAll([
          "Slow weight gain over time",
          "Increased body fat percentage",
          "Energy fluctuations"
        ]);
      }
    } else if (caloriePercentage < 80) {
      // Slightly low calories
      if (_isElderly) {
        risks.addAll([
          "Reduced energy",
          "Muscle maintenance issues",
          "Weaker bones"
        ]);
      } else {
        risks.addAll([
          "Low energy levels",
          "Difficulty building muscle",
          "Nutrient gaps"
        ]);
      }
    }

    return risks;
  }

  // Get age-specific calorie suggestions
  List<NutritionSuggestion> _getCalorieSuggestions() {
    final suggestions = <NutritionSuggestion>[];
    final filteredMeals = _getFilteredMeals();
    if (filteredMeals.isEmpty) return suggestions;

    final filterDays = _calculateFilterDays();
    final shouldUseAverage = _shouldUseAverageValues();

    // Calculate appropriate values
    double displayCalories = _totalCalories;
    if (shouldUseAverage) {
      displayCalories = _totalCalories / filterDays;
    }

    final caloriePercentage = (displayCalories / _dailyCalorieGoal) * 100;
    final ageGroup = _getAgeGroupDescription(_userAge);
    final calorieRisks = _getCalorieRisks(caloriePercentage);

    // Get age-specific messages
    final (title, message, recommendations) = _getAgeSpecificCalorieAdvice(
      caloriePercentage,
      displayCalories,
      ageGroup,
      _userAge,
      shouldUseAverage,
      calorieRisks,
    );

    if (title.isNotEmpty) {
      suggestions.add(NutritionSuggestion(
        title: title,
        message: message,
        type: caloriePercentage < 50 || caloriePercentage > 150 ? SuggestionType.warning : SuggestionType.info,
        icon: caloriePercentage < 50 || caloriePercentage > 150 ? Icons.warning_rounded : Icons.info_rounded,
        recommendations: recommendations,
        risks: calorieRisks,
      ));
    }

    return suggestions;
  }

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

    if (_isElderly) {
      // SIMPLIFIED for elderly
      if (caloriePercentage < 50) {
        title = "Too Little Food";
        message = "You're eating too little. This can cause weakness.";
        recommendations = [
          "Add small snacks between meals",
          "Try eggs, yogurt, or smoothies",
          "Drink milk or nutritional drinks"
        ];
      } else if (caloriePercentage > 150) {
        title = "Too Much Food";
        message = "You're eating too much. This can cause weight gain.";
        recommendations = [
          "Eat smaller portions",
          "Choose healthy foods",
          "Stay active"
        ];
      } else if (caloriePercentage >= 80 && caloriePercentage <= 120) {
        title = "Good Food Balance";
        message = "You're eating the right amount.";
        recommendations = [
          "Keep eating like this",
          "Stay active",
          "Drink enough water"
        ];
      } else if (caloriePercentage > 120) {
        title = "Slightly Too Much";
        message = "You're eating a bit too much.";
        recommendations = [
          "Smaller portions",
          "More vegetables",
          "Keep active"
        ];
      } else if (caloriePercentage < 80) {
        title = "Slightly Too Little";
        message = "You could eat a bit more.";
        recommendations = [
          "Add a healthy snack",
          "Don't skip meals",
          "Listen to hunger"
        ];
      }
    } else if (age == null || age < 18) {
      // For children and teenagers (unchanged)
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
    } else {
      // For adults (18-64) (unchanged)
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

  // Get macronutrient balance suggestions
  List<NutritionSuggestion> _getMacronutrientSuggestions() {
    final suggestions = <NutritionSuggestion>[];
    final filteredMeals = _getFilteredMeals();
    if (filteredMeals.isEmpty) return suggestions;

    final filterDays = _calculateFilterDays();
    final shouldUseAverage = _shouldUseAverageValues();

    // Calculate appropriate values
    double displayProtein = _totalProtein;
    double displayCarbs = _totalCarbs;
    double displayFat = _totalFat;

    if (shouldUseAverage) {
      displayProtein = _totalProtein / filterDays;
      displayCarbs = _totalCarbs / filterDays;
      displayFat = _totalFat / filterDays;
    }

    final displayCalories = shouldUseAverage ? (_totalCalories / filterDays) : _totalCalories;

    // Calculate percentages of calories from each macro
    final proteinCalories = displayProtein * 4;
    final carbsCalories = displayCarbs * 4;
    final fatCalories = displayFat * 9;
    final totalMacroCalories = proteinCalories + carbsCalories + fatCalories;

    final proteinPercentage = totalMacroCalories > 0 ? (proteinCalories / totalMacroCalories) * 100 : 0;
    final carbsPercentage = totalMacroCalories > 0 ? (carbsCalories / totalMacroCalories) * 100 : 0;
    final fatPercentage = totalMacroCalories > 0 ? (fatCalories / totalMacroCalories) * 100 : 0;

    // Age-specific protein recommendations
    double minProteinPct = 15.0;
    double maxProteinPct = 25.0;

    if (_userAge != null) {
      if (_isElderly) {
        // Elderly need more protein to prevent sarcopenia
        minProteinPct = 20.0;
        maxProteinPct = 30.0;
      } else if (_userAge! < 18) {
        // Children/teens need adequate protein for growth
        minProteinPct = 15.0;
        maxProteinPct = 25.0;
      }
    }

    // Protein suggestions
    if (proteinPercentage < minProteinPct) {
      final message = _isElderly
          ? "You need more protein to keep muscles strong."
          : "Protein is only ${proteinPercentage.toStringAsFixed(1)}% of your calories (recommended: ${minProteinPct.toInt()}-${maxProteinPct.toInt()}%).";

      suggestions.add(NutritionSuggestion(
        title: _isElderly
            ? "Need More Protein"
            : "Increase Protein Intake",
        message: message,
        type: SuggestionType.info,
        icon: Icons.fitness_center_rounded,
        recommendations: _isElderly
            ? [
          "Eat eggs, yogurt, or cottage cheese",
          "Add ground meat or fish to meals",
          "Try protein drinks or smoothies"
        ]
            : [
          "Add lean protein sources like chicken, fish, or tofu",
          "Include Greek yogurt or cottage cheese as snacks",
          "Add protein powder to smoothies or oatmeal",
          "Try eggs, beans, or lentils in your meals"
        ],
        risks: [],
      ));
    } else if (proteinPercentage > maxProteinPct) {
      suggestions.add(NutritionSuggestion(
        title: "High Protein Intake",
        message: _isElderly
            ? "You're eating a lot of protein. Balance with other foods."
            : "Protein is ${proteinPercentage.toStringAsFixed(1)}% of your calories. Consider balancing with other macros.",
        type: SuggestionType.info,
        icon: Icons.info_rounded,
        recommendations: _isElderly
            ? [
          "Add fruits and vegetables",
          "Eat whole grains like rice or bread",
          "Drink enough water"
        ]
            : [
          "Balance with healthy carbs like whole grains",
          "Include more fruits and vegetables",
          "Ensure adequate fiber intake",
          "Stay well-hydrated"
        ],
        risks: [],
      ));
    }

    // Carbohydrate suggestions
    if (carbsPercentage < 40) {
      suggestions.add(NutritionSuggestion(
        title: _isElderly ? "Need More Carbs" : "Consider More Complex Carbs",
        message: _isElderly
            ? "Add more carbs for energy."
            : "Carbs are ${carbsPercentage.toStringAsFixed(1)}% of your calories (recommended: 45-65%).",
        type: SuggestionType.info,
        icon: Icons.energy_savings_leaf_rounded,
        recommendations: _isElderly
            ? [
          "Eat rice, bread, or potatoes",
          "Add fruits like bananas or apples",
          "Try oatmeal or cereal"
        ]
            : [
          "Add whole grains like brown rice or quinoa",
          "Include more fruits and starchy vegetables",
          "Try oats or whole grain bread",
          "Add beans or lentils for fiber and carbs"
        ],
        risks: [],
      ));
    }

    // Fat suggestions
    if (fatPercentage < 20) {
      suggestions.add(NutritionSuggestion(
        title: _isElderly ? "Need More Healthy Fats" : "Add Healthy Fats",
        message: _isElderly
            ? "Add healthy fats for health."
            : "Fats are only ${fatPercentage.toStringAsFixed(1)}% of your calories (recommended: 20-35%).",
        type: SuggestionType.info,
        icon: Icons.water_drop_rounded,
        recommendations: _isElderly
            ? [
          "Add avocado to meals",
          "Use olive oil for cooking",
          "Eat nuts or seeds"
        ]
            : [
          "Add avocado to meals or snacks",
          "Include nuts and seeds",
          "Use olive oil for cooking",
          "Try fatty fish like salmon"
        ],
        risks: [],
      ));
    }

    // Overall balance suggestion
    if (proteinPercentage >= minProteinPct && proteinPercentage <= maxProteinPct &&
        carbsPercentage >= 45 && carbsPercentage <= 65 &&
        fatPercentage >= 20 && fatPercentage <= 35) {

      String ageSpecificMessage = _isElderly
          ? " Good food balance!"
          : " Excellent macronutrient balance for healthy aging!";

      suggestions.add(NutritionSuggestion(
        title: _isElderly ? "Good Food Mix" : "Excellent Macronutrient Balance",
        message: _isElderly
            ? "Your food mix is good. Keep it up!"
            : "Your macronutrient distribution is well-balanced!$ageSpecificMessage",
        type: SuggestionType.success,
        icon: Icons.star_rounded,
        recommendations: _isElderly
            ? [
          "Protein: Good",
          "Carbs: Good",
          "Fats: Good",
          "Keep eating like this!"
        ]
            : [
          "Protein: ${proteinPercentage.toStringAsFixed(1)}%",
          "Carbs: ${carbsPercentage.toStringAsFixed(1)}%",
          "Fats: ${fatPercentage.toStringAsFixed(1)}%",
          "Keep up the great work!"
        ],
        risks: [],
      ));
    }

    return suggestions;
  }

  // Get meal timing suggestions
  List<NutritionSuggestion> _getMealTimingSuggestions() {
    final suggestions = <NutritionSuggestion>[];
    final filteredMeals = _getFilteredMeals();

    if (filteredMeals.isEmpty || filteredMeals.length < 2) return suggestions;

    // Group meals by hour
    final mealHours = filteredMeals.map((meal) => meal.date.hour).toList();

    // Check if meals are evenly distributed
    if (mealHours.isNotEmpty) {
      mealHours.sort();
      final timeSpan = mealHours.last - mealHours.first;

      if (timeSpan < 8) {
        suggestions.add(NutritionSuggestion(
          title: "Meal Timing",
          message: _isElderly
              ? "Try smaller meals more often."
              : "Your meals are clustered within $timeSpan hours. Spreading them out can help maintain energy levels.",
          type: SuggestionType.info,
          icon: Icons.access_time_rounded,
          recommendations: _isElderly
              ? [
            "Eat small meals 4-5 times a day",
            "Don't skip meals",
            "Finish eating 2-3 hours before bed"
          ]
              : [
            "Aim for 3-4 hours between meals",
            "Add a small snack between main meals",
            "Don't skip breakfast to start metabolism",
            "Finish eating 2-3 hours before bedtime"
          ],
          risks: [],
        ));
      }
    }

    return suggestions;
  }

  // Get food diversity suggestions
  List<NutritionSuggestion> _getFoodDiversitySuggestions() {
    final suggestions = <NutritionSuggestion>[];
    final filteredMeals = _getFilteredMeals();

    if (filteredMeals.isEmpty || filteredMeals.length <= 3) return suggestions;

    // Count unique foods
    final uniqueFoods = filteredMeals.map((meal) => meal.foodName.toLowerCase()).toSet();

    if (uniqueFoods.length <= 3) {
      suggestions.add(NutritionSuggestion(
        title: "Food Variety",
        message: _isElderly
            ? "Try more different foods."
            : "You've eaten ${uniqueFoods.length} different foods. Variety ensures a wider range of nutrients.",
        type: SuggestionType.info,
        icon: Icons.diversity_3_rounded,
        recommendations: _isElderly
            ? [
          "Try a new vegetable this week",
          "Eat different proteins (fish, chicken, eggs)",
          "Add fruits like berries or oranges"
        ]
            : [
          "Try a new vegetable each week",
          "Rotate protein sources",
          "Experiment with different grains",
          "Add herbs and spices for flavor"
        ],
        risks: [],
      ));
    }

    return suggestions;
  }

  // Get all suggestions
  List<NutritionSuggestion> _getAllSuggestions() {
    final filteredMeals = _getFilteredMeals();
    if (filteredMeals.isEmpty) return [];

    return [
      ..._getCalorieSuggestions(),
      ..._getMacronutrientSuggestions(),
      ..._getMealTimingSuggestions(),
      ..._getFoodDiversitySuggestions(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingUserData) {
      return Scaffold(
        backgroundColor: Color(0xFFF8FAFB),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF2E96B2)),
        ),
      );
    }

    final filteredMeals = _getFilteredMeals();
    final allSuggestions = _getAllSuggestions();
    final isTimeBasedFilter = widget.filterType == 'Last 7 Days' ||
        widget.filterType == 'This Month' ||
        widget.filterType == 'All Time';

    return Scaffold(
      backgroundColor: Color(0xFFF8FAFB),
      appBar: AppBar(
        title: Text(
          _isElderly ? "Food Summary" : "Nutrition Analytics",
          style: TextStyle(fontSize: 16, color: Colors.white),
        ),
        backgroundColor: Color(0xFF2E96B2),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Personalization Header (Simplified for elderly)
            if (_userName != null || _userAge != null)
              _buildPersonalizedHeader(),

            // Summary Card
            _buildSummaryCard(),
            const SizedBox(height: 16),

            // Show content based on whether there are meals
            if (filteredMeals.isNotEmpty) ...[
              // Show analytics if there are meals AND it's a time-based filter
              if (isTimeBasedFilter)
                _buildAnalyticsSection()
              else
                _buildSuggestionsSection(allSuggestions),
            ] else ...[
              // Show "no data" suggestions section when there are no meals
              _buildNoDataSection(),
            ],

            const SizedBox(height: 20),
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
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 16),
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
      child: Row(
        children: [
          Icon(Icons.person_rounded, color: Color(0xFF2E96B2), size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isElderly
                      ? "Hello, ${_userName ?? 'User'}!"
                      : "Personalized Analysis${_userName != null ? ' for: $_userName' : ''}",
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey[800],
                  ),
                ),
                if (ageInfo.isNotEmpty && !_isElderly)
                  Text(
                    "Age-based recommendations$ageInfo",
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey[600],
                    ),
                  ),
                if (_isElderly)
                  Text(
                    "Your food summary is below:",
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey[600],
                    ),
                  ),
                if (_userAge == null && !_isElderly)
                  Text(
                    "⚠️ Set your age in profile for better recommendations",
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.orange,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard() {
    final filterDays = _calculateFilterDays();
    final shouldUseAverage = _shouldUseAverageValues();
    final filteredMeals = _getFilteredMeals();

    // If no meals, show "no data" summary
    if (filteredMeals.isEmpty) {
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
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Color(0xFF2E96B2).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.analytics_rounded, color: Color(0xFF2E96B2), size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isElderly ? "Food Summary" : "Nutrition Summary",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey[800],
                        ),
                      ),
                      Text(
                        _getFilterDescription(),
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey[600],
                        ),
                      ),
                      if (_userAge != null && !_isElderly)
                        Text(
                          "Daily goal: ${_dailyCalorieGoal.toInt()} kcal (age-adjusted)",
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
            const SizedBox(height: 16),

            // No Data Message
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.grey[50],
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.restaurant_menu_outlined,
                    size: 36,
                    color: Colors.grey[400],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    "No Meals Logged",
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey[700],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _isElderly
                        ? "Add meals to see your food summary"
                        : "Log meals to see your nutrition summary",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Placeholder progress bars (showing 0%)
            _buildProgressBar(
              label: shouldUseAverage ? "Average Calories" : "Calories",
              value: 0,
              goal: _dailyCalorieGoal,
              unit: "kcal",
              color: Colors.grey,
              percentage: 0,
              isAverage: shouldUseAverage,
              hasData: false,
            ),
            const SizedBox(height: 12),

            // Macronutrient Progress (placeholder)
            Row(
              children: [
                Expanded(
                  child: _buildMiniProgressBar(
                    label: "Protein",
                    value: 0,
                    goal: _dailyProteinGoal,
                    unit: "g",
                    color: Colors.blue,
                    percentage: 0,
                    isAverage: shouldUseAverage,
                    hasData: false,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildMiniProgressBar(
                    label: "Carbs",
                    value: 0,
                    goal: _dailyCarbsGoal,
                    unit: "g",
                    color: Colors.green,
                    percentage: 0,
                    isAverage: shouldUseAverage,
                    hasData: false,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildMiniProgressBar(
                    label: "Fat",
                    value: 0,
                    goal: _dailyFatGoal,
                    unit: "g",
                    color: Colors.amber,
                    percentage: 0,
                    isAverage: shouldUseAverage,
                    hasData: false,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    // Calculate appropriate values
    double displayCalories = _totalCalories;
    double displayProtein = _totalProtein;
    double displayCarbs = _totalCarbs;
    double displayFat = _totalFat;

    if (shouldUseAverage && filterDays > 0) {
      displayCalories = _totalCalories / filterDays;
      displayProtein = _totalProtein / filterDays;
      displayCarbs = _totalCarbs / filterDays;
      displayFat = _totalFat / filterDays;
    }

    // Calculate percentages of GOAL
    final double caloriePercentage =
    _totalCalories > 0 ? (displayCalories / _dailyCalorieGoal) * 100 : 0.0;
    final double proteinPercentage =
    _totalCalories > 0 ? (displayProtein / _dailyProteinGoal) * 100 : 0.0;
    final double carbsPercentage =
    _totalCalories > 0 ? (displayCarbs / _dailyCarbsGoal) * 100 : 0.0;
    final double fatPercentage =
    _totalCalories > 0 ? (displayFat / _dailyFatGoal) * 100 : 0.0;

    // Determine calorie status
    Color calorieStatusColor;
    String calorieStatusText = "";
    List<String> calorieRisks = [];

    if (caloriePercentage < 50) {
      calorieStatusColor = Colors.red;
      calorieStatusText = _isElderly ? "Too Little" : "Very Low Calories";
      calorieRisks = _getCalorieRisks(caloriePercentage);
    } else if (caloriePercentage > 150) {
      calorieStatusColor = Colors.red;
      calorieStatusText = _isElderly ? "Too Much" : "Very High Calories";
      calorieRisks = _getCalorieRisks(caloriePercentage);
    } else if (caloriePercentage > 120) {
      calorieStatusColor = Colors.orange;
      calorieStatusText = _isElderly ? "Bit High" : "Slightly High";
    } else if (caloriePercentage < 80) {
      calorieStatusColor = Colors.green;
      calorieStatusText = _isElderly ? "Bit Low" : "Slightly Low";
    } else {
      calorieStatusColor = Colors.green;
      calorieStatusText = _isElderly ? "Good" : "Good Balance";
    }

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
                child: Icon(Icons.analytics_rounded, color: Color(0xFF2E96B2), size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isElderly ? "Food Summary" : "Nutrition Summary",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey[800],
                      ),
                    ),
                    Text(
                      _getFilterDescription(),
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600],
                      ),
                    ),
                    if (_userAge != null && _totalCalories > 0 && !_isElderly)
                      Text(
                        shouldUseAverage
                            ? "Daily average: ${displayCalories.toInt()} / ${_dailyCalorieGoal.toInt()} kcal"
                            : "Daily goal: ${_dailyCalorieGoal.toInt()} kcal (age-adjusted)",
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
          const SizedBox(height: 16),

          // Calorie Status Alert (only if extreme)
          if (caloriePercentage < 50 || caloriePercentage > 150)
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: calorieStatusColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: calorieStatusColor.withOpacity(0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: calorieStatusColor,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        calorieStatusText,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: calorieStatusColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _isElderly
                        ? "Important for your health:"
                        : "Potential Health Risks:",
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey[800],
                    ),
                  ),
                  const SizedBox(height: 4),
                  // Show simplified risks for elderly
                  if (_isElderly) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.circle,
                            size: 6,
                            color: calorieStatusColor,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              caloriePercentage < 50
                                  ? "Can cause weakness and falls"
                                  : "Can cause weight gain and joint pain",
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.grey[700],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    // Full risks for non-elderly
                    ...calorieRisks.map((risk) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.circle,
                            size: 6,
                            color: calorieStatusColor,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              risk,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey[700],
                              ),
                            ),
                          ),
                        ],
                      ),
                    )),
                  ],
                ],
              ),
            ),

          // Calorie Progress
          _buildProgressBar(
            label: shouldUseAverage ?
            (_isElderly ? "Avg Calories" : "Average Calories") :
            "Calories",
            value: displayCalories,
            goal: _dailyCalorieGoal,
            unit: "kcal",
            color: caloriePercentage < 50 ? Colors.red :
            caloriePercentage > 150 ? Colors.red :
            caloriePercentage > 120 ? Colors.orange : Colors.green,
            percentage: caloriePercentage,
            isAverage: shouldUseAverage,
            hasData: _totalCalories > 0,
          ),
          const SizedBox(height: 12),

          // Macronutrient Progress
          Row(
            children: [
              Expanded(
                child: _buildMiniProgressBar(
                  label: "Protein",
                  value: displayProtein,
                  goal: _dailyProteinGoal,
                  unit: "g",
                  color: Colors.blue,
                  percentage: proteinPercentage,
                  isAverage: shouldUseAverage,
                  hasData: _totalCalories > 0,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildMiniProgressBar(
                  label: "Carbs",
                  value: displayCarbs,
                  goal: _dailyCarbsGoal,
                  unit: "g",
                  color: Colors.green,
                  percentage: carbsPercentage,
                  isAverage: shouldUseAverage,
                  hasData: _totalCalories > 0,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildMiniProgressBar(
                  label: "Fat",
                  value: displayFat,
                  goal: _dailyFatGoal,
                  unit: "g",
                  color: Colors.amber,
                  percentage: fatPercentage,
                  isAverage: shouldUseAverage,
                  hasData: _totalCalories > 0,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProgressBar({
    required String label,
    required double value,
    required double goal,
    required String unit,
    required Color color,
    required double percentage,
    required bool isAverage,
    required bool hasData,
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
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.grey[700],
              ),
            ),
            Text(
              hasData ? "${value.toInt()}/${goal.toInt()} $unit" : "No data",
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: hasData ? color : Colors.grey[400],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Stack(
          children: [
            Container(
              height: 8,
              decoration: BoxDecoration(
                color: Colors.grey[200],
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            if (hasData)
              Container(
                height: 8,
                width: percentage > 100 ? double.infinity : MediaQuery.of(context).size.width * (percentage / 100) * 0.8,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          hasData
              ? isAverage
              ? (_isElderly
              ? "${percentage.toInt()}% of goal (avg)"
              : "${percentage.toInt()}% of daily goal (average)")
              : (_isElderly
              ? "${percentage.toInt()}% of goal"
              : "${percentage.toInt()}% of daily goal")
              : (_isElderly
              ? "Add meals to see"
              : "Add meals to see your progress"),
          style: TextStyle(
            fontSize: 12,
            color: hasData ? Colors.grey[600] : Colors.grey[400],
          ),
        ),
      ],
    );
  }

  Widget _buildMiniProgressBar({
    required String label,
    required double value,
    required double goal,
    required String unit,
    required Color color,
    required double percentage,
    required bool isAverage,
    required bool hasData,
  }) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: hasData ? color : Colors.grey[400],
              ),
            ),
            Text(
              hasData
                  ? isAverage
                  ? "${value.toStringAsFixed(1)}$unit"
                  : "${value.toInt()}$unit"
                  : "--",
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: hasData ? Colors.grey[700] : Colors.grey[400],
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Container(
          height: 4,
          decoration: BoxDecoration(
            color: Colors.grey[200],
            borderRadius: BorderRadius.circular(2),
          ),
          child: hasData
              ? FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: percentage > 100 ? 1.0 : percentage / 100,
            child: Container(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          )
              : null,
        ),
      ],
    );
  }

  Widget _buildAnalyticsSection() {
    // Only show analytics if there's data
    if (_totalCalories <= 0) {
      return _buildNoDataSection();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Pie Chart Section (for everyone)
        Container(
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
              Text(
                _isElderly ? "Food Groups" : "Macronutrient Distribution",
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[800],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _isElderly
                    ? "Your food mix breakdown"
                    : "Calories from each macronutrient",
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey[600],
                ),
              ),
              const SizedBox(height: 16),

              // Pie Chart (only if there are calories)
              if (_pieChartData.isNotEmpty)
                SizedBox(
                  height: 300,
                  child: SfCircularChart(
                    series: <CircularSeries>[
                      PieSeries<NutritionData, String>(
                        dataSource: _pieChartData,
                        xValueMapper: (NutritionData data, _) => data.category,
                        yValueMapper: (NutritionData data, _) => data.value,
                        pointColorMapper: (NutritionData data, _) => data.color,
                        dataLabelMapper: (NutritionData data, _) =>
                        '${data.category}\n${((data.value / _totalCalories) * 100).toStringAsFixed(1)}%',
                        dataLabelSettings: const DataLabelSettings(
                          isVisible: true,
                          labelPosition: ChartDataLabelPosition.outside,
                          textStyle: TextStyle(fontSize: 12),
                        ),
                        explode: true,
                        explodeIndex: 0,
                      ),
                    ],
                    legend: Legend(
                      isVisible: true,
                      position: LegendPosition.bottom,
                      overflowMode: LegendItemOverflowMode.wrap,
                    ),
                    tooltipBehavior: TooltipBehavior(enable: true),
                  ),
                )
              else
                Container(
                  height: 200,
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.pie_chart_outline_rounded, size: 48, color: Colors.grey[400]),
                      SizedBox(height: 12),
                      Text(
                        _isElderly ? "No food data" : "No nutrition data available",
                        style: TextStyle(
                          fontSize: 16,
                          color: Colors.grey[500],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Trend Chart Section (for everyone)
        if (_trendData.isNotEmpty && _trendData.any((data) => data.calories > 0)) ...[
          Container(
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
                Text(
                  _isElderly ? "Food Trends" : "Calorie Trends",
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey[800],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _getTrendDescription(),
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey[600],
                  ),
                ),
                const SizedBox(height: 16),

                // Line Chart
                SizedBox(
                  height: 250,
                  child: SfCartesianChart(
                    primaryXAxis: CategoryAxis(),
                    primaryYAxis: NumericAxis(
                      title: AxisTitle(text: _isElderly ? 'Calories' : 'Calories'),
                      labelFormat: '{value} kcal',
                    ),
                    series: <CartesianSeries>[
                      LineSeries<CalorieTrendData, String>(
                        dataSource: _trendData,
                        xValueMapper: (CalorieTrendData data, _) => data.date,
                        yValueMapper: (CalorieTrendData data, _) => data.calories,
                        name: _isElderly ? 'Food' : 'Calories',
                        color: Color(0xFF2E96B2),
                        markerSettings: const MarkerSettings(isVisible: true),
                        dataLabelSettings: const DataLabelSettings(isVisible: false),
                      ),
                    ],
                    tooltipBehavior: TooltipBehavior(enable: true),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),
        ],

        // Suggestions Section
        _buildSuggestionsSection(_getAllSuggestions()),
      ],
    );
  }

  Widget _buildNoDataSection() {
    return Container(
      padding: const EdgeInsets.all(24),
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
        children: [
          Icon(
            Icons.restaurant_menu_outlined,
            size: 64,
            color: Colors.grey[400],
          ),
          const SizedBox(height: 16),
          Text(
            _isElderly ? "No Food Data" : "No Nutrition Data Available",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.grey[700],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _getNoDataMessage(),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey[600],
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Color(0xFF2E96B2),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () {
              // Navigate back to the NutritionMealPage
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(
                  builder: (context) => NutritionMealPage(userName: _userName),
                ),
                    (route) => false,
              );
            },
            child: Text(
              _isElderly ? "Add First Meal" : "Add Your First Meal",
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _getNoDataMessage() {
    switch (widget.filterType) {
      case 'Today':
        return _isElderly
            ? "You haven't added any meals today."
            : "You haven't logged any meals today. Add your first meal to start tracking your nutrition!";
      case 'Yesterday':
        return _isElderly
            ? "No meals yesterday."
            : "No meals were logged yesterday.";
      case 'Custom Date':
        return widget.selectedDate != null
            ? (_isElderly
            ? "No meals on ${DateFormat('MMM dd, yyyy').format(widget.selectedDate!)}"
            : "No meals logged on ${DateFormat('MMM dd, yyyy').format(widget.selectedDate!)}")
            : "No data for selected date.";
      case 'Last 7 Days':
        return _isElderly
            ? "No meals in last 7 days."
            : "No meals logged in the last 7 days.";
      case 'This Month':
        return _isElderly
            ? "No meals this month."
            : "No meals logged this month.";
      case 'All Time':
        return _isElderly
            ? "Add your first meal to see your food summary."
            : "No meals logged yet. Add your first meal to see your nutrition analytics!";
      default:
        return _isElderly
            ? "No food data."
            : "No nutrition data available for the selected filter.";
    }
  }

  Widget _buildSuggestionsSection(List<NutritionSuggestion> suggestions) {
    // Show empty state if no suggestions AND no calories
    if (suggestions.isEmpty) {
      final filteredMeals = _getFilteredMeals();
      if (filteredMeals.isEmpty) {
        return _buildNoDataSection();
      }

      // Only show "Great Nutrition Balance" if there are actual calories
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
          children: [
            Icon(
              Icons.check_circle_rounded,
              color: Colors.green,
              size: 48,
            ),
            const SizedBox(height: 12),
            Text(
              _isElderly
                  ? "Good Eating!"
                  : "Great Nutrition Balance!",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.green,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _isElderly
                  ? "You're eating well. Keep it up!"
                  : "Your nutrition looks well-balanced. Keep up the good work!",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey[600],
              ),
            ),
          ],
        ),
      );
    }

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
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Color(0xFF2E96B2).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.lightbulb_rounded, color: Color(0xFF2E96B2), size: 20),
              ),
              const SizedBox(width: 10),
              Text(
                _isElderly ? "Tips for You" : "Personalized Suggestions",
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[800],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            _isElderly
                ? "Simple tips for better health:"
                : "Based on your nutrition data, here are some recommendations:",
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey[600],
            ),
          ),
          const SizedBox(height: 16),

          // Suggestions List
          ...suggestions.map((suggestion) => _buildSuggestionCard(suggestion)),
        ],
      ),
    );
  }

  Widget _buildSuggestionCard(NutritionSuggestion suggestion) {
    Color cardColor;
    Color iconColor;

    switch (suggestion.type) {
      case SuggestionType.warning:
        cardColor = Colors.orange.shade50;
        iconColor = Colors.orange;
        break;
      case SuggestionType.info:
        cardColor = Colors.blue.shade50;
        iconColor = Colors.blue;
        break;
      case SuggestionType.success:
        cardColor = Colors.green.shade50;
        iconColor = Colors.green;
        break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: iconColor.withOpacity(0.2)),
      ),
      child: _isElderly
          ? _buildSimpleSuggestion(suggestion, cardColor, iconColor)
          : _buildDetailedSuggestion(suggestion, cardColor, iconColor),
    );
  }

  Widget _buildSimpleSuggestion(NutritionSuggestion suggestion, Color cardColor, Color iconColor) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(suggestion.icon, color: iconColor, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  suggestion.title,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[800],
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            suggestion.message,
            style: TextStyle(
              color: Colors.grey[700],
              fontSize: 12,
            ),
          ),
          if (suggestion.recommendations.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...suggestion.recommendations.take(3).map((recommendation) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.check_circle, color: Colors.green, size: 16),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      recommendation,
                      style: TextStyle(
                        color: Colors.grey[700],
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            )),
          ],
        ],
      ),
    );
  }

  Widget _buildDetailedSuggestion(NutritionSuggestion suggestion, Color cardColor, Color iconColor) {
    return ExpansionTile(
      tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      leading: Icon(suggestion.icon, color: iconColor),
      title: Text(
        suggestion.title,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: Colors.grey[800],
        ),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                suggestion.message,
                style: TextStyle(
                  color: Colors.grey[700],
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 12),

              // Show risks if available
              if (suggestion.risks.isNotEmpty) ...[
                Text(
                  "Potential Health Risks:",
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[800],
                  ),
                ),
                const SizedBox(height: 8),
                ...suggestion.risks.map((risk) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.warning_amber_rounded, color: Colors.red, size: 18),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          risk,
                          style: TextStyle(
                            color: Colors.red,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                )),
                const SizedBox(height: 12),
              ],

              if (suggestion.recommendations.isNotEmpty) ...[
                Text(
                  "Recommendations:",
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[800],
                  ),
                ),
                const SizedBox(height: 8),
                ...suggestion.recommendations.map((recommendation) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.chevron_right_rounded, color: iconColor, size: 20),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          recommendation,
                          style: TextStyle(
                            color: Colors.grey[700],
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                )),
              ],
            ],
          ),
        ),
      ],
    );
  }

  String _getFilterDescription() {
    switch (widget.filterType) {
      case 'Today':
        return _isElderly ? "Today's food" : "Today's nutrition analysis";
      case 'Yesterday':
        return _isElderly ? "Yesterday's food" : "Yesterday's nutrition analysis";
      case 'Custom Date':
        return widget.selectedDate != null
            ? (_isElderly
            ? "Food on ${DateFormat('MMM dd').format(widget.selectedDate!)}"
            : "Analysis for ${DateFormat('MMM dd, yyyy').format(widget.selectedDate!)}")
            : "Custom date";
      case 'Last 7 Days':
        return _isElderly
            ? "Last 7 days (average)"
            : "7-day nutrition trend analysis (showing daily averages)";
      case 'This Month':
        return _isElderly
            ? "This month (average)"
            : "Monthly nutrition overview (showing daily averages)";
      case 'All Time':
        return _isElderly
            ? "All time (average)"
            : "Complete nutrition history (showing daily averages)";
      default:
        return _isElderly ? "Food analysis" : "Nutrition analysis";
    }
  }

  String _getTrendDescription() {
    switch (widget.filterType) {
      case 'Last 7 Days':
        return _isElderly
            ? "Your food over the past week"
            : "Daily calorie intake over the past week";
      case 'This Month':
        return _isElderly
            ? "Your food this month"
            : "Daily calorie intake this month";
      case 'All Time':
        return _isElderly
            ? "Your food over time"
            : "Monthly average calorie intake";
      default:
        return _isElderly
            ? "Your food trends"
            : "Calorie trend";
    }
  }
}

// Data Models for Analytics (Keep these separate from MealLog)
class NutritionData {
  final String category;
  final double value;
  final Color color;

  NutritionData(this.category, this.value, this.color);
}

class CalorieTrendData {
  final String date;
  final double calories;

  CalorieTrendData(this.date, this.calories);
}

class NutritionSuggestion {
  final String title;
  final String message;
  final SuggestionType type;
  final IconData icon;
  final List<String> recommendations;
  final List<String> risks;

  NutritionSuggestion({
    required this.title,
    required this.message,
    required this.type,
    required this.icon,
    required this.recommendations,
    this.risks = const [],
  });
}

enum SuggestionType {
  warning,
  info,
  success,
}