import 'dart:io';
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'medicationModel.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:care_companion/services/app_localizations.dart';

class MedicationReportPage extends StatefulWidget {
  final List<Medication> medications;

  const MedicationReportPage({required this.medications, Key? key})
      : super(key: key);

  @override
  State<MedicationReportPage> createState() => _MedicationReportPageState();
}

class _MedicationReportPageState extends State<MedicationReportPage> with SingleTickerProviderStateMixin {
  late List<Medication> filteredMedications;
  late TabController _tabController;
  String _stockStatusFilter = 'All'; 
  String _selectedCategory = 'All';
  String _searchQuery = '';
  String _selectedForm = 'All';
  DateTimeRange? _selectedDateRange;

  @override
  void initState() {
    super.initState();
    filteredMedications = widget.medications;
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _applyFilters() {
    setState(() {
      filteredMedications = widget.medications.where((med) {
        // Status Filter
        bool statusCondition = true;
        if (_stockStatusFilter == 'Critical') {
            statusCondition = med.stock <= (med.refillThreshold * 0.5) && med.stock > 0;
        } else if (_stockStatusFilter == 'Low') {
            statusCondition = med.stock <= med.refillThreshold && med.stock > (med.refillThreshold * 0.5);
        } else if (_stockStatusFilter == 'Good') {
            statusCondition = med.stock > med.refillThreshold;
        } else if (_stockStatusFilter == 'Out of Stock') {
            statusCondition = med.stock == 0;
        }

        // Form Filter
        final formCondition = _selectedForm == 'All' || med.dosageForm == _selectedForm;

        // Category Filter
        final categoryCondition = _selectedCategory == 'All' ||
            (med.categories?.contains(_selectedCategory) ?? false);      

        // Search Filter
        final searchCondition = _searchQuery.isEmpty ||
            med.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
            (med.genericName?.toLowerCase().contains(_searchQuery.toLowerCase()) ?? false);

        // Date Filter (based on inventory history or intake history if needed, 
        // but usually for report we might filter medications created/updated in range 
        // or just medications that have activity in that range)
        // For now, let's filter medications that had ANY inventory activity in the range if specified
        bool dateCondition = true;
        if (_selectedDateRange != null) {
          dateCondition = med.inventoryHistory.any((history) {
            final date = history['date'] as DateTime;
            return date.isAfter(_selectedDateRange!.start.subtract(const Duration(days: 1))) && 
                   date.isBefore(_selectedDateRange!.end.add(const Duration(days: 1)));
          }) || med.suspensionHistory.any((history) {
            final date = history['date'] as DateTime;
            return date.isAfter(_selectedDateRange!.start.subtract(const Duration(days: 1))) && 
                   date.isBefore(_selectedDateRange!.end.add(const Duration(days: 1)));
          });
        }
            
        return statusCondition && categoryCondition && searchCondition && dateCondition && formCondition;
      }).toList();
    });
  }

  List<String> get _availableForms {
    final forms = <String>{};
    for (final med in widget.medications) {
      forms.add(med.dosageForm);
    }
    final formList = forms.toList()..sort();
    formList.insert(0, 'All');
    return formList;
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
    final totalMeds = widget.medications.length;
    final lowStockCount = widget.medications
        .where((m) => m.stock <= m.refillThreshold && m.stock > 0)
        .length;
    final outOfStockCount = widget.medications.where((m) => m.stock == 0).length;
    final goodStockCount = totalMeds - lowStockCount - outOfStockCount;

    // Category distribution - calculate from ALL medications for a stable chart baseline
    final categoryCounts = <String, int>{};
    for (final med in widget.medications) {
      if (med.categories != null && med.categories!.isNotEmpty) {
        for (final category in med.categories!) {
          categoryCounts[category] = (categoryCounts[category] ?? 0) + 1;
        }
      } else {
        final uncategorized = AppLocalizations.of(context)!.translate('uncategorized');
        categoryCounts[uncategorized] = (categoryCounts[uncategorized] ?? 0) + 1;
      }
    }

    // New activity metrics for date range
    int medsWithInventoryUpdate = 0;
    int medsWithSuspension = 0;
    
    if (_selectedDateRange != null) {
      medsWithInventoryUpdate = widget.medications.where((med) => 
        med.inventoryHistory.any((h) {
          final d = h['date'] as DateTime;
          return d.isAfter(_selectedDateRange!.start.subtract(const Duration(days: 1))) && 
                 d.isBefore(_selectedDateRange!.end.add(const Duration(days: 1)));
        })
      ).length;
      
      medsWithSuspension = widget.medications.where((med) => 
        med.suspensionHistory.any((h) {
          final hDate = h['date'] as DateTime;
          return (h['action'] == 'suspend' || h['action'] == 'recover') && 
                 hDate.isAfter(_selectedDateRange!.start.subtract(const Duration(days: 1))) && 
                 hDate.isBefore(_selectedDateRange!.end.add(const Duration(days: 1)));
        })
      ).length;
    }

    return Scaffold(
        backgroundColor: const Color(0xFFF8FAFB),
        body: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) => [
            SliverAppBar(
              expandedHeight: 150,
              toolbarHeight: 80,
              floating: false,
              pinned: true,
              backgroundColor: const Color(0xFF2E96B2),
              centerTitle: false,
              title: Padding(
                padding: EdgeInsets.only(top: 20),
                child: Text(
                  AppLocalizations.of(context)!.translate('inventory_report'),
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.2,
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
                Builder(builder: (context) {
                  final hasActiveFilters = _stockStatusFilter != 'All' || 
                                         _selectedCategory != 'All' || 
                                         _selectedForm != 'All' || 
                                         _selectedDateRange != null;
                  return Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: _buildModernActionBadge(
                      icon: Icons.filter_alt_rounded,
                      onTap: _showFilterDialog,
                      isPrimary: true,
                      hasBadge: hasActiveFilters,
                    ),
                  );
                }),
                Padding(
                  padding: const EdgeInsets.only(top: 20),
                  child: _buildModernActionBadge(
                    icon: Icons.share_rounded,
                    onTap: _exportReport,
                    isPrimary: true,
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
                              AppLocalizations.of(context)!.translate('detailed_analytics_logs'),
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
                    controller: _tabController,
                    indicatorSize: TabBarIndicatorSize.label,
                    indicatorColor: const Color(0xFF2E96B2),
                    indicatorWeight: 3,
                    labelColor: const Color(0xFF2E96B2),
                    unselectedLabelColor: Colors.grey[400],
                    labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, letterSpacing: 0.3),
                    tabs: [
                      Tab(text: AppLocalizations.of(context)!.translate('analytics')),
                      Tab(text: AppLocalizations.of(context)!.translate('medication_list')),
                    ],
                  ),
                ),
              ),
            ),
          ],
          body: Container(
            color: Colors.white,
            child: TabBarView(
              controller: _tabController,
              children: [
                // Analytics Tab
                SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 40),
                  child: Column(
                    children: [
                      _buildDashboard(totalMeds, lowStockCount, outOfStockCount),
                      const SizedBox(height: 24),
                      _buildAnalyticsSection(totalMeds, lowStockCount, outOfStockCount, goodStockCount, categoryCounts, medsWithInventoryUpdate, medsWithSuspension),
                    ],
                  ),
                ),
                // Details Tab
                _buildMedicationListTab(),
              ],
            ),
          ),
        ),
      );
  }

  Widget _buildAnalyticsSection(
      int totalMeds,
      int lowStockCount,
      int outOfStockCount,
      int goodStockCount,
      Map<String, int> categoryCounts,
      int inventoryInRange,
      int suspensionsInRange
      ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        if (_selectedDateRange != null) ...[
          _buildSectionTitle(AppLocalizations.of(context)!.translate('activity_summary'), Icons.history_edu_rounded),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildSimpleStatCard(
                  AppLocalizations.of(context)!.translate('inventory_updates'),
                  inventoryInRange.toString(),
                  Icons.inventory_2_outlined,
                  const Color(0xFF2E96B2),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildSimpleStatCard(
                  AppLocalizations.of(context)!.translate('status_changes'),
                  suspensionsInRange.toString(),
                  Icons.rule_rounded,
                  Colors.deepPurple,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        const SizedBox(height: 32),
        _buildSectionTitle(AppLocalizations.of(context)!.translate('inventory_insights'), Icons.insights_outlined),
        const SizedBox(height: 16),
        _buildStockStatusCard(goodStockCount, lowStockCount, outOfStockCount, totalMeds),
        const SizedBox(height: 16),
        _buildCategoryChartCard(categoryCounts),
        const SizedBox(height: 32),
        _buildSectionTitle(AppLocalizations.of(context)!.translate('category_distribution'), Icons.pie_chart_outline),
        const SizedBox(height: 16),
        _buildCategorySection(categoryCounts, totalMeds),
        const SizedBox(height: 32),
        if (widget.medications.any((m) => m.stock <= m.refillThreshold)) ...[
          _buildSectionTitle(AppLocalizations.of(context)!.translate('items_requiring_attention'), Icons.notifications_active_outlined),
          const SizedBox(height: 16),
          _buildAttentionList(),
          const SizedBox(height: 24),
        ],
      ],
    );
  }

  Widget _buildAttentionList() {
    final attentionMeds = widget.medications.where((m) => m.stock <= m.refillThreshold).toList();
    attentionMeds.sort((a, b) => (a.stock / a.refillThreshold).compareTo(b.stock / b.refillThreshold));

    return Column(
      children: attentionMeds.take(5).map((med) {
        bool isCritical = med.stock <= (med.refillThreshold * 0.5);
        Color color = isCritical ? Color(0xFFEF4444) : Color(0xFFF59E0B);
        
        return Container(
          margin: EdgeInsets.only(bottom: 12),
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: color.withOpacity(0.05),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withOpacity(0.2)),
          ),
          child: Row(
            children: [
              Icon(isCritical ? Icons.report_problem_rounded : Icons.warning_rounded, color: color, size: 20),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      med.name,
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    Text(
                      "${AppLocalizations.of(context)!.translate('current_stock')}: ${med.stock} ${med.dosageUnit}",
                      style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                    ),
                  ],
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isCritical ? AppLocalizations.of(context)!.translate('status_critical') : AppLocalizations.of(context)!.translate('status_low'),
                  style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildSectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFF2E96B2).withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: const Color(0xFF2E96B2), size: 20),
        ),
        const SizedBox(width: 12),
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Color(0xFF1F2937),
            letterSpacing: -0.5,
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
              Icon(Icons.pie_chart_outline, color: Color(0xFF2E96B2), size: 18),
              SizedBox(width: 8),
              Text(
                AppLocalizations.of(context)!.translate('stock_status'),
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
            height: 250,
            child: SfCircularChart(
              margin: EdgeInsets.zero,
              legend: Legend(
                isVisible: true,
                position: LegendPosition.bottom,
                overflowMode: LegendItemOverflowMode.wrap,
                textStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
              series: <PieSeries<ChartData, String>>[
                PieSeries<ChartData, String>(
                  onPointTap: (ChartPointDetails details) {
                    if (details.pointIndex != null) {
                      final statusFilters = ['Good', 'Low', 'Critical'];
                      setState(() {
                        _stockStatusFilter = statusFilters[details.pointIndex!];
                        _applyFilters();
                      });
                      _tabController.animateTo(1);
                    }
                  },
                  dataSource: [
                    ChartData(AppLocalizations.of(context)!.translate('status_good'), good, Color(0xFF10B981)),
                    ChartData(AppLocalizations.of(context)!.translate('status_low'), low, Color(0xFFF59E0B)),
                    ChartData(AppLocalizations.of(context)!.translate('status_critical'), critical, Color(0xFFEF4444)),
                  ],
                  xValueMapper: (ChartData data, _) => data.x,
                  yValueMapper: (ChartData data, _) => data.y,
                  pointColorMapper: (ChartData data, _) => data.color,
                  dataLabelMapper: (ChartData data, _) => '${(data.y / total * 100).toStringAsFixed(1)}%',
                  dataLabelSettings: DataLabelSettings(
                    isVisible: true,
                    labelPosition: ChartDataLabelPosition.outside,
                    textStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  enableTooltip: true,
                  explode: true,
                  explodeIndex: 2, 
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
              Icon(Icons.category_rounded, color: Color(0xFF2E96B2), size: 18),
              SizedBox(width: 8),
              Text(
                AppLocalizations.of(context)!.translate('by_category'),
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
            height: 220,
            child: SfCartesianChart(
              margin: EdgeInsets.all(8),
              primaryXAxis: CategoryAxis(
                labelStyle: TextStyle(fontSize: 10, fontWeight: FontWeight.w500),
                majorGridLines: MajorGridLines(width: 0),
              ),
              primaryYAxis: NumericAxis(
                minimum: 0,
                majorGridLines: MajorGridLines(width: 1, color: Colors.grey[200]),
              ),
              series: <ColumnSeries<ChartData, String>>[
                ColumnSeries<ChartData, String>(
                  onPointTap: (ChartPointDetails details) {
                    if (details.pointIndex != null) {
                      final categories = categoryCounts.keys.toList();
                      setState(() {
                        _selectedCategory = categories[details.pointIndex!];
                        _applyFilters();
                      });
                      _tabController.animateTo(1);
                    }
                  },
                  dataSource: categoryCounts.entries
                      .map((e) => ChartData(e.key, e.value, Color(0xFF2E96B2)))
                      .toList(),
                  xValueMapper: (ChartData data, _) => data.x,
                  yValueMapper: (ChartData data, _) => data.y,
                  color: Color(0xFF2E96B2),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(8),
                    topRight: Radius.circular(8),
                  ),
                  dataLabelSettings: DataLabelSettings(isVisible: true),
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
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [const Color(0xFFFFF7ED), Colors.white],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.orange.withOpacity(0.1), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.orange.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.orange.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.tune_rounded, color: Colors.orange, size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocalizations.of(context)!.translate('active_filters').toUpperCase(),
                  style: TextStyle(
                    color: Colors.orange[800],
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _getFilterDescription(),
                  style: TextStyle(
                    color: Colors.orange[900],
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: _clearFilters,
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Icon(Icons.close_rounded, color: Colors.orange[300], size: 20),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _getFilterDescription() {
    List<String> filters = [];
    if (_searchQuery.isNotEmpty) {
      filters.add('"${_searchQuery}"');
    }
    if (_stockStatusFilter != 'All') {
      String statusLoc = _stockStatusFilter;
      if (_stockStatusFilter == 'Critical') statusLoc = AppLocalizations.of(context)!.translate('status_critical');
      else if (_stockStatusFilter == 'Low') statusLoc = AppLocalizations.of(context)!.translate('status_low');
      else if (_stockStatusFilter == 'Good') statusLoc = AppLocalizations.of(context)!.translate('status_good');
      
      filters.add(AppLocalizations.of(context)!.translate('filter_description_status').replaceAll('{status}', statusLoc));
    }
    if (_selectedCategory != 'All') {
      filters.add(AppLocalizations.of(context)!.translate('filter_description_category').replaceAll('{category}', _selectedCategory));
    }
    if (_selectedForm != 'All') {
      filters.add(_selectedForm);
    }
    if (_selectedDateRange != null) {
      filters.add("${_selectedDateRange!.start.day}/${_selectedDateRange!.start.month} - ${_selectedDateRange!.end.day}/${_selectedDateRange!.end.month}");
    }
    return filters.join(' • ');
  }

  void _clearFilters() {
    setState(() {
      _stockStatusFilter = 'All';
      _selectedCategory = 'All';
      _selectedForm = 'All';
      _searchQuery = '';
      _selectedDateRange = null;
      filteredMedications = widget.medications;
    });
  }

  Widget _buildDashboard(int total, int low, int out) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        _buildSectionTitle(AppLocalizations.of(context)!.translate('dashboard_summary'), Icons.analytics_outlined),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 0.95,
          children: [
            _buildSummaryCard(AppLocalizations.of(context)!.translate('total_medications'), total.toString(), Icons.medication_outlined, Colors.blue),
            _buildSummaryCard(AppLocalizations.of(context)!.translate('low_in_stock'), low.toString(), Icons.warning_amber_outlined, Colors.orange),
            _buildSummaryCard(AppLocalizations.of(context)!.translate('out_of_stock'), out.toString(), Icons.error_outline_rounded, Colors.red),
          ],
        ),
      ],
    );
  }

  Widget _buildSummaryCard(String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.05),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.1), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.grey[600],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  void _showFilterDialog() {
    // Temporary variables to hold state during dialog interaction
    String tempStockFilter = _stockStatusFilter;
    String tempFormFilter = _selectedForm;
    String tempCategoryFilter = _selectedCategory;
    DateTimeRange? tempDateRange = _selectedDateRange;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Container(
          height: MediaQuery.of(context).size.height * 0.85,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(30),
              topRight: Radius.circular(30),
            ),
          ),
          child: Column(
            children: [
              // Header
              Container(
                padding: const EdgeInsets.fromLTRB(24, 20, 16, 16),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: Colors.grey[100]!)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      AppLocalizations.of(context)!.translate('filter_medications'),
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF1F2937)),
                    ),
                    TextButton(
                      onPressed: () {
                        setSheetState(() {
                          tempStockFilter = 'All';
                          tempFormFilter = 'All';
                          tempCategoryFilter = 'All';
                          tempDateRange = null;
                        });
                      },
                      child: Text(
                        AppLocalizations.of(context)!.translate('clear_all'),
                        style: const TextStyle(color: Color(0xFF2E96B2), fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),

              // Scrollable Content
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Stock Status Chips
                      _buildFilterLabel(AppLocalizations.of(context)!.translate('filtered_by_status')),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: ['All', 'Good', 'Low', 'Critical', 'Out of Stock'].map((status) {
                          final isSelected = tempStockFilter == status;
                          String display = status;
                          if (status == 'All') display = AppLocalizations.of(context)!.translate('all_medication');
                          else if (status == 'Good') display = AppLocalizations.of(context)!.translate('status_good');
                          else if (status == 'Low') display = AppLocalizations.of(context)!.translate('status_low');
                          else if (status == 'Critical') display = AppLocalizations.of(context)!.translate('status_critical');
                          else if (status == 'Out of Stock') display = AppLocalizations.of(context)!.translate('out_of_stock');

                          return ChoiceChip(
                            label: Text(display),
                            selected: isSelected,
                            onSelected: (val) => setSheetState(() => tempStockFilter = status),
                            selectedColor: const Color(0xFF2E96B2).withOpacity(0.15),
                            backgroundColor: Colors.grey[100],
                            labelStyle: TextStyle(
                              color: isSelected ? const Color(0xFF2E96B2) : Colors.grey[700],
                              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                              fontSize: 13,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(color: isSelected ? const Color(0xFF2E96B2) : Colors.transparent),
                            ),
                            showCheckmark: false,
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                          );
                        }).toList(),
                      ),

                      const SizedBox(height: 32),
                      // Dosage Form Chips
                      _buildFilterLabel(AppLocalizations.of(context)!.translate('filter_by_type')),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _availableForms.map((form) {
                          final isSelected = tempFormFilter == form;
                          return ChoiceChip(
                            label: Text(form),
                            selected: isSelected,
                            onSelected: (val) => setSheetState(() => tempFormFilter = form),
                            selectedColor: const Color(0xFF2E96B2).withOpacity(0.15),
                            backgroundColor: Colors.grey[100],
                            labelStyle: TextStyle(
                              color: isSelected ? const Color(0xFF2E96B2) : Colors.grey[700],
                              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                              fontSize: 13,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(color: isSelected ? const Color(0xFF2E96B2) : Colors.transparent),
                            ),
                            showCheckmark: false,
                          );
                        }).toList(),
                      ),

                      const SizedBox(height: 32),
                      // Date Range
                      _buildFilterLabel(AppLocalizations.of(context)!.translate('filter_by_date_range')),
                      const SizedBox(height: 12),
                      InkWell(
                        onTap: () async {
                          final DateTimeRange? picked = await showDateRangePicker(
                            context: context,
                            firstDate: DateTime(2020),
                            lastDate: DateTime.now().add(const Duration(days: 365)),
                            initialDateRange: tempDateRange,
                            builder: (context, child) => Theme(
                              data: Theme.of(context).copyWith(
                                colorScheme: ColorScheme.light(
                                  primary: const Color(0xFF2E96B2),
                                  onPrimary: Colors.white,
                                  onSurface: Colors.grey[800]!,
                                ),
                              ),
                              child: child!,
                            ),
                          );
                          if (picked != null) setSheetState(() => tempDateRange = picked);
                        },
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2E96B2).withOpacity(0.05),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFF2E96B2).withOpacity(0.15)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.calendar_today_rounded, size: 18, color: Color(0xFF2E96B2)),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  tempDateRange == null 
                                    ? AppLocalizations.of(context)!.translate('select_date_range')
                                    : "${tempDateRange!.start.day}/${tempDateRange!.start.month}/${tempDateRange!.start.year} - ${tempDateRange!.end.day}/${tempDateRange!.end.month}/${tempDateRange!.end.year}",
                                  style: TextStyle(
                                    fontSize: 14, 
                                    color: tempDateRange == null ? Colors.grey[500] : const Color(0xFF2E96B2),
                                    fontWeight: tempDateRange == null ? FontWeight.normal : FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 32),
                      // Categories
                      _buildFilterLabel(AppLocalizations.of(context)!.translate('filtered_by_category')),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _availableCategories.map((cat) {
                          final isSelected = tempCategoryFilter == cat;
                          return ChoiceChip(
                            label: Text(cat),
                            selected: isSelected,
                            onSelected: (val) => setSheetState(() => tempCategoryFilter = cat),
                            selectedColor: const Color(0xFF2E96B2).withOpacity(0.15),
                            backgroundColor: Colors.grey[100],
                            labelStyle: TextStyle(
                              color: isSelected ? const Color(0xFF2E96B2) : Colors.grey[700],
                              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                              fontSize: 13,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(color: isSelected ? const Color(0xFF2E96B2) : Colors.transparent),
                            ),
                            showCheckmark: false,
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),

              // Bottom Action
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, -5)),
                  ],
                ),
                child: SafeArea(
                  child: ElevatedButton(
                    onPressed: () {
                      setState(() {
                        _stockStatusFilter = tempStockFilter;
                        _selectedForm = tempFormFilter;
                        _selectedCategory = tempCategoryFilter;
                        _selectedDateRange = tempDateRange;
                      });
                      _applyFilters();
                      Navigator.pop(context);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2E96B2),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 56),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      elevation: 0,
                    ),
                    child: Text(
                      AppLocalizations.of(context)!.translate('apply_filters'),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: 0.5),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterLabel(String label) {
    return Text(
      label,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w800,
        color: Color(0xFF374151),
        letterSpacing: -0.2,
      ),
    );
  }

  Widget _buildSimpleStatCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1A1A1A),
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey[600],
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
  // ---------------- NEW MEDICATION LIST SECTION ----------------
  Widget _buildMedicationListTab() {
    if (filteredMedications.isEmpty) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 40),
        child: Column(
          children: [
            _buildSearchBar(),
            const SizedBox(height: 20),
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
                      AppLocalizations.of(context)!.translate('no_matching_medications'),
                      style: TextStyle(fontSize: 18, color: Colors.grey[800], fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      AppLocalizations.of(context)!.translate('no_matching_medications_desc'),
                      style: TextStyle(color: Colors.grey[500]),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 40),
      itemCount: filteredMedications.length + 1, // +1 for Search Bar
      itemBuilder: (context, index) {
        if (index == 0) {
          return Column(
            children: [
              _buildSearchBar(),
              const SizedBox(height: 20),
            ],
          );
        }
        return _buildMedicationCard(filteredMedications[index - 1]);
      },
    );
  }

  
  Widget _buildSearchBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2E96B2).withOpacity(0.08),
            blurRadius: 15,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: TextField(
        onChanged: (value) {
          setState(() {
            _searchQuery = value;
          });
          _applyFilters();
        },
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
        decoration: InputDecoration(
          hintText: AppLocalizations.of(context)!.translate('search_medications_hint'),
          hintStyle: TextStyle(color: Colors.grey[400], fontSize: 15, fontWeight: FontWeight.w400),
          prefixIcon: Icon(Icons.search_rounded, color: const Color(0xFF2E96B2), size: 22),
          suffixIcon: _searchQuery.isNotEmpty 
            ? IconButton(
                icon: const Icon(Icons.clear_rounded, size: 20),
                onPressed: () {
                  setState(() {
                    _searchQuery = '';
                  });
                  _applyFilters();
                },
              ) 
            : null,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: BorderSide.none,
          ),
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(vertical: 15, horizontal: 20),
        ),
      ),
    );
  }

  Widget _buildMedicationCard(Medication med) {
    bool isCritical = med.stock <= (med.refillThreshold * 0.5);
    bool isLow = med.stock <= med.refillThreshold && !isCritical;
    Color statusColor = isCritical ? Color(0xFFEF4444) : isLow ? Color(0xFFF59E0B) : Color(0xFF10B981);
    String statusText = isCritical 
        ? AppLocalizations.of(context)!.translate('status_critical') 
        : isLow 
            ? AppLocalizations.of(context)!.translate('status_low') 
            : AppLocalizations.of(context)!.translate('status_good');

    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.05),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: _buildMedicationImage(med, med.suspended),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            med.name,
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF1F2937),
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 6),

                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: statusColor.withOpacity(0.1), width: 1),
                      ),
                      child: Text(
                        statusText,
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.w800,
                          fontSize: 10,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                // Modern Stock Progress
                InkWell(
                  onTap: () => _showHistorySheet(med),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF9FAFB),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.grey[100]!.withOpacity(0.5)),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              AppLocalizations.of(context)!.translate('current_inventory'),
                              style: TextStyle(fontSize: 14, color: Colors.grey[600], fontWeight: FontWeight.w700),
                            ),
                            RichText(
                              text: TextSpan(
                                children: [
                                  TextSpan(
                                    text: "${med.stock} / ",
                                    style: TextStyle(fontSize: 22, color: statusColor, fontWeight: FontWeight.w900),
                                  ),
                                  TextSpan(
                                    text: "${med.refillThreshold}",
                                    style: TextStyle(fontSize: 16, color: Colors.grey[400], fontWeight: FontWeight.w700),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Stack(
                          children: [
                            Container(
                              height: 12,
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.grey[100]!, width: 1),
                              ),
                            ),
                            LayoutBuilder(builder: (context, constraints) {
                              final progress = (med.stock / (med.refillThreshold * 2.5)).clamp(0.0, 1.0);
                              return AnimatedContainer(
                                duration: const Duration(milliseconds: 600),
                                height: 12,
                                width: constraints.maxWidth * progress,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [statusColor, statusColor.withOpacity(0.8)],
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                  boxShadow: [
                                    BoxShadow(
                                      color: statusColor.withOpacity(0.2),
                                      blurRadius: 4,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey[100]!),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.touch_app_rounded, size: 18, color: const Color(0xFF2E96B2)),
                              const SizedBox(width: 8),
                              Text(
                                AppLocalizations.of(context)!.translate('tap_to_view_details'),
                                style: const TextStyle(
                                  fontSize: 14, 
                                  color: Color(0xFF2E96B2), 
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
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
          ),
        ],
      ),
    );
  }

  void _showHistorySheet(Medication med) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.75,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(30),
            topRight: Radius.circular(30),
          ),
        ),
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[200],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Row(
                children: [
                  _buildMedicationIcon(med, med.suspended),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          med.name,
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF1F2937)),
                        ),
                        Builder(builder: (context) {
                          final totalUnits = med.inventoryHistory.fold(0.0, (sum, item) => sum + (item['change'] as num).abs());
                          return Text(
                            "${med.inventoryHistory.length} ${AppLocalizations.of(context)!.translate('records_found')} • ${totalUnits.toStringAsFixed(totalUnits % 1 == 0 ? 0 : 1)} ${AppLocalizations.of(context)!.translate('total_units_affected')}",
                            style: TextStyle(fontSize: 12, color: Colors.grey[500], fontWeight: FontWeight.w600),
                          );
                        }),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: DefaultTabController(
                length: 2,
                child: Column(
                  children: [
                    TabBar(
                      indicatorColor: const Color(0xFF2E96B2),
                      indicatorWeight: 3,
                      labelColor: const Color(0xFF2E96B2),
                      unselectedLabelColor: Colors.grey[400],
                      labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, letterSpacing: 0.5),
                      tabs: [
                        Tab(text: AppLocalizations.of(context)!.translate('inventory_log').toUpperCase()),
                        Tab(text: AppLocalizations.of(context)!.translate('status_log').toUpperCase()),
                      ],
                    ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          _buildLogList(med, 'inventory'),
                          _buildLogList(med, 'suspension'),
                        ],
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

  Widget _buildLogList(Medication med, String type) {
    List<Map<String, dynamic>> history = [];
    if (type == 'inventory') {
      history = med.inventoryHistory.map((e) => {...e, 'logType': 'inventory'}).toList();
    } else {
      history = med.suspensionHistory.map((e) => {...e, 'logType': 'suspension'}).toList();
    }
    history.sort((a, b) => (b['date'] as DateTime).compareTo(a['date'] as DateTime));

    if (history.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.history_toggle_off_rounded, size: 80, color: Colors.grey[300]),
            const SizedBox(height: 16),
            Text(
              AppLocalizations.of(context)!.translate('no_records_found'),
              style: TextStyle(color: Colors.grey[400], fontWeight: FontWeight.w500, fontSize: 16),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(24),
      itemCount: history.length,
      itemBuilder: (context, index) {
        final item = history[index];
        final date = item['date'] as DateTime;
        final isInventory = item['logType'] == 'inventory';
        
        return Container(
          margin: const EdgeInsets.only(bottom: 24),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isInventory 
                      ? const Color(0xFF2E96B2).withOpacity(0.08) 
                      : (item['action'] == 'suspend' ? Colors.red[50] : Colors.green[50]),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isInventory 
                      ? Icons.inventory_2_outlined 
                      : (item['action'] == 'suspend' ? Icons.pause_circle_outline : Icons.play_circle_outline),
                  size: 18,
                  color: isInventory 
                      ? const Color(0xFF2E96B2) 
                      : (item['action'] == 'suspend' ? Colors.red[400] : Colors.green[400]),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isInventory 
                          ? (item['reason'] == 'Stock Refill' 
                              ? AppLocalizations.of(context)!.translate('stock_refill') 
                              : item['reason'] == 'Quick Refill'
                                  ? AppLocalizations.of(context)!.translate('quick_refill')
                                      : item['reason'] == 'Manual Correction'
                                          ? AppLocalizations.of(context)!.translate('manual_correction')
                                          : item['reason'] == 'Manual Adjustment'
                                              ? AppLocalizations.of(context)!.translate('manual_adjustment')
                                              : item['reason'] == 'Edit Total Stock'
                                                  ? AppLocalizations.of(context)!.translate('edit_total_stock')
                                                  : item['reason'])
                          : (item['action'] == 'suspend' 
                              ? AppLocalizations.of(context)!.translate('device_suspended') 
                              : AppLocalizations.of(context)!.translate('intake_restored')),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF1F2937)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "${date.day}/${date.month}/${date.year} • ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}",
                      style: TextStyle(fontSize: 12, color: Colors.grey[500], fontWeight: FontWeight.w500),
                    ),
                    if (isInventory)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: item['change'] > 0 ? Colors.green[50] : Colors.orange[50],
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            "${item['change'] > 0 ? '+' : ''}${item['change'].toStringAsFixed(item['change'] % 1 == 0 ? 0 : 1)} units",
                            style: TextStyle(
                              fontSize: 12, 
                              color: item['change'] > 0 ? Colors.green[700] : Colors.orange[700], 
                              fontWeight: FontWeight.w800
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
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
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isSuspended 
            ? [Colors.grey[100]!, Colors.grey[200]!] 
            : [_getColorFromValue(med.color).withOpacity(0.15), _getColorFromValue(med.color).withOpacity(0.05)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isSuspended ? Colors.grey[300]! : _getColorFromValue(med.color).withOpacity(0.1),
          width: 2,
        ),
      ),
      child: Center(
        child: Icon(
          _getIconFromCodePoint(med.icon),
          size: 32,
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
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.grey[100]!, width: 2),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Image.network(
            imagePathToUse,
            width: 64,
            height: 64,
            fit: BoxFit.cover,
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    value: loadingProgress.expectedTotalBytes != null
                        ? loadingProgress.cumulativeBytesLoaded /
                            loadingProgress.expectedTotalBytes!
                        : null,
                  ),
                ),
              );
            },
            errorBuilder: (context, error, stackTrace) =>
                _buildMedicationIcon(med, isSuspended),
          ),
        ),
      );
    } else if (imagePathToUse.isNotEmpty) {
      try {
        final file = File(imagePathToUse);
        if (file.existsSync()) {
          return Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.grey[100]!, width: 2),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.file(
                file,
                width: 64,
                height: 64,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    _buildMedicationIcon(med, isSuspended),
              ),
            ),
          );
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
                AppLocalizations.of(context)!.translate('category_distribution'),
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
            Text(AppLocalizations.of(context)!.translate('export_report_as'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            SizedBox(height: 16),
            ListTile(
              leading: Icon(Icons.picture_as_pdf, color: Colors.red),
              title: Text(AppLocalizations.of(context)!.translate('pdf_document')),
              onTap: () {
                Navigator.pop(context);
                _generateAndSharePdf();
              },
            ),
            ListTile(
              leading: Icon(Icons.table_chart, color: Colors.green),
              title: Text(AppLocalizations.of(context)!.translate('excel_spreadsheet')),
              onTap: () {
                Navigator.pop(context);
                _showExportMessage(AppLocalizations.of(context)!.translate('excel_export_msg'));
              },
            ),
            ListTile(
              leading: Icon(Icons.image, color: Colors.blue),
              title: Text(AppLocalizations.of(context)!.translate('image')),
              onTap: () {
                Navigator.pop(context);
                _showExportMessage(AppLocalizations.of(context)!.translate('image_export_msg'));
              },
            ),
          ],
        ),
      ),
    );
  }

  String _formatDosage(double quantity, String unit) {
    if (quantity == quantity.toInt().toDouble()) {
      return "${quantity.toInt()} $unit";
    }
    return "${quantity.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '')} $unit";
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
           
      // Localize strings for PDF
      final String title = AppLocalizations.of(context)!.translate('inventory_report');
      final String generatedOn = AppLocalizations.of(context)!.translate('generated_on');
      
      // Load Chinese-supporting font for PDF
      final font = await PdfGoogleFonts.notoSansSCRegular();
      final boldFont = await PdfGoogleFonts.notoSansSCBold();
      
      final String quickStats = AppLocalizations.of(context)!.translate('quick_statistics');
      final String totalMedsLabel = AppLocalizations.of(context)!.translate('total_meds');
      final String lowStockLabel = AppLocalizations.of(context)!.translate('low_stock');
      final String criticalStockLabel = AppLocalizations.of(context)!.translate('critical');
      final String medDetailsLabel = AppLocalizations.of(context)!.translate('medication_details');
      final String noMedsFound = AppLocalizations.of(context)!.translate('no_medications_found');
      final String nameHeader = AppLocalizations.of(context)!.translate('medication_name');
      final String dosageHeader = AppLocalizations.of(context)!.translate('dosage');
      final String stockHeader = AppLocalizations.of(context)!.translate('stock');
      final String categoriesHeader = AppLocalizations.of(context)!.translate('categories');
      final String statusHeader = AppLocalizations.of(context)!.translate('stock_status');
      final String inventoryLogLabel = AppLocalizations.of(context)!.translate('inventory_log');
      final String statusLogLabel = AppLocalizations.of(context)!.translate('status_log');
      final String suspendedLabel = AppLocalizations.of(context)!.translate('suspended_status');
      final String recoveredLabel = AppLocalizations.of(context)!.translate('recovered_status');

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.all(32),
          theme: pw.ThemeData.withFont(
            base: font,
            bold: boldFont,
          ),
          build: (pw.Context pdfContext) {
            return [
              // Professional Header
              pw.Header(
                level: 0,
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          title,
                          style: pw.TextStyle(
                            color: PdfColor.fromInt(0xFF2E96B2),
                            fontSize: 28,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                         pw.Text(
                          "Care Companion Health Services",
                          style: pw.TextStyle(
                            font: pw.Font.helvetica(),
                            color: PdfColors.grey700,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        if (_selectedDateRange != null)
                          pw.Text(
                            "${_selectedDateRange!.start.day}/${_selectedDateRange!.start.month}/${_selectedDateRange!.start.year} - ${_selectedDateRange!.end.day}/${_selectedDateRange!.end.month}/${_selectedDateRange!.end.year}",
                            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10, color: PdfColors.grey700),
                          ),
                        pw.Text(
                          "${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}",
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                        ),
                        pw.Text(
                          "${DateTime.now().hour}:${DateTime.now().minute.toString().padLeft(2, '0')}",
                          style: pw.TextStyle(color: PdfColors.grey600, fontSize: 10),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 24),

              // Summary Section
              pw.Container(
                padding: pw.EdgeInsets.all(16),
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey100,
                  borderRadius: pw.BorderRadius.circular(8),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(quickStats, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
                    pw.SizedBox(height: 12),
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                      children: [
                        _buildPdfStatCard(totalMedsLabel, totalMeds.toString(), PdfColor.fromInt(0xFF2E96B2)),
                        _buildPdfStatCard(lowStockLabel, lowStockCount.toString(), PdfColors.orange),
                        _buildPdfStatCard(criticalStockLabel, criticalStockCount.toString(), PdfColors.red),
                      ],
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 32),

              // Alert Section (if any critical items)
              if (criticalStockCount > 0) ...[
                pw.Container(
                  padding: pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.red, width: 2),
                    borderRadius: pw.BorderRadius.circular(8),
                  ),
                  child: pw.Row(
                    children: [
                      pw.Container(
                        width: 10,
                        height: 10,
                        decoration: pw.BoxDecoration(color: PdfColors.red, shape: pw.BoxShape.circle),
                      ),
                      pw.SizedBox(width: 8),
                      pw.Text(
                        AppLocalizations.of(context)!.translate('critical_stock_alert').replaceAll('{count}', criticalStockCount.toString()),
                        style: pw.TextStyle(color: PdfColors.red, fontWeight: pw.FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(height: 24),
              ],

              // Medication Detail Table
              pw.Text(
                medDetailsLabel,
                style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 12),

              if (filteredMedications.isEmpty)
                pw.Text(noMedsFound, style: pw.TextStyle(fontSize: 12, color: PdfColors.grey500)),

              if (filteredMedications.isNotEmpty)
                pw.TableHelper.fromTextArray(
                  headerDecoration: pw.BoxDecoration(color: PdfColor.fromInt(0xFF2E96B2)),
                  headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold),
                  cellAlignment: pw.Alignment.centerLeft,
                  headerAlignment: pw.Alignment.centerLeft,
                  data: [
                    [nameHeader, dosageHeader, stockHeader, categoriesHeader, statusHeader],
                    ...filteredMedications.map((med) {
                      final isCritical = med.stock <= (med.refillThreshold * 0.5);
                      final isLow = med.stock <= med.refillThreshold && !isCritical;
                      final statusKey = isCritical ? 'status_critical' : isLow ? 'status_low' : 'status_good';
                      final statusTranslate = AppLocalizations.of(context)!.translate(statusKey);
                      final categoriesText = (med.categories == null || med.categories!.isEmpty) 
                          ? AppLocalizations.of(context)!.translate('uncategorized')
                          : med.categories!.join(', ');
                      return [
                        med.name,
                        _formatDosage(med.dosageQuantity, med.dosageUnit),
                        med.stock.toString(),
                        categoriesText,
                        statusTranslate
                      ];
                    }),
                  ],
                ),
              
              pw.SizedBox(height: 30),

              // History Logs Section
              pw.Text(
                AppLocalizations.of(context)!.translate('recent_activity_logs'),
                style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 10),
              ...filteredMedications.where((m) {
                if (_selectedDateRange == null) return m.inventoryHistory.isNotEmpty || m.suspensionHistory.isNotEmpty;
                return m.inventoryHistory.any((h) {
                  final d = h['date'] as DateTime;
                  return d.isAfter(_selectedDateRange!.start.subtract(const Duration(days: 1))) && 
                         d.isBefore(_selectedDateRange!.end.add(const Duration(days: 1)));
                }) || m.suspensionHistory.any((h) {
                  final d = h['date'] as DateTime;
                  return d.isAfter(_selectedDateRange!.start.subtract(const Duration(days: 1))) && 
                         d.isBefore(_selectedDateRange!.end.add(const Duration(days: 1)));
                });
              }).map((med) {
                final invHistory = _selectedDateRange == null 
                  ? med.inventoryHistory.take(2).toList()
                  : med.inventoryHistory.where((h) {
                      final d = h['date'] as DateTime;
                      return d.isAfter(_selectedDateRange!.start.subtract(const Duration(days: 1))) && 
                             d.isBefore(_selectedDateRange!.end.add(const Duration(days: 1)));
                    }).toList();

                final suspHistory = _selectedDateRange == null 
                  ? med.suspensionHistory.take(2).toList()
                  : med.suspensionHistory.where((h) {
                      final d = h['date'] as DateTime;
                      return d.isAfter(_selectedDateRange!.start.subtract(const Duration(days: 1))) && 
                             d.isBefore(_selectedDateRange!.end.add(const Duration(days: 1)));
                    }).toList();

                return pw.Padding(
                  padding: pw.EdgeInsets.only(bottom: 12),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(med.name, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
                      pw.SizedBox(height: 4),
                      if (invHistory.isNotEmpty) 
                        pw.Bullet(
                          text: "${AppLocalizations.of(context)!.translate('inventory_label_short')}${invHistory.map((h) => 
                            "${(h['date'] as DateTime).day}/${(h['date'] as DateTime).month}: ${h['change'] > 0 ? '+' : ''}${h['change']} (${h['reason']})").join('; ')}",
                          style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
                        ),
                      if (suspHistory.isNotEmpty)
                        pw.Bullet(
                          text: "${AppLocalizations.of(context)!.translate('status_label_short')}${suspHistory.map((h) {
                            final statusKey = h['action'] == 'suspend' ? 'suspended_status' : 'recovered_status';
                            return "${(h['date'] as DateTime).day}/${(h['date'] as DateTime).month}: ${AppLocalizations.of(context)!.translate(statusKey)}";
                          }).join('; ')}",
                          style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
                        ),
                    ],
                  ),
                );
              }).toList(),
            ];
          },
          footer: (pw.Context pdfContext) {
            return pw.Container(
              alignment: pw.Alignment.centerRight,
              margin: pw.EdgeInsets.only(top: 10),
              child: pw.Text(
                AppLocalizations.of(context)!.translate('page_indicator')
                  .replaceAll('{current}', pdfContext.pageNumber.toString())
                  .replaceAll('{total}', pdfContext.pagesCount.toString()),
                style: pw.TextStyle(color: PdfColors.grey500, fontSize: 10),
              ),
            );
          }
        ),
      );

      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdf.save(),
        name: '${title}_${DateTime.now().millisecondsSinceEpoch}.pdf',
      );

    } catch (e) {
      print("PDF Generation Error: $e");
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("${AppLocalizations.of(context)!.translate('pdf_generation_error')} ${e.toString()}"),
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
          width: 50,
          height: 50,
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
              size: 26,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModernActionBadge({
    required IconData icon, 
    required VoidCallback onTap, 
    bool isPrimary = false,
    bool hasBadge = false,
  }) {
    return Stack(
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: 50,
              height: 50,
              margin: const EdgeInsets.only(right: 8),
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
                  color: (hasBadge && icon == Icons.filter_alt_rounded) 
                      ? Colors.orange 
                      : const Color(0xFF2E96B2),
                  size: 26,
                ),
              ),
            ),
          ),
        ),
        if (hasBadge)
          Positioned(
            top: 2,
            right: 10,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: Colors.orange,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
              ),
            ),
          ),
      ],
    );
  }
}

class ChartData {
  final String x;
  final int y;
  final Color color;

  ChartData(this.x, this.y, this.color);
}