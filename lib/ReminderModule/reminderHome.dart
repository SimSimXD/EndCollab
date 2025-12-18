import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'notificationService.dart';
import 'reminderRepository.dart';
import 'reminderModel.dart';

/// Reminder module UI that mirrors the current system styling.
class ReminderModulePage extends StatefulWidget {
  const ReminderModulePage({super.key});

  @override
  State<ReminderModulePage> createState() => _ReminderModulePageState();
}

class _ReminderModulePageState extends State<ReminderModulePage> {
  final Color _primary = const Color(0xFF2E96B2);
  final Color _secondary = const Color(0xFF3AA8C6);
  final NotificationService _notifier = NotificationService();
  final ReminderRepository _reminderRepository = ReminderRepository();

  List<Reminder> _activeReminders = [];
  List<Reminder> _inactiveReminders = [];
  List<AdherenceLog> _history = [];
  bool _isLoading = true;

  DateTimeRange? _dateRange;

  @override
  void initState() {
    super.initState();
    _loadReminders();
    _loadHistory();
  }

  Future<void> _loadReminders() async {
    setState(() => _isLoading = true);
    try {
      final allReminders = await _reminderRepository.getReminders();
      setState(() {
        _activeReminders = allReminders.where((r) => r.isActive).toList();
        _inactiveReminders = allReminders.where((r) => !r.isActive).toList();
        _isLoading = false;
      });
    } catch (e) {
      print('Error loading reminders: $e');
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading reminders: $e')),
        );
      }
    }
  }

  Future<void> _loadHistory() async {
    try {
      final logs = await _reminderRepository.getAdherenceLogs(
        startDate: DateTime.now().subtract(const Duration(days: 30)),
      );
      setState(() {
        _history = logs;
      });
    } catch (e) {
      print('Error loading history: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8F9FA),
        body: Column(
          children: [
            _buildHeader(context),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : TabBarView(
                children: [
                  _buildRemindersTab(context),
                  _buildHistoryTab(context),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [_primary, _secondary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
        boxShadow: [
          BoxShadow(
            color: _primary.withOpacity(0.25),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(20, 48, 20, 12),
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _circleButton(
                  icon: Icons.arrow_back_ios_new_rounded,
                  onTap: () => Navigator.pop(context),
                  background: Colors.white.withOpacity(0.9),
                  color: _primary,
                ),
                const Spacer(),
                Text(
                  "Reminder Module",
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                _circleButton(
                  icon: Icons.notifications_active_outlined,
                  onTap: () => _showNotificationPreview(context),
                  background: Colors.white.withOpacity(0.18),
                  color: Colors.white,
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              "Manage reminders, snooze or skip, and review adherence.",
              style: TextStyle(
                color: Colors.white70,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.12),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const TabBar(
                indicatorColor: Colors.white,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white70,
                tabs: [
                  Tab(text: "Reminders"),
                  Tab(text: "Adherence"),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRemindersTab(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async {
        await _loadReminders();
        await _loadHistory();
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _notificationPreviewCard(context),
            const SizedBox(height: 20),
            _sectionTitle("Active Reminders (${_activeReminders.length})"),
            const SizedBox(height: 12),
            if (_activeReminders.isEmpty)
              _emptyStateCard("No active reminders", Icons.notifications_off)
            else
              ..._activeReminders.map((reminder) => _reminderCard(reminder, true)),
            const SizedBox(height: 20),
            _sectionTitle("Inactive Reminders (${_inactiveReminders.length})"),
            const SizedBox(height: 12),
            if (_inactiveReminders.isEmpty)
              _emptyStateCard("No inactive reminders", Icons.check_circle)
            else
              ..._inactiveReminders.map((reminder) => _reminderCard(reminder, false)),
            const SizedBox(height: 28),
            _primaryButton(
              label: "Create Reminder",
              icon: Icons.add_rounded,
              onTap: () => _openCreateReminder(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryTab(BuildContext context) {
    final logs = _filteredHistory();
    final total = logs.length;
    final taken = logs.where((e) => e.status == "Taken").length;
    final missed = logs.where((e) => e.status == "Missed").length;
    final skipped = logs.where((e) => e.status == "Skipped").length;
    final adherence = total == 0 ? 0 : ((taken / total) * 100).round();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _dateRangeCard(context),
          const SizedBox(height: 14),
          _historyStatRow(adherence, total, taken, missed + skipped),
          const SizedBox(height: 18),
          _sectionTitle("Medication Log (${logs.length} entries)"),
          const SizedBox(height: 10),
          ...logs.map((entry) => _historyTile(entry)),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: _primary.withOpacity(0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(Icons.event_note, color: _primary, size: 18),
        ),
        const SizedBox(width: 10),
        Text(
          text,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.grey.shade800,
          ),
        ),
      ],
    );
  }

  Widget _notificationPreviewCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _primary.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.notifications_active, color: _primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text(
                  "Preview Notification Flow",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  "Try Take, Snooze, or Skip to see the UI states.",
                  style: TextStyle(color: Colors.black54),
                ),
              ],
            ),
          ),
          _primaryButton(
            label: "Preview",
            onTap: () => _showNotificationPreview(context),
            compact: true,
          ),
        ],
      ),
    );
  }

  Widget _reminderCard(Reminder reminder, bool active) {
    final critical = reminder.isCritical;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: critical ? Colors.redAccent.withOpacity(0.25) : Colors.transparent,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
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
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [_primary, _secondary]),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.medication_rounded, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reminder.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.alarm, size: 16, color: Colors.grey.shade500),
                        const SizedBox(width: 4),
                        Text(
                          reminder.times.join(", "),
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                        const SizedBox(width: 12),
                        Icon(Icons.calendar_today, size: 16, color: Colors.grey.shade500),
                        const SizedBox(width: 4),
                        Text(
                          reminder.frequency,
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (critical)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    "Critical",
                    style: TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _secondaryButton(
                  label: active ? "Disable" : "Enable",
                  color: active ? Colors.grey : _primary,
                  onTap: () => _toggleReminder(reminder, !active),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _secondaryButton(
                  label: "Edit",
                  color: const Color(0xFF10B981),
                  onTap: () => _openEditReminder(context, reminder, active),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _secondaryButton(
                  label: "Delete",
                  color: Colors.redAccent,
                  onTap: () => _confirmDelete(reminder, active),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _historyStatRow(int adherence, int total, int taken, int missed) {
    return Row(
      children: [
        Expanded(child: _statCard("Adherence Rate", "$adherence%", Icons.analytics_outlined)),
        const SizedBox(width: 12),
        Expanded(child: _statCard("Total Doses", total.toString(), Icons.medication_outlined)),
        const SizedBox(width: 12),
        Expanded(child: _statCard("Taken", taken.toString(), Icons.check_circle, color: const Color(0xFF10B981))),
        const SizedBox(width: 12),
        Expanded(child: _statCard("Missed/Skipped", missed.toString(), Icons.cancel_outlined, color: Colors.redAccent)),
      ],
    );
  }

  Widget _statCard(String label, String value, IconData icon, {Color? color}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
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
          Row(
            children: [
              Icon(icon, color: color ?? _primary, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: Colors.grey.shade600,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Colors.grey.shade900,
            ),
          ),
        ],
      ),
    );
  }

  Widget _historyTile(AdherenceLog entry) {
    final status = entry.status;
    Color bg;
    Color fg;
    IconData icon;
    switch (status) {
      case "Taken":
        bg = const Color(0xFF10B981).withOpacity(0.12);
        fg = const Color(0xFF10B981);
        icon = Icons.check_circle;
        break;
      case "Skipped":
        bg = const Color(0xFFFFA000).withOpacity(0.15);
        fg = const Color(0xFFFFA000);
        icon = Icons.more_horiz;
        break;
      default:
        bg = Colors.redAccent.withOpacity(0.12);
        fg = Colors.redAccent;
        icon = Icons.error_outline;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                entry.reminderName,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(icon, color: fg, size: 16),
                    const SizedBox(width: 6),
                    Text(
                      status,
                      style: TextStyle(
                        color: fg,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            DateFormat("EEE, MMM d • hh:mm a").format(entry.scheduledTime),
            style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
          ),
          if (entry.notes != null && entry.notes!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              "Reason: ${entry.notes}",
              style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  Widget _dateRangeCard(BuildContext context) {
    final rangeText = _dateRange == null
        ? "17/08/2025 - 24/11/2025"
        : "${DateFormat('dd/MM/yyyy').format(_dateRange!.start)} - ${DateFormat('dd/MM/yyyy').format(_dateRange!.end)}";

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(Icons.date_range, color: _primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Date Range",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                Text(
                  rangeText,
                  style: TextStyle(color: Colors.grey.shade700),
                ),
              ],
            ),
          ),
          _secondaryButton(
            label: "Filter",
            color: _primary,
            onTap: () => _openFilterSheet(context),
          ),
        ],
      ),
    );
  }

  List<AdherenceLog> _filteredHistory() {
    if (_dateRange == null) return _history;
    return _history
        .where((entry) {
      final date = entry.scheduledTime;
      // Include entries that fall within the date range (inclusive of start and end dates)
      final startOfDay = DateTime(_dateRange!.start.year, _dateRange!.start.month, _dateRange!.start.day);
      final endOfDay = DateTime(_dateRange!.end.year, _dateRange!.end.month, _dateRange!.end.day, 23, 59, 59);
      return date.isAfter(startOfDay.subtract(const Duration(seconds: 1))) &&
          date.isBefore(endOfDay.add(const Duration(seconds: 1)));
    })
        .toList();
  }

  Future<void> _openFilterSheet(BuildContext context) async {
    await showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) {
        DateTimeRange? tempRange = _dateRange;
        String? selectedQuickRange;

        // Determine which quick range is currently selected
        if (tempRange != null) {
          final now = DateTime.now();
          final daysDiff = now.difference(tempRange.start).inDays;
          final endDiff = now.difference(tempRange.end).inDays;

          if (daysDiff == 7 && endDiff == 0) {
            selectedQuickRange = "7days";
          } else if (daysDiff == 30 && endDiff == 0) {
            selectedQuickRange = "30days";
          } else if (tempRange.start.day == 1 &&
              tempRange.start.month == now.month &&
              tempRange.start.year == now.year &&
              endDiff == 0) {
            selectedQuickRange = "thismonth";
          } else {
            final lastMonth = DateTime(now.year, now.month - 1, 1);
            if (tempRange.start.year == lastMonth.year &&
                tempRange.start.month == lastMonth.month &&
                tempRange.start.day == 1) {
              selectedQuickRange = "lastmonth";
            }
          }
        }

        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        "Filter by Date Range",
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _dateField(
                    label: "Start Date",
                    value: tempRange?.start ?? DateTime.now().subtract(const Duration(days: 30)),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: tempRange?.start ?? DateTime.now().subtract(const Duration(days: 30)),
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null) {
                        setSheetState(() {
                          selectedQuickRange = null; // Clear quick selection when manually picking
                          if (tempRange == null) {
                            tempRange = DateTimeRange(start: picked, end: picked);
                          } else {
                            tempRange = DateTimeRange(start: picked, end: tempRange!.end);
                          }
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  _dateField(
                    label: "End Date",
                    value: tempRange?.end ?? DateTime.now(),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: tempRange?.end ?? DateTime.now(),
                        firstDate: tempRange?.start ?? DateTime(2020),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null) {
                        setSheetState(() {
                          selectedQuickRange = null; // Clear quick selection when manually picking
                          if (tempRange == null) {
                            tempRange = DateTimeRange(start: picked, end: picked);
                          } else {
                            tempRange = DateTimeRange(start: tempRange!.start, end: picked);
                          }
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _buildQuickRangeChip(
                        "Last 7 Days",
                        selectedQuickRange == "7days",
                            () {
                          final now = DateTime.now();
                          setSheetState(() {
                            tempRange = DateTimeRange(
                              start: now.subtract(const Duration(days: 7)),
                              end: now,
                            );
                            selectedQuickRange = "7days";
                          });
                        },
                      ),
                      _buildQuickRangeChip(
                        "Last 30 Days",
                        selectedQuickRange == "30days",
                            () {
                          final now = DateTime.now();
                          setSheetState(() {
                            tempRange = DateTimeRange(
                              start: now.subtract(const Duration(days: 30)),
                              end: now,
                            );
                            selectedQuickRange = "30days";
                          });
                        },
                      ),
                      _buildQuickRangeChip(
                        "This Month",
                        selectedQuickRange == "thismonth",
                            () {
                          final now = DateTime.now();
                          setSheetState(() {
                            tempRange = DateTimeRange(
                              start: DateTime(now.year, now.month, 1),
                              end: now,
                            );
                            selectedQuickRange = "thismonth";
                          });
                        },
                      ),
                      _buildQuickRangeChip(
                        "Last Month",
                        selectedQuickRange == "lastmonth",
                            () {
                          final now = DateTime.now();
                          final lastMonth = DateTime(now.year, now.month - 1, 1);
                          setSheetState(() {
                            tempRange = DateTimeRange(
                              start: lastMonth,
                              end: DateTime(now.year, now.month, 0),
                            );
                            selectedQuickRange = "lastmonth";
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            setState(() => _dateRange = null);
                            Navigator.pop(context);
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.grey.shade700,
                            side: BorderSide(color: Colors.grey.shade300),
                          ),
                          child: const Text("Clear"),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () {
                            setState(() => _dateRange = tempRange);
                            Navigator.pop(context);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text("Apply Filter"),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildQuickRangeChip(String label, bool isSelected, VoidCallback onTap) {
    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => onTap(),
      selectedColor: _primary,
      checkmarkColor: Colors.white,
      labelStyle: TextStyle(
        color: isSelected ? Colors.white : _primary,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isSelected ? _primary : Colors.grey.shade300,
          width: isSelected ? 2 : 1,
        ),
      ),
    );
  }

  Widget _dateField({required String label, required DateTime value, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Row(
          children: [
            Icon(Icons.calendar_today, color: _primary, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                  Text(
                    DateFormat("dd/MM/yyyy").format(value),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.grey.shade800,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.edit_calendar, color: Colors.black54),
          ],
        ),
      ),
    );
  }

  Widget _quickChip(String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: () {
        onTap();
        Navigator.pop(context);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: _primary.withOpacity(0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: _primary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Future<void> _pickDate(bool isStart) async {
    final initialDate = isStart ? (_dateRange?.start ?? DateTime.now()) : (_dateRange?.end ?? DateTime.now());
    final result = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (result != null) {
      setState(() {
        if (_dateRange == null) {
          _dateRange = DateTimeRange(start: result, end: result);
        } else if (isStart) {
          _dateRange = DateTimeRange(start: result, end: _dateRange!.end);
        } else {
          _dateRange = DateTimeRange(start: _dateRange!.start, end: result);
        }
      });
    }
  }

  void _setQuickRange({required int days}) {
    final now = DateTime.now();
    setState(() {
      _dateRange = DateTimeRange(
        start: now.subtract(Duration(days: days)),
        end: now,
      );
    });
  }

  void _setMonthRange(DateTime month) {
    final start = DateTime(month.year, month.month, 1);
    final end = DateTime(month.year, month.month + 1, 0);
    setState(() {
      _dateRange = DateTimeRange(start: start, end: end);
    });
  }

  Future<void> _showNotificationPreview(BuildContext context, {Map<String, dynamic>? notificationData}) async {
    final data = notificationData ?? {
      'time': '08:00 AM',
      'medication': 'AliBaba',
      'dosage': 'Biomega',
    };

    await showDialog(
      context: context,
      barrierColor: Colors.black54,
      barrierDismissible: false,
      builder: (ctx) {
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Blue header section
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [_primary, _secondary],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(24),
                      topRight: Radius.circular(24),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.notifications_active,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          "Time for Medication!",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Content section
                Container(
                  padding: const EdgeInsets.all(24),
                  color: Colors.white,
                  child: Column(
                    children: [
                      // Time and medication info
                      Text(
                        data['time'] ?? '08:00 AM',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey.shade900,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        data['medication'] ?? 'AliBaba',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey.shade800,
                          letterSpacing: 0.3,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.check_circle, color: _primary, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            data['dosage'] ?? 'Biomega',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: _primary,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      // Action buttons
                      _notificationActionButton(
                        label: "Taken",
                        icon: Icons.check_circle,
                        color: _primary,
                        onTap: () => _handleTaken(context, data),
                      ),
                      const SizedBox(height: 12),
                      _notificationActionButton(
                        label: "Snooze",
                        icon: Icons.schedule,
                        color: Colors.orangeAccent,
                        onTap: () => _handleSnooze(context, data),
                      ),
                      const SizedBox(height: 12),
                      _notificationActionButton(
                        label: "Skip",
                        icon: Icons.close,
                        color: Colors.grey.shade600,
                        onTap: () => _handleSkip(context, data),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _notificationActionButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: color.withOpacity(0.3),
                blurRadius: 8,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleTaken(BuildContext context, Map<String, dynamic> data) async {
    Navigator.pop(context); // close notification sheet
    // Log to history
    _addToHistory(data['medication'] ?? 'Unknown', 'Taken', '');
    // Show inline message
    await _showInlineMessage(
      context,
      title: "Logged Successfully",
      message: "Your response has been added!",
      color: _primary,
    );
  }

  Future<void> _handleSnooze(BuildContext context, Map<String, dynamic> data) async {
    Navigator.pop(context);
    await _showSnoozeSheet(context, notificationData: data);
  }

  Future<void> _handleSkip(BuildContext context, Map<String, dynamic> data) async {
    Navigator.pop(context);
    await _showSkipSheet(context, notificationData: data);
  }

  Future<void> _addToHistory(String medication, String status, String note) async {
    try {
      // Find the reminder by name to get reminderId
      final reminder = _activeReminders.firstWhere(
            (r) => r.name == medication,
        orElse: () => _inactiveReminders.firstWhere(
              (r) => r.name == medication,
          orElse: () => Reminder(
            id: '',
            name: medication,
            dosage: '',
            type: '',
            times: [],
            frequency: 'Daily',
            startDate: DateTime.now(),
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        ),
      );

      final log = AdherenceLog(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        reminderId: reminder.id,
        reminderName: medication,
        scheduledTime: DateTime.now(),
        actualTime: DateTime.now(),
        status: status,
        notes: note.isEmpty ? null : note,
        createdAt: DateTime.now(),
      );

      await _reminderRepository.logAdherence(log);
      await _loadHistory();
    } catch (e) {
      print('Error adding to history: $e');
    }
  }

  Future<void> _toggleReminder(Reminder reminder, bool enable) async {
    try {
      // Update reminder in Firebase
      final updatedReminder = reminder.copyWith(
        isActive: enable,
        updatedAt: DateTime.now(),
      );

      await _reminderRepository.updateReminder(updatedReminder);

      // Reload reminders from Firebase
      await _loadReminders();

      final action = enable ? "enabled" : "disabled";
      if (mounted) {
        _showInlineMessage(
          context,
          title: "Reminder $action",
          message: "${reminder.name} has been $action.",
          color: enable ? _primary : Colors.grey.shade700,
        );
      }
    } catch (e) {
      print('Error toggling reminder: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Widget _emptyStateCard(String message, IconData icon) {
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Column(
            children: [
              Icon(icon, size: 48, color: Colors.grey[400]),
              const SizedBox(height: 12),
              Text(
                message,
                style: TextStyle(fontSize: 14, color: Colors.grey[600]),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(Reminder reminder, bool active) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.delete, color: Colors.red),
              ),
              const SizedBox(width: 12),
              const Text("Delete Reminder"),
            ],
          ),
          content: Text(
            "Are you sure you want to delete ${reminder.name}?",
            style: TextStyle(color: Colors.grey.shade800),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text("Delete"),
            ),
          ],
        );
      },
    );

    if (result == true) {
      try {
        await _reminderRepository.deleteReminder(reminder.id, confirmed: true);
        await _loadReminders();

        if (mounted) {
          _showInlineMessage(
            context,
            title: "Deleted",
            message: "${reminder.name} has been removed.",
            color: Colors.redAccent,
          );
        }
      } catch (e) {
        print('Error deleting reminder: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }


  Future<void> _showInlineMessage(
      BuildContext context, {
        required String title,
        required String message,
        required Color color,
      }) async {
    await showDialog(
      context: context,
      barrierDismissible: true,
      builder: (_) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: color.withOpacity(0.2),
                blurRadius: 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.info, color: color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                  color: Colors.grey.shade900,
                                ),
                              ),
                            ),
                            IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              icon: const Icon(Icons.close, size: 20),
                              color: Colors.grey.shade600,
                              onPressed: () => Navigator.pop(context),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                message,
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey.shade700,
                ),
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text("OK"),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _scheduleNextReminder() async {
    // Use the first active reminder for demo scheduling.
    if (_activeReminders.isEmpty) return;

    final first = _activeReminders.first;
    if (first.times.isEmpty) return;

    final parsedTime = DateFormat('hh:mm a').parse(first.times.first);
    final now = DateTime.now();
    final scheduled = DateTime(now.year, now.month, now.day, parsedTime.hour, parsedTime.minute);

    await _notifier.scheduleDaily(
      id: 1001,
      time: scheduled,
      title: "Time for Medication!",
      body: "${first.name} • ${first.times.first}",
      medicationName: first.name,
      dosage: first.dosage,
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Notification scheduled for ${first.times.first}"),
          backgroundColor: _primary,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }


  Future<void> _showSnoozeSheet(BuildContext context, {Map<String, dynamic>? notificationData}) async {
    int? selectedMinutes;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) {
        return StatefulBuilder(
          builder: (context, setState) {
            final bottomInset = MediaQuery.of(context).viewInsets.bottom;
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 20,
                  bottom: bottomInset + 20,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            "Snooze Reminder",
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        "Remind me in:",
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [5, 10, 15, 20].map((m) {
                          final isSelected = selectedMinutes == m;
                          return GestureDetector(
                            onTap: () => setState(() => selectedMinutes = m),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                              decoration: BoxDecoration(
                                color: isSelected ? _primary : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isSelected ? _primary : Colors.grey.shade300,
                                  width: isSelected ? 2 : 1,
                                ),
                              ),
                              child: Text(
                                "$m min",
                                style: TextStyle(
                                  color: isSelected ? Colors.white : Colors.grey.shade700,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(context),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.grey.shade700,
                                side: BorderSide(color: Colors.grey.shade300),
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text("Back"),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: selectedMinutes == null
                                  ? null
                                  : () {
                                Navigator.pop(context);
                                _handleSnoozeConfirm(selectedMinutes!, notificationData);
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _primary,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text("Confirm"),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _handleSnoozeConfirm(int minutes, Map<String, dynamic>? data) async {
    // Schedule a new notification for X minutes from now
    final scheduledTime = DateTime.now().add(Duration(minutes: minutes));
    await _notifier.scheduleDaily(
      id: 2000 + minutes, // Unique ID based on minutes
      time: scheduledTime,
      title: "Time for Medication!",
      body: "${data?['medication'] ?? 'AliBaba'} • ${data?['dosage'] ?? 'Biomega'}",
      medicationName: data?['medication'] ?? 'AliBaba',
      dosage: data?['dosage'] ?? 'Biomega',
    );

    if (mounted) {
      await _showInlineMessage(
        context,
        title: "Snoozed",
        message: "We'll remind you in $minutes minutes.",
        color: _primary,
      );
    }
  }

  Future<void> _showSkipSheet(BuildContext context, {Map<String, dynamic>? notificationData}) async {
    String? selectedReason;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) {
        final reasons = [
          "Feeling Unwell",
          "Side Effects",
          "Already Took It",
          "Out of Medication",
          "Forgot",
          "Doctor Advised",
        ];

        return StatefulBuilder(
          builder: (context, setState) {
            final bottomInset = MediaQuery.of(context).viewInsets.bottom;
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 20,
                  bottom: bottomInset + 20,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            "Skip Medication",
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        "Please Select a Skip Reason.",
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 16),
                      ...reasons.map((reason) {
                        final isSelected = selectedReason == reason;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSelected ? _primary : Colors.grey.shade300,
                              width: isSelected ? 2 : 1,
                            ),
                            color: isSelected ? _primary.withOpacity(0.1) : Colors.white,
                          ),
                          child: ListTile(
                            title: Text(
                              reason,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: isSelected ? _primary : Colors.grey.shade800,
                              ),
                            ),
                            trailing: isSelected
                                ? Icon(Icons.check_circle, color: _primary)
                                : const Icon(Icons.chevron_right, color: Colors.grey),
                            onTap: () => setState(() => selectedReason = reason),
                          ),
                        );
                      }),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(context),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.grey.shade700,
                                side: BorderSide(color: Colors.grey.shade300),
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text("Back"),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: selectedReason == null
                                  ? null
                                  : () {
                                Navigator.pop(context);
                                _handleSkipConfirm(selectedReason!, notificationData);
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _primary,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text("Confirm"),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _handleSkipConfirm(String reason, Map<String, dynamic>? data) async {
    // Log to history
    _addToHistory(
      data?['medication'] ?? 'Unknown',
      'Skip',
      reason,
    );

    if (mounted) {
      await _showInlineMessage(
        context,
        title: "Skipped",
        message: "Reason: $reason",
        color: Colors.grey.shade600,
      );
    }
  }

  Future<void> _openCreateReminder(BuildContext context) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) {
        // Form state variables
        final nameController = TextEditingController();
        final dosageController = TextEditingController();
        final isCritical = ValueNotifier<bool>(false);
        String selectedSchedule = "Daily";
        DateTime startDate = DateTime.now();
        List<String> times = ["08:00 AM"];
        List<int> selectedDays = []; // For specific days (0=Sunday, 1=Monday, etc.)
        bool showSpecificDays = false;
        String? nameError;
        String? timesError;
        String? daysError;

        return StatefulBuilder(
          builder: (context, setFormState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          "Create Reminder",
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _labeledFieldWithController(
                      "Reminder Name",
                      "e.g., Aspirin, Metformin",
                      nameController,
                      errorText: nameError,
                      onChanged: () {
                        if (nameError != null) {
                          setFormState(() => nameError = null);
                        }
                      },
                    ),
                    if (nameError != null) ...[
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Text(
                          nameError!,
                          style: TextStyle(color: Colors.redAccent, fontSize: 12),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    _labeledFieldWithController(
                      "Dosage",
                      "e.g., 100mg, 2 tablets, 5ml",
                      dosageController,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      "Schedule",
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        _scheduleChip(
                          "Daily",
                          selectedSchedule == "Daily",
                              () => setFormState(() {
                            selectedSchedule = "Daily";
                            showSpecificDays = false;
                            selectedDays.clear();
                          }),
                        ),
                        _scheduleChip(
                          "Every Week",
                          selectedSchedule == "Every Week",
                              () => setFormState(() {
                            selectedSchedule = "Every Week";
                            showSpecificDays = false;
                            selectedDays.clear();
                          }),
                        ),
                        _scheduleChip(
                          "Every Month",
                          selectedSchedule == "Every Month",
                              () => setFormState(() {
                            selectedSchedule = "Every Month";
                            showSpecificDays = false;
                            selectedDays.clear();
                          }),
                        ),
                        _scheduleChip(
                          "Specific Days",
                          selectedSchedule == "Specific Days",
                              () => setFormState(() {
                            selectedSchedule = "Specific Days";
                            showSpecificDays = true;
                          }),
                        ),
                      ],
                    ),
                    if (showSpecificDays) ...[
                      const SizedBox(height: 16),
                      const Text(
                        "Select Days",
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      const SizedBox(height: 10),
                      _buildDaySelector(selectedDays, (days) {
                        setFormState(() {
                          selectedDays = days;
                          if (daysError != null) {
                            daysError = null;
                          }
                        });
                      }),
                      if (daysError != null) ...[
                        const SizedBox(height: 4),
                        Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Text(
                            daysError!,
                            style: TextStyle(color: Colors.redAccent, fontSize: 12),
                          ),
                        ),
                      ],
                    ],
                    const SizedBox(height: 16),
                    _dateField(
                      label: "Start Date",
                      value: startDate,
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: startDate,
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
                        );
                        if (picked != null) {
                          setFormState(() => startDate = picked);
                        }
                      },
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          "Reminder Time(s)",
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        if (times.length > 1)
                          TextButton.icon(
                            onPressed: () {
                              setFormState(() {
                                if (times.length > 1) times.removeLast();
                              });
                            },
                            icon: const Icon(Icons.remove_circle_outline, size: 18),
                            label: const Text("Remove", style: TextStyle(fontSize: 12)),
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.redAccent,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ...times.asMap().entries.map((entry) {
                      final index = entry.key;
                      final time = entry.value;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _timeField(
                          "Time ${index + 1}",
                          time,
                          onTap: () async {
                            final picked = await showTimePicker(
                              context: context,
                              initialTime: _parseTime(time),
                            );
                            if (picked != null) {
                              setFormState(() {
                                times[index] = _formatTime(picked);
                                if (timesError != null) {
                                  timesError = null;
                                }
                              });
                            }
                          },
                        ),
                      );
                    }),
                    if (timesError != null) ...[
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Text(
                          timesError!,
                          style: TextStyle(color: Colors.redAccent, fontSize: 12),
                        ),
                      ),
                    ],
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () {
                          setFormState(() => times.add("08:00 AM"));
                        },
                        icon: const Icon(Icons.add_circle_outline),
                        label: const Text("Add Time"),
                        style: TextButton.styleFrom(
                          foregroundColor: _primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.red.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.red.withOpacity(0.2)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(Icons.priority_high, color: Colors.red.shade700, size: 20),
                                    const SizedBox(width: 8),
                                    const Text(
                                      "Critical Alert",
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  "Enable for medications that cannot be missed",
                                  style: TextStyle(
                                    color: Colors.grey.shade600,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ValueListenableBuilder<bool>(
                            valueListenable: isCritical,
                            builder: (context, value, child) {
                              return Switch(
                                value: value,
                                onChanged: (newValue) {
                                  isCritical.value = newValue;
                                },
                                activeColor: Colors.red,
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () {
                              nameController.clear();
                              dosageController.clear();
                              isCritical.value = false;
                              setFormState(() {
                                selectedSchedule = "Daily";
                                startDate = DateTime.now();
                                times = ["08:00 AM"];
                                selectedDays.clear();
                                showSpecificDays = false;
                              });
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.grey.shade700,
                              side: BorderSide(color: Colors.grey.shade300),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            child: const Text("Clear"),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () async {
                              // Validation
                              bool isValid = true;
                              setFormState(() {
                                nameError = null;
                                timesError = null;
                                daysError = null;

                                if (nameController.text.trim().isEmpty) {
                                  nameError = "Please enter a reminder name";
                                  isValid = false;
                                }

                                if (times.isEmpty || times.any((t) => t.isEmpty)) {
                                  timesError = "Please set all reminder times";
                                  isValid = false;
                                }

                                if (showSpecificDays && selectedDays.isEmpty) {
                                  daysError = "Please select at least one day";
                                  isValid = false;
                                }
                              });

                              if (!isValid) return;

                              // Create reminder and save to Firebase
                              final now = DateTime.now();
                              final newReminder = Reminder(
                                id: '', // Will be set by Firebase
                                name: nameController.text.trim(),
                                dosage: dosageController.text.trim().isEmpty
                                    ? "1 tablet"
                                    : dosageController.text.trim(),
                                type: dosageController.text.trim().isEmpty
                                    ? "Pill"
                                    : dosageController.text.trim(),
                                times: times,
                                frequency: selectedSchedule,
                                specificDays: showSpecificDays ? selectedDays : null,
                                startDate: startDate,
                                endDate: null,
                                isCritical: isCritical.value,
                                isActive: true,
                                notes: null,
                                createdAt: now,
                                updatedAt: now,
                              );

                              try {
                                await _reminderRepository.createReminder(newReminder);
                                await _loadReminders();

                                if (context.mounted) {
                                  Navigator.pop(context);
                                  _showInlineMessage(
                                    context,
                                    title: "Reminder Created",
                                    message: "${nameController.text.trim()} has been added successfully!",
                                    color: _primary,
                                  );
                                }
                              } catch (e) {
                                print('Error creating reminder: $e');
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Error: $e'),
                                      backgroundColor: Colors.red,
                                    ),
                                  );
                                }
                              }
                            }, child: null,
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
      },
    );
  }

  Future<void> _openEditReminder(BuildContext context, Reminder reminder, bool active) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) {
        // Form state variables - pre-populate with existing data
        final nameController = TextEditingController(text: reminder.name);
        final dosageController = TextEditingController(text: reminder.dosage);
        final isCritical = ValueNotifier<bool>(reminder.isCritical);
        String selectedSchedule = reminder.frequency;
        DateTime startDate = reminder.startDate;
        List<String> times = List<String>.from(reminder.times);
        List<int> selectedDays = reminder.specificDays ?? [];
        bool showSpecificDays = selectedSchedule == "Specific Days";
        String? nameError;
        String? timesError;
        String? daysError;

        return StatefulBuilder(
          builder: (context, setFormState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          "Edit Reminder",
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _labeledFieldWithController(
                      "Reminder Name",
                      "e.g., Aspirin, Metformin",
                      nameController,
                      errorText: nameError,
                      onChanged: () {
                        if (nameError != null) {
                          setFormState(() => nameError = null);
                        }
                      },
                    ),
                    if (nameError != null) ...[
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Text(
                          nameError!,
                          style: TextStyle(color: Colors.redAccent, fontSize: 12),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    _labeledFieldWithController(
                      "Dosage",
                      "e.g., 100mg, 2 tablets, 5ml",
                      dosageController,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      "Schedule",
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        _scheduleChip(
                          "Daily",
                          selectedSchedule == "Daily",
                              () => setFormState(() {
                            selectedSchedule = "Daily";
                            showSpecificDays = false;
                            selectedDays.clear();
                          }),
                        ),
                        _scheduleChip(
                          "Every Week",
                          selectedSchedule == "Every Week",
                              () => setFormState(() {
                            selectedSchedule = "Every Week";
                            showSpecificDays = false;
                            selectedDays.clear();
                          }),
                        ),
                        _scheduleChip(
                          "Every Month",
                          selectedSchedule == "Every Month",
                              () => setFormState(() {
                            selectedSchedule = "Every Month";
                            showSpecificDays = false;
                            selectedDays.clear();
                          }),
                        ),
                        _scheduleChip(
                          "Specific Days",
                          selectedSchedule == "Specific Days",
                              () => setFormState(() {
                            selectedSchedule = "Specific Days";
                            showSpecificDays = true;
                          }),
                        ),
                      ],
                    ),
                    if (showSpecificDays) ...[
                      const SizedBox(height: 16),
                      const Text(
                        "Select Days",
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      const SizedBox(height: 10),
                      _buildDaySelector(selectedDays, (days) {
                        setFormState(() {
                          selectedDays = days;
                          if (daysError != null) {
                            daysError = null;
                          }
                        });
                      }),
                      if (daysError != null) ...[
                        const SizedBox(height: 4),
                        Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Text(
                            daysError!,
                            style: TextStyle(color: Colors.redAccent, fontSize: 12),
                          ),
                        ),
                      ],
                    ],
                    const SizedBox(height: 16),
                    _dateField(
                      label: "Start Date",
                      value: startDate,
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: startDate,
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
                        );
                        if (picked != null) {
                          setFormState(() => startDate = picked);
                        }
                      },
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          "Reminder Time(s)",
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        if (times.length > 1)
                          TextButton.icon(
                            onPressed: () {
                              setFormState(() {
                                if (times.length > 1) times.removeLast();
                              });
                            },
                            icon: const Icon(Icons.remove_circle_outline, size: 18),
                            label: const Text("Remove", style: TextStyle(fontSize: 12)),
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.redAccent,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ...times.asMap().entries.map((entry) {
                      final index = entry.key;
                      final time = entry.value;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _timeField(
                          "Time ${index + 1}",
                          time,
                          onTap: () async {
                            final picked = await showTimePicker(
                              context: context,
                              initialTime: _parseTime(time),
                            );
                            if (picked != null) {
                              setFormState(() {
                                times[index] = _formatTime(picked);
                                if (timesError != null) {
                                  timesError = null;
                                }
                              });
                            }
                          },
                        ),
                      );
                    }),
                    if (timesError != null) ...[
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Text(
                          timesError!,
                          style: TextStyle(color: Colors.redAccent, fontSize: 12),
                        ),
                      ),
                    ],
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () {
                          setFormState(() => times.add("08:00 AM"));
                        },
                        icon: const Icon(Icons.add_circle_outline),
                        label: const Text("Add Time"),
                        style: TextButton.styleFrom(
                          foregroundColor: _primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.red.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.red.withOpacity(0.2)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(Icons.priority_high, color: Colors.red.shade700, size: 20),
                                    const SizedBox(width: 8),
                                    const Text(
                                      "Critical Alert",
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  "Enable for medications that cannot be missed",
                                  style: TextStyle(
                                    color: Colors.grey.shade600,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ValueListenableBuilder<bool>(
                            valueListenable: isCritical,
                            builder: (context, value, child) {
                              return Switch(
                                value: value,
                                onChanged: (newValue) {
                                  isCritical.value = newValue;
                                },
                                activeColor: Colors.red,
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(context),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.grey.shade700,
                              side: BorderSide(color: Colors.grey.shade300),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            child: const Text("Cancel"),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () async {
                              // Validation
                              bool isValid = true;
                              setFormState(() {
                                nameError = null;
                                timesError = null;
                                daysError = null;

                                if (nameController.text.trim().isEmpty) {
                                  nameError = "Please enter a reminder name";
                                  isValid = false;
                                }

                                if (times.isEmpty || times.any((t) => t.isEmpty)) {
                                  timesError = "Please set all reminder times";
                                  isValid = false;
                                }

                                if (showSpecificDays && selectedDays.isEmpty) {
                                  daysError = "Please select at least one day";
                                  isValid = false;
                                }
                              });

                              if (!isValid) return;

                              // Update reminder in Firebase
                              final updatedReminder = reminder.copyWith(
                                name: nameController.text.trim(),
                                dosage: dosageController.text.trim().isEmpty
                                    ? reminder.dosage
                                    : dosageController.text.trim(),
                                type: dosageController.text.trim().isEmpty
                                    ? reminder.type
                                    : dosageController.text.trim(),
                                times: times,
                                frequency: selectedSchedule,
                                isCritical: isCritical.value,
                                isActive: active,
                                startDate: startDate,
                                specificDays: showSpecificDays ? selectedDays : null,
                                updatedAt: DateTime.now(),
                              );

                              try {
                                await _reminderRepository.updateReminder(updatedReminder);
                                await _loadReminders();

                                if (context.mounted) {
                                  Navigator.pop(context);
                                  _showInlineMessage(
                                    context,
                                    title: "Reminder Updated",
                                    message: "${nameController.text.trim()} has been updated successfully!",
                                    color: _primary,
                                  );
                                }
                              } catch (e) {
                                print('Error updating reminder: $e');
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Error: $e'),
                                      backgroundColor: Colors.red,
                                    ),
                                  );
                                }
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: const Text("Create"),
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
      },
    );
  }

  Widget _scheduleChip(String label, bool isSelected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? _primary : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? _primary : Colors.grey.shade300,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.grey.shade700,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildDaySelector(List<int> selectedDays, Function(List<int>) onChanged) {
    final days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: List.generate(7, (index) {
        final isSelected = selectedDays.contains(index);
        return GestureDetector(
          onTap: () {
            final newDays = List<int>.from(selectedDays);
            if (isSelected) {
              newDays.remove(index);
            } else {
              newDays.add(index);
            }
            onChanged(newDays);
          },
          child: Container(
            width: 45,
            height: 45,
            decoration: BoxDecoration(
              color: isSelected ? _primary : Colors.grey.shade100,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected ? _primary : Colors.grey.shade300,
                width: isSelected ? 2 : 1,
              ),
            ),
            child: Center(
              child: Text(
                days[index],
                style: TextStyle(
                  color: isSelected ? Colors.white : Colors.grey.shade700,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _timeField(String label, String time, {required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Row(
          children: [
            Icon(Icons.access_time, color: _primary, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                  Text(
                    time,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.grey.shade800,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.edit_calendar, color: Colors.black54),
          ],
        ),
      ),
    );
  }

  TimeOfDay _parseTime(String time) {
    try {
      final parts = time.split(" ");
      final timePart = parts[0];
      final amPm = parts.length > 1 ? parts[1] : "AM";
      final hourMin = timePart.split(":");
      int hour = int.parse(hourMin[0]);
      final minute = int.parse(hourMin[1]);
      if (amPm == "PM" && hour != 12) hour += 12;
      if (amPm == "AM" && hour == 12) hour = 0;
      return TimeOfDay(hour: hour, minute: minute);
    } catch (e) {
      return const TimeOfDay(hour: 8, minute: 0);
    }
  }

  String _formatTime(TimeOfDay time) {
    final hour = time.hour == 0
        ? 12
        : time.hour > 12
        ? time.hour - 12
        : time.hour;
    final minute = time.minute.toString().padLeft(2, '0');
    final amPm = time.hour >= 12 ? "PM" : "AM";
    return "$hour:$minute $amPm";
  }

  Widget _labeledFieldWithController(String label, String hint, TextEditingController controller, {IconData? icon, String? errorText, VoidCallback? onChanged}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Colors.grey.shade800,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, color: Colors.grey.shade600),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: TextField(
                  controller: controller,
                  decoration: InputDecoration(
                    hintText: hint,
                    border: InputBorder.none,
                  ),
                  onChanged: (_) => onChanged?.call(),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _labeledField(String label, String hint, {IconData? icon}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Colors.grey.shade800,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, color: Colors.grey.shade600),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: TextField(
                  decoration: InputDecoration(
                    hintText: hint,
                    border: InputBorder.none,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _primaryButton({required String label, required VoidCallback onTap, IconData? icon, bool compact = false}) {
    return ElevatedButton.icon(
      onPressed: onTap,
      icon: icon != null ? Icon(icon, size: compact ? 18 : 22) : const SizedBox.shrink(),
      label: Text(label),
      style: ElevatedButton.styleFrom(
        backgroundColor: _primary,
        foregroundColor: Colors.white,
        padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 20, vertical: compact ? 10 : 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        minimumSize: Size(compact ? 0 : double.infinity, 0),
      ),
    );
  }

  Widget _secondaryButton({required String label, required Color color, required VoidCallback onTap}) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        side: BorderSide(color: color.withOpacity(0.5)),
        foregroundColor: color,
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _circleButton({
    required IconData icon,
    required VoidCallback onTap,
    Color? background,
    Color? color,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: background ?? Colors.white,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: color ?? _primary),
        ),
      ),
    );
  }
}

