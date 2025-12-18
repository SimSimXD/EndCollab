import 'dart:io';
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'medicationModel.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

class MedicationReportPage extends StatefulWidget {
  final List<Medication> medications;

  const MedicationReportPage({required this.medications, Key? key})
      : super(key: key);

  @override
  State<MedicationReportPage> createState() => _MedicationReportPageState();
}

class _MedicationReportPageState extends State<MedicationReportPage> {
  late List<Medication> filteredMedications;
  String _stockStatusFilter = 'All'; // Changed from boolean to support multiple states
  String _selectedCategory = 'All';

  @override
  void initState() {
    super.initState();
    filteredMedications = widget.medications;
  }

  void _applyFilters() {
    setState(() {
      filteredMedications = widget.medications.where((med) {
        // Status Filter
        bool statusCondition = true;
        if (_stockStatusFilter == 'Critical') {
            statusCondition = med.stock <= (med.refillThreshold * 0.5);
        } else if (_stockStatusFilter == 'Low') {
            statusCondition = med.stock <= med.refillThreshold && med.stock > (med.refillThreshold * 0.5);
        } else if (_stockStatusFilter == 'Good') {
            statusCondition = med.stock > med.refillThreshold;
        }

        // Category Filter
        final categoryCondition = _selectedCategory == 'All' ||
            (med.categories?.contains(_selectedCategory) ?? false);      
            
        return statusCondition && categoryCondition;
      }).toList();
    });
  }

  List<String> get _availableCategories {
    final categories = <String>{};
    for (final med in widget.medications) {
      if (med.categories != null) {
        categories.addAll(med.categories!);
      }
    }
    final categoryList = categories.toList();
    categoryList.insert(0, 'All');
    return categoryList;
  }

  @override
  Widget build(BuildContext context) {
    final totalMeds = widget.medications.length; // Use total from all medications for stats context
    final lowStockCount = widget.medications
        .where((m) => m.stock <= m.refillThreshold && m.stock > (m.refillThreshold * 0.5))
        .length;
    final criticalStockCount = widget.medications
        .where((m) => m.stock <= (m.refillThreshold * 0.5))
        .length;
    final goodStockCount = totalMeds - lowStockCount - criticalStockCount;

    // Category distribution - updated for multiple categories
    final categoryCounts = <String, int>{};
    for (final med in filteredMedications) {
      if (med.categories != null) {
        for (final category in med.categories!) {
          categoryCounts[category] = (categoryCounts[category] ?? 0) + 1;
        }
      } else {
        final uncategorized = "Uncategorized";
        categoryCounts[uncategorized] = (categoryCounts[uncategorized] ?? 0) + 1;
      }
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFB),
        body: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) => [
            SliverAppBar(
              expandedHeight: 150,
              toolbarHeight: 80,
              floating: false,
              pinned: true,
              backgroundColor: const Color(0xFF2E96B2),
              centerTitle: true,
              title: const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  "Inventory Report",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              automaticallyImplyLeading: false,
              leadingWidth: 70,
              leading: Padding(
                padding: const EdgeInsets.only(left: 16, top: 20, bottom: 8),
                child: _buildModernBackButton(),
              ),
              actions: [
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: _buildModernActionBadge(
                    icon: Icons.share_outlined,
                    onTap: _exportReport,
                  ),
                ),
                const SizedBox(width: 16),
              ],
              flexibleSpace: FlexibleSpaceBar(
                background: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF2E96B2), Color(0xFF3AA8C6)],
                    ),
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        right: -50,
                        top: -50,
                        child: CircleAvatar(
                          radius: 100,
                          backgroundColor: Colors.white.withOpacity(0.05),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 90, 24, 0),
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.white.withOpacity(0.1)),
                            ),
                            child: Text(
                              "Detailed Analytics & Stock Logs",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.95),
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(60),
                child: Container(
                  height: 60,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(30),
                      topRight: Radius.circular(30),
                    ),
                  ),
                  child: TabBar(
                    indicatorSize: TabBarIndicatorSize.label,
                    indicatorColor: const Color(0xFF2E96B2),
                    indicatorWeight: 3,
                    labelColor: const Color(0xFF2E96B2),
                    unselectedLabelColor: Colors.grey[400],
                    labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, letterSpacing: 0.3),
                    tabs: const [
                      Tab(text: "Analytics"),
                      Tab(text: "Medication List"),
                    ],
                  ),
                ),
              ),
            ),
          ],
          body: Container(
            color: Colors.white,
            child: TabBarView(
              children: [
                // Analytics Tab
                SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 40),
                  child: Column(
                    children: [
                      if (_stockStatusFilter != 'All' || _selectedCategory != 'All')
                        _buildFilterIndicator(),
                      _buildAnalyticsSection(totalMeds, lowStockCount, criticalStockCount, goodStockCount, categoryCounts),
                    ],
                  ),
                ),
                // Details Tab
                SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 40),
                  child: Column(
                    children: [
                      if (_stockStatusFilter != 'All' || _selectedCategory != 'All')
                        _buildFilterIndicator(),
                      _buildMedicationListSection(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAnalyticsSection(
      int totalMeds,
      int lowStockCount,
      int criticalStockCount,
      int goodStockCount,
      Map<String, int> categoryCounts
      ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        _buildStatsSection(totalMeds, lowStockCount, criticalStockCount),
        const SizedBox(height: 32),
        _buildSectionTitle("Inventory Insights", Icons.insights_rounded),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _buildStockStatusCard(goodStockCount, lowStockCount, criticalStockCount, totalMeds),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildCategoryChartCard(categoryCounts),
            ),
          ],
        ),
        const SizedBox(height: 32),
        _buildSectionTitle("Category Breakdown", Icons.pie_chart_outline_rounded),
        const SizedBox(height: 16),
        _buildCategorySection(categoryCounts, totalMeds),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildSectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFF2E96B2).withOpacity(0.08),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: const Color(0xFF2E96B2), size: 18),
        ),
        const SizedBox(width: 14),
        Text(
          title,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Colors.grey[800],
            letterSpacing: -0.2,
          ),
        ),
      ],
    );
  }

  Widget _buildStockStatusCard(int good, int low, int critical, int total) {
    return Container(
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.pie_chart, color: Color(0xFF2E96B2), size: 18),
              SizedBox(width: 8),
              Text(
                "Stock Status",
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey[800],
                ),
              ),
            ],
          ),
          SizedBox(height: 16),
          Container(
            height: 120,
            child: SfCircularChart(
              margin: EdgeInsets.zero,
              series: <PieSeries<ChartData, String>>[
                PieSeries<ChartData, String>(
                  dataSource: [
                    ChartData('Good', good, Color(0xFF10B981)),
                    ChartData('Low', low, Color(0xFFF59E0B)),
                    ChartData('Critical', critical, Color(0xFFEF4444)),
                  ],
                  xValueMapper: (ChartData data, _) => data.x,
                  yValueMapper: (ChartData data, _) => data.y,
                  pointColorMapper: (ChartData data, _) => data.color,
                  dataLabelMapper: (ChartData data, _) => '${data.x}',
                  dataLabelSettings: DataLabelSettings(isVisible: true),
                )
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryChartCard(Map<String, int> categoryCounts) {
    return Container(
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.category, color: Color(0xFF2E96B2), size: 18),
              SizedBox(width: 8),
              Text(
                "By Category",
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey[800],
                ),
              ),
            ],
          ),
          SizedBox(height: 16),
          Container(
            height: 120,
            child: SfCartesianChart(
              margin: EdgeInsets.zero,
              primaryXAxis: CategoryAxis(),
              series: <ColumnSeries<ChartData, String>>[
                ColumnSeries<ChartData, String>(
                  dataSource: categoryCounts.entries
                      .map((e) => ChartData(e.key, e.value, Color(0xFF2E96B2)))
                      .toList(),
                  xValueMapper: (ChartData data, _) => data.x,
                  yValueMapper: (ChartData data, _) => data.y,
                  color: Color(0xFF2E96B2),
                )
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterIndicator() {
    return Container(
      margin: EdgeInsets.only(bottom: 16),
      padding: EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.filter_alt, color: Colors.orange, size: 16),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              _getFilterDescription(),
              style: TextStyle(
                color: Colors.orange[800],
                fontSize: 12,
              ),
            ),
          ),
          InkWell(
            onTap: _clearFilters,
            child: Text(
              "Clear",
              style: TextStyle(
                color: Colors.orange,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _getFilterDescription() {
    List<String> filters = [];
    if (_stockStatusFilter != 'All') filters.add('Status: $_stockStatusFilter');
    if (_selectedCategory != 'All') filters.add('Category: $_selectedCategory');
    return filters.join(' • ');
  }

  void _clearFilters() {
    setState(() {
      _stockStatusFilter = 'All';
      _selectedCategory = 'All';
      filteredMedications = widget.medications;
    });
  }

  void _showFilterDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("Filter Medications"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("Filter by Status:", style: TextStyle(fontWeight: FontWeight.bold)),
            DropdownButton<String>(
              isExpanded: true,
              value: _stockStatusFilter,
              items: ['All', 'Good', 'Low', 'Critical'].map((String value) {
                return DropdownMenuItem<String>(
                  value: value,
                  child: Text(value),
                );
              }).toList(),
              onChanged: (newValue) {
                setState(() {
                  _stockStatusFilter = newValue!;
                });
              },
            ),
            Divider(),
            Text("Filter by Category:", style: TextStyle(fontWeight: FontWeight.bold)),
            ..._availableCategories.map((category) => RadioListTile(
              title: Text(category),
              value: category,
              groupValue: _selectedCategory,
              onChanged: (value) {
                setState(() {
                  _selectedCategory = value.toString();
                });
              },
            )).toList(),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _clearFilters();
            },
            child: Text("Clear All"),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _applyFilters();
            },
            child: Text("Apply Filters"),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsSection(int totalMeds, int lowStockCount, int criticalStockCount) {
    return Row(
      children: [
        Expanded(
          child: _buildStatCard(
            "Overall",
            totalMeds.toString(),
            Icons.medication,
            const Color(0xFF2E96B2),
            'All',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildStatCard(
            "Wait List",
            criticalStockCount.toString(),
            Icons.error_outline,
            const Color(0xFFEF4444),
            'Critical',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildStatCard(
            "Reorder",
            lowStockCount.toString(),
            Icons.warning_amber_rounded,
            const Color(0xFFF59E0B),
            'Low',
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard(String label, String value, IconData icon, Color color, String filterType) {
    final isSelected = _stockStatusFilter == filterType;
    
    return GestureDetector(
      onTap: () {
        setState(() {
          _stockStatusFilter = isSelected ? 'All' : filterType;
          _applyFilters();
        });
      },
      child: AnimatedContainer(
        duration: Duration(milliseconds: 200),
        padding: const EdgeInsets.all(12), // Reduced padding slightly to fit 4 items
        decoration: BoxDecoration(
          color: isSelected ? color.withOpacity(0.1) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: isSelected ? Border.all(color: color, width: 2) : Border.all(color: Colors.transparent, width: 2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: color, size: 18),
                ),
              ],
            ),
            SizedBox(height: 10),
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey[600],
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  // ---------------- NEW MEDICATION LIST SECTION ----------------
  Widget _buildMedicationListSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
         if (filteredMedications.isEmpty)
           Center(
             child: Padding(
               padding: const EdgeInsets.symmetric(vertical: 60),
               child: Column(
                 children: [
                   Container(
                     padding: const EdgeInsets.all(24),
                     decoration: BoxDecoration(
                       color: Colors.grey[100],
                       shape: BoxShape.circle,
                     ),
                     child: Icon(Icons.search_off_rounded, size: 60, color: Colors.grey[300]),
                   ),
                   const SizedBox(height: 20),
                   Text(
                     "No matching medications",
                     style: TextStyle(fontSize: 18, color: Colors.grey[800], fontWeight: FontWeight.bold),
                   ),
                   const SizedBox(height: 8),
                   Text(
                     "Try adjusting your filters to see more results",
                     style: TextStyle(color: Colors.grey[500]),
                   ),
                 ],
               ),
             ),
           )
         else
           ...filteredMedications.map((med) => _buildMedicationCard(med)).toList(),
      ],
    );
  }

  Widget _buildMedicationCard(Medication med) {
    bool isCritical = med.stock <= (med.refillThreshold * 0.5);
    bool isLow = med.stock <= med.refillThreshold && !isCritical;
    Color statusColor = isCritical ? Color(0xFFEF4444) : isLow ? Color(0xFFF59E0B) : Color(0xFF10B981);
    String statusText = isCritical ? "Critical" : isLow ? "Low" : "Good";

    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: statusColor, width: 6)),
              ),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildMedicationImage(med, med.suspended),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              med.name,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1A1A1A),
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              "${med.dosageQuantity} ${med.dosageUnit} • ${med.frequency ?? 'Daily'}",
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.grey[500],
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: statusColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: Text(
                          statusText,
                          style: TextStyle(
                            color: statusColor,
                            fontWeight: FontWeight.w800,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  "Current Stock",
                                  style: TextStyle(fontSize: 12, color: Colors.grey[600], fontWeight: FontWeight.w500),
                                ),
                                Text(
                                  "${med.stock} units",
                                  style: TextStyle(fontSize: 12, color: statusColor, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: LinearProgressIndicator(
                                value: (med.stock / (med.refillThreshold * 2.5)).clamp(0.0, 1.0),
                                backgroundColor: Colors.grey[100],
                                valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                                minHeight: 8,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (med.inventoryHistory.isNotEmpty || med.suspensionHistory.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                color: const Color(0xFFFBFDFF),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.history_rounded, size: 16, color: Colors.grey[400]),
                        const SizedBox(width: 8),
                        Text(
                          "RECENT ACTIVITY",
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: Colors.grey[400],
                            letterSpacing: 1.2,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (med.inventoryHistory.isNotEmpty)
                      ...med.inventoryHistory.take(2).map((item) {
                        final date = item['date'] as DateTime;
                        final change = item['change'] as int;
                        final reason = item['reason'] as String;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: (change > 0 ? Colors.green : Colors.orange).withOpacity(0.08),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  change > 0 ? Icons.add_rounded : Icons.remove_rounded,
                                  size: 14,
                                  color: change > 0 ? Colors.green : Colors.orange,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      reason,
                                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF333333)),
                                    ),
                                    Text(
                                      "${date.day}/${date.month}/${date.year} • Stock ${change > 0 ? '+' : ''}$change units",
                                      style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    if (med.suspensionHistory.isNotEmpty)
                      Builder(builder: (context) {
                        final lastStatus = med.suspensionHistory.first;
                        final date = lastStatus['date'] as DateTime;
                        final action = lastStatus['action'] == 'suspend' ? 'Device Suspended' : 'Intake Restored';
                        final isSuspend = lastStatus['action'] == 'suspend';
                        return Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: (isSuspend ? Colors.red : Colors.blue).withOpacity(0.08),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  isSuspend ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                  size: 14,
                                  color: isSuspend ? Colors.red : Colors.blue,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      action,
                                      style: TextStyle(
                                        fontSize: 13, 
                                        fontWeight: FontWeight.w700, 
                                        color: isSuspend ? Colors.red[700] : Colors.blue[700]
                                      ),
                                    ),
                                    Text(
                                      "${date.day}/${date.month}/${date.year}",
                                      style: TextStyle(fontSize: 11, color: Colors.grey[400]),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  IconData _getIconFromCodePoint(int? codePoint) {
    if (codePoint == null) return Icons.medication;
    try {
      return IconData(codePoint, fontFamily: 'MaterialIcons');
    } catch (e) {
      return Icons.medication;
    }
  }

  Color _getColorFromValue(int? colorValue) {
    if (colorValue == null) return const Color(0xFF2E96B2);
    try {
      return Color(colorValue);
    } catch (e) {
      return const Color(0xFF2E96B2);
    }
  }

  Widget _buildMedicationIcon(Medication med, bool isSuspended) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: isSuspended ? Colors.grey[100] : _getColorFromValue(med.color).withOpacity(0.1),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Center(
        child: Icon(
          _getIconFromCodePoint(med.icon),
          size: 28,
          color: isSuspended ? Colors.grey[400] : _getColorFromValue(med.color),
        ),
      ),
    );
  }

  Widget _buildMedicationImage(Medication med, bool isSuspended) {
    String? imagePathToUse = med.imagePath;

    if (imagePathToUse.isNotEmpty &&
        (imagePathToUse.startsWith('http://') || imagePathToUse.startsWith('https://'))) {
      return Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Image.network(
            imagePathToUse,
            width: 48,
            height: 48,
            fit: BoxFit.cover,
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    value: loadingProgress.expectedTotalBytes != null
                        ? loadingProgress.cumulativeBytesLoaded /
                        loadingProgress.expectedTotalBytes!
                        : null,
                    strokeWidth: 2,
                  ),
                ),
              );
            },
            errorBuilder: (context, error, stackTrace) {
              return _buildMedicationIcon(med, isSuspended);
            },
          ),
        ),
      );
    } else if (imagePathToUse.isNotEmpty) {
      try {
        final file = File(imagePathToUse);
        if (file.existsSync()) {
          return Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.file(
                file,
                width: 48,
                height: 48,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return _buildMedicationIcon(med, isSuspended);
                },
              ),
            ),
          );
        } else {
          return _buildMedicationIcon(med, isSuspended);
        }
      } catch (e) {
        return _buildMedicationIcon(med, isSuspended);
      }
    }
    return _buildMedicationIcon(med, isSuspended);
  }

  Widget _buildCategorySection(Map<String, int> categoryCounts, int total) {
    return Container(
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.category, color: Color(0xFF2E96B2), size: 18),
              SizedBox(width: 8),
              Text(
                "Category Distribution",
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey[800],
                ),
              ),
            ],
          ),
          SizedBox(height: 16),
          ...categoryCounts.entries.map((entry) =>
              _buildCategoryRow(entry.key, entry.value, total)),
        ],
      ),
    );
  }

  Widget _buildCategoryRow(String category, int count, int total) {
    final percentage = (count / total * 100).toStringAsFixed(1);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.blue.withOpacity(0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(Icons.medication, size: 14, color: Colors.blue),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(category,
                style: const TextStyle(
                    fontWeight: FontWeight.w500, color: Color(0xFF1A1A1A))),
          ),
          Text("$count ($percentage%)",
              style: TextStyle(color: Colors.grey[600], fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  void _exportReport() {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("Export Report As", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            SizedBox(height: 16),
            ListTile(
              leading: Icon(Icons.picture_as_pdf, color: Colors.red),
              title: Text("PDF Document"),
              onTap: () {
                Navigator.pop(context);
                _generateAndSharePdf();
              },
            ),
            ListTile(
              leading: Icon(Icons.table_chart, color: Colors.green),
              title: Text("Excel Spreadsheet"),
              onTap: () {
                Navigator.pop(context);
                _showExportMessage("Excel export would require additional packages");
              },
            ),
            ListTile(
              leading: Icon(Icons.image, color: Colors.blue),
              title: Text("Image"),
              onTap: () {
                Navigator.pop(context);
                _showExportMessage("Image capture functionality would need to be implemented");
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _generateAndSharePdf() async {
    try {
      final pdf = pw.Document();
      final totalMeds = filteredMedications.length;
      final lowStockCount = filteredMedications
          .where((m) => m.stock <= m.refillThreshold && m.stock > (m.refillThreshold * 0.5))
          .length;
      final criticalStockCount = filteredMedications
          .where((m) => m.stock <= (m.refillThreshold * 0.5))
          .length;

      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (pw.Context context) {
            return pw.Padding(
              padding: pw.EdgeInsets.all(20),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  // Header
                  pw.Container(
                    width: double.infinity,
                    padding: pw.EdgeInsets.all(20),
                    decoration: pw.BoxDecoration(
                      color: PdfColor.fromInt(0xFF2E96B2),
                      borderRadius: pw.BorderRadius.circular(10),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          "Medication Inventory Report",
                          style: pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 23,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 10),
                        pw.Text(
                          "Generated on: ${DateTime.now().toString().split('.').first}",
                          style: pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(height: 20),

                  // Quick Stats
                  pw.Text(
                    "Quick Statistics",
                    style: pw.TextStyle(
                      fontSize: 18,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 10),
                  pw.Row(
                    children: [
                      _buildPdfStatCard("Total Meds", totalMeds.toString(), PdfColors.blue),
                      pw.SizedBox(width: 10),
                      _buildPdfStatCard("Low Stock", lowStockCount.toString(), PdfColors.orange),
                    ],
                  ),
                  pw.SizedBox(height: 10),
                  pw.Row(
                    children: [
                      _buildPdfStatCard("Critical Stock", criticalStockCount.toString(), PdfColors.red),
                      pw.SizedBox(width: 10),
                      pw.Expanded(child: pw.Container()),
                    ],
                  ),
                  pw.SizedBox(height: 20),

                  // Medication List
                  pw.Text(
                    "Medication Details (${filteredMedications.length} items)",
                    style: pw.TextStyle(
                      fontSize: 18,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 10),

                  if (filteredMedications.isEmpty)
                    pw.Text("No medications found", style: pw.TextStyle(fontSize: 12)),

                  if (filteredMedications.isNotEmpty)
                    pw.Table(
                      border: pw.TableBorder.all(),
                      columnWidths: {
                        0: pw.FlexColumnWidth(2),
                        1: pw.FlexColumnWidth(1.5),
                        2: pw.FlexColumnWidth(1),
                        3: pw.FlexColumnWidth(1.5),
                        4: pw.FlexColumnWidth(1),
                      },
                      children: [
                        // Table Header
                        pw.TableRow(
                          decoration: pw.BoxDecoration(
                            color: PdfColors.grey200,
                          ),
                          children: [
                            pw.Padding(
                              child: pw.Text(
                                "Name",
                                style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                              ),
                              padding: pw.EdgeInsets.all(8),
                            ),
                            pw.Padding(
                              child: pw.Text(
                                "Dosage",
                                style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                              ),
                              padding: pw.EdgeInsets.all(8),
                            ),
                            pw.Padding(
                              child: pw.Text(
                                "Stock",
                                style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                              ),
                              padding: pw.EdgeInsets.all(8),
                            ),
                            pw.Padding(
                              child: pw.Text(
                                "Categories", // Updated header
                                style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                              ),
                              padding: pw.EdgeInsets.all(8),
                            ),
                            pw.Padding(
                              child: pw.Text(
                                "Status",
                                style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                              ),
                              padding: pw.EdgeInsets.all(8),
                            ),
                          ],
                        ),
                        // Table Rows
                        ...filteredMedications.expand((med) {
                          final isCritical = med.stock <= (med.refillThreshold * 0.5);
                          final isLow = med.stock <= med.refillThreshold && !isCritical;
                          final status = isCritical ? "Critical" : isLow ? "Low" : "Good";
                          final categoriesText = med.categories?.join(', ') ?? "Uncategorized";

                          // Prepare history text summary
                          String historySummary = "";
                          if (med.inventoryHistory.isNotEmpty) {
                            historySummary += "Inventory Log:\n";
                            final recent = med.inventoryHistory.take(3).toList();
                            for (var item in recent) {
                              final date = item['date'] as DateTime;
                              final change = item['change'] as int;
                              final reason = item['reason'] as String;
                              historySummary += "• ${date.day}/${date.month}: ${change > 0 ? '+' : ''}$change ($reason)\n";
                            }
                          }
                          
                          if (med.suspensionHistory.isNotEmpty) {
                            historySummary += "\nStatus Log:\n";
                            final recent = med.suspensionHistory.take(2).toList();
                            for (var item in recent) {
                              final date = item['date'] as DateTime;
                              final action = item['action'] == 'suspend' ? 'Suspended' : 'Recovered';
                              historySummary += "• ${date.day}/${date.month}: $action\n";
                            }
                          }

                          return [
                            pw.TableRow(
                              children: [
                                pw.Padding(
                                  child: pw.Text(med.name, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                                  padding: pw.EdgeInsets.all(6),
                                ),
                                pw.Padding(
                                  child: pw.Text("${med.dosageQuantity} ${med.dosageUnit}", style: pw.TextStyle(fontSize: 10)),
                                  padding: pw.EdgeInsets.all(6),
                                ),
                                pw.Padding(
                                  child: pw.Text(med.stock.toString(), style: pw.TextStyle(fontSize: 10)),
                                  padding: pw.EdgeInsets.all(6),
                                ),
                                pw.Padding(
                                  child: pw.Text(categoriesText, style: pw.TextStyle(fontSize: 10)),
                                  padding: pw.EdgeInsets.all(6),
                                ),
                                pw.Padding(
                                  child: pw.Container(
                                    padding: pw.EdgeInsets.all(4),
                                    decoration: pw.BoxDecoration(
                                      color: _getStatusBackgroundColor(status),
                                      borderRadius: pw.BorderRadius.circular(4),
                                    ),
                                    child: pw.Text(
                                      status,
                                      style: pw.TextStyle(
                                        color: _getStatusTextColor(status),
                                        fontSize: 8,
                                        fontWeight: pw.FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  padding: pw.EdgeInsets.all(6),
                                ),
                              ],
                            ),
                            // History Detail Row
                            if (historySummary.isNotEmpty)
                              pw.TableRow(
                                children: [
                                  pw.Padding(
                                    padding: pw.EdgeInsets.only(left: 20, top: 4, bottom: 8, right: 6),
                                    child: pw.Text(
                                      historySummary,
                                      style: pw.TextStyle(fontSize: 8, color: PdfColors.grey700, fontStyle: pw.FontStyle.italic),
                                    ),
                                  ),
                                  pw.Padding(padding: pw.EdgeInsets.all(0), child: pw.Container()),
                                  pw.Padding(padding: pw.EdgeInsets.all(0), child: pw.Container()),
                                  pw.Padding(padding: pw.EdgeInsets.all(0), child: pw.Container()),
                                  pw.Padding(padding: pw.EdgeInsets.all(0), child: pw.Container()),
                                ],
                              ),
                          ];
                        }).toList(),
                      ],
                    ),
                ],
              ),
            );
          },
        ),
      );

      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdf.save(),
      );

    } catch (e) {
      print("PDF Generation Error: $e");
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Failed to generate PDF: ${e.toString()}"),
          backgroundColor: Colors.red,
        ),
      );
    }
  }



  pw.Widget _buildPdfStatCard(String label, String value, PdfColor color) {
    PdfColor backgroundColor;
    PdfColor borderColor;

    if (color == PdfColors.blue) {
      backgroundColor = PdfColor.fromInt(0xFFE3F2FD);
      borderColor = PdfColor.fromInt(0xFF90CAF9);
    } else if (color == PdfColors.orange) {
      backgroundColor = PdfColor.fromInt(0xFFFFF3E0);
      borderColor = PdfColor.fromInt(0xFFFFCC80);
    } else if (color == PdfColors.red) {
      backgroundColor = PdfColor.fromInt(0xFFFFEBEE);
      borderColor = PdfColor.fromInt(0xFFFF8A80);
    } else {
      backgroundColor = PdfColors.grey100;
      borderColor = PdfColors.grey300;
    }

    return pw.Expanded(
      child: pw.Container(
        padding: pw.EdgeInsets.all(12),
        decoration: pw.BoxDecoration(
          color: backgroundColor,
          borderRadius: pw.BorderRadius.circular(8),
          border: pw.Border.all(color: borderColor),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 20,
                fontWeight: pw.FontWeight.bold,
                color: color,
              ),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              label,
              style: pw.TextStyle(
                fontSize: 10,
                color: PdfColors.grey600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  PdfColor _getStatusBackgroundColor(String status) {
    switch (status) {
      case "Critical":
        return PdfColor.fromInt(0xFFFFCDD2);
      case "Low":
        return PdfColor.fromInt(0xFFFFE0B2);
      case "Good":
      default:
        return PdfColor.fromInt(0xFFC8E6C9);
    }
  }

  PdfColor _getStatusTextColor(String status) {
    switch (status) {
      case "Critical":
        return PdfColors.red;
      case "Low":
        return PdfColor.fromInt(0xFFFF8C00);
      case "Good":
      default:
        return PdfColors.green;
    }
  }

  void _showExportMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.orange,
      ),
    );
  }

  Widget _buildModernBackButton() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => Navigator.pop(context),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.9),
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: const Center(
            child: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Color(0xFF1A1A1A),
              size: 20,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModernActionBadge({required IconData icon, required VoidCallback onTap}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.9),
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Center(
            child: Icon(
              icon,
              color: const Color(0xFF1A1A1A),
              size: 20,
            ),
          ),
        ),
      ),
    );
  }
}

class ChartData {
  final String x;
  final int y;
  final Color color;

  ChartData(this.x, this.y, this.color);
}