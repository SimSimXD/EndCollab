import 'package:care_companion/ReminderModule/safetyNet.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'notificationService.dart';
import 'reminderRepository.dart';
import 'reminderModel.dart';
import 'notificationDialog.dart';
import 'dart:async';
import 'dart:io';
import '../services/firebase_service.dart';
import '../Medication/medicationModel.dart';

/// Reminder module UI that mirrors the current system styling.
class ReminderModulePage extends StatefulWidget {
  final String? targetUserId;
  final String? targetUserName;
  final String? accessLevel;

  const ReminderModulePage({
    super.key,
    this.targetUserId,
    this.targetUserName,
    this.accessLevel,
  });

  @override
  State<ReminderModulePage> createState() => _ReminderModulePageState();
}

class _ReminderModulePageState extends State<ReminderModulePage> {
  final Color _primary = const Color(0xFF2E96B2);
  final Color _secondary = const Color(0xFF3AA8C6);
  final NotificationService _notifier = NotificationService();
  final ReminderRepository _reminderRepository = ReminderRepository();
  final Map<String, Map<String, dynamic>> _medicationStyles = {};

  List<Reminder> _activeReminders = [];
  List<Reminder> _inactiveReminders = [];
  List<AdherenceLog> _history = [];
  bool _isLoading = true;

  DateTimeRange? _dateRange;
  StreamSubscription? _notificationSubscription;

  @override
  void initState() {
    super.initState();
    _loadReminders();
    _loadHistory();
    SafetyNetService().stopMonitoring();;

    _notificationSubscription = _notifier.onNotificationStream.listen((data) {
      print("🔔 Received notification payload: $data");
      if (mounted) {
        _showNotificationPreview(context, notificationData: data);
      }
    });
  }

  @override
  void dispose() {
    SafetyNetService().startMonitoring();
    _notificationSubscription?.cancel(); // Stop listening to avoid memory leaks
    super.dispose();
  }

  Future<void> _runAutoSync() async {
    print("🧹 Starting Auto-Cleanup of Ghost Alarms...");

    // 1. Wipe everything (Safety First)
    await _notifier.cancelAll();

    // 2. Reschedule from DB
    await _reminderRepository.synchronizeNotifications();

    print("✅ Auto-Cleanup Complete: System synced with Database.");
  }

  Future<void> _loadReminders() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final allReminders = await _reminderRepository.getReminders();

      // NEW: Fetch Custom Styles for these reminders
      await _loadMedicationStyles(allReminders);

      if (!mounted) return;
      setState(() {
        _activeReminders = allReminders.where((r) => r.isActive).toList();
        _inactiveReminders = allReminders.where((r) => !r.isActive).toList();
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  // NEW HELPER FUNCTION (Add this right below _loadReminders)
  Future<void> _loadMedicationStyles(List<Reminder> reminders) async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) return;

    final Set<String> medIds = reminders
        .map((r) => r.medicationId)
        .where((id) => id != null && id.isNotEmpty)
        .cast<String>()
        .toSet();

    for (var medId in medIds) {
      if (_medicationStyles.containsKey(medId)) continue;

      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('medications')
            .doc(medId)
            .get();

        if (doc.exists) {
          final data = doc.data();
          if (data != null) {
            _medicationStyles[medId] = {
              'color': data['color'],
              'icon': data['icon'],
            };
          }
        }
      } catch (e) {
        print("Error loading style for $medId: $e");
      }
    }
  }

  Future<void> _loadHistory() async {
    try {
      final logs = await _reminderRepository.getAdherenceLogs(
        startDate: DateTime.now().subtract(const Duration(days: 365)),
      );
      setState(() {
        _history = logs;
      });
    } catch (e) {
      print('Error loading history: $e');
    }
  }

  Future<void> _openFilterSheet(BuildContext context) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true, // 1. Allows sheet to be taller than default
      backgroundColor: Colors.transparent,
      builder: (_) {
        DateTimeRange? tempRange = _dateRange;
        String? selectedQuickRange;

        // Logic to highlight quick chips based on current range
        if (tempRange != null) {
          final now = DateTime.now();
          final daysDiff = now.difference(tempRange!.start).inDays;
          final endDiff = now.difference(tempRange!.end).inDays;

          if (daysDiff >= 6 && daysDiff <= 7 && endDiff == 0) selectedQuickRange = "7days";
          else if (daysDiff >= 29 && daysDiff <= 30 && endDiff == 0) selectedQuickRange = "30days";
        }

        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Container(
              // 2. Set height to 75% of screen to fix "41px overflow"
              height: MediaQuery.of(context).size.height * 0.75,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                children: [
                  // --- HEADER (Fixed) ---
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          "Filter History",
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(context),
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.grey.shade100,
                            padding: const EdgeInsets.all(8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 30),

                  // --- SCROLLABLE CONTENT ---
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 3. Redesigned Quick Select (Grid Style)
                          const Text("Quick Select", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.grey)),
                          const SizedBox(height: 12),

                          // Row 1
                          Row(
                            children: [
                              Expanded(
                                child: _buildQuickOptionTile("Last 7 Days", selectedQuickRange == "7days", () {
                                  final now = DateTime.now();
                                  setSheetState(() {
                                    tempRange = DateTimeRange(start: now.subtract(const Duration(days: 7)), end: now);
                                    selectedQuickRange = "7days";
                                  });
                                }),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _buildQuickOptionTile("Last 30 Days", selectedQuickRange == "30days", () {
                                  final now = DateTime.now();
                                  setSheetState(() {
                                    tempRange = DateTimeRange(start: now.subtract(const Duration(days: 30)), end: now);
                                    selectedQuickRange = "30days";
                                  });
                                }),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          // Row 2 (Single item stretched or kept compact)
                          Row(
                            children: [
                              Expanded(
                                child: _buildQuickOptionTile("This Month", selectedQuickRange == "thismonth", () {
                                  final now = DateTime.now();
                                  setSheetState(() {
                                    tempRange = DateTimeRange(start: DateTime(now.year, now.month, 1), end: now);
                                    selectedQuickRange = "thismonth";
                                  });
                                }),
                              ),
                              const SizedBox(width: 12),

                              // --- FIX: ADDED 4TH OPTION "All Time" ---
                              Expanded(
                                child: _buildQuickOptionTile("All Time", selectedQuickRange == "all", () {
                                  setSheetState(() {
                                    tempRange = null; // Setting to null disables the filter
                                    selectedQuickRange = "all";
                                  });
                                }),
                              ),
                            ],
                          ),

                          // 4. Redesigned Custom Range (Stacked Vertically)
                          const Text("Custom Range", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.grey)),
                          const SizedBox(height: 12),

                          _dateFieldFullWidth(
                              label: "Start Date",
                              value: tempRange?.start ?? DateTime.now(),
                              icon: Icons.calendar_today_outlined,
                              onTap: () async {
                                final picked = await showDatePicker(
                                    context: context,
                                    initialDate: tempRange?.start ?? DateTime.now(),
                                    firstDate: DateTime(2020),
                                    lastDate: DateTime.now()
                                );
                                if(picked != null) {
                                  setSheetState(() {
                                    tempRange = DateTimeRange(start: picked, end: tempRange?.end ?? picked);
                                    selectedQuickRange = null;
                                  });
                                }
                              }
                          ),
                          const SizedBox(height: 12),
                          _dateFieldFullWidth(
                              label: "End Date",
                              value: tempRange?.end ?? DateTime.now(),
                              icon: Icons.event,
                              onTap: () async {
                                final picked = await showDatePicker(
                                    context: context,
                                    initialDate: tempRange?.end ?? DateTime.now(),
                                    firstDate: tempRange?.start ?? DateTime(2020),
                                    lastDate: DateTime.now()
                                );
                                if(picked != null) {
                                  setSheetState(() {
                                    tempRange = DateTimeRange(start: tempRange?.start ?? picked, end: picked);
                                    selectedQuickRange = null;
                                  });
                                }
                              }
                          ),

                          // Extra space at bottom for scrolling feel
                          const SizedBox(height: 100),
                        ],
                      ),
                    ),
                  ),

                  // --- BOTTOM ACTIONS (Sticky) ---
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border(top: BorderSide(color: Colors.grey.shade200)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () {
                              setState(() => _dateRange = null);
                              Navigator.pop(context);
                            },
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              foregroundColor: Colors.grey.shade700,
                              side: BorderSide(color: Colors.grey.shade300),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              elevation: 0,
                            ),
                            child: const Text("Apply Filter"),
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
      },
    );
  }

  // --- NEW HELPER WIDGETS ---

  Widget _buildQuickOptionTile(String label, bool isSelected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: isSelected ? _primary.withOpacity(0.1) : Colors.grey.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? _primary : Colors.grey.shade200,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: isSelected ? _primary : Colors.grey.shade700,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _dateFieldFullWidth({required String label, required DateTime value, required IconData icon, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _primary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: _primary, size: 20),
            ),
            const SizedBox(width: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
                const SizedBox(height: 2),
                Text(
                  DateFormat("dd MMMM yyyy").format(value), // Use full date format
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.grey.shade800,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
            const Spacer(),
            const Icon(Icons.edit, size: 18, color: Colors.grey),
          ],
        ),
      ),
    );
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
                const Text(
                  "Reminder Module",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                const SizedBox(width: 44),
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

  Widget _buildReminderImage(Reminder reminder, bool isActive) {
    // 1. Try to use specific image if available
    String? imagePathToUse = reminder.imagePath;

    // A. Network Image
    if (imagePathToUse != null && imagePathToUse.isNotEmpty &&
        (imagePathToUse.startsWith('http://') || imagePathToUse.startsWith('https://'))) {
      return Container(
        width: 65,
        height: 65,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.network(
            imagePathToUse,
            width: 65,
            height: 65,
            fit: BoxFit.cover,
            errorBuilder: (ctx, err, stack) => _buildReminderIcon(reminder, isActive),
          ),
        ),
      );
    }
    // B. Local File Image
    else if (imagePathToUse != null && imagePathToUse.isNotEmpty) {
      try {
        final file = File(imagePathToUse);
        if (file.existsSync()) {
          return Container(
            width: 65,
            height: 65,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(
                file,
                width: 65,
                height: 65,
                fit: BoxFit.cover,
                errorBuilder: (ctx, err, stack) => _buildReminderIcon(reminder, isActive),
              ),
            ),
          );
        }
      } catch (e) {
        // Fallback
      }
    }

    // 2. Fallback to Icon
    return _buildReminderIcon(reminder, isActive);
  }

  Widget _buildReminderIcon(Reminder reminder, bool isActive) {
    // Determine Style from Map
    Color medColor = _primary;
    IconData medIcon = Icons.medication_rounded;

    if (reminder.medicationId != null && _medicationStyles.containsKey(reminder.medicationId)) {
      final style = _medicationStyles[reminder.medicationId]!;
      if (style['color'] != null) medColor = Color(style['color']);
      if (style['icon'] != null) medIcon = IconData(style['icon'], fontFamily: 'MaterialIcons');
    }

    // Logic: If inactive, show grey (like "Suspended" in Med Module)
    // Otherwise show custom color
    final bgColor = !isActive ? Colors.grey[300] : medColor.withOpacity(0.1);
    final iconColor = !isActive ? Colors.grey[600] : medColor;

    return Container(
      width: 65,
      height: 65,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        child: Icon(
          medIcon,
          size: 40, // Matches Medication Module Size
          color: iconColor,
        ),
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
          // TOP SECTION: Icon + Details
          Row(
            // --- FIX: Changed to center so the icon sits in the middle vertically ---
            crossAxisAlignment: CrossAxisAlignment.center,
            // -----------------------------------------------------------------------
            children: [
              _buildReminderImage(reminder, active),
              const SizedBox(width: 16),

              // 2. Name & Critical Badge & Metadata
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ROW A: Name + Critical Badge
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            reminder.name,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                              color: !active ? Colors.grey[600] : Colors.grey[900],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (critical) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.red.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.red.withOpacity(0.2)),
                            ),
                            child: const Text(
                              "CRITICAL",
                              style: TextStyle(
                                  color: Colors.red,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 10
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),

                    // ROW B: Metadata (Time & Frequency)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Time
                        Row(
                          children: [
                            Icon(Icons.alarm, size: 16, color: Colors.grey.shade500),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                reminder.times.join(", "),
                                style: TextStyle(color: Colors.grey.shade600, fontSize: 13, fontWeight: FontWeight.w500),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        // Frequency
                        Row(
                          children: [
                            Icon(Icons.calendar_today, size: 16, color: Colors.grey.shade500),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                reminder.frequency,
                                style: TextStyle(color: Colors.grey.shade600, fontSize: 13, fontWeight: FontWeight.w500),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // BOTTOM SECTION: Action Buttons
          Row(
            children: [
              Expanded(
                child: _secondaryButton(
                  label: active ? "Disable" : "Enable",
                  color: active ? Colors.grey : _primary,
                  onTap: () => _toggleReminder(reminder, !active),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _secondaryButton(
                  label: "Edit",
                  color: const Color(0xFF10B981),
                  onTap: () => _openEditReminder(context, reminder, active),
                ),
              ),
              const SizedBox(width: 8),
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
    return Column(
      children: [
        // 1. Highlight Card for Adherence
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [_primary, _secondary],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: _primary.withOpacity(0.3),
                blurRadius: 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 54,
                    height: 54,
                    child: CircularProgressIndicator(
                      value: adherence / 100,
                      backgroundColor: Colors.white.withOpacity(0.2),
                      valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                      strokeWidth: 6,
                    ),
                  ),
                  Text(
                    "$adherence%",
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 20),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Overall Adherence",
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    Text(
                      "Keep up the good work!",
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 2. Row of Secondary Stats
        Row(
          children: [
            Expanded(child: _statCard("Total", total.toString(), Icons.medication_outlined, Colors.blue)),
            const SizedBox(width: 12),
            Expanded(child: _statCard("Taken", taken.toString(), Icons.check_circle_outline, const Color(0xFF10B981))),
            const SizedBox(width: 12),
            Expanded(child: _statCard("Missed", missed.toString(), Icons.cancel_outlined, Colors.redAccent)),
          ],
        ),
      ],
    );
  }

  Widget _statCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.15)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: color.withOpacity(0.9)
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
                fontSize: 12,
                color: color.withOpacity(0.7),
                fontWeight: FontWeight.w600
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
              // FIX: Wrap the name in Expanded to prevent right-side overflow
              Expanded(
                child: Text(
                  entry.reminderName,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                  overflow: TextOverflow.ellipsis, // Adds "..." if still too long
                ),
              ),
              const SizedBox(width: 8), // Add spacing before the badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min, // Ensure badge doesn't expand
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
          SizedBox(
            height: 48, // Minimum accessible touch height
            child: OutlinedButton.icon(
              onPressed: () => _openFilterSheet(context),
              icon: Icon(Icons.filter_list_rounded, size: 20, color: _primary),
              label: Text(
                  "Filter",
                  style: TextStyle(
                      color: _primary,
                      fontWeight: FontWeight.bold,
                      fontSize: 16
                  )
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: _primary.withOpacity(0.5), width: 1.5),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 20),
              ),
            ),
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
      'medication': 'Acetocillin',
      'dosage': '1 application(s)',
      'type': 'reminder', // Default type
      'isPreview': true, // This flag stops DB writes in the Dialog
    };

    await showDialog(
      context: context,
      barrierColor: Colors.black54,
      barrierDismissible: false,
      builder: (context) {
        // USE THE REAL WIDGET
        return NotificationDialog(data: data);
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

    //If it's Preview, do not write anything to DB
    if (data['isPreview'] == true) {
      if (mounted) {
        await _showInlineMessage(
          context,
          title: "Preview Mode",
          message: "Simulation: Medication taken. (No data saved)",
          color: Colors.orange,
        );
      }
      return; // <--- CRITICAL: This stops the function here.
    }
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

    //If it's Preview, Pass the data still to the sheet
    if (data['isPreview'] == true) {
      await _showInlineMessage(
        context,
        title: "Preview Mode",
        message: "Simulation: Opening Snooze options...",
        color: Colors.orange,
      );
    }
    await _showSnoozeSheet(context, notificationData: data);
  }

  Future<void> _handleSkip(BuildContext context, Map<String, dynamic> data) async {
    Navigator.pop(context);

    // If it's Preview Check
    if (data['isPreview'] == true) {
      await _showInlineMessage(
        context,
        title: "Preview Mode",
        message: "Simulation: Opening Skip options...",
        color: Colors.orange,
      );
    }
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

      await _reminderRepository.logAdherence(
        log,
        userId: widget.targetUserId,
      );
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

      await _reminderRepository.updateReminder(
        updatedReminder,
        userId: widget.targetUserId,
      );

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
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)), // Matched radius
          title: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.delete_outline_rounded, color: Colors.red, size: 32),
              ),
              const SizedBox(height: 16),
              const Text("Delete Reminder", style: TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          content: Text(
            "Are you sure you want to delete ${reminder.name}?",
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600),
          ),
          actions: [
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: Text("Cancel", style: TextStyle(color: Colors.grey[600], fontSize: 16)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
                    ),
                    child: const Text("Delete", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );

    if (result == true) {
      try {
        await _reminderRepository.deleteReminder(
          reminder.id,
          confirmed: true,
          userId: widget.targetUserId,
        );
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
      builder: (dialogContext) => Dialog( // <--- CHANGED: Named this 'dialogContext'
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
                              // CHANGED: Use dialogContext to ensure we pop THIS dialog
                              onPressed: () => Navigator.pop(dialogContext),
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
                  // CHANGED: Use dialogContext here too
                  onPressed: () => Navigator.pop(dialogContext),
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
    var scheduled = DateTime(now.year, now.month, now.day, parsedTime.hour, parsedTime.minute);

    // If time passed, schedule for tomorrow
    if (scheduled.isBefore(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }

    // Construct payload for the pop-up
    final Map<String, dynamic> payload = {
      'id': first.id,
      'medication': first.name,
      'dosage': first.dosage,
      'time': first.times.first,
      'type': 'reminder'
    };

    // Use the new scheduleReminder method
    await _notifier.scheduleReminder(
      id: 1001,
      title: "Time for Medication!",
      body: "${first.name} • ${first.times.first}",
      scheduledTime: scheduled,
      payload: payload,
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
    //If it's Preview, don't actually set notification
    if (data?['isPreview'] == true) {
      if (mounted) {
        await _showInlineMessage(
          context,
          title: "Preview Mode",
          message: "Simulation: Snoozed for $minutes min. (No alarm set)",
          color: Colors.orange,
        );
      }
      return;
    }
    // Schedule a new notification for X minutes from now
    final scheduledTime = DateTime.now().add(Duration(minutes: minutes));

    // Create payload, preserving original data or defaults
    final Map<String, dynamic> payload = data ?? {
      'medication': 'Medication',
      'dosage': '',
      'time': 'Snoozed',
      'type': 'reminder'
    };

    // Use the new scheduleReminder method
    await _notifier.scheduleReminder(
      id: 2000 + minutes, // Unique ID based on minutes
      title: "Snoozed Reminder",
      body: "Time to take ${payload['medication'] ?? 'your medication'}",
      scheduledTime: scheduledTime,
      payload: payload,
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
    // If Preview, dont actually save data
    if (data?['isPreview'] == true) {
      if (mounted) {
        await _showInlineMessage(
          context,
          title: "Preview Mode",
          message: "Simulation: Skipped due to $reason. (No data saved)",
          color: Colors.orange,
        );
      }
      return; // <--- CRITICAL: Stops DB write
    }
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
    // 1. Create the Future OUTSIDE the builder so it doesn't restart on every rebuild
    final Future<List<Medication>> medicationsFuture = FirebaseService.getMedicationsFromFirebase(
      userId: widget.targetUserId,
    );

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: true,
      enableDrag: true,
      backgroundColor: Colors.transparent,
      builder: (_) {
        // Form Controllers
        final nameController = TextEditingController();
        final dosageController = TextEditingController();
        final isCritical = ValueNotifier<bool>(false);

        // State Variables
        String selectedSchedule = "Daily";
        DateTime startDate = DateTime.now();
        List<String> times = ["08:00 AM"];
        List<int> selectedDays = [];
        bool showSpecificDays = false;

        // Selected Data
        Medication? selectedMedication;
        String? medicationId;

        // Validation
        String? nameError;
        String? dosageError;

        // --- Helper Methods ---
        List<String> _calculateTimesFromFrequency(String freq) {
          final f = freq.toLowerCase();
          if (f.contains("twice") || f.contains("2 times") || f.contains("every 12 hours")) {
            return ["08:00 AM", "08:00 PM"];
          } else if (f.contains("3 times") || f.contains("every 8 hours")) {
            return ["08:00 AM", "02:00 PM", "08:00 PM"];
          } else if (f.contains("4 times") || f.contains("every 6 hours")) {
            return ["08:00 AM", "12:00 PM", "04:00 PM", "08:00 PM"];
          } else if (f.contains("every 4 hours")) {
            return ["08:00 AM", "12:00 PM", "04:00 PM", "08:00 PM", "12:00 AM", "04:00 AM"];
          }
          return ["08:00 AM"];
        }

        String _mapFrequencyType(String medFreq) {
          if (medFreq.toLowerCase().contains("weekly")) return "Every Week";
          if (medFreq.toLowerCase().contains("monthly")) return "Every Month";
          return "Daily";
        }

        DateTime _getStartDateFromMedication(Map<String, dynamic> duration) {
          try {
            if (duration.containsKey('start')) {
              final val = duration['start'];
              if (val is Timestamp) return val.toDate();
              if (val is String) return DateTime.parse(val);
            }
          } catch (e) {
            print("Error parsing date: $e");
          }
          return DateTime.now();
        }

        return StatefulBuilder(
          builder: (context, setFormState) {
            final bool isLinked = selectedMedication != null;

            return Container(
              height: MediaQuery.of(context).size.height * 0.85,
              decoration: const BoxDecoration(
                color: Color(0xFFF8F9FA),
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                children: [
                  // --- Header ---
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                      boxShadow: [
                        BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 4)),
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text("Create Reminder", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20)),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(context),
                          style: IconButton.styleFrom(backgroundColor: Colors.grey.shade100),
                        ),
                      ],
                    ),
                  ),

                  // --- Scrollable Content ---
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [

                          // --- SECTION 1: AUTO-FILL CARD (With FutureBuilder) ---
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(color: _primary.withOpacity(0.08), blurRadius: 15, offset: const Offset(0, 5)),
                              ],
                              border: Border.all(color: _primary.withOpacity(0.1)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: _primary.withOpacity(0.1),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(Icons.auto_awesome, size: 18, color: _primary),
                                    ),
                                    const SizedBox(width: 12),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          "Auto-fill Details",
                                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                        ),
                                        Text(
                                          "Select a medication to sync data",
                                          style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),

                                // --- FUTURE BUILDER HERE ---
                                FutureBuilder<List<Medication>>(
                                  future: medicationsFuture,
                                  builder: (context, snapshot) {
                                    if (snapshot.connectionState == ConnectionState.waiting) {
                                      // Show Loading State
                                      return Center(
                                        child: Padding(
                                          padding: const EdgeInsets.all(12.0),
                                          child: SizedBox(
                                            height: 20,
                                            width: 20,
                                            child: CircularProgressIndicator(strokeWidth: 2, color: _primary),
                                          ),
                                        ),
                                      );
                                    }

                                    if (snapshot.hasError) {
                                      return Text("Error loading medications", style: TextStyle(color: Colors.red.shade300));
                                    }

                                    final medications = snapshot.data ?? [];

                                    return Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 16),
                                      decoration: BoxDecoration(
                                        color: Colors.grey.shade50,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: Colors.grey.shade300),
                                      ),
                                      child: DropdownButtonHideUnderline(
                                        child: DropdownButton<Medication>(
                                          isExpanded: true,
                                          value: selectedMedication,
                                          hint: Text("Select Medication...", style: TextStyle(color: Colors.grey.shade500)),
                                          items: [
                                            const DropdownMenuItem<Medication>(
                                              value: null,
                                              child: Text("None (Manual Entry)"),
                                            ),
                                            ...medications.map((med) => DropdownMenuItem(
                                              value: med,
                                              child: Text(med.name, overflow: TextOverflow.ellipsis),
                                            )),
                                          ],
                                          onChanged: (Medication? med) {
                                            setFormState(() {
                                              selectedMedication = med;
                                              if (med != null) {
                                                // Auto-fill logic
                                                medicationId = med.id;
                                                nameController.text = med.name;
                                                final qty = med.dosageQuantity == med.dosageQuantity.toInt()
                                                    ? med.dosageQuantity.toInt().toString()
                                                    : med.dosageQuantity.toString();
                                                dosageController.text = "$qty ${med.dosageUnit}";
                                                selectedSchedule = _mapFrequencyType(med.frequency);
                                                times = _calculateTimesFromFrequency(med.frequency);
                                                startDate = _getStartDateFromMedication(med.duration);
                                                showSpecificDays = false;
                                                selectedDays.clear();
                                                nameError = null;
                                                dosageError = null;
                                              } else {
                                                // Reset logic
                                                medicationId = null;
                                                nameController.clear();
                                                dosageController.clear();
                                                times = ["08:00 AM"];
                                                selectedSchedule = "Daily";
                                                startDate = DateTime.now();
                                              }
                                            });
                                          },
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),

                          // --- SECTION 2: INPUTS ---
                          _labeledFieldWithController(
                            "Reminder Name",
                            "e.g., Aspirin",
                            nameController,
                            errorText: nameError,
                            enabled: !isLinked,
                            fillColor: isLinked ? Colors.grey.shade100 : Colors.white,
                            icon: Icons.edit_note,
                          ),
                          const SizedBox(height: 16),
                          _labeledFieldWithController(
                            "Dosage",
                            "e.g., 100mg",
                            dosageController,
                            errorText: dosageError,
                            enabled: !isLinked,
                            fillColor: isLinked ? Colors.grey.shade100 : Colors.white,
                            icon: Icons.water_drop_outlined,
                          ),

                          const SizedBox(height: 24),

                          // --- SECTION 3: SCHEDULE ---
                          const Text("Schedule & Time", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          const SizedBox(height: 12),

                          // Date Picker
                          _dateField(
                            label: "Start Date",
                            value: startDate,
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: startDate,
                                firstDate: DateTime(2000),
                                lastDate: DateTime(2100),
                                builder: (context, child) {
                                  return Theme(
                                    data: Theme.of(context).copyWith(
                                      colorScheme: ColorScheme.light(primary: _primary),
                                    ),
                                    child: child!,
                                  );
                                },
                              );
                              if (picked != null) setFormState(() => startDate = picked);
                            },
                          ),
                          const SizedBox(height: 16),

                          // Schedule Chips
                          Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(child: _scheduleChip("Daily", selectedSchedule == "Daily", () => setFormState(() { selectedSchedule = "Daily"; showSpecificDays = false; }))),
                                  const SizedBox(width: 12),
                                  Expanded(child: _scheduleChip("Every Week", selectedSchedule == "Every Week", () => setFormState(() { selectedSchedule = "Every Week"; showSpecificDays = false; }))),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(child: _scheduleChip("Every Month", selectedSchedule == "Every Month", () => setFormState(() { selectedSchedule = "Every Month"; showSpecificDays = false; }))),
                                  const SizedBox(width: 12),
                                  Expanded(child: _scheduleChip("Specific Days", selectedSchedule == "Specific Days", () => setFormState(() { selectedSchedule = "Specific Days"; showSpecificDays = true; }))),
                                ],
                              ),
                            ],
                          ),
                          if (showSpecificDays) ...[
                            const SizedBox(height: 16),
                            _buildDaySelector(selectedDays, (days) => setFormState(() => selectedDays = days)),
                          ],

                          const SizedBox(height: 24),

                          // Time List
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text("Time(s)", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                              if (times.length > 1)
                                InkWell(
                                  onTap: () => setFormState(() => times.removeLast()),
                                  child: const Text("Remove Last", style: TextStyle(color: Colors.redAccent, fontSize: 13, fontWeight: FontWeight.bold)),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ...times.asMap().entries.map((entry) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _timeField("Time ${entry.key + 1}", entry.value, onTap: () async {
                              final picked = await showTimePicker(
                                context: context,
                                initialTime: _parseTime(entry.value),
                                builder: (context, child) {
                                  return Theme(
                                    data: Theme.of(context).copyWith(
                                      colorScheme: ColorScheme.light(primary: _primary),
                                    ),
                                    child: child!,
                                  );
                                },
                              );
                              if (picked != null) setFormState(() => times[entry.key] = _formatTime(picked));
                            }),
                          )),

                          OutlinedButton.icon(
                            onPressed: () => setFormState(() => times.add("08:00 AM")),
                            icon: const Icon(Icons.add_circle_outline, size: 18),
                            label: const Text("Add Another Time"),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _primary,
                              side: BorderSide(color: _primary.withOpacity(0.5)),
                              minimumSize: const Size(double.infinity, 45),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),

                          const SizedBox(height: 24),

                          // Critical Alert
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.red.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.red.withOpacity(0.15)),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.priority_high, color: Colors.red.shade700, size: 22),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text("Critical Alert", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.red.shade900)),
                                      Text("Enable override for silent mode", style: TextStyle(fontSize: 12, color: Colors.red.shade700)),
                                    ],
                                  ),
                                ),
                                Switch(
                                  value: isCritical.value,
                                  onChanged: (v) => setFormState(() => isCritical.value = v),
                                  activeColor: Colors.red,
                                )
                              ],
                            ),
                          ),
                          const SizedBox(height: 30),
                        ],
                      ),
                    ),
                  ),

                  // --- Bottom Buttons (Sticky) ---
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border(top: BorderSide(color: Colors.grey.shade200)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(context),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              side: BorderSide(color: Colors.grey.shade300),
                              foregroundColor: Colors.grey.shade700,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: const Text("Cancel"),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              elevation: 2,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () async {
                              // Validation Logic
                              bool isValid = true;
                              String? localNameError;
                              String? localDosageError;

                              if (nameController.text.trim().isEmpty) {
                                localNameError = "Required";
                                isValid = false;
                              }
                              if (dosageController.text.trim().isEmpty) {
                                localDosageError = "Required";
                                isValid = false;
                              }

                              if (!isValid) {
                                setFormState(() {
                                  nameError = localNameError;
                                  dosageError = localDosageError;
                                });
                                return;
                              }

                              final newReminder = Reminder(
                                id: '',
                                name: nameController.text.trim(),
                                dosage: dosageController.text.trim(),
                                type: selectedMedication?.dosageForm ?? "Pill",
                                times: times,
                                frequency: selectedSchedule,
                                specificDays: showSpecificDays ? selectedDays : null,
                                startDate: startDate,
                                isCritical: isCritical.value,
                                isActive: true,
                                medicationId: medicationId,
                                createdAt: DateTime.now(),
                                updatedAt: DateTime.now(),
                              );

                              try {
                                await _reminderRepository.createReminder(
                                  newReminder,
                                  userId: widget.targetUserId,
                                );
                                await _loadReminders();
                                if (context.mounted) {
                                  Navigator.pop(context);
                                  _showInlineMessage(
                                      context,
                                      title: "Success",
                                      message: "Reminder created successfully",
                                      color: _primary
                                  );
                                }
                              } catch (e) {
                                print("Error: $e");
                              }
                            },
                            child: const Text("Create Reminder", style: TextStyle(fontWeight: FontWeight.bold)),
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
      },
    );
  }

  Future<void> _openEditReminder(BuildContext context, Reminder reminder, bool active) async {
    // 1. Initialize Future OUTSIDE the builder to prevent reloading on typing
    final Future<List<Medication>> medicationsFuture = FirebaseService.getMedicationsFromFirebase(
      userId: widget.targetUserId,
    );

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: true,
      enableDrag: true,
      backgroundColor: Colors.transparent, // For rounded corners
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
        String? dosageError;

        Medication? selectedMedication;
        String? medicationId = reminder.medicationId;

        return StatefulBuilder(
          builder: (context, setFormState) {
            return Container(
              height: MediaQuery.of(context).size.height * 0.85,
              decoration: const BoxDecoration(
                color: Color(0xFFF8F9FA),
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                children: [
                  // --- Header ---
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                      boxShadow: [
                        BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 4)),
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text("Edit Reminder", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20)),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(context),
                          style: IconButton.styleFrom(backgroundColor: Colors.grey.shade100),
                        ),
                      ],
                    ),
                  ),

                  // --- Scrollable Form ---
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // --- Medication Link Section ---
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(color: _primary.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 4)),
                              ],
                              border: Border.all(color: Colors.grey.shade200),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text("Linked Medication", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.grey)),
                                const SizedBox(height: 8),
                                FutureBuilder<List<Medication>>(
                                  future: medicationsFuture,
                                  builder: (context, snapshot) {
                                    if (snapshot.connectionState == ConnectionState.waiting) {
                                      return const LinearProgressIndicator(minHeight: 2);
                                    }

                                    final meds = snapshot.data ?? [];

                                    // Initial selection logic: Run only once when data is ready
                                    if (selectedMedication == null && medicationId != null) {
                                      try {
                                        final found = meds.where((m) => m.id == medicationId);
                                        if (found.isNotEmpty) {
                                          selectedMedication = found.first;
                                        }
                                      } catch (e) { /* ignore */ }
                                    }

                                    return Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12),
                                      decoration: BoxDecoration(
                                        color: Colors.grey.shade50,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: Colors.grey.shade300),
                                      ),
                                      child: DropdownButtonHideUnderline(
                                        child: DropdownButton<Medication>(
                                          isExpanded: true,
                                          value: selectedMedication,
                                          hint: const Text("Select to auto-fill..."),
                                          items: [
                                            const DropdownMenuItem<Medication>(
                                              value: null,
                                              child: Text("None (Manual Mode)"),
                                            ),
                                            ...meds.map((med) => DropdownMenuItem(
                                              value: med,
                                              child: Text(med.name, overflow: TextOverflow.ellipsis),
                                            )),
                                          ],
                                          onChanged: (med) {
                                            setFormState(() {
                                              selectedMedication = med;
                                              medicationId = med?.id;

                                              if (med != null) {
                                                // Auto-fill logic
                                                nameController.text = med.name;
                                                final qty = med.dosageQuantity == med.dosageQuantity.toInt()
                                                    ? med.dosageQuantity.toInt().toString()
                                                    : med.dosageQuantity.toString();
                                                dosageController.text = "$qty ${med.dosageUnit}";

                                                // Basic mapping
                                                if (med.frequency.toLowerCase().contains("weekly")) {
                                                  selectedSchedule = "Every Week";
                                                } else if (med.frequency.toLowerCase().contains("monthly")) {
                                                  selectedSchedule = "Every Month";
                                                } else {
                                                  selectedSchedule = "Daily";
                                                }
                                                // We don't overwrite times automatically on EDIT to prevent accidental data loss
                                                showSpecificDays = false;
                                              }
                                            });
                                          },
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),

                          // --- Inputs ---
                          _labeledFieldWithController(
                            "Reminder Name",
                            "e.g., Aspirin",
                            nameController,
                            errorText: nameError,
                            // Lock if linked, similar to Create page
                            enabled: selectedMedication == null,
                            fillColor: selectedMedication != null ? Colors.grey.shade100 : Colors.white,
                            icon: Icons.edit_note,
                          ),
                          const SizedBox(height: 16),
                          _labeledFieldWithController(
                            "Dosage",
                            "e.g., 100mg",
                            dosageController,
                            errorText: dosageError,
                            enabled: selectedMedication == null,
                            fillColor: selectedMedication != null ? Colors.grey.shade100 : Colors.white,
                            icon: Icons.water_drop_outlined,
                          ),

                          const SizedBox(height: 24),
                          const Text("Schedule & Time", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          const SizedBox(height: 12),

                          // Start Date
                          _dateField(
                            label: "Start Date",
                            value: startDate,
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: startDate,
                                firstDate: DateTime(2000),
                                lastDate: DateTime(2100),
                                builder: (context, child) {
                                  return Theme(
                                    data: Theme.of(context).copyWith(
                                      colorScheme: ColorScheme.light(primary: _primary),
                                    ),
                                    child: child!,
                                  );
                                },
                              );
                              if (picked != null) setFormState(() => startDate = picked);
                            },
                          ),
                          const SizedBox(height: 16),

                          // Chips
                          Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(child: _scheduleChip("Daily", selectedSchedule == "Daily", () => setFormState(() { selectedSchedule = "Daily"; showSpecificDays = false; }))),
                                  const SizedBox(width: 12),
                                  Expanded(child: _scheduleChip("Every Week", selectedSchedule == "Every Week", () => setFormState(() { selectedSchedule = "Every Week"; showSpecificDays = false; }))),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(child: _scheduleChip("Every Month", selectedSchedule == "Every Month", () => setFormState(() { selectedSchedule = "Every Month"; showSpecificDays = false; }))),
                                  const SizedBox(width: 12),
                                  Expanded(child: _scheduleChip("Specific Days", selectedSchedule == "Specific Days", () => setFormState(() { selectedSchedule = "Specific Days"; showSpecificDays = true; }))),
                                ],
                              ),
                            ],
                          ),
                          if (showSpecificDays) ...[
                            const SizedBox(height: 16),
                            // Correctly using the class method here
                            _buildDaySelector(selectedDays, (days) {
                              setFormState(() => selectedDays = days);
                            }),
                          ],

                          const SizedBox(height: 24),

                          // Time List
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text("Time(s)", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                              if (times.length > 1)
                                InkWell(
                                  onTap: () => setFormState(() => times.removeLast()),
                                  child: const Text("Remove Last", style: TextStyle(color: Colors.redAccent, fontSize: 13, fontWeight: FontWeight.bold)),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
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
                                    builder: (context, child) {
                                      return Theme(
                                        data: Theme.of(context).copyWith(
                                          colorScheme: ColorScheme.light(primary: _primary),
                                        ),
                                        child: child!,
                                      );
                                    },
                                  );
                                  if (picked != null) {
                                    setFormState(() => times[index] = _formatTime(picked));
                                  }
                                },
                              ),
                            );
                          }),

                          OutlinedButton.icon(
                            onPressed: () => setFormState(() => times.add("08:00 AM")),
                            icon: const Icon(Icons.add_circle_outline, size: 18),
                            label: const Text("Add Another Time"),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _primary,
                              side: BorderSide(color: _primary.withOpacity(0.5)),
                              minimumSize: const Size(double.infinity, 45),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),

                          const SizedBox(height: 24),

                          // Critical Alert Box
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.red.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.red.withOpacity(0.15)),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.priority_high, color: Colors.red.shade700, size: 22),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text("Critical Alert", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.red.shade900)),
                                      Text("Override silent mode", style: TextStyle(fontSize: 12, color: Colors.red.shade700)),
                                    ],
                                  ),
                                ),
                                Switch(
                                  value: isCritical.value,
                                  onChanged: (v) => setFormState(() => isCritical.value = v),
                                  activeColor: Colors.red,
                                )
                              ],
                            ),
                          ),
                          const SizedBox(height: 30),
                        ],
                      ),
                    ),
                  ),

                  // --- Bottom Buttons (Sticky) ---
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border(top: BorderSide(color: Colors.grey.shade200)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(context),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              side: BorderSide(color: Colors.grey.shade300),
                              foregroundColor: Colors.grey.shade700,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: const Text("Cancel"),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              elevation: 2,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () async {
                              // Validation
                              bool isValid = true;
                              setFormState(() {
                                nameError = null;
                                dosageError = null;

                                if (nameController.text.trim().isEmpty) {
                                  nameError = "Required";
                                  isValid = false;
                                }
                                if (dosageController.text.trim().isEmpty) {
                                  dosageError = "Required";
                                  isValid = false;
                                }
                                if (times.isEmpty) {
                                  isValid = false;
                                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Add at least one time")));
                                }
                              });

                              if (!isValid) return;

                              // Update reminder object
                              final updatedReminder = reminder.copyWith(
                                name: nameController.text.trim(),
                                dosage: dosageController.text.trim(),
                                type: selectedMedication?.dosageForm ?? reminder.type,
                                times: times,
                                frequency: selectedSchedule,
                                isCritical: isCritical.value,
                                isActive: active,
                                startDate: startDate,
                                specificDays: showSpecificDays ? selectedDays : null,
                                medicationId: medicationId,
                                updatedAt: DateTime.now(),
                              );

                              try {
                                await _reminderRepository.updateReminder(
                                  updatedReminder,
                                  userId: widget.targetUserId,
                                );
                                await _loadReminders();

                                if (context.mounted) {
                                  Navigator.pop(context);
                                  _showInlineMessage(
                                    context,
                                    title: "Updated",
                                    message: "${nameController.text.trim()} updated successfully!",
                                    color: _primary,
                                  );
                                }
                              } catch (e) {
                                print('Error updating reminder: $e');
                              }
                            },
                            child: const Text("Save Changes", style: TextStyle(fontWeight: FontWeight.bold)),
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
      },
    );
  }

  Widget _scheduleChip(String label, bool isSelected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        // Added width: double.infinity and alignment to fill the grid cell
        width: double.infinity,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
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
          textAlign: TextAlign.center, // Ensure text is centered
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.grey.shade700,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            fontSize: 13, // Slightly smaller font to fit "Specific Days"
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

  Widget _labeledFieldWithController(
      String label,
      String hint,
      TextEditingController controller,
      {String? errorText, bool enabled = true, VoidCallback? onChanged, Color? fillColor, Color? textColor, IconData? icon}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: fillColor ?? Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: enabled ? [
              BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 6, offset: const Offset(0, 2))
            ] : null,
          ),
          child: TextField(
            controller: controller,
            enabled: enabled,
            onChanged: (_) => onChanged?.call(),
            style: TextStyle(color: textColor ?? Colors.black87, fontWeight: FontWeight.w500),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(color: Colors.grey.shade400),
              prefixIcon: icon != null ? Icon(icon, size: 20, color: enabled ? _primary : Colors.grey) : null,
              errorText: errorText,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: _primary, width: 1.5),
              ),
              disabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade200),
              ),
              filled: true,
              fillColor: fillColor ?? Colors.white,
            ),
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

      // --- FIX: Removed 'Flexible'. Just use FittedBox. ---
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(label),
      ),
      // ----------------------------------------------------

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
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2), // Tighter padding
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        minimumSize: const Size(0, 36), // Allows buttons to be shorter
        tapTargetSize: MaterialTapTargetSize.shrinkWrap, // Removes invisible padding
      ),
      child: FittedBox( // <--- THIS prevents the 42px overflow
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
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

