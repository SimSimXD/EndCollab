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
  final int initialIndex;

  const MedicationReportPage({
    required this.medications,
    this.initialIndex = 0,
    Key? key,
  }) : super(key: key);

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
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    filteredMedications = widget.medications;
    _tabController = TabController(length: 2, vsync: this, initialIndex: widget.initialIndex);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(MedicationReportPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.medications != oldWidget.medications) {
      _applyFilters();
    }
  }

  void _applyFilters() {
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
        appBar: AppBar(
          toolbarHeight: 80,
          backgroundColor: const Color(0xFF2E96B2),
          centerTitle: false,
          elevation: 0,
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
          flexibleSpace: Container(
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
                  padding: const EdgeInsets.fromLTRB(24, 75, 24, 0), // Adjusted top padding for layout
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
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Text(
            AppLocalizations.of(context)!.translate('tap_charts_to_filter'),
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey[600],
              fontStyle: FontStyle.italic,
            ),
          ),
        ),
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
                      "${AppLocalizations.of(context)!.translate('current_stock')}: ${med.stock % 1 == 0 ? med.stock.toInt() : med.stock} ${AppLocalizations.of(context)!.translate(med.dosageUnit.toLowerCase())}",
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
              const Spacer(),
              Text(
                AppLocalizations.of(context)!.translate('tap_to_view_details'),
                style: TextStyle(
                  fontSize: 11,
                  color: const Color(0xFF2E96B2),
                  fontWeight: FontWeight.w500,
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
                        _selectedCategory = 'All'; // Clear category filter to avoid mixing
                        _applyFilters();
                      });
                      _tabController.animateTo(1);
                      _ensureScrollToTop();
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
              const Spacer(),
              Text(
                AppLocalizations.of(context)!.translate('tap_to_view_details'),
                style: TextStyle(
                  fontSize: 11,
                  color: const Color(0xFF2E96B2),
                  fontWeight: FontWeight.w500,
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
                        _stockStatusFilter = 'All'; // Clear status filter to avoid mixing
                        _applyFilters();
                      });
                      _tabController.animateTo(1);
                      _ensureScrollToTop();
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
                    fontSize: 13, // Increased from 11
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
  void _ensureScrollToTop() {
    // Scroll inner list to top
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    
    // Retry logic for inner list
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) _scrollController.jumpTo(0);
    });

    // Try multiple delays to catch animations
    Future.delayed(const Duration(milliseconds: 100), () {
       if (_scrollController.hasClients) _scrollController.jumpTo(0);
    });
    Future.delayed(const Duration(milliseconds: 300), () {
       if (_scrollController.hasClients) _scrollController.jumpTo(0);
    });
    Future.delayed(const Duration(milliseconds: 500), () {
       if (_scrollController.hasClients) _scrollController.jumpTo(0);
    });
  }

  Widget _buildMedicationListTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: _buildSearchBar(),
        ),
        const SizedBox(height: 20),
        Expanded(
          child: filteredMedications.isEmpty
              ? SingleChildScrollView( // Allow scrolling even when empty content might be small, but mostly for the center alignment
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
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
                )
              : ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                  itemCount: filteredMedications.length,
                  itemBuilder: (context, index) {
                    if (index < 0 || index >= filteredMedications.length) return const SizedBox.shrink();
                    return _buildMedicationCard(filteredMedications[index]);
                  },
                ),
        ),
      ],
    );
  }

  
  Widget _buildSearchBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        // Removed shadow "highlight"
      ),
      child: TextField(
        controller: _searchController,
        onChanged: (value) {
          setState(() {
            _searchQuery = value;
            _applyFilters();
          });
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
                  _searchController.clear();
                  setState(() {
                    _searchQuery = '';
                    _applyFilters();
                  });
                },
              ) 
            : null,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: BorderSide(color: Colors.grey.shade300, width: 1.5), // Grey border as requested
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: BorderSide(color: Colors.grey.shade300, width: 1.5), // Grey border as requested
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: const BorderSide(color: Color(0xFF2E96B2), width: 2.0),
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
                          // Package size info
                          if (med.packageSize != null && med.packageSize! > 0) ...[
                            Text(
                              () {
                                final locale = Localizations.localeOf(context);
                                String containerUnit = locale.languageCode == 'zh' ? '瓶' : 'bottle';
                                return "(${med.packageSize! % 1 == 0 ? med.packageSize!.toInt() : med.packageSize} ${_getLocalizedUnit(med.unit)}/$containerUnit)";
                              }(),
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.grey[600],
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                          ],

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
                          fontSize: 12, // Increased from 10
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
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              AppLocalizations.of(context)!.translate('current_inventory'),
                              style: TextStyle(fontSize: 14, color: Colors.grey[600], fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 8),
                            RichText(
                              text: TextSpan(
                                children: [
                                  TextSpan(
                                    text: "${med.stock % 1 == 0 ? med.stock.toInt() : med.stock} ${_getLocalizedUnit(med.unit)}",
                                    style: TextStyle(fontSize: 22, color: statusColor, fontWeight: FontWeight.w900),
                                  ),
                                  // Add bottle count if available and is integer
                                  if (med.packageSize != null && med.packageSize! > 0) ...[
                                    () {
                                      final bottles = med.stock / med.packageSize!;
                                      if (bottles == bottles.toInt().toDouble() && bottles >= 1) {
                                        final locale = Localizations.localeOf(context);
                                        String bottleUnit = locale.languageCode == 'zh' ? '瓶' : 'bottle';
                                        if (bottles > 1 && locale.languageCode != 'zh') bottleUnit = 'bottles';
                                        return TextSpan(
                                          text: " (${bottles.toInt()} $bottleUnit)",
                                          style: TextStyle(fontSize: 14, color: Colors.grey[500], fontWeight: FontWeight.w600),
                                        );
                                      }
                                      return const TextSpan(text: "");
                                    }(),
                                  ],
                                  TextSpan(
                                    text: " / ${med.refillThreshold % 1 == 0 ? med.refillThreshold.toInt() : med.refillThreshold} ${_getLocalizedUnit(med.unit)}",
                                    style: TextStyle(fontSize: 15, color: Colors.grey[400], fontWeight: FontWeight.w700),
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
                child: StatefulBuilder(
                  builder: (BuildContext context, StateSetter setModalState) {
                    // Define state variables inside the builder closure? 
                    // No, StatefulBuilder doesn't persist state across rebuilds if variables are defined inside 'builder'. 
                    // They must be outside or we rely on 'setModalState' updating variables defined in the parent scope?
                    // Actually, StatefulBuilder is just a widget. To hold state *local* to the sheet, 
                    // we usually define variables outside the builder but *inside* the function if it's a closure, 
                    // BUT showModalBottomSheet creates a new context.
                    // A better way for simple local state in a modal is to use a local variable in the outer method (if it's not rebuilt) 
                    // or just rely on the fact that 'builder' is called once?
                    // Wait, if I define variables in _showHistorySheet, they persist as long as the function execution... which ends immediately.
                    // The 'builder' of showModalBottomSheet is called once. 
                    // To handle state, I'll need to use a separate widget class OR careful variable placement.
                    
                    // Let's try defining variables *outside* StatefulBuilder but inside the builder of showModalBottomSheet.
                    // But showModalBottomSheet takes a builder.
                    
                    return Column(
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
                          child: Builder(
                            builder: (context) {
                              // We need a way to store state. Since we can't easily add a new class right now without more refactoring,
                              // let's use a ValueNotifier or similar, OR just use StatefulBuilder and variables in the closure?
                              // Variables defined in the outer scope of the 'builder' callback of showModalBottomSheet *should* persist
                              // because that callback is a closure that captures them? No, the builder is called to return a widget.
                              
                              // Correct approach with StatefulBuilder:
                              DateTime? startDate;
                              DateTime? endDate;

                              return StatefulBuilder(
                                builder: (context, setState) {
                                  return TabBarView(
                                    children: [
                                      _buildLogList(med, 'inventory', 
                                        startDate: startDate, 
                                        endDate: endDate,
                                        onDateRangeChanged: (start, end) {
                                          setState(() {
                                            startDate = start;
                                            endDate = end;
                                          });
                                        }
                                      ),
                                      _buildLogList(med, 'suspension',
                                        startDate: startDate, 
                                        endDate: endDate,
                                        onDateRangeChanged: (start, end) {
                                          setState(() {
                                            startDate = start;
                                            endDate = end;
                                          });
                                        }
                                      ),
                                    ],
                                  );
                                }
                              );
                            }
                          ),
                        ),
                      ],
                    );
                  }
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getLocalizedUnit(String unit) {
    String key = '';
    String lowerUnit = unit.toLowerCase();
    
    if (lowerUnit.contains('tablet')) key = 'unit_tablet';
    else if (lowerUnit.contains('capsule')) key = 'unit_capsule';
    else if (lowerUnit.contains('ml')) key = 'unit_ml';
    else if (lowerUnit.contains('mg')) key = 'unit_mg';
    else if (lowerUnit.contains('drop')) key = 'unit_drops';
    else if (lowerUnit.contains('puff')) key = 'unit_puff';
    else if (lowerUnit.contains('spray')) key = 'unit_spray';
    else if (lowerUnit.contains('tsp')) key = 'unit_tsp';
    else if (lowerUnit.contains('tbsp')) key = 'unit_tbsp';
    else if (lowerUnit.contains('inhalation')) key = 'unit_inhalation';
    else if (lowerUnit.contains('application')) key = 'unit_application';
    else if (lowerUnit.contains('suppository')) key = 'unit_suppository';
    else if (lowerUnit.contains('piece')) key = 'unit_piece';
    else if (lowerUnit.contains('patch')) key = 'unit_patch';
    else if (lowerUnit.contains('sachet')) key = 'unit_sachet';
    else if (lowerUnit == 'g') key = 'unit_g';
    else if (lowerUnit == 'units') key = 'unit_units';
    
    if (key.isNotEmpty) {
      return AppLocalizations.of(context)!.translate(key);
    }
    return unit;
  }

  String _formatValue(double value) {
    return value % 1 == 0 ? value.toInt().toString() : value.toString();
  }

  String _getLocalizedFrequency(String frequency) {
    String key = '';
    String lowerFreq = frequency.toLowerCase();
    
    if (lowerFreq.contains('once') || lowerFreq == 'daily') key = 'freq_once_daily';
    else if (lowerFreq.contains('twice')) key = 'freq_twice_day';
    else if (lowerFreq.contains('3 times') || lowerFreq.contains('three times')) key = 'freq_3_times_day';
    else if (lowerFreq.contains('4 times') || lowerFreq.contains('four times')) key = 'freq_4_times_day';
    else if (lowerFreq.contains('every 4 hours')) key = 'freq_every_4_hours';
    else if (lowerFreq.contains('every 6 hours')) key = 'freq_every_6_hours';
    else if (lowerFreq.contains('every 8 hours')) key = 'freq_every_8_hours';
    else if (lowerFreq.contains('every 12 hours')) key = 'freq_every_12_hours';
    else if (lowerFreq.contains('weekly')) key = 'freq_weekly';
    else if (lowerFreq.contains('as needed')) key = 'freq_as_needed';
    
    if (key.isNotEmpty) {
      return AppLocalizations.of(context)!.translate(key);
    }
    return frequency;
  }

  String _getLocalizedMealTiming(String timing) {
    String key = '';
    String lowerTiming = timing.toLowerCase();
    
    if (lowerTiming.contains('before meal')) key = 'timing_before_meal';
    else if (lowerTiming.contains('after meal')) key = 'timing_after_meal';
    else if (lowerTiming.contains('with meal')) key = 'timing_with_meal';
    else if (lowerTiming.contains('empty stomach')) key = 'timing_empty_stomach';
    else if (lowerTiming.contains('before bedtime') || lowerTiming.contains('bedtime')) key = 'timing_before_bedtime';
    else if (lowerTiming.contains('anytime')) key = 'timing_anytime';
    
    if (key.isNotEmpty) {
      return AppLocalizations.of(context)!.translate(key);
    }
    return timing;
  }

  String _getLocalizedReason(String reason) {
    String key = '';
    
    if (reason == 'Manual Adjustment') key = 'manual_adjustment';
    else if (reason == 'Manual Correction') key = 'manual_correction';
    else if (reason == 'Stock Refill') key = 'stock_refill';
    else if (reason == 'Quick Refill') key = 'quick_refill';
    else if (reason == 'Edit Total Stock') key = 'edit_total_stock';
    else if (reason == 'Manual Refill') key = 'manual_refill';
    else if (reason == 'Manual Reduction') key = 'manual_reduction';
    
    if (key.isNotEmpty) {
      return AppLocalizations.of(context)!.translate(key);
    }
    return reason;
  }

  String _formatLocalizedDate(DateTime date) {
    // Universal format: 2025/12/12
    return "${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}";
  }

  String _formatPdfDate(DateTime date) {
    // Universal format: 2025/12/12
    return "${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}";
  }

  String _formatStockWithBottles(double stock, String unit, double? packageSize) {
    final locale = Localizations.localeOf(context);
    String stockText = "${stock % 1 == 0 ? stock.toInt() : stock} ${_getLocalizedUnit(unit)}";
    
    // Add package size remark if packageSize is available
    if (packageSize != null && packageSize > 0 && stock >= packageSize) {
      final bottles = stock / packageSize;
      String bottleCount = bottles == bottles.toInt().toDouble()
          ? "${bottles.toInt()}"
          : bottles.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');
      
      String bottleUnit = locale.languageCode == 'zh' ? '瓶' : 'bottle';
      if (bottles > 1 && locale.languageCode != 'zh') bottleUnit = 'bottles';
      
      // Format: 30ml (12ml/1 bottle)
      String packageSizeStr = packageSize % 1 == 0 ? packageSize.toInt().toString() : packageSize.toString();
      stockText += " (${packageSizeStr}${_getLocalizedUnit(unit)}/$bottleCount $bottleUnit)";
    }
    
    return stockText;
  }

  String _getMonthAbbreviation(int month) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return months[month - 1];
  }

  String _formatDateRange(DateTime start, DateTime end) {
    return "${start.day} ${_getMonthAbbreviation(start.month)} ${start.year} - ${end.day} ${_getMonthAbbreviation(end.month)} ${end.year}";
  }

  Widget _buildLogList(Medication med, String type, {
    DateTime? startDate, 
    DateTime? endDate, 
    Function(DateTime?, DateTime?)? onDateRangeChanged
  }) {
    List<Map<String, dynamic>> history = [];
    if (type == 'inventory') {
      history = med.inventoryHistory.map((e) => {...e, 'logType': 'inventory'}).toList();
    } else {
      history = med.suspensionHistory.map((e) => {...e, 'logType': 'suspension'}).toList();
    }
    
    // Apply date filter
    if (startDate != null && endDate != null) {
      history = history.where((item) {
        final date = item['date'] as DateTime;
        // Normalize dates to remove time component for comparison
        final itemDate = DateTime(date.year, date.month, date.day);
        final start = DateTime(startDate.year, startDate.month, startDate.day);
        final end = DateTime(endDate.year, endDate.month, endDate.day);
        return (itemDate.isAtSameMomentAs(start) || itemDate.isAfter(start)) && 
               (itemDate.isAtSameMomentAs(end) || itemDate.isBefore(end));
      }).toList();
    }
    
    history.sort((a, b) => (b['date'] as DateTime).compareTo(a['date'] as DateTime));

    // build filter header widget
    Widget filterHeader = const SizedBox.shrink();
    if (onDateRangeChanged != null) {
        filterHeader = Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () async {
                    final picked = await showDateRangePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now(),
                      initialDateRange: startDate != null && endDate != null 
                          ? DateTimeRange(start: startDate, end: endDate) 
                          : null,
                      builder: (context, child) {
                        return Theme(
                          data: Theme.of(context).copyWith(
                            colorScheme: const ColorScheme.light(
                              primary: Color(0xFF2E96B2),
                              onPrimary: Colors.white,
                              surface: Colors.white,
                              onSurface: Colors.black,
                            ),
                          ),
                          child: child!,
                        );
                      },
                    );
                    if (picked != null) {
                      onDateRangeChanged(picked.start, picked.end);
                    }
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: Colors.grey[300]!),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.date_range_rounded, color: Color(0xFF2E96B2), size: 20),
                        const SizedBox(width: 8),
                        Text(
                          startDate != null && endDate != null
                              ? _formatDateRange(startDate!, endDate!)
                              : AppLocalizations.of(context)!.translate('filter_by_date'),
                          style: TextStyle(
                            color: startDate != null ? const Color(0xFF2E96B2) : Colors.grey[600],
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        const Spacer(),
                        if (startDate != null)
                          GestureDetector(
                            onTap: () => onDateRangeChanged(null, null), // Clear filter
                            child: const Icon(Icons.close_rounded, size: 18, color: Colors.grey),
                          )
                        else
                          const Icon(Icons.arrow_drop_down_rounded, color: Colors.grey),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
    }

    if (history.isEmpty) {
      return Column(
        children: [
          filterHeader,
          Expanded(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.grey[100],
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.history_toggle_off_rounded, size: 50, color: Colors.grey[300]),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    AppLocalizations.of(context)!.translate('no_records_found'),
                    style: TextStyle(color: Colors.grey[400], fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    // Group history by date
    Map<String, List<Map<String, dynamic>>> groupedHistory = {};
    for (var item in history) {
      final date = item['date'] as DateTime;
      final dateKey = "${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}"; // YYYY/MM/DD format
      
      if (!groupedHistory.containsKey(dateKey)) {
        groupedHistory[dateKey] = [];
      }
      groupedHistory[dateKey]!.add(item);
    }

    return Column(
      children: [
        filterHeader,
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
            itemCount: groupedHistory.length,
            itemBuilder: (context, index) {
              final dateKey = groupedHistory.keys.elementAt(index);
              final items = groupedHistory[dateKey]!;
              
              // Use dateKey directly as it's already in YYYY/MM/DD format
              final dateDisplay = dateKey;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Date Header - Enhanced visual
                  Padding(
                    padding: EdgeInsets.only(bottom: 16, top: index == 0 ? 8 : 24),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF2FDFF), // Very light blue
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xFFB2EBF2)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.calendar_today_rounded, size: 14, color: Colors.black87),
                              const SizedBox(width: 8),
                              Text(
                                dateDisplay,
                                style: const TextStyle(
                                  color: Colors.black87,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Divider line removed
                      ],
                    ),
                  ),
                  // Items for this date
                  ...items.asMap().entries.map((entry) {
                    final itemIndex = entry.key;
                    final item = entry.value;
                    final isLastInGroup = itemIndex == items.length - 1;

                    if (type == 'inventory') {
                      return _buildReportInventoryItem(item, isLastInGroup, med, itemIndex);
                    } else {
                      return _buildReportSuspensionItem(item, isLastInGroup);
                    }
                  }).toList(),
                  const SizedBox(height: 8),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildReportInventoryItem(Map<String, dynamic> item, bool isLast, Medication med, int index) {
    final DateTime date = item['date'] as DateTime;
    final double change = (item['change'] as num).toDouble();
    final double previousStock = (item['previousStock'] as num).toDouble();
    final double newStock = (item['newStock'] as num).toDouble();
    final String reason = item['reason'] as String;
    final bool isIncrease = change > 0;
    
    final String formattedTime = "${date.hour > 12 ? date.hour - 12 : (date.hour == 0 ? 12 : date.hour)}:${date.minute.toString().padLeft(2, '0')} ${date.hour >= 12 ? 'PM' : 'AM'}";

    // Format reason text
    String reasonText = reason == 'Manual Adjustment'
        ? AppLocalizations.of(context)!.translate('manual_adjustment')
        : reason == 'Manual Correction'
          ? AppLocalizations.of(context)!.translate('manual_correction')
          : reason == 'Stock Refill'
            ? AppLocalizations.of(context)!.translate('stock_refill')
            : reason == 'Quick Refill'
              ? AppLocalizations.of(context)!.translate('quick_refill')
              : reason == 'Edit Total Stock'
                ? AppLocalizations.of(context)!.translate('edit_total_stock')
                : reason == 'Manual Refill'
                  ? AppLocalizations.of(context)!.translate('manual_refill')
                  : reason == 'Manual Reduction'
                    ? AppLocalizations.of(context)!.translate('reduction') // Shortened for display
                    : reason;

    // Further robust check: if the translated string was still used and is "Manual Reduction", shorten it
    if (reason == 'Manual Reduction' && reasonText.contains('Manual')) {
       reasonText = AppLocalizations.of(context)!.translate('reduction');
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isIncrease ? const Color(0xFFE0F2F1) : const Color(0xFFFFEBEE),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isIncrease ? const Color(0xFF2E96B2) : Colors.redAccent,
                    width: 2,
                  ),
                ),
                child: Icon(
                  isIncrease ? Icons.add_rounded : Icons.remove_rounded,
                  size: 18,
                  color: isIncrease ? const Color(0xFF2E96B2) : Colors.redAccent,
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.grey[200],
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Container(
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.withOpacity(0.1)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.02),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            reasonText,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF2D3748),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: isIncrease ? Colors.green.withOpacity(0.1) : Colors.red.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            "${isIncrease ? '+' : ''}${_formatValue(change)} ${_getLocalizedUnit(med.dosageUnit)}",
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: isIncrease ? Colors.green[700] : Colors.red[700],
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.calendar_today_rounded, size: 12, color: Colors.grey[400]),
                        const SizedBox(width: 6),
                        Text(
                          "${_formatLocalizedDate(date)} • $formattedTime",
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey[500],
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.grey[50],
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _buildStockChangeItem(AppLocalizations.of(context)!.translate('previous'), previousStock, med.unit),
                            Icon(Icons.arrow_forward_rounded, size: 20, color: Colors.grey[400]),
                            _buildStockChangeItem(AppLocalizations.of(context)!.translate('new_stock'), newStock, med.unit, isHighlight: true),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReportSuspensionItem(Map<String, dynamic> item, bool isLast) {
    final DateTime date = item['date'] as DateTime;
    final String action = item['action'] as String;
    final bool isSuspendAction = action == 'suspend';
    
    final String formattedTime = "${date.hour > 12 ? date.hour - 12 : (date.hour == 0 ? 12 : date.hour)}:${date.minute.toString().padLeft(2, '0')} ${date.hour >= 12 ? 'PM' : 'AM'}";

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isSuspendAction ? const Color(0xFFFFF3E0) : const Color(0xFFE8F5E9),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSuspendAction ? Colors.orange : Colors.green,
                    width: 2,
                  ),
                ),
                child: Icon(
                  isSuspendAction ? Icons.pause_circle_outline_rounded : Icons.play_circle_outline_rounded,
                  size: 18,
                  color: isSuspendAction ? Colors.orange[800] : Colors.green[800],
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.grey[200],
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Container(
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.withOpacity(0.1)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.02),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isSuspendAction 
                          ? AppLocalizations.of(context)!.translate('suspended_status') 
                          : AppLocalizations.of(context)!.translate('recovered_status'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: isSuspendAction ? Colors.orange[800] : Colors.green[800],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.calendar_today_rounded, size: 12, color: Colors.grey[400]),
                        const SizedBox(width: 6),
                        Text(
                          "${_formatLocalizedDate(date)} • $formattedTime",
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey[500],
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStockChangeItem(String label, double value, String unit, {bool isHighlight = false}) {
    return Flexible(
      child: Column(
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: Colors.grey[400],
              letterSpacing: 0.5,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            "${_formatValue(value)} ${_getLocalizedUnit(unit)}",
            style: TextStyle(
              fontSize: 16,
              fontWeight: isHighlight ? FontWeight.w800 : FontWeight.w600,
              color: isHighlight ? const Color(0xFF2E96B2) : Colors.grey[700],
            ),
            overflow: TextOverflow.ellipsis,
            maxLines: 2,
            textAlign: TextAlign.center,
          ),
        ],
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

  Future<void> _exportReport() async {
    // Show generating report dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return Center(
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
                    AppLocalizations.of(context)!.translate('generating_report'),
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
        );
      },
    );

    try {
      await _generateAndSharePdf();
    } finally {
      // Close generating report dialog
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
    }
  }



  String _formatDosage(double quantity, String unit) {
    String localizedUnit = _getLocalizedUnit(unit);
    if (quantity == quantity.toInt().toDouble()) {
      return "${quantity.toInt()} $localizedUnit";
    }
    return "${quantity.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '')} $localizedUnit";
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
      
      // Use Noto Sans SC for Unicode support (Chinese/Japanese/etc.) and better styling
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
      final String freqHeader = AppLocalizations.of(context)!.translate('frequency');
      final String timingHeader = AppLocalizations.of(context)!.translate('meal_timing');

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
                          AppLocalizations.of(context)!.translate('care_companion_health_services'),
                          style: pw.TextStyle(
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
                pw.Table(
                  border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
                  columnWidths: const {
                    0: pw.FlexColumnWidth(2.5), // Name
                    1: pw.FlexColumnWidth(1.2), // Dosage
                    2: pw.FlexColumnWidth(1.5), // Stock
                    3: pw.FlexColumnWidth(1.2), // Frequency
                    4: pw.FlexColumnWidth(1.2), // Timing
                    5: pw.FlexColumnWidth(2.0), // Categories
                    6: pw.FlexColumnWidth(1.2), // Status
                  },
                  children: [
                    // Header Row
                    pw.TableRow(
                      decoration: pw.BoxDecoration(color: PdfColor.fromInt(0xFF2E96B2)),
                      children: [
                        _buildTableHeader(nameHeader),
                        _buildTableHeader(dosageHeader),
                        _buildTableHeader(stockHeader),
                        _buildTableHeader(freqHeader),
                        _buildTableHeader(timingHeader),
                        _buildTableHeader(categoriesHeader),
                        _buildTableHeader(statusHeader),
                      ],
                    ),
                    // Data Rows
                    ...filteredMedications.map((med) {
                      final isCritical = med.stock <= (med.refillThreshold * 0.5);
                      final isLow = med.stock <= med.refillThreshold && !isCritical;
                      
                      final statusKey = isCritical ? 'status_critical' : isLow ? 'status_low' : 'status_good';
                      final statusTranslate = AppLocalizations.of(context)!.translate(statusKey);
                      final categoriesText = (med.categories == null || med.categories!.isEmpty) 
                          ? AppLocalizations.of(context)!.translate('uncategorized')
                          : med.categories!.join(', ');

                      return pw.TableRow(
                        children: [
                          pw.Padding(
                            padding: const pw.EdgeInsets.all(5),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  med.name,
                                  style: pw.TextStyle(
                                    fontSize: 8,
                                    color: isCritical ? PdfColors.red : isLow ? PdfColors.orange : PdfColors.black,
                                  ),
                                ),
                                if (med.packageSize != null && med.packageSize! > 0)
                                  pw.Text(
                                    "(${med.packageSize! % 1 == 0 ? med.packageSize!.toInt() : med.packageSize}${_getLocalizedUnit(med.dosageUnit)}/${AppLocalizations.of(context)!.translate('bottle')})",
                                    style: pw.TextStyle(
                                      fontSize: 6,
                                      color: PdfColors.grey600,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          _buildTableCell(_formatDosage(med.dosageQuantity, med.dosageUnit), isCritical: isCritical, isLow: isLow),
                          _buildTableCell(
                            "${med.stock % 1 == 0 ? med.stock.toInt() : med.stock} ${_getLocalizedUnit(med.dosageUnit)}",
                            isCritical: isCritical,
                            isLow: isLow,
                          ),
                          _buildTableCell(_getLocalizedFrequency(med.frequency), isCritical: isCritical, isLow: isLow),
                          _buildTableCell(_getLocalizedMealTiming(med.mealTiming), isCritical: isCritical, isLow: isLow),
                          _buildTableCell(categoriesText, isCritical: isCritical, isLow: isLow),
                          _buildTableCell(statusTranslate, isCritical: isCritical, isLow: isLow),
                        ],
                      );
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
                  ? med.inventoryHistory.take(5).toList()
                  : med.inventoryHistory.where((h) {
                      final d = h['date'] as DateTime;
                      return d.isAfter(_selectedDateRange!.start.subtract(const Duration(days: 1))) && 
                             d.isBefore(_selectedDateRange!.end.add(const Duration(days: 1)));
                    }).toList();

                final suspHistory = _selectedDateRange == null 
                  ? med.suspensionHistory.take(5).toList()
                  : med.suspensionHistory.where((h) {
                      final d = h['date'] as DateTime;
                      return d.isAfter(_selectedDateRange!.start.subtract(const Duration(days: 1))) && 
                             d.isBefore(_selectedDateRange!.end.add(const Duration(days: 1)));
                    }).toList();

                // Sort all history by date descending
                invHistory.sort((a, b) => (b['date'] as DateTime).compareTo(a['date'] as DateTime));
                suspHistory.sort((a, b) => (b['date'] as DateTime).compareTo(a['date'] as DateTime));

                final double currentStock = med.stock;
                final PdfColor accentColor = PdfColor.fromInt(0xFF2E96B2);

                return pw.Container(
                  margin: const pw.EdgeInsets.only(bottom: 15),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey300),
                    borderRadius: pw.BorderRadius.circular(5),
                    color: PdfColors.grey50,
                  ),
                  padding: const pw.EdgeInsets.all(10),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Expanded(
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  med.name,
                                  style: pw.TextStyle(
                                    fontWeight: pw.FontWeight.bold,
                                    fontSize: 12,
                                    color: accentColor,
                                  ),
                                ),
                                // Add package size info as a note
                                if (med.packageSize != null && med.packageSize! > 0) ...[
                                  pw.SizedBox(height: 2),
                                  pw.Text(
                                    "(${med.packageSize! % 1 == 0 ? med.packageSize!.toInt() : med.packageSize}${_getLocalizedUnit(med.dosageUnit)}/${Localizations.localeOf(context).languageCode == 'zh' ? '瓶' : 'bottle'})",
                                    style: pw.TextStyle(
                                      fontSize: 8,
                                      color: PdfColors.grey600,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          pw.Text(
                            () {
                              String stockText = "${AppLocalizations.of(context)!.translate('stock')}: ${currentStock % 1 == 0 ? currentStock.toInt() : currentStock} ${_getLocalizedUnit(med.dosageUnit)}";
                              
                              // Add bottle count only if it's an integer
                              if (med.packageSize != null && med.packageSize! > 0) {
                                final bottles = currentStock / med.packageSize!;
                                if (bottles == bottles.toInt().toDouble() && bottles >= 1) {
                                  final locale = Localizations.localeOf(context);
                                  String bottleUnit = bottles > 1 && locale.languageCode != 'zh' 
                                      ? AppLocalizations.of(context)!.translate('bottles') 
                                      : AppLocalizations.of(context)!.translate('bottle');
                                  stockText += " (${bottles.toInt()} $bottleUnit)";
                                }
                              }
                              
                              return stockText;
                            }(),
                            style: pw.TextStyle(
                              fontSize: 10,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.grey700,
                            ),
                          ),
                        ],
                      ),
                      pw.Divider(color: PdfColors.grey300, thickness: 0.5),
                      pw.SizedBox(height: 5),
                      
                      if (invHistory.isNotEmpty) ...[
                        pw.Text(
                          AppLocalizations.of(context)!.translate('inventory_log'),
                          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700),
                        ),
                        pw.SizedBox(height: 4),
                        ...(() {
                          // Group by date
                          Map<String, List<Map<String, dynamic>>> grouped = {};
                          for (var item in invHistory) {
                            final d = item['date'] as DateTime;
                            final dKey = "${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}";
                            grouped.putIfAbsent(dKey, () => []).add(item);
                          }
                          
                          return grouped.entries.map((group) {
                            // Parse the date key back to DateTime for localized formatting
                            final dateParts = group.key.split('/');
                            final groupDate = DateTime(int.parse(dateParts[0]), int.parse(dateParts[1]), int.parse(dateParts[2]));
                            final localizedDate = _formatPdfDate(groupDate);
                            
                            return pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Padding(
                                  padding: const pw.EdgeInsets.symmetric(vertical: 4),
                                  child: pw.Text(localizedDate, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.black)),
                                ),
                                pw.Table(
                                  border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
                                  columnWidths: {
                                    0: const pw.FixedColumnWidth(40), // For time
                                    1: const pw.FlexColumnWidth(),   // For activity
                                  },
                                  children: [
                                    // Header Row
                                    pw.TableRow(
                                      decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                                      children: [
                                        pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text(AppLocalizations.of(context)!.translate('time'), style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                                        ),
                                        pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text(AppLocalizations.of(context)!.translate('activity_details'), style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                                        ),
                                      ],
                                    ),
                                    // Data Rows
                                    ...group.value.map((h) {
                                      final d = h['date'] as DateTime;
                                      final timeStr = "${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}";
                                      final change = h['change'];
                                      final reason = _getLocalizedReason(h['reason'].toString());
                                      
                                      final absChange = change.abs().toDouble();
                                      String formattedAmount = absChange == absChange.toInt().toDouble() 
                                          ? "${absChange.toInt()}" 
                                          : absChange.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');
                                      
                                      // Calculate package information if packageSize exists
                                      String packageInfo = '';
                                      if (med.packageSize != null && med.packageSize! > 0) {
                                        final packages = absChange / med.packageSize!;
                                        if (packages >= 1) {
                                          String packageCount = packages == packages.toInt().toDouble()
                                              ? "${packages.toInt()}"
                                              : packages.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');
                                          
                                          // Get localized unit for package
                                          final locale = Localizations.localeOf(context);
                                          String packageUnit = packages > 1 && locale.languageCode != 'zh' 
                                              ? AppLocalizations.of(context)!.translate('bottles') 
                                              : AppLocalizations.of(context)!.translate('bottle');
                                          
                                          packageInfo = " ($packageCount $packageUnit)";
                                        }
                                      }
                                      
                                      final color = change > 0 ? PdfColors.green700 : PdfColors.red700;
                                      return pw.TableRow(
                                        children: [
                                          pw.Padding(
                                            padding: const pw.EdgeInsets.all(3),
                                            child: pw.Text(timeStr, style: pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
                                          ),
                                          pw.Padding(
                                            padding: const pw.EdgeInsets.all(3),
                                            child: pw.Text(
                                              "$reason: ${change > 0 ? '+' : '-'}$formattedAmount ${_getLocalizedUnit(med.dosageUnit)}$packageInfo",
                                              style: pw.TextStyle(fontSize: 8, color: color, fontWeight: pw.FontWeight.bold),
                                            ),
                                          ),
                                        ],
                                      );
                                    }).toList(),
                                  ],
                                ),
                                pw.SizedBox(height: 8),
                              ],
                            );
                          }).toList();
                        })(),
                      ],

                      if (suspHistory.isNotEmpty) ...[
                        pw.Text(
                          AppLocalizations.of(context)!.translate('status_log'),
                          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700),
                        ),
                        pw.SizedBox(height: 4),
                        ...(() {
                          // Group by date
                          Map<String, List<Map<String, dynamic>>> grouped = {};
                          for (var item in suspHistory) {
                            final d = item['date'] as DateTime;
                            final dKey = "${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}";
                            grouped.putIfAbsent(dKey, () => []).add(item);
                          }

                          return grouped.entries.map((group) {
                            // Parse the date key back to DateTime for localized formatting
                            final dateParts = group.key.split('/');
                            final groupDate = DateTime(int.parse(dateParts[0]), int.parse(dateParts[1]), int.parse(dateParts[2]));
                            final localizedDate = _formatPdfDate(groupDate);
                            
                            return pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Padding(
                                  padding: const pw.EdgeInsets.symmetric(vertical: 4),
                                  child: pw.Text(localizedDate, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.black)),
                                ),
                                pw.Table(
                                  border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
                                  columnWidths: {
                                    0: const pw.FixedColumnWidth(40),
                                    1: const pw.FlexColumnWidth(),
                                  },
                                  children: [
                                    // Header Row
                                    pw.TableRow(
                                      decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                                      children: [
                                        pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text(AppLocalizations.of(context)!.translate('time'), style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                                        ),
                                        pw.Padding(
                                          padding: const pw.EdgeInsets.all(3),
                                          child: pw.Text(AppLocalizations.of(context)!.translate('status_details'), style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                                        ),
                                      ],
                                    ),
                                    // Data Rows
                                    ...group.value.map((h) {
                                      final d = h['date'] as DateTime;
                                      final timeStr = "${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}";
                                      final action = h['action'] == 'suspend' ? 'suspended_status' : 'recovered_status';
                                      final actionText = AppLocalizations.of(context)!.translate(action);
                                      final color = h['action'] == 'suspend' ? PdfColors.orange700 : PdfColors.blue700;
                                      
                                      return pw.TableRow(
                                        children: [
                                          pw.Padding(
                                            padding: const pw.EdgeInsets.all(3),
                                            child: pw.Text(timeStr, style: pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
                                          ),
                                          pw.Padding(
                                            padding: const pw.EdgeInsets.all(3),
                                            child: pw.Text(actionText, style: pw.TextStyle(fontSize: 8, color: color, fontWeight: pw.FontWeight.bold)),
                                          ),
                                        ],
                                      );
                                    }).toList(),
                                  ],
                                ),
                                pw.SizedBox(height: 8),
                              ],
                            );
                          }).toList();
                        })(),
                      ],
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

  pw.Widget _buildTableHeader(String text) {
    return pw.Padding(
      padding: const pw.EdgeInsets.all(5),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          color: PdfColors.white,
          fontWeight: pw.FontWeight.bold,
          fontSize: 9,
        ),
      ),
    );
  }

  pw.Widget _buildTableCell(String text, {bool isCritical = false, bool isLow = false}) {
    PdfColor textColor = PdfColors.black;
    pw.FontWeight fontWeight = pw.FontWeight.normal;

    if (isCritical) {
      textColor = PdfColors.red;
    } else if (isLow) {
      textColor = PdfColors.orange;
    }

    return pw.Padding(
      padding: const pw.EdgeInsets.all(5),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: 8,
          color: textColor,
          fontWeight: fontWeight,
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