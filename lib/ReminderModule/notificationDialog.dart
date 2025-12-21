import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'reminderRepository.dart';
import 'reminderModel.dart';
import 'notificationService.dart';

class NotificationDialog extends StatefulWidget {
  final Map<String, dynamic> data;

  const NotificationDialog({super.key, required this.data});

  @override
  State<NotificationDialog> createState() => _NotificationDialogState();
}

class _NotificationDialogState extends State<NotificationDialog> {
  final ReminderRepository _repository = ReminderRepository();
  final NotificationService _notifier = NotificationService();
  bool _isProcessing = false;

  final Color _primary = const Color(0xFF00695C);
  final Color _secondary = const Color(0xFF2E96B2);
  final Color _snoozeColor = const Color(0xFFE65100);

  @override
  void initState() {
    super.initState();
    // Only play alert sound if NOT in preview mode (to avoid annoying the user during testing)
    if (widget.data['isPreview'] != true) {
      _playAlert();
    }
  }

  Future<void> _playAlert() async {
    await SystemSound.play(SystemSoundType.click);
    for (int i = 0; i < 3; i++) {
      await HapticFeedback.heavyImpact();
      await Future.delayed(const Duration(milliseconds: 500));
    }
  }

  @override
  Widget build(BuildContext context) {
    // 1. Extract Data
    final String medicationName = widget.data['medication'] ?? 'Medication';
    final String dosage = widget.data['dosage'] ?? 'Check dosage';
    final String time = widget.data['time'] ?? 'Now';
    final String reminderId = widget.data['id']?.toString() ?? '';

    // 2. Logic Flags
    final bool isPreview = widget.data['isPreview'] == true;
    final int snoozeCount = widget.data['snoozeCount'] ?? 0;

    // Limit: Allow snooze only if count is 0 (first time)
    final bool canSnooze = snoozeCount < 1;

    // 3. LOCK THE DIALOG: WillPopScope prevents the Android "Back" button
    return WillPopScope(
      onWillPop: () async => false,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        elevation: 24,
        backgroundColor: Colors.transparent,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 400),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // --- HEADER ---
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [_secondary, _primary],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(28),
                    topRight: Radius.circular(28),
                  ),
                ),
                child: Column(
                  children: [
                    if (isPreview)
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(
                            color: Colors.black26,
                            borderRadius: BorderRadius.circular(12)
                        ),
                        child: const Text("PREVIEW MODE", style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                      ),
                    const Icon(Icons.medication_rounded, color: Colors.white, size: 48),
                    const SizedBox(height: 12),
                    const Text(
                      "It's time for your medicine",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),

              // --- CONTENT ---
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
                child: _isProcessing
                    ? const Padding(
                  padding: EdgeInsets.all(40.0),
                  child: CircularProgressIndicator(),
                )
                    : Column(
                  children: [
                    Text(
                      time,
                      style: TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey.shade900,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      medicationName,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: _primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Text(
                        dosage,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey.shade800,
                        ),
                      ),
                    ),

                    const SizedBox(height: 40),

                    // --- ACTION BUTTONS ---

                    // 1. TAKEN
                    SizedBox(
                      width: double.infinity,
                      height: 64,
                      child: ElevatedButton.icon(
                        onPressed: () => _handleAction('Taken', reminderId, medicationName, isPreview),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _primary,
                          foregroundColor: Colors.white,
                          elevation: 4,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        icon: const Icon(Icons.check_circle_outline, size: 32),
                        label: const Text(
                          "I've Taken It",
                          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),

                    const SizedBox(height: 16),

                    // 2. SNOOZE (Conditional Logic)
                    if (canSnooze)
                      SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: OutlinedButton.icon(
                          onPressed: () => _showSnoozeOptions(context, widget.data, isPreview),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _snoozeColor,
                            side: BorderSide(color: _snoozeColor, width: 2),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          icon: const Icon(Icons.access_alarm, size: 28),
                          label: const Text(
                            "Snooze (Remind Later)",
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                        ),
                      )
                    else
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          children: [
                            Icon(Icons.timer_off_outlined, color: Colors.grey.shade500),
                            const SizedBox(height: 4),
                            Text(
                              "Snooze limit reached. Please take or skip.",
                              style: TextStyle(color: Colors.grey.shade600, fontSize: 13, fontStyle: FontStyle.italic),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),

                    const SizedBox(height: 24),

                    // 3. SKIP
                    TextButton(
                      onPressed: () => _handleAction('Skipped', reminderId, medicationName, isPreview),
                      style: TextButton.styleFrom(foregroundColor: Colors.grey.shade600),
                      child: const Text(
                        "Skip this dose",
                        style: TextStyle(fontSize: 16, decoration: TextDecoration.underline),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- LOGIC METHODS ---

  Future<void> _handleAction(String status, String reminderId, String medName, bool isPreview) async {
    // 4. PREVIEW CHECK: Don't save to DB if this is a preview
    if (isPreview) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Preview Mode: Marked as '$status' (No data saved)"),
          backgroundColor: Colors.blueGrey,
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    setState(() => _isProcessing = true);
    try {
      final log = AdherenceLog(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        reminderId: reminderId,
        reminderName: medName,
        scheduledTime: DateTime.now(),
        actualTime: DateTime.now(),
        status: status,
        createdAt: DateTime.now(),
      );
      await _repository.logAdherence(log);

      if (mounted) Navigator.pop(context);
    } catch (e) {
      print("Error: $e");
      setState(() => _isProcessing = false);
    }
  }

  Future<void> _showSnoozeOptions(BuildContext context, Map<String, dynamic> originalData, bool isPreview) async {
    await showModalBottomSheet(
      context: context,
      isDismissible: isPreview, // Lock bottom sheet if real mode
      enableDrag: isPreview,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text("Snooze for...", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                const SizedBox(height: 24),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [5, 10, 15, 30].map((min) {
                    return ActionChip(
                      label: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 4.0),
                        child: Text("$min min", style: const TextStyle(fontSize: 18)),
                      ),
                      backgroundColor: Colors.teal.shade50,
                      labelStyle: TextStyle(color: _primary, fontWeight: FontWeight.bold),
                      onPressed: () async {
                        Navigator.pop(ctx);
                        Navigator.pop(context);

                        if (isPreview) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text("Preview Mode: Snoozed for $min min")),
                          );
                          return;
                        }

                        // 5. UPDATE SNOOZE COUNT
                        final Map<String, dynamic> newData = Map.from(originalData);
                        newData['snoozeCount'] = (originalData['snoozeCount'] ?? 0) + 1;

                        await _notifier.scheduleReminder(
                          id: DateTime.now().millisecondsSinceEpoch % 100000,
                          title: "Snoozed: ${originalData['medication']}",
                          body: "Time to take your medication",
                          scheduledTime: DateTime.now().add(Duration(minutes: min)),
                          payload: newData, // Pass the incremented count!
                        );
                      },
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}