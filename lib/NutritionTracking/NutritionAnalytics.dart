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
          _dailyCalorieGoal = 2000.0;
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
          final ageString = userData['UserAge']?.toString() ?? '';
          _userAge = int.tryParse(ageString);
          _dailyCalorieGoal = _calculateAgeBasedCalorieGoal(_userAge);
          _isLoadingUserData = false;
        });
      } else {
        setState(() {
          _isLoadingUserData = false;
          _dailyCalorieGoal = 2000.0;
        });
      }
    } catch (e) {
      print('Error fetching user data: $e');
      setState(() {
        _isLoadingUserData = false;
        _dailyCalorieGoal = 2000.0;
      });
    }

    _calculateStatistics();
    _prepareChartData();
  }

  double _calculateAgeBasedCalorieGoal(int? age) {
    if (age == null) return 2000.0;

    if (age <= 2) return 1000.0;
    if (age <= 8) return 1400.0;
    if (age <= 13) return 2000.0;
    if (age <= 18) return 2400.0;
    if (age <= 30) return 2200.0;
    if (age <= 50) return 2000.0;
    if (age <= 65) return 1800.0;
    return 1600.0;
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

    _totalCalories = 0;
    _totalProtein = 0;
    _totalCarbs = 0;
    _totalFat = 0;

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
    if (_totalCalories > 0) {
      _pieChartData = [
        NutritionData('Protein', _totalProtein * 4, Colors.blue),
        NutritionData('Carbs', _totalCarbs * 4, Colors.green),
        NutritionData('Fat', _totalFat * 9, Colors.amber),
      ];
    } else {
      _pieChartData = [];
    }

    if (widget.filterType == 'Last 7 Days') {
      _trendData = _prepareLast7DaysTrendData();
    } else if (widget.filterType == 'This Month') {
      _trendData = _prepareMonthlyTrendData();
    } else if (widget.filterType == 'All Time') {
      _trendData = _prepareAllTimeTrendData();
    } else {
      _trendData = [];
    }
  }

  List<CalorieTrendData> _prepareLast7DaysTrendData() {
    final List<CalorieTrendData> trendData = [];
    final now = DateTime.now();

    for (int i = 6; i >= 0; i--) {
      final date = now.subtract(Duration(days: i));
      final formattedDate = DateFormat('MMM dd').format(date);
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
      if (date.isAfter(now)) break;

      final formattedDate = DateFormat('MMM dd').format(date);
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

    final Map<String, double> monthlyCalories = {};

    for (var meal in allMeals) {
      final monthYear = DateFormat('MMM yyyy').format(meal.date);
      monthlyCalories[monthYear] = (monthlyCalories[monthYear] ?? 0) + meal.calories;
    }

    final sortedMonths = monthlyCalories.keys.toList()
      ..sort((a, b) => DateFormat('MMM yyyy').parse(a).compareTo(DateFormat('MMM yyyy').parse(b)));

    final displayMonths = sortedMonths.length > 12 ? sortedMonths.sublist(sortedMonths.length - 12) : sortedMonths;

    for (var month in displayMonths) {
      trendData.add(CalorieTrendData(month, monthlyCalories[month]!));
    }

    return trendData;
  }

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
        final allMeals = widget.mealLogs.entries.expand((entry) => entry.value).toList();
        if (allMeals.isEmpty) return 1;

        final dates = allMeals.map((meal) => meal.date).toList();
        dates.sort();
        final earliestDate = dates.first;
        final latestDate = dates.last;

        final daysDifference = latestDate.difference(earliestDate).inDays + 1;
        return daysDifference > 0 ? daysDifference : 1;
      default:
        return 1;
    }
  }

  bool _shouldUseAverageValues() {
    return widget.filterType == 'Last 7 Days' ||
        widget.filterType == 'This Month' ||
        widget.filterType == 'All Time';
  }

  List<NutritionSuggestion> _getCalorieSuggestions() {
    final suggestions = <NutritionSuggestion>[];
    if (_totalCalories <= 0) return suggestions;

    final filterDays = _calculateFilterDays();
    final shouldUseAverage = _shouldUseAverageValues();

    double displayCalories = _totalCalories;
    if (shouldUseAverage) {
      displayCalories = _totalCalories / filterDays;
    }

    final caloriePercentage = (displayCalories / _dailyCalorieGoal) * 100;

    final (title, message, recommendations) = _getAgeSpecificCalorieAdvice(
      caloriePercentage,
      displayCalories,
      _userAge,
      shouldUseAverage,
    );

    if (title.isNotEmpty) {
      // Determine suggestion type based on calorie percentage
      SuggestionType suggestionType;
      IconData suggestionIcon;

      if (caloriePercentage < 50) {
        suggestionType = SuggestionType.warning;
        suggestionIcon = Icons.warning_rounded;
      } else if (caloriePercentage >= 50 && caloriePercentage < 80) {
        suggestionType = SuggestionType.info;
        suggestionIcon = Icons.info_rounded;
      } else if (caloriePercentage >= 80 && caloriePercentage <= 100) {
        suggestionType = SuggestionType.success;
        suggestionIcon = Icons.check_circle_rounded;
      } else if (caloriePercentage > 100 && caloriePercentage <= 120) {
        suggestionType = SuggestionType.info;
        suggestionIcon = Icons.info_rounded;
      } else { // > 120%
        suggestionType = SuggestionType.warning;
        suggestionIcon = Icons.warning_rounded;
      }

      suggestions.add(NutritionSuggestion(
        title: title,
        message: message,
        type: suggestionType,
        icon: suggestionIcon,
        recommendations: recommendations,
      ));
    }

    return suggestions;
  }

  (String, String, List<String>) _getAgeSpecificCalorieAdvice(
      double caloriePercentage,
      double displayCalories,
      int? age,
      bool isAverage,
      ) {
    String title = "";
    String message = "";
    List<String> recommendations = [];

    final calorieText = isAverage
        ? "${displayCalories.toInt()} kcal daily"
        : "${displayCalories.toInt()} kcal";
    final percentageText = "(${caloriePercentage.toInt()}% of goal)";

    // Check if user is elderly (65+)
    final isElderly = age != null && age >= 65;

    if (age == null || age < 18) {
      // For children and teenagers - detailed with risks
      if (caloriePercentage < 50) {
        title = "⚠️ Critically Low Calorie Intake";
        message = "As a ${_getAgeGroupDescription(age)}, your $calorieText is $percentageText. This is dangerously low for proper growth and development.";
        recommendations = [
          "⚠️ Potential risks: Stunted growth, developmental delays, weakened immune system, nutrient deficiencies, learning difficulties, fatigue",
          "Schedule a pediatrician appointment immediately",
          "Add energy-dense foods like nut butters, avocados, and whole milk dairy",
          "Consider nutritional supplements under medical supervision",
          "Small, frequent meals every 2-3 hours",
          "Include high-calorie smoothies with banana, oats, and honey"
        ];
      } else if (caloriePercentage >= 50 && caloriePercentage < 80) {
        title = "Low Calorie Intake for Growth";
        message = "Your $calorieText is $percentageText. This may be insufficient for optimal growth and development.";
        recommendations = [
          "⚠️ Potential risks: Slower growth rate, reduced energy levels, possible nutrient deficiencies, lower resistance to illness",
          "Increase portion sizes gradually",
          "Add healthy snacks between meals",
          "Include nutrient-dense foods like eggs, cheese, and whole grains",
          "Ensure adequate protein intake for muscle development"
        ];
      } else if (caloriePercentage > 100 && caloriePercentage <= 120) {
        title = "Slightly High Calorie Intake";
        message = "Your $calorieText is $percentageText. This is above your recommended intake.";
        recommendations = [
          "Monitor portion sizes",
          "Focus on nutrient-dense foods",
          "Increase physical activity",
          "Limit sugary snacks and drinks"
        ];
      } else if (caloriePercentage > 120) {
        title = "⚠️ Excessive Calorie Intake";
        message = "Your $calorieText is $percentageText. This excessive intake poses health risks.";

        String riskMessage;
        if (age == null) {
          riskMessage = "⚠️ Potential risks: Childhood obesity, early onset type 2 diabetes, fatty liver disease, hypertension, joint problems, and psychological impacts";
        } else if (age <= 8) {
          riskMessage = "⚠️ Potential risks: Childhood obesity, early onset of type 2 diabetes, fatty liver disease, early puberty, bullying risk, and low self-esteem";
        } else {
          riskMessage = "⚠️ Potential risks: Adolescent obesity, metabolic syndrome, bone development issues, sleep apnea, and increased cardiovascular risk";
        }

        recommendations = [
          riskMessage,
          "Focus on nutrient-dense rather than empty-calorie foods",
          "Include plenty of fruits and vegetables",
          "Stay active with age-appropriate exercise",
          "Limit sugary drinks and processed snacks",
          "Consult with a pediatric nutritionist"
        ];
      } else if (caloriePercentage >= 80 && caloriePercentage <= 100) {
        title = "Excellent Nutrition for Growth";
        message = "Perfect! Your $calorieText supports healthy growth and development.";
        recommendations = [
          "Maintain this balanced approach",
          "Continue with regular physical activity",
          "Include calcium-rich foods for bone health",
          "Eat a variety of colorful fruits and vegetables"
        ];
      }
    } else if (isElderly) {
      // For elderly users - SIMPLIFIED
      if (caloriePercentage < 50) {
        title = "Too Few Calories";
        message = "Your $calorieText is $percentageText. Too low for health.";
        recommendations = [
          "Add easy-to-eat foods",
          "Small meals, 5-6 times daily",
          "Include protein at meals"
        ];
      } else if (caloriePercentage >= 50 && caloriePercentage < 80) {
        title = "Low Calories";
        message = "Your $calorieText is $percentageText. May be too low.";
        recommendations = [
          "Add nutrient-rich foods",
          "Eat more frequently",
          "Drink enough water"
        ];
      } else if (caloriePercentage > 100 && caloriePercentage <= 120) {
        title = "Slightly High Calories";
        message = "Your $calorieText is $percentageText. Above your goal.";
        recommendations = [
          "Choose nutrient-dense foods",
          "Eat smaller portions",
          "Stay gently active"
        ];
      } else if (caloriePercentage > 120) {
        title = "Too Many Calories";
        message = "Your $calorieText is $percentageText. Can harm health.";
        recommendations = [
          "Focus on nutrient density over quantity",
          "Practice portion control",
          "Increase gentle activity"
        ];
      } else if (caloriePercentage >= 80 && caloriePercentage <= 100) {
        title = "Good Calories";
        message = "Your $calorieText is ideal for healthy aging.";
        recommendations = [
          "Keep balanced meals",
          "Include colorful foods",
          "Stay socially active"
        ];
      }
    } else {
      // For adults (18-64) - DETAILED with risks
      if (caloriePercentage < 50) {
        title = "⚠️ Dangerously Low Calorie Intake";
        message = "Your $calorieText is $percentageText. This severe restriction can lead to serious health complications.";
        recommendations = [
          "⚠️ Potential risks: Severe nutrient deficiencies, muscle wasting, hormonal imbalances, metabolic slowdown, electrolyte disturbances, gallstones, hair loss, infertility, increased eating disorder risk",
          "Seek medical attention immediately if this is unintentional",
          "Gradually increase calorie intake by 200-300 kcal per week",
          "Focus on nutrient-dense whole foods",
          "Include healthy fats like nuts, seeds, and avocado",
          "Consider consulting a registered dietitian",
          "Monitor for signs of malnutrition: fatigue, dizziness, hair loss"
        ];
      } else if (caloriePercentage >= 50 && caloriePercentage < 80) {
        title = "Low Calorie Intake";
        message = "Your $calorieText is $percentageText. This may be insufficient for maintaining optimal health and energy levels.";
        recommendations = [
          "⚠️ Potential risks: Fatigue, reduced metabolic rate, nutrient deficiencies, muscle loss, poor concentration, weakened immune function, menstrual irregularities in women",
          "Increase portion sizes at meals",
          "Add healthy snacks between meals",
          "Include energy-dense foods like nuts, seeds, and whole grains",
          "Ensure adequate protein intake for satiety and muscle preservation",
          "Monitor energy levels and adjust accordingly"
        ];
      } else if (caloriePercentage > 100 && caloriePercentage <= 120) {
        title = "Moderately High Calorie Intake";
        message = "Your $calorieText is $percentageText. This exceeds your daily goal and may lead to gradual weight gain.";
        recommendations = [
          "⚠️ Consistently exceeding calorie goals can lead to weight gain over time",
          "Practice portion control at meals",
          "Choose whole foods over processed options",
          "Increase daily physical activity",
          "Track food intake more carefully",
          "Limit high-calorie beverages"
        ];
      } else if (caloriePercentage > 120) {
        title = "⚠️ High Calorie Intake - Health Risk Alert";
        message = "Your $calorieText is $percentageText. This excessive intake significantly increases risk of chronic diseases.";
        recommendations = [
          "⚠️ Potential risks: Weight gain, increased cardiovascular disease risk, type 2 diabetes, hypertension, metabolic syndrome, fatty liver disease, and certain cancers",
          "Focus on nutrient-dense foods over empty calories",
          "Increase physical activity level",
          "Practice portion control and mindful eating",
          "Limit processed foods and sugary beverages",
          "Include plenty of fiber-rich vegetables",
          "Consider tracking food intake more closely"
        ];
      } else if (caloriePercentage >= 80 && caloriePercentage <= 100) {
        title = "Excellent Calorie Balance";
        message = "Perfect! Your $calorieText supports optimal health and energy levels.";
        recommendations = [
          "Maintain this balanced approach",
          "Continue with regular physical activity",
          "Focus on food quality and variety",
          "Stay hydrated throughout the day"
        ];
      }
    }

    return (title, message, recommendations);
  }

  List<NutritionSuggestion> _getMacronutrientSuggestions() {
    final suggestions = <NutritionSuggestion>[];
    if (_totalCalories <= 0) return suggestions;

    final filterDays = _calculateFilterDays();
    final shouldUseAverage = _shouldUseAverageValues();

    double displayProtein = _totalProtein;
    double displayCarbs = _totalCarbs;
    double displayFat = _totalFat;

    if (shouldUseAverage) {
      displayProtein = _totalProtein / filterDays;
      displayCarbs = _totalCarbs / filterDays;
      displayFat = _totalFat / filterDays;
    }

    final proteinCalories = displayProtein * 4;
    final carbsCalories = displayCarbs * 4;
    final fatCalories = displayFat * 9;
    final totalMacroCalories = proteinCalories + carbsCalories + fatCalories;

    final proteinPercentage = totalMacroCalories > 0 ? (proteinCalories / totalMacroCalories) * 100 : 0;
    final carbsPercentage = totalMacroCalories > 0 ? (carbsCalories / totalMacroCalories) * 100 : 0;
    final fatPercentage = totalMacroCalories > 0 ? (fatCalories / totalMacroCalories) * 100 : 0;

    double minProteinPct = 15.0;
    double maxProteinPct = 25.0;

    if (_userAge != null) {
      if (_userAge! >= 65) {
        minProteinPct = 20.0;
        maxProteinPct = 30.0;
      }
    }

    final isElderly = _userAge != null && _userAge! >= 65;

    if (proteinPercentage < minProteinPct) {
      final message = isElderly
          ? "Protein is ${proteinPercentage.toStringAsFixed(0)}% of calories. Need more for muscle."
          : "Protein is only ${proteinPercentage.toStringAsFixed(0)}% of calories (recommended: ${minProteinPct.toInt()}-${maxProteinPct.toInt()}%).";

      suggestions.add(NutritionSuggestion(
        title: isElderly ? "Add More Protein" : "Increase Protein Intake",
        message: message,
        type: SuggestionType.info,
        icon: Icons.fitness_center_rounded,
        recommendations: isElderly
            ? [
          "Eggs and yogurt",
          "Ground meat or fish",
          "Protein powder in drinks"
        ]
            : [
          "⚠️ Insufficient protein can lead to muscle loss, fatigue, and weakened immunity",
          "Add lean protein sources like chicken, fish, or tofu",
          "Include Greek yogurt or cottage cheese as snacks",
          "Add protein powder to smoothies or oatmeal",
          "Try eggs, beans, or lentils in your meals"
        ],
      ));
    } else if (proteinPercentage > maxProteinPct) {
      suggestions.add(NutritionSuggestion(
        title: "High Protein Intake",
        message: "Protein is ${proteinPercentage.toStringAsFixed(0)}% of calories. Consider balancing with other macros.",
        type: SuggestionType.info,
        icon: Icons.info_rounded,
        recommendations: isElderly
            ? [
          "Balance with healthy carbs",
          "Include more vegetables",
          "Stay well-hydrated"
        ]
            : [
          "⚠️ Excess protein can strain kidneys and lead to nutrient imbalances",
          "Balance with healthy carbs like whole grains",
          "Include more fruits and vegetables",
          "Ensure adequate fiber intake",
          "Stay well-hydrated"
        ],
      ));
    }

    if (carbsPercentage < 40) {
      suggestions.add(NutritionSuggestion(
        title: isElderly ? "Add Healthy Carbs" : "Consider More Complex Carbs",
        message: "Carbs are ${carbsPercentage.toStringAsFixed(0)}% of calories${isElderly ? "" : " (recommended: 45-65%)"}.",
        type: SuggestionType.info,
        icon: Icons.energy_savings_leaf_rounded,
        recommendations: isElderly
            ? [
          "Whole grains",
          "Fruits",
          "Starchy vegetables"
        ]
            : [
          "⚠️ Low carb intake can cause fatigue, brain fog, and exercise intolerance",
          "Add whole grains like brown rice or quinoa",
          "Include more fruits and starchy vegetables",
          "Try oats or whole grain bread",
          "Add beans or lentils for fiber and carbs"
        ],
      ));
    }

    if (fatPercentage < 20) {
      suggestions.add(NutritionSuggestion(
        title: "Add Healthy Fats",
        message: "Fats are ${fatPercentage.toStringAsFixed(0)}% of calories${isElderly ? "" : " (recommended: 20-35%)"}.",
        type: SuggestionType.info,
        icon: Icons.water_drop_rounded,
        recommendations: isElderly
            ? [
          "Avocado",
          "Nuts and seeds",
          "Olive oil"
        ]
            : [
          "⚠️ Insufficient fat can lead to hormone imbalances, dry skin, and poor nutrient absorption",
          "Add avocado to meals or snacks",
          "Include nuts and seeds",
          "Use olive oil for cooking",
          "Try fatty fish like salmon for omega-3s"
        ],
      ));
    }

    if (proteinPercentage >= minProteinPct && proteinPercentage <= maxProteinPct &&
        carbsPercentage >= 45 && carbsPercentage <= 65 &&
        fatPercentage >= 20 && fatPercentage <= 35) {

      suggestions.add(NutritionSuggestion(
        title: "Excellent Macronutrient Balance",
        message: isElderly
            ? "Your nutrients are well balanced."
            : "Your macronutrient distribution is well-balanced! Perfect for optimal health.",
        type: SuggestionType.success,
        icon: Icons.star_rounded,
        recommendations: [
          "Protein: ${proteinPercentage.toStringAsFixed(0)}%",
          "Carbs: ${carbsPercentage.toStringAsFixed(0)}%",
          "Fats: ${fatPercentage.toStringAsFixed(0)}%",
          isElderly ? "Keep it up!" : "This balance supports energy, muscle maintenance, and overall health!"
        ],
      ));
    }

    return suggestions;
  }

  List<NutritionSuggestion> _getMealTimingSuggestions() {
    final suggestions = <NutritionSuggestion>[];
    final filteredMeals = _getFilteredMeals();

    if (filteredMeals.isEmpty || filteredMeals.length < 2) return suggestions;

    final mealHours = filteredMeals.map((meal) => meal.date.hour).toList();

    if (mealHours.isNotEmpty) {
      mealHours.sort();
      final timeSpan = mealHours.last - mealHours.first;

      if (timeSpan < 8) {
        final isElderly = _userAge != null && _userAge! >= 65;

        suggestions.add(NutritionSuggestion(
          title: "Consider Meal Timing",
          message: "Your meals are clustered within $timeSpan hours. Spreading them out can help maintain energy levels.",
          type: SuggestionType.info,
          icon: Icons.access_time_rounded,
          recommendations: isElderly
              ? [
            "Consider smaller, more frequent meals",
            "Add a small snack between meals",
            "Don't skip breakfast",
            "Finish eating 2-3 hours before bedtime"
          ]
              : [
            "⚠️ Clustered meals can cause energy crashes, overeating, and poor nutrient absorption",
            "Aim for 3-4 hours between meals for steady energy",
            "Add a small snack between main meals",
            "Don't skip breakfast to jumpstart metabolism",
            "Finish eating 2-3 hours before bedtime for better sleep"
          ],
        ));
      }
    }

    return suggestions;
  }

  List<NutritionSuggestion> _getFoodDiversitySuggestions() {
    final suggestions = <NutritionSuggestion>[];
    final filteredMeals = _getFilteredMeals();

    if (filteredMeals.isEmpty || filteredMeals.length <= 3) return suggestions;

    final uniqueFoods = filteredMeals.map((meal) => meal.foodName.toLowerCase()).toSet();

    if (uniqueFoods.length <= 3) {
      final isElderly = _userAge != null && _userAge! >= 65;

      suggestions.add(NutritionSuggestion(
        title: "Increase Food Variety",
        message: isElderly
            ? "You ate ${uniqueFoods.length} different foods. More variety is better."
            : "You've eaten ${uniqueFoods.length} different foods. Variety ensures a wider range of nutrients.",
        type: SuggestionType.info,
        icon: Icons.diversity_3_rounded,
        recommendations: isElderly
            ? [
          "Include colorful vegetables",
          "Rotate protein sources",
          "Try different grains"
        ]
            : [
          "⚠️ Limited food variety can lead to nutrient deficiencies and food boredom",
          "Try a new vegetable each week for diverse phytonutrients",
          "Rotate protein sources (animal and plant-based) for complete amino acids",
          "Experiment with different whole grains for varied fiber types",
          "Add herbs and spices for flavor and additional health benefits"
        ],
      ));
    }

    return suggestions;
  }

  List<NutritionSuggestion> _getAllSuggestions() {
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

    final allSuggestions = _getAllSuggestions();
    final isTimeBasedFilter = widget.filterType == 'Last 7 Days' ||
        widget.filterType == 'This Month' ||
        widget.filterType == 'All Time';

    return Scaffold(
      backgroundColor: Color(0xFFF8FAFB),
      appBar: AppBar(
        title: Text(
          "Nutrition Summary",
          style: TextStyle(fontSize: 18, color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Color(0xFF2E96B2),
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_userName != null || _userAge != null)
              _buildPersonalizedHeader(),

            _buildSummaryCard(),
            const SizedBox(height: 16),

            if (isTimeBasedFilter && _totalCalories > 0)
              _buildAnalyticsSection()
            else
              _buildSuggestionsSection(allSuggestions),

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
      ageInfo = " • ${_userAge} years ($ageGroup)";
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
          Icon(Icons.person_rounded, color: Color(0xFF2E96B2), size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _userName != null ? "For $_userName" : "Your Analysis",
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey[800],
                  ),
                ),
                if (ageInfo.isNotEmpty)
                  Text(
                    "Age-based advice$ageInfo",
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey[600],
                    ),
                  ),
                if (_userAge == null)
                  Text(
                    "Set your age in profile for personalized advice",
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

    final double caloriePercentage =
    _totalCalories > 0 ? (displayCalories / _dailyCalorieGoal) * 100 : 0.0;
    final double proteinPercentage =
    _totalCalories > 0 ? (displayProtein / _dailyProteinGoal) * 100 : 0.0;
    final double carbsPercentage =
    _totalCalories > 0 ? (displayCarbs / _dailyCarbsGoal) * 100 : 0.0;
    final double fatPercentage =
    _totalCalories > 0 ? (displayFat / _dailyFatGoal) * 100 : 0.0;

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
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Color(0xFF2E96B2).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.analytics_rounded, color: Color(0xFF2E96B2), size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Daily Summary",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey[800],
                      ),
                    ),
                    Text(
                      _getFilterDescription(),
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey[600],
                      ),
                    ),
                    if (_userAge != null && _totalCalories > 0)
                      Text(
                        shouldUseAverage
                            ? "Avg: ${displayCalories.toInt()}/${_dailyCalorieGoal.toInt()} kcal"
                            : "Goal: ${_dailyCalorieGoal.toInt()} kcal (age-adjusted)",
                        style: TextStyle(
                          fontSize: 13,
                          color: Color(0xFF2E96B2),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          _buildProgressBar(
            label: shouldUseAverage ? "Avg Calories" : "Calories",
            value: displayCalories,
            goal: _dailyCalorieGoal,
            unit: "kcal",
            color: Colors.red, // Always red now
            percentage: caloriePercentage > 100 ? 100.0 : caloriePercentage,
            isAverage: shouldUseAverage,
            hasData: _totalCalories > 0,
          ),
          const SizedBox(height: 16),

          Row(
            children: [
              Expanded(
                child: _buildMiniProgressBar(
                  label: "Protein",
                  value: displayProtein,
                  goal: _dailyProteinGoal,
                  unit: "g",
                  color: Colors.blue,
                  percentage: proteinPercentage > 100 ? 100.0 : proteinPercentage,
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
                  percentage: carbsPercentage > 100 ? 100.0 : carbsPercentage,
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
                  percentage: fatPercentage > 100 ? 100.0 : fatPercentage,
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
    final isOverGoal = value > goal;
    final displayPercentage = isOverGoal ? 100.0 : percentage;
    final displayColor = isOverGoal ? Colors.red : color;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Colors.grey[700],
              ),
            ),
            Text(
              hasData
                  ? "${value.toInt()}$unit"
                  : "No data",
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: hasData ? displayColor : Colors.grey[400],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Stack(
          children: [
            Container(
              height: 10,
              decoration: BoxDecoration(
                color: Colors.grey[200],
                borderRadius: BorderRadius.circular(5),
              ),
            ),
            if (hasData)
              Container(
                height: 10,
                width: displayPercentage > 100
                    ? double.infinity
                    : MediaQuery.of(context).size.width * (displayPercentage / 100) * 0.8,
                decoration: BoxDecoration(
                  color: displayColor,
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          hasData
              ? isAverage
              ? "${displayPercentage.toInt()}% of goal (average)"
              : "${displayPercentage.toInt()}% of goal"
              : "Add meals to see progress",
          style: TextStyle(
            fontSize: 14,
            color: hasData ? (isOverGoal ? Colors.red : Colors.grey[600]) : Colors.grey[400],
            fontWeight: isOverGoal ? FontWeight.bold : FontWeight.normal,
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
    final isOverGoal = value > goal;
    final displayPercentage = isOverGoal ? 100.0 : percentage;
    final displayColor = isOverGoal ? Colors.red : color;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label.substring(0, 1),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: hasData ? displayColor : Colors.grey[400],
              ),
            ),
            Text(
              hasData
                  ? "${value.toInt()}$unit"
                  : "--",
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: hasData ? Colors.grey[700] : Colors.grey[400],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          height: 6,
          decoration: BoxDecoration(
            color: Colors.grey[200],
            borderRadius: BorderRadius.circular(3),
          ),
          child: hasData
              ? FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: displayPercentage > 100 ? 1.0 : displayPercentage / 100,
            child: Container(
              decoration: BoxDecoration(
                color: displayColor,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          )
              : null,
        ),
      ],
    );
  }

  Widget _buildAnalyticsSection() {
    if (_totalCalories <= 0) {
      return _buildNoDataSection();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
                "Nutrient Breakdown",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[800],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                "Calories from each type",
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey[600],
                ),
              ),
              const SizedBox(height: 16),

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
                        '${data.category}\n${((data.value / _totalCalories) * 100).toStringAsFixed(0)}%',
                        dataLabelSettings: const DataLabelSettings(
                          isVisible: true,
                          labelPosition: ChartDataLabelPosition.outside,
                          textStyle: TextStyle(fontSize: 14),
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
                        "No data yet",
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
                  "Calorie Trends",
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey[800],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _getTrendDescription(),
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey[600],
                  ),
                ),
                const SizedBox(height: 16),

                SizedBox(
                  height: 250,
                  child: SfCartesianChart(
                    primaryXAxis: CategoryAxis(),
                    primaryYAxis: NumericAxis(
                      title: AxisTitle(text: 'Calories'),
                      labelFormat: '{value} kcal',
                    ),
                    series: <CartesianSeries>[
                      LineSeries<CalorieTrendData, String>(
                        dataSource: _trendData,
                        xValueMapper: (CalorieTrendData data, _) => data.date,
                        yValueMapper: (CalorieTrendData data, _) => data.calories,
                        name: 'Calories',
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
              blurRadius:12,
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
              "No Data Yet",
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.grey[700],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _getNoDataMessage(),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Color(0xFF2E96B2),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                Navigator.pop(context);
              },
              child: Text(
                "Add First Meal",
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        )
    );
  }

  String _getNoDataMessage() {
    switch (widget.filterType) {
      case 'Today':
        return "Add your first meal today to start tracking.";
      case 'Yesterday':
        return "No meals yesterday.";
      case 'Custom Date':
        return widget.selectedDate != null
            ? "No meals on ${DateFormat('MMM dd').format(widget.selectedDate!)}"
            : "No data.";
      case 'Last 7 Days':
        return "No meals in the last 7 days.";
      case 'This Month':
        return "No meals this month.";
      case 'All Time':
        return "Add your first meal to see your nutrition.";
      default:
        return "No data for selected filter.";
    }
  }

  Widget _buildSuggestionsSection(List<NutritionSuggestion> suggestions) {
    final isElderly = _userAge != null && _userAge! >= 65;

    if (suggestions.isEmpty) {
      if (_totalCalories <= 0) {
        return _buildNoDataSection();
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
            Icon(
              Icons.check_circle_rounded,
              color: Colors.green,
              size: 48,
            ),
            const SizedBox(height: 12),
            Text(
              isElderly
                  ? "Great Nutrition!"
                  : "Excellent Nutrition Balance!",
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.green,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isElderly
                  ? "Your nutrition supports healthy aging."
                  : "Your nutrition is well-balanced and supports optimal health!",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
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
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Color(0xFF2E96B2).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.lightbulb_rounded, color: Color(0xFF2E96B2), size: 24),
              ),
              const SizedBox(width: 12),
              Text(
                "Personalized Suggestions",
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
            isElderly
                ? "Based on your age and nutrition data:"
                : "Based on your age and nutrition data, here are personalized recommendations and risk assessments:",
            style: TextStyle(
              fontSize: 16,
              color: Colors.grey[600],
            ),
          ),
          const SizedBox(height: 16),

          ...suggestions.map((suggestion) => _buildSuggestionCard(suggestion, isElderly)),
        ],
      ),
    );
  }

  Widget _buildSuggestionCard(NutritionSuggestion suggestion, bool isElderly) {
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
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        leading: Icon(suggestion.icon, color: iconColor, size: 24),
        title: Text(
          suggestion.title.replaceAll('⚠️', '').trim(),
          style: TextStyle(
            fontSize: 16,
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
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 12),
                if (suggestion.recommendations.isNotEmpty) ...[
                  Text(
                    isElderly ? "Tips:" : "Recommendations & Risks:",
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey[800],
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...suggestion.recommendations.map((recommendation) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // For elderly: simple checkmark, for others: warning icon for risks
                        isElderly
                            ? Icon(Icons.check_circle_outline_rounded, color: iconColor, size: 20)
                            : recommendation.startsWith('⚠️')
                            ? Icon(Icons.warning_amber_rounded, color: Colors.red, size: 18)
                            : Icon(Icons.check_circle_outline_rounded, color: iconColor, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            // Remove warning emoji for display
                            recommendation.startsWith('⚠️')
                                ? recommendation.substring(2).trim()
                                : recommendation,
                            style: TextStyle(
                              color: !isElderly && recommendation.startsWith('⚠️')
                                  ? Colors.red
                                  : Colors.grey[700],
                              fontSize: 15,
                              fontWeight: !isElderly && recommendation.startsWith('⚠️')
                                  ? FontWeight.w600
                                  : FontWeight.normal,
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
      ),
    );
  }

  String _getFilterDescription() {
    switch (widget.filterType) {
      case 'Today':
        return "Today's summary";
      case 'Yesterday':
        return "Yesterday's summary";
      case 'Custom Date':
        return widget.selectedDate != null
            ? "${DateFormat('MMM dd').format(widget.selectedDate!)}"
            : "Selected date";
      case 'Last 7 Days':
        return "7-day average";
      case 'This Month':
        return "Monthly average";
      case 'All Time':
        return "Overall average";
      default:
        return "Summary";
    }
  }

  String _getTrendDescription() {
    switch (widget.filterType) {
      case 'Last 7 Days':
        return "Daily calories last week";
      case 'This Month':
        return "Daily calories this month";
      case 'All Time':
        return "Monthly averages";
      default:
        return "Trend";
    }
  }
}

// Data Models for Analytics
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

  NutritionSuggestion({
    required this.title,
    required this.message,
    required this.type,
    required this.icon,
    required this.recommendations,
  });
}

enum SuggestionType {
  warning,
  info,
  success,
}