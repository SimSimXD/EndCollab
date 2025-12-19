import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'package:intl/intl.dart';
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

  // User goals (can be fetched from user profile later)
  final double _dailyCalorieGoal = 2000.0;
  final double _dailyProteinGoal = 50.0;
  final double _dailyCarbsGoal = 250.0;
  final double _dailyFatGoal = 65.0;

  @override
  void initState() {
    super.initState();
    _calculateStatistics();
    _prepareChartData();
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
    // Pie chart data for macronutrients
    _pieChartData = [
      NutritionData('Protein', _totalProtein * 4, Colors.blue),
      NutritionData('Carbs', _totalCarbs * 4, Colors.green),
      NutritionData('Fat', _totalFat * 9, Colors.amber),
    ];

    // Prepare trend data for last 7 days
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

  // Get calorie-based suggestions
  List<NutritionSuggestion> _getCalorieSuggestions() {
    final suggestions = <NutritionSuggestion>[];

    if (_totalCalories <= 0) return suggestions;

    // Calculate percentage of goal
    final caloriePercentage = (_totalCalories / _dailyCalorieGoal) * 100;

    // Calorie level suggestions
    if (caloriePercentage < 50) {
      suggestions.add(NutritionSuggestion(
        title: "Calorie Intake Too Low",
        message: "You've only consumed ${_totalCalories.toInt()} calories (${caloriePercentage.toInt()}% of goal). This may not provide enough energy for your daily activities.",
        type: SuggestionType.warning,
        icon: Icons.warning_rounded,
        recommendations: [
          "Add a nutrient-dense snack like nuts or avocado",
          "Include healthy fats in your next meal",
          "Consider increasing portion sizes slightly",
          "Add a protein shake or smoothie"
        ],
      ));
    } else if (caloriePercentage > 150) {
      suggestions.add(NutritionSuggestion(
        title: "Calorie Intake Too High",
        message: "You've consumed ${_totalCalories.toInt()} calories (${caloriePercentage.toInt()}% of goal). Consider balancing your intake throughout the day.",
        type: SuggestionType.warning,
        icon: Icons.warning_rounded,
        recommendations: [
          "Focus on high-volume, low-calorie foods (vegetables)",
          "Increase physical activity to balance intake",
          "Consider smaller, more frequent meals",
          "Drink water before meals to help with fullness"
        ],
      ));
    } else if (caloriePercentage >= 80 && caloriePercentage <= 120) {
      suggestions.add(NutritionSuggestion(
        title: "Great Calorie Balance",
        message: "Your calorie intake is well-balanced at ${_totalCalories.toInt()} calories.",
        type: SuggestionType.success,
        icon: Icons.check_circle_rounded,
        recommendations: [
          "Maintain this balanced approach",
          "Continue focusing on nutrient-dense foods",
          "Keep tracking to maintain consistency"
        ],
      ));
    }

    return suggestions;
  }

  // Get macronutrient balance suggestions
  List<NutritionSuggestion> _getMacronutrientSuggestions() {
    final suggestions = <NutritionSuggestion>[];

    if (_totalCalories <= 0) return suggestions;

    // Calculate percentages
    final proteinPercentage = ((_totalProtein * 4) / _totalCalories) * 100;
    final carbsPercentage = ((_totalCarbs * 4) / _totalCalories) * 100;
    final fatPercentage = ((_totalFat * 9) / _totalCalories) * 100;

    // Protein suggestions
    if (proteinPercentage < 10) {
      suggestions.add(NutritionSuggestion(
        title: "Increase Protein Intake",
        message: "Protein is only ${proteinPercentage.toStringAsFixed(1)}% of your calories (recommended: 15-25%).",
        type: SuggestionType.info,
        icon: Icons.fitness_center_rounded,
        recommendations: [
          "Add lean protein sources like chicken, fish, or tofu",
          "Include Greek yogurt or cottage cheese as snacks",
          "Add protein powder to smoothies or oatmeal",
          "Try eggs, beans, or lentils in your meals"
        ],
      ));
    } else if (proteinPercentage > 35) {
      suggestions.add(NutritionSuggestion(
        title: "High Protein Intake",
        message: "Protein is ${proteinPercentage.toStringAsFixed(1)}% of your calories. Consider balancing with other macros.",
        type: SuggestionType.info,
        icon: Icons.info_rounded,
        recommendations: [
          "Balance with healthy carbs like whole grains",
          "Include more fruits and vegetables",
          "Ensure adequate fiber intake",
          "Stay well-hydrated"
        ],
      ));
    }

    // Carbohydrate suggestions
    if (carbsPercentage < 40) {
      suggestions.add(NutritionSuggestion(
        title: "Consider More Complex Carbs",
        message: "Carbs are ${carbsPercentage.toStringAsFixed(1)}% of your calories (recommended: 45-65%).",
        type: SuggestionType.info,
        icon: Icons.energy_savings_leaf_rounded,
        recommendations: [
          "Add whole grains like brown rice or quinoa",
          "Include more fruits and starchy vegetables",
          "Try oats or whole grain bread",
          "Add beans or lentils for fiber and carbs"
        ],
      ));
    }

    // Fat suggestions
    if (fatPercentage < 20) {
      suggestions.add(NutritionSuggestion(
        title: "Add Healthy Fats",
        message: "Fats are only ${fatPercentage.toStringAsFixed(1)}% of your calories (recommended: 20-35%).",
        type: SuggestionType.info,
        icon: Icons.water_drop_rounded,
        recommendations: [
          "Add avocado to meals or snacks",
          "Include nuts and seeds",
          "Use olive oil for cooking",
          "Try fatty fish like salmon"
        ],
      ));
    }

    // Overall balance suggestion
    if (proteinPercentage >= 15 && proteinPercentage <= 25 &&
        carbsPercentage >= 45 && carbsPercentage <= 65 &&
        fatPercentage >= 20 && fatPercentage <= 35) {
      suggestions.add(NutritionSuggestion(
        title: "Excellent Macronutrient Balance",
        message: "Your macronutrient distribution is well-balanced!",
        type: SuggestionType.success,
        icon: Icons.star_rounded,
        recommendations: [
          "Protein: ${proteinPercentage.toStringAsFixed(1)}%",
          "Carbs: ${carbsPercentage.toStringAsFixed(1)}%",
          "Fats: ${fatPercentage.toStringAsFixed(1)}%",
          "Keep up the great work!"
        ],
      ));
    }

    return suggestions;
  }

  // Get meal timing suggestions
  List<NutritionSuggestion> _getMealTimingSuggestions() {
    final suggestions = <NutritionSuggestion>[];
    final filteredMeals = _getFilteredMeals();

    if (filteredMeals.isEmpty) return suggestions;

    // Group meals by hour
    final mealHours = filteredMeals.map((meal) => meal.date.hour).toList();

    // Check if meals are evenly distributed
    if (mealHours.isNotEmpty) {
      mealHours.sort();
      final timeSpan = mealHours.last - mealHours.first;

      if (timeSpan < 8 && filteredMeals.length >= 2) {
        suggestions.add(NutritionSuggestion(
          title: "Consider Meal Timing",
          message: "Your meals are clustered within $timeSpan hours. Spreading them out can help maintain energy levels.",
          type: SuggestionType.info,
          icon: Icons.access_time_rounded,
          recommendations: [
            "Aim for 3-4 hours between meals",
            "Add a small snack between main meals",
            "Don't skip breakfast to start metabolism",
            "Finish eating 2-3 hours before bedtime"
          ],
        ));
      }
    }

    return suggestions;
  }

  // Get food diversity suggestions
  List<NutritionSuggestion> _getFoodDiversitySuggestions() {
    final suggestions = <NutritionSuggestion>[];
    final filteredMeals = _getFilteredMeals();

    if (filteredMeals.isEmpty) return suggestions;

    // Count unique foods
    final uniqueFoods = filteredMeals.map((meal) => meal.foodName.toLowerCase()).toSet();

    if (uniqueFoods.length <= 3 && filteredMeals.length > 3) {
      suggestions.add(NutritionSuggestion(
        title: "Increase Food Variety",
        message: "You've eaten ${uniqueFoods.length} different foods. Variety ensures a wider range of nutrients.",
        type: SuggestionType.info,
        icon: Icons.diversity_3_rounded,
        recommendations: [
          "Try a new vegetable each week",
          "Rotate protein sources",
          "Experiment with different grains",
          "Add herbs and spices for flavor"
        ],
      ));
    }

    return suggestions;
  }

  // Get all suggestions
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
    final allSuggestions = _getAllSuggestions();
    final isTimeBasedFilter = widget.filterType == 'Last 7 Days' ||
        widget.filterType == 'This Month' ||
        widget.filterType == 'All Time';

    return Scaffold(
      backgroundColor: Color(0xFFF8FAFB),
      appBar: AppBar(
        title: Text(
          "Nutrition Analytics",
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
            // Summary Card
            _buildSummaryCard(),
            const SizedBox(height: 16),

            // Show different content based on filter type
            if (isTimeBasedFilter)
              _buildAnalyticsSection()
            else
              _buildSuggestionsSection(allSuggestions),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCard() {
    final caloriePercentage = (_totalCalories / _dailyCalorieGoal) * 100;
    final proteinPercentage = (_totalProtein / _dailyProteinGoal) * 100;
    final carbsPercentage = (_totalCarbs / _dailyCarbsGoal) * 100;
    final fatPercentage = (_totalFat / _dailyFatGoal) * 100;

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
                      "Nutrition Summary",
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
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Calorie Progress
          _buildProgressBar(
            label: "Calories",
            value: _totalCalories,
            goal: _dailyCalorieGoal,
            unit: "cal",
            color: Colors.red,
            percentage: caloriePercentage,
          ),
          const SizedBox(height: 12),

          // Macronutrient Progress
          Row(
            children: [
              Expanded(
                child: _buildMiniProgressBar(
                  label: "Protein",
                  value: _totalProtein,
                  goal: _dailyProteinGoal,
                  unit: "g",
                  color: Colors.blue,
                  percentage: proteinPercentage,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildMiniProgressBar(
                  label: "Carbs",
                  value: _totalCarbs,
                  goal: _dailyCarbsGoal,
                  unit: "g",
                  color: Colors.green,
                  percentage: carbsPercentage,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildMiniProgressBar(
                  label: "Fat",
                  value: _totalFat,
                  goal: _dailyFatGoal,
                  unit: "g",
                  color: Colors.amber,
                  percentage: fatPercentage,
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
              "${value.toInt()}/${goal.toInt()} $unit",
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: color,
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
          "${percentage.toInt()}% of daily goal",
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey[600],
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
  }) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label.substring(0, 1),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(
              "${value.toInt()}g",
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.grey[700],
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
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: percentage > 100 ? 1.0 : percentage / 100,
            child: Container(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAnalyticsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Pie Chart Section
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
                "Macronutrient Distribution",
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[800],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                "Calories from each macronutrient",
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey[600],
                ),
              ),
              const SizedBox(height: 16),

              // Pie Chart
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
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Trend Chart Section
        if (_trendData.isNotEmpty) ...[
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
                      title: AxisTitle(text: 'Calories'),
                      labelFormat: '{value} cal',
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

        // Suggestions Section
        _buildSuggestionsSection(_getAllSuggestions()),
      ],
    );
  }

  Widget _buildSuggestionsSection(List<NutritionSuggestion> suggestions) {
    if (suggestions.isEmpty) {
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
              "Great Nutrition Balance!",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.green,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "Your nutrition looks well-balanced. Keep up the good work!",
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
            "Based on your nutrition data, here are some recommendations:",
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
      child: ExpansionTile(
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
      ),
    );
  }

  String _getFilterDescription() {
    switch (widget.filterType) {
      case 'Today':
        return "Today's nutrition analysis";
      case 'Yesterday':
        return "Yesterday's nutrition analysis";
      case 'Custom Date':
        return widget.selectedDate != null
            ? "Analysis for ${DateFormat('MMM dd, yyyy').format(widget.selectedDate!)}"
            : "Custom date analysis";
      case 'Last 7 Days':
        return "7-day nutrition trend analysis";
      case 'This Month':
        return "Monthly nutrition overview";
      case 'All Time':
        return "Complete nutrition history";
      default:
        return "Nutrition analysis";
    }
  }

  String _getTrendDescription() {
    switch (widget.filterType) {
      case 'Last 7 Days':
        return "Daily calorie intake over the past week";
      case 'This Month':
        return "Daily calorie intake this month";
      case 'All Time':
        return "Monthly average calorie intake";
      default:
        return "Calorie trend";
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