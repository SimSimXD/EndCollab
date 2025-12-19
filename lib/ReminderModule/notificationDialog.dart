import 'package:flutter/material.dart';
import 'notificationService.dart';
import 'reminderRepository.dart';
import 'reminderModel.dart';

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

  final Color _primary = const Color(0xFF2E96B2);
  final Color _secondary = const Color(0xFF3AA8C6);

  @override
  Widget build(BuildContext context) {
    // Extract data safely
    final String medicationName = widget.data['medication'] ?? 'Medication';
    final String dosage = widget.data['dosage'] ?? '';
    final String time = widget.data['time'] ?? 'Now';
    final String reminderId = widget.data['id']?.toString() ?? '';

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      elevation: 24,
      backgroundColor: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.2),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // --- 1. Enhanced Header ---
            Container(
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [_primary, _secondary],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.medication_rounded, color: Colors.white, size: 32),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Time for Medication",
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          time,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // --- 2. Medication Details ---
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Text(
                    medicationName,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey.shade800,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (dosage.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: _primary.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        dosage,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: _primary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // --- 3. Action Buttons (Functional) ---
            if (_isProcessing)
              const Padding(
                padding: EdgeInsets.only(bottom: 30),
                child: CircularProgressIndicator(),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                child: Column(
                  children: [
                    // TAKEN BUTTON (Primary)
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: ElevatedButton.icon(
                        onPressed: () => _handleAction('Taken', reminderId, medicationName),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _primary,
                          foregroundColor: Colors.white,
                          elevation: 4,
                          shadowColor: _primary.withOpacity(0.4),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        icon: const Icon(Icons.check_circle_outline_rounded, size: 22),
                        label: const Text(
                          "Taken",
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    Row(
                      children: [
                        // SNOOZE BUTTON
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _showSnoozeOptions(context, widget.data),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.orange.shade700,
                              side: BorderSide(color: Colors.orange.shade200),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            ),
                            icon: const Icon(Icons.snooze_rounded, size: 20),
                            label: const Text("Snooze"),
                          ),
                        ),
                        const SizedBox(width: 12),
                        // SKIP BUTTON
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _handleAction('Skipped', reminderId, medicationName),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.grey.shade600,
                              side: BorderSide(color: Colors.grey.shade300),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            ),
                            icon: const Icon(Icons.close_rounded, size: 20),
                            label: const Text("Skip"),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  // --- Logic Methods ---

  Future<void> _handleAction(String status, String reminderId, String medName) async {
    setState(() => _isProcessing = true);

    try {
      // 1. Log to History
      final log = AdherenceLog(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        reminderId: reminderId,
        reminderName: medName,
        scheduledTime: DateTime.now(), // Approximate
        actualTime: DateTime.now(),
        status: status,
        createdAt: DateTime.now(),
      );

      await _repository.logAdherence(log);

      // 2. Close Dialog
      if (mounted) Navigator.pop(context);

    } catch (e) {
      print("Error processing action: $e");
      setState(() => _isProcessing = false);
    }
  }

  Future<void> _showSnoozeOptions(BuildContext context, Map<String, dynamic> originalData) async {
    // Hide current dialog temporarily or push on top
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text("Snooze for...", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [5, 10, 15, 30].map((min) {
                  return ActionChip(
                    label: Text("$min m"),
                    backgroundColor: _primary.withOpacity(0.1),
                    labelStyle: TextStyle(color: _primary, fontWeight: FontWeight.bold),
                    onPressed: () async {
                      Navigator.pop(ctx); // Close sheet

                      // Reschedule Notification
                      await _notifier.scheduleReminder(
                        id: DateTime.now().millisecondsSinceEpoch % 100000,
                        title: "Snoozed: ${originalData['medication']}",
                        body: "Time to take your medication",
                        scheduledTime: DateTime.now().add(Duration(minutes: min)),
                        payload: originalData,
                      );

                      if (mounted) Navigator.pop(context); // Close main dialog
                    },
                  );
                }).toList(),
              )
            ],
          ),
        );
      },
    );
  }
}