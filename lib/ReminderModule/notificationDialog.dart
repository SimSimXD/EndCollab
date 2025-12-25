import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'reminderRepository.dart';
import 'reminderModel.dart';
import 'notificationService.dart';
import 'safetyNet.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class NotificationDialog extends StatefulWidget {
  final Map<String, dynamic> data;

  const NotificationDialog({super.key, required this.data});

  @override
  State<NotificationDialog> createState() => _NotificationDialogState();
}

class _NotificationDialogState extends State<NotificationDialog> {
  final ReminderRepository _repository = ReminderRepository();
  final NotificationService _notifier = NotificationService();
  final SafetyNetService _safetyNet = SafetyNetService();

  bool _isProcessing = false;
  bool _isConfirmingSkip = false;
  bool _isConfirmingTaken = false;

  final Color _defaultTeal = const Color(0xFF2E96B2);

  @override
  void initState() {
    super.initState();
    if (widget.data['isPreview'] != true) {
      _playAlert();
    }
  }

  Future<void> _playAlert() async {
    await SystemSound.play(SystemSoundType.click);
    for (int i = 0; i < 2; i++) {
      await HapticFeedback.heavyImpact();
      await Future.delayed(const Duration(milliseconds: 500));
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final bool isHydration = data['subtype'] == 'hydration';
    final bool isPreview = data['isPreview'] == true;
    final bool isMissed = data['type'] == 'missed';
    final bool isLowStock = data['type'] == 'low_stock';

    // --- DETERMINE BRANDING ---
    IconData headerIcon;
    List<Color> gradientColors;
    String titleText;
    String bodyText;

    Color? customColor;
    if (data['color'] != null) {
      customColor = Color(data['color']);
    }
    IconData? customIcon;
    if (data['icon'] != null) {
      customIcon = IconData(data['icon'], fontFamily: 'MaterialIcons');
    }

    // --- LOGIC TREE ---

    // A. Confirmation States
    if (_isConfirmingSkip) {
      gradientColors = [Colors.orange, Colors.orangeAccent];
      headerIcon = Icons.question_mark_rounded;
      titleText = "Skip this Dose?";
      bodyText = "This will be logged as missed. Are you sure?";
    } else if (_isConfirmingTaken) {
      gradientColors = [const Color(0xFF4CAF50), const Color(0xFF66BB6A)];
      headerIcon = Icons.check_rounded;
      titleText = "Confirm Intake";
      bodyText = "Did you just take your medication?";
    }
    // B. Low Stock Warning (NEW)
    else if (isLowStock) {
      gradientColors = [Colors.orange, Colors.deepOrangeAccent];
      headerIcon = Icons.inventory_2_rounded;
      titleText = data['title'] ?? "Low Stock Alert";
      bodyText = data['body'] ?? "Please refill your medication.";
    }
    // C. Missed Dose
    else if (isMissed) {
      gradientColors = [Colors.redAccent, Colors.red];
      headerIcon = Icons.event_busy;
      titleText = "Missed: ${data['medication']}";
      bodyText = "This dose was automatically logged as missed.";
    }
    // D. Hydration
    else if (isHydration) {
      gradientColors = [Colors.blue, Colors.lightBlueAccent];
      headerIcon = Icons.water_drop_rounded;
      titleText = data['medication'] ?? "Hydration Check";
      bodyText = data['dosage'] ?? "Stay hydrated!";
    }
    // E. Standard Reminder
    else {
      if (customColor != null) {
        gradientColors = [customColor, customColor.withOpacity(0.7)];
      } else {
        gradientColors = [_defaultTeal, const Color(0xFF3AA8C6)];
      }
      headerIcon = customIcon ?? Icons.medication_rounded;
      titleText = data['medication'] ?? "Medication Reminder";
      bodyText = data['dosage'] ?? "Time to take your meds";
    }

    final Color primaryAccent = gradientColors.first;

    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 400),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.15),
                blurRadius: 20, offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
            child: AnimatedSize(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOut,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildBrandedLogo(headerIcon, gradientColors),
                  const SizedBox(height: 24),

                  if (isPreview)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.orange.shade200),
                      ),
                      child: Text("PREVIEW MODE", style: TextStyle(color: Colors.orange.shade800, fontSize: 11, fontWeight: FontWeight.bold)),
                    ),

                  // --- MEDICATION NAME ---
                  Text(
                    titleText,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 26, // Increased from 22
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                        height: 1.2
                    ),
                  ),
                  const SizedBox(height: 16), // More breathing room

                  // --- BODY MESSAGE ---
                  Text(
                    bodyText,
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 18, // Increased from 16
                        color: Colors.grey[700], // Slightly darker for readability
                        height: 1.5,
                        fontWeight: FontWeight.w500
                    ),
                  ),

                  // --- SCHEDULED TIME ---
                  if (!_isConfirmingSkip && !_isConfirmingTaken && !isHydration && !isLowStock && !isMissed)
                    Padding(
                      padding: const EdgeInsets.only(top: 12.0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.grey[100],
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          data['time'] ?? 'Now',
                          style: TextStyle(
                              fontSize: 16, // Increased from 14
                              fontWeight: FontWeight.bold,
                              color: Colors.grey[600] // Darker contrast
                          ),
                        ),
                      ),
                    ),

                  const SizedBox(height: 32),

                  if (_isProcessing)
                    const CircularProgressIndicator()
                  else if (isLowStock)
                    _buildLowStockActions() // <--- Show Simple "Okay" Button
                  else if (isMissed)
                      _buildMissedActions()
                    else if (isHydration)
                        _buildHydrationActions(primaryAccent)
                      else if (_isConfirmingSkip)
                          _buildSkipConfirmationActions()
                        else if (_isConfirmingTaken)
                            _buildTakenConfirmationActions()
                          else
                            _buildMainMedicationActions(primaryAccent),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBrandedLogo(IconData icon, List<Color> colors) {
    return Container(
      width: 100, // Increased from 72
      height: 100, // Increased from 72
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28), // Slightly more rounded
        gradient: LinearGradient(
          colors: colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: colors.first.withOpacity(0.3),
            blurRadius: 15,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Center(
        child: Icon(icon, size: 48, color: Colors.white), // Increased from 32
      ),
    );
  }

  // --- ACTIONS ---

  Widget _buildLowStockActions() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: () => Navigator.pop(context),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.orange,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 0,
        ),
        child: const Text("Okay, I'll Refill", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildHydrationActions(Color color) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: () => Navigator.pop(context),
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 0,
        ),
        child: const Text("Got it, I'll drink!", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildMissedActions() {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.grey[200],
              foregroundColor: Colors.black87,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 0,
            ),
            child: const Text("Dismiss", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () => setState(() => _isConfirmingTaken = true),
          style: TextButton.styleFrom(foregroundColor: Colors.grey[600]),
          child: const Text("Actually, I took it"),
        ),
      ],
    );
  }

  Widget _buildMainMedicationActions(Color color) {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => setState(() => _isConfirmingTaken = true),
            icon: const Icon(Icons.check_circle_outline),
            label: const Text("Mark as Taken", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 0,
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _showSnoozeOptions,
            icon: const Icon(Icons.snooze),
            label: const Text("Snooze", style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.grey[800],
              side: BorderSide(color: Colors.grey.shade300, width: 1.5),
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () => setState(() => _isConfirmingSkip = true),
          style: TextButton.styleFrom(foregroundColor: Colors.grey[500]),
          child: const Text("Skip this dose"),
        ),
      ],
    );
  }

  Widget _buildTakenConfirmationActions() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () => setState(() => _isConfirmingTaken = false),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              side: BorderSide(color: Colors.grey.shade300),
              foregroundColor: Colors.grey[700],
            ),
            child: const Text("Cancel"),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ElevatedButton(
            onPressed: () => _handleAction('Taken'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4CAF50),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 0,
            ),
            child: const Text("Yes, Taken", style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }

  Widget _buildSkipConfirmationActions() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () => setState(() => _isConfirmingSkip = false),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              side: BorderSide(color: Colors.grey.shade300),
              foregroundColor: Colors.grey[700],
            ),
            child: const Text("Back"),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ElevatedButton(
            onPressed: () => _handleAction('Skipped'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE53935),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 0,
            ),
            child: const Text("Yes, Skip", style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }

  Future<void> _handleAction(String status) async {
    setState(() => _isProcessing = true);
    final bool isPreview = widget.data['isPreview'] == true;

    if (isPreview) {
      await Future.delayed(const Duration(seconds: 1));
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Preview: Marked as $status"),
            backgroundColor: status == 'Taken' ? const Color(0xFF4CAF50) : Colors.grey[700],
          ),
        );
      }
      return;
    }

    try {
      // 1. Cancel notification
      final notificationId = widget.data['notificationId'] as int?;
      if (notificationId != null) {
        await _notifier.cancel(notificationId);
        print("✅ Cancelled notification ID: $notificationId");
      }

      // 2. Prepare Adherence Data
      final String? rId = widget.data['id'];
      if (rId != null) {
        // Parse scheduled time for log entry
        DateTime scheduledDate = DateTime.now();
        
        // Priority 1: Use exact date from payload if available (Snoozes, Nudges, Future Alarms)
        if (widget.data['scheduledDate'] != null) {
          scheduledDate = DateTime.fromMillisecondsSinceEpoch(widget.data['scheduledDate']);
        } 
        // Priority 2: Parse from time string (Fallback for Today)
        else {
          final String? timeStr = widget.data['time'];
          if (timeStr != null) {
            try {
              final parts = timeStr.split(RegExp(r'[:\s]'));
              int hour = int.parse(parts[0]);
              int minute = int.parse(parts[1]);
              final isPM = timeStr.toLowerCase().contains('pm');
              
              if (isPM && hour < 12) hour += 12;
              if (!isPM && hour == 12) hour = 0;
              
              scheduledDate = DateTime(
                scheduledDate.year,
                scheduledDate.month,
                scheduledDate.day,
                hour,
                minute,
              );
            } catch (e) {
              print("Time parsing failed, using now: $e");
            }
          }
        }

        final log = AdherenceLog(
          id: '${rId}_${scheduledDate.millisecondsSinceEpoch}',
          reminderId: rId,
          reminderName: widget.data['medication'] ?? 'Unknown',
          scheduledTime: scheduledDate,
          actualTime: DateTime.now(),
          status: status, // 'Taken' or 'Skipped'
          createdAt: DateTime.now(),
        );

        // 3. Save Log
        await _repository.logAdherence(log);

        // 4. Special logic for 'Taken'
        if (status == 'Taken') {
          await _safetyNet.acknowledgeNotification(rId);
          await _repository.decreaseMedicationStock(rId);
        }
        
        print("✅ Action $status logged for $rId");
      }

      if (mounted) Navigator.pop(context);
    } catch (e) {
      print("Error in _handleAction: $e");
      setState(() => _isProcessing = false);
    }
  }

  void _showSnoozeOptions() {
    // 1. Local state for the selected option
    int? selectedMinutes;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true, // Prevents overflow on small screens
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))
      ),
      builder: (ctx) {
        // 2. StatefulBuilder allows the sheet to update its own UI (selection highlights)
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) {
            return SafeArea(
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Handle Bar
                      Container(
                        width: 40, height: 4,
                        margin: const EdgeInsets.only(bottom: 24),
                        decoration: BoxDecoration(
                            color: Colors.grey[300],
                            borderRadius: BorderRadius.circular(2)
                        ),
                      ),

                      const Text(
                          "Snooze for...",
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)
                      ),
                      const SizedBox(height: 24),

                      // 3. Selection List (5, 10, 15, 20 minutes)
                      ...[5, 10, 15, 20].map((mins) {
                        final bool isSelected = selectedMinutes == mins;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: InkWell(
                            onTap: () {
                              setSheetState(() {
                                selectedMinutes = mins;
                              });
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
                              decoration: BoxDecoration(
                                color: isSelected ? _defaultTeal.withOpacity(0.1) : Colors.grey[50],
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: isSelected ? _defaultTeal : Colors.grey.shade200,
                                    width: isSelected ? 2 : 1
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                      Icons.timer_outlined,
                                      color: isSelected ? _defaultTeal : Colors.grey[600]
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Text(
                                        "$mins minutes",
                                        style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                            color: isSelected ? _defaultTeal : Colors.black87
                                        )
                                    ),
                                  ),
                                  // Radio selection indicator
                                  Icon(
                                    isSelected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                                    color: isSelected ? _defaultTeal : Colors.grey[400],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),

                      const SizedBox(height: 16),

                      // 4. Confirm Button (Disabled until selection)
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: selectedMinutes == null
                              ? null // Disable if nothing selected
                              : () {
                            Navigator.pop(ctx);
                            _confirmSnooze(selectedMinutes!);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _defaultTeal,
                            foregroundColor: Colors.white,
                            disabledBackgroundColor: Colors.grey[300],
                            disabledForegroundColor: Colors.grey[500],
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            elevation: 0,
                          ),
                          child: const Text(
                              "Snooze Reminder",
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)
                          ),
                        ),
                      ),

                      const SizedBox(height: 12),

                      // Cancel Button
                      SizedBox(
                        width: double.infinity,
                        child: TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text(
                              "Cancel",
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.grey)
                          ),
                        ),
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

  Widget _snoozeTile(BuildContext ctx, int minutes) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () {
          Navigator.pop(ctx);
          _confirmSnooze(minutes);
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
          decoration: BoxDecoration(
            color: Colors.grey[50],
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Row(
            children: [
              Icon(Icons.timer_outlined, color: _defaultTeal),
              const SizedBox(width: 16),
              // FIX: Wrap text in Expanded so it doesn't push the arrow off-screen
              Expanded(
                child: Text(
                    "$minutes minutes",
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)
                ),
              ),
              Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey[400]),
            ],
          ),
        ),
      ),
    );
  }


  Future<void> _confirmSnooze(int minutes) async {
    final bool isPreview = widget.data['isPreview'] == true;
    if (isPreview) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Preview: Snoozed for $minutes min")));
      return;
    }
    final scheduledTime = DateTime.now().add(Duration(minutes: minutes));
    // generate a stable notification id for the snooze instance
    final int notificationId = DateTime.now().millisecondsSinceEpoch.remainder(1000000000);
    // ensure the payload contains the notificationId and reminderId so cancel will work
    final Map<String, dynamic> payloadWithId = Map<String, dynamic>.from(widget.data);
    payloadWithId['notificationId'] = notificationId;
    payloadWithId['reminderId'] = payloadWithId['reminderId'] ?? payloadWithId['id'];

    // Persist a pendingNotifications doc so SafetyNet can monitor snoozes
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        final pending = PendingNotification(
          reminderId: payloadWithId['reminderId'] ?? 'unknown',
          reminderName: payloadWithId['medication'] ?? 'Reminder',
          dosage: payloadWithId['dosage'] ?? '',
          scheduledTime: scheduledTime,
          isCritical: payloadWithId['isCritical'] == true,
          notificationId: notificationId,
          createdAt: DateTime.now(),
        );
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('pendingNotifications')
            .add(pending.toMap());
      }
    } catch (e) {
      print("⚠️ Failed to persist snooze pendingNotification: $e");
    }

    await _notifier.scheduleReminder(
      id: notificationId,
      title: "Snoozed: ${widget.data['medication']}",
      body: "Time to take your medication.",
      scheduledTime: scheduledTime,
      payload: payloadWithId,
    );
    if (mounted) Navigator.pop(context);
  }
}