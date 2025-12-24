import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'reminderRepository.dart';
import 'reminderModel.dart';
import 'notificationService.dart';
import 'safetyNet.dart';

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

    // --- DETERMINE BRANDING ---
    IconData headerIcon;
    List<Color> gradientColors;
    String titleText;
    String bodyText;

    // 1. Check for User-Customized Design (Passed via Payload from Repository)
    Color? customColor;
    if (data['color'] != null) {
      customColor = Color(data['color']);
    }

    IconData? customIcon;
    if (data['icon'] != null) {
      customIcon = IconData(data['icon'], fontFamily: 'MaterialIcons');
    }

    // --- LOGIC TREE ---

    // A. Confirmation States (Highest Priority - Overrides custom logos for clarity)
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
    // B. Hydration
    else if (isHydration) {
      gradientColors = [Colors.blue, Colors.lightBlueAccent];
      headerIcon = Icons.water_drop_rounded;
      titleText = data['medication'] ?? "Hydration Check";
      bodyText = data['dosage'] ?? "Stay hydrated!";
    }
    // C. Medication (Default or Custom)
    else {
      if (customColor != null) {
        // Use the user's selected color with a gradient effect
        gradientColors = [
          customColor,
          customColor.withOpacity(0.7) // Lighter shade for gradient
        ];
      } else {
        // Fallback to App Theme Teal
        gradientColors = [_defaultTeal, const Color(0xFF3AA8C6)];
      }

      // Use user's selected icon or fallback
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
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.15),
                blurRadius: 20,
                offset: const Offset(0, 10),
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
                  // --- BRANDED LOGO ---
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

                  Text(
                    titleText,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.black87, height: 1.2),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    bodyText,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, color: Colors.grey[600], height: 1.4),
                  ),

                  if (!_isConfirmingSkip && !_isConfirmingTaken && !isHydration)
                    Padding(
                      padding: const EdgeInsets.only(top: 8.0),
                      child: Text(
                        data['time'] ?? 'Now',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.grey[400]),
                      ),
                    ),

                  const SizedBox(height: 32),

                  if (_isProcessing)
                    const CircularProgressIndicator()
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

  // --- THE "SQUIRCLE" LOGO GENERATOR ---
  // This shape matches the style of your Add Medication buttons and Hydration Badge
  Widget _buildBrandedLogo(IconData icon, List<Color> colors) {
    return Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        // Radius 24 creates the smooth "Squircle" look
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          colors: colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: colors.first.withOpacity(0.3),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Center(
        child: Icon(icon, size: 32, color: Colors.white),
      ),
    );
  }

  // --- ACTIONS ---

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
      final log = AdherenceLog(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        reminderId: widget.data['id'] ?? 'unknown',
        reminderName: widget.data['medication'] ?? 'Unknown Med',
        scheduledTime: DateTime.now(),
        actualTime: DateTime.now(),
        status: status,
        createdAt: DateTime.now(),
      );

      await _repository.logAdherence(log);

      if (status == 'Taken' && widget.data['id'] != null) {
        await _safetyNet.acknowledgeNotification(widget.data['id']);
        await _repository.decreaseMedicationStock(widget.data['id']);
      }

      if (mounted) Navigator.pop(context);
    } catch (e) {
      print("Error: $e");
      setState(() => _isProcessing = false);
    }
  }

  void _showSnoozeOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40, height: 4,
                  margin: const EdgeInsets.only(bottom: 24),
                  decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
                ),
                const Text("Snooze for...", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 24),
                _snoozeTile(ctx, 5),
                _snoozeTile(ctx, 10),
                _snoozeTile(ctx, 30),
                _snoozeTile(ctx, 60),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text("Cancel", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.grey)),
                  ),
                ),
              ],
            ),
          ),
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
              Text("$minutes minutes", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const Spacer(),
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
    await _notifier.scheduleReminder(
      id: DateTime.now().millisecondsSinceEpoch % 100000,
      title: "Snoozed: ${widget.data['medication']}",
      body: "Time to take your medication.",
      scheduledTime: scheduledTime,
      payload: widget.data,
    );
    if (mounted) Navigator.pop(context);
  }
}