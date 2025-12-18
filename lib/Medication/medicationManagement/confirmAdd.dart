import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import '../../services/firebase_service.dart';
import '../medicationHome.dart';
import '../medicationModel.dart';

class MedReviewPage extends StatefulWidget {
  final Medication medication;

  const MedReviewPage({super.key, required this.medication});

  @override
  State<MedReviewPage> createState() => _MedReviewPageState();
}

class _MedReviewPageState extends State<MedReviewPage> {
  bool _isSaving = false;
  
  final List<String> frequencyOptions = [
    'Once daily', 'Twice a day', '3 times a day', '4 times a day',
    'Every 4 hours', 'Every 6 hours', 'Every 8 hours', 'Every 12 hours',
    'Weekly', 'As needed',
  ];

  final List<String> mealTimingOptions = [
    'Before meal', 'After meal', 'With meal', 'On empty stomach', 'Before bedtime', 'Anytime',
  ];

  final List<String> unitOptions = [
    'tablet(s)', 'capsule(s)', 'ml', 'mg', 'drops', 'puff(s)', 'spray(s)',
    'g', 'tsp', 'tbsp', 'units', 'inhalation(s)', 'application(s)',
    'suppository', 'piece(s)', 'patch', 'sachet(s)',
  ];

  Future<void> _saveAndNavigate() async {
    setState(() => _isSaving = true);
    try {
      await FirebaseService.saveMedicationToFirebase(widget.medication);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Medication added successfully!"),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );

      // Wait a bit to show success message
      await Future.delayed(const Duration(seconds: 1));

      if (!mounted) return;
      
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => MedicationHomePage()),
        (route) => false,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error saving medication: $e"),
            backgroundColor: Colors.red,
          ),
        );
        setState(() => _isSaving = false);
      }
    }
  }

  // Helper method to get IconData
  IconData _getIconFromCodePoint(int? codePoint) {
    if (codePoint == null) return Icons.medication;
    try {
      return IconData(codePoint, fontFamily: 'MaterialIcons');
    } catch (e) {
      return Icons.medication;
    }
  }

  // Helper method to get Color
  Color _getColorFromValue(int? colorValue) {
    if (colorValue == null) return const Color(0xFF2E96B2);
    try {
      return Color(colorValue);
    } catch (e) {
      return const Color(0xFF2E96B2);
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeColor = const Color(0xFF2E96B2);

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          // Blue Header Background
          Container(
            height: 250,
            width: double.infinity,
            color: themeColor,
          ),
          SafeArea(
            child: Column(
              children: [
                  // Header Content
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(15),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.1),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: IconButton(
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(
                                Icons.arrow_back_ios_new,
                                color: Color(0xFF2E96B2),
                                size: 28,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              widget.medication.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.center,
                              overflow: TextOverflow.visible,
                            ),
                          ),
                          // Invisible container to balance the row
                          Opacity(
                            opacity: 0,
                            child: Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(15),
                              ),
                              child: IconButton(
                                onPressed: null,
                                icon: const Icon(
                                  Icons.arrow_back_ios_new,
                                  size: 28,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 15),
                      const Text(
                        "Confirm Details",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        "Please review the details below",
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.8),
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),

                // Main Content Card
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(30),
                        topRight: Radius.circular(30),
                      ),
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(left: 24, top: 24, right: 24, bottom: 120),
                      physics: const BouncingScrollPhysics(),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildMedicationHeader(themeColor),
                          const SizedBox(height: 30),
                          _buildSectionTitle("Schedule & Dosage", themeColor),
                          const SizedBox(height: 16),
                          _buildInfoRow(
                            Icons.access_time_rounded, 
                            "Frequency", 
                            widget.medication.frequency,
                            onTap: () => _showEditFrequencyDialog(),
                          ),
                          _buildInfoRow(
                            Icons.restaurant_rounded, 
                            "Timing", 
                            widget.medication.mealTiming,
                            onTap: () => _showEditTimingDialog(),
                          ),
                          _buildInfoRow(
                            Icons.medication_rounded, 
                            "Dosage", 
                            "${_formatDosageQuantity(widget.medication.dosageQuantity)} ${widget.medication.dosageUnit}",
                            onTap: () => _showEditDosageDialog(),
                          ),
                          _buildInfoRow(
                            Icons.calendar_today_rounded, 
                            "Duration", 
                            _formatDuration(widget.medication.duration),
                            onTap: () => _showEditDurationDialog(),
                          ),
                          
                          const SizedBox(height: 30),
                          _buildSectionTitle("Inventory", themeColor),
                          const SizedBox(height: 16),
                          _buildInfoRow(
                            Icons.inventory_2_rounded, 
                            "Current Stock", 
                            "${widget.medication.stock} ${widget.medication.dosageUnit}",
                            onTap: () => _showEditStockDialog(),
                          ),
                          _buildInfoRow(
                            Icons.notifications_active_rounded, 
                            "Refill Alert", 
                            "When below ${widget.medication.refillThreshold} ${widget.medication.dosageUnit}",
                            onTap: () => _showEditRefillDialog(),
                          ),
                          
                          const SizedBox(height: 30),
                          if (widget.medication.categories.isNotEmpty) ...[
                            _buildSectionTitle("Categories", themeColor),
                            const SizedBox(height: 12),
                            GestureDetector(
                              onTap: () => _showEditCategoriesDialog(),
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  ...widget.medication.categories.map((cat) => Chip(
                                    label: Text(cat),
                                    backgroundColor: themeColor.withOpacity(0.1),
                                    labelStyle: TextStyle(color: themeColor, fontWeight: FontWeight.bold),
                                  )).toList(),
                                  Container(
                                    padding: EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Colors.grey.withOpacity(0.1),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(Icons.add, size: 24, color: themeColor),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 30),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          
          // Bottom Action Bar
          if (!_isSaving)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 10,
                      offset: const Offset(0, -5),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _saveAndNavigate,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: themeColor,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text("Confirm & Add", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            
          // Loading Overlay
          if (_isSaving)
            Container(
              color: Colors.black.withOpacity(0.5),
              child: Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }



  Widget _buildMedicationHeader(Color color) {
    return Row(
      children: [
        Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            color: _getColorFromValue(widget.medication.color).withOpacity(0.1),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _getColorFromValue(widget.medication.color).withOpacity(0.3)),
          ),
          child: widget.medication.imagePath.isNotEmpty 
            ? ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Image.file(
                  File(widget.medication.imagePath),
                  fit: BoxFit.cover,
                  errorBuilder: (c, e, s) => Icon(_getIconFromCodePoint(widget.medication.icon), size: 40, color: _getColorFromValue(widget.medication.color)),
                ),
              )
            : Icon(_getIconFromCodePoint(widget.medication.icon), size: 40, color: _getColorFromValue(widget.medication.color)),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: InkWell(
            onTap: () => _showEditNameDialog(),
            borderRadius: BorderRadius.circular(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.medication.name,
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.black87),
                      ),
                    ),
                    Icon(Icons.edit_rounded, size: 24, color: Colors.grey[600]),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  widget.medication.dosageForm,
                  style: TextStyle(fontSize: 16, color: Colors.grey.shade600, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSectionTitle(String title, Color color) {
    return Row(
      children: [
        Container(width: 4, height: 24, color: color),
        const SizedBox(width: 12),
        Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Colors.black87)),
      ],
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value, {VoidCallback? onTap}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: Colors.grey.shade600, size: 22),
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TextStyle(fontSize: 14, color: Colors.grey.shade500, fontWeight: FontWeight.w500)),
                  Text(value, style: const TextStyle(fontSize: 18, color: Colors.black87, fontWeight: FontWeight.w600)),
                ],
              ),
              if (onTap != null) ...[
                const Spacer(),
                Icon(Icons.edit_rounded, size: 24, color: Colors.grey[600]),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showEditStockDialog() {
    final controller = TextEditingController(text: widget.medication.stock.toString());
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Edit Stock"),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(labelText: "Current Stock"),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel")),
          TextButton(
            onPressed: () {
              setState(() {
                widget.medication.stock = int.tryParse(controller.text) ?? widget.medication.stock;
              });
              Navigator.pop(context);
            },
            child: const Text("Update"),
          ),
        ],
      ),
    );
  }

  void _showEditRefillDialog() {
    final controller = TextEditingController(text: widget.medication.refillThreshold.toString());
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Edit Refill Threshold"),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(labelText: "Remind me when below"),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel")),
          TextButton(
            onPressed: () {
              setState(() {
                widget.medication.refillThreshold = int.tryParse(controller.text) ?? widget.medication.refillThreshold;
              });
              Navigator.pop(context);
            },
            child: const Text("Update"),
          ),
        ],
      ),
    );
  }

  void _showEditFrequencyDialog() {
    String currentFrequency = widget.medication.frequency;
    if (!frequencyOptions.contains(currentFrequency)) {
      currentFrequency = frequencyOptions.first;
    }

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text("Edit Frequency"),
          content: DropdownButtonFormField<String>(
            value: currentFrequency,
            items: frequencyOptions
                .map((f) => DropdownMenuItem(value: f, child: Text(f)))
                .toList(),
            onChanged: (val) {
              if (val != null) setDialogState(() => currentFrequency = val);
            },
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel")),
            TextButton(
              onPressed: () {
                setState(() => widget.medication.frequency = currentFrequency);
                Navigator.pop(context);
              },
              child: const Text("Save"),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditTimingDialog() {
    String currentTiming = widget.medication.mealTiming;
    if (!mealTimingOptions.contains(currentTiming)) {
      currentTiming = mealTimingOptions.first;
    }

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text("Edit Timing"),
          content: DropdownButtonFormField<String>(
            value: currentTiming,
            items: mealTimingOptions
                .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                .toList(),
            onChanged: (val) {
              if (val != null) setDialogState(() => currentTiming = val);
            },
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel")),
            TextButton(
              onPressed: () {
                setState(() => widget.medication.mealTiming = currentTiming);
                Navigator.pop(context);
              },
              child: const Text("Save"),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditDosageDialog() {
    final qtyController = TextEditingController(text: widget.medication.dosageQuantity.toString());
    String currentUnit = widget.medication.dosageUnit;
    if (!unitOptions.contains(currentUnit)) {
      currentUnit = unitOptions.first;
    }

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text("Edit Dosage"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: qtyController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: "Quantity"),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: currentUnit,
                items: unitOptions
                    .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setDialogState(() => currentUnit = val);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel")),
            TextButton(
              onPressed: () {
                setState(() {
                  widget.medication.dosageQuantity = double.tryParse(qtyController.text) ?? widget.medication.dosageQuantity;
                  widget.medication.dosageUnit = currentUnit;
                });
                Navigator.pop(context);
              },
              child: const Text("Save"),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditDurationDialog() {
    final Map<String, dynamic> duration = Map<String, dynamic>.from(widget.medication.duration);
    final valueController = TextEditingController(text: duration['value']?.toString() ?? '0');
    String type = duration['type'] ?? 'Ongoing';

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text("Edit Duration"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: type,
                items: ['Ongoing', 'days', 'weeks', 'months']
                    .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setDialogState(() => type = val);
                },
              ),
              if (type != 'Ongoing') ...[
                const SizedBox(height: 16),
                TextField(
                  controller: valueController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: "Value"),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel")),
            TextButton(
              onPressed: () {
                setState(() {
                  widget.medication.duration = {
                    'type': type,
                    'value': type == 'Ongoing' ? 0 : (int.tryParse(valueController.text) ?? 0),
                  };
                });
                Navigator.pop(context);
              },
              child: const Text("Save"),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditNameDialog() {
    final nameController = TextEditingController(text: widget.medication.name);
    final formController = TextEditingController(text: widget.medication.dosageForm);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Edit Medication Name"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameController, decoration: const InputDecoration(labelText: "Name")),
            TextField(controller: formController, decoration: const InputDecoration(labelText: "Form (e.g. Tablet)")),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel")),
          TextButton(
            onPressed: () {
              setState(() {
                widget.medication.name = nameController.text;
                widget.medication.dosageForm = formController.text;
              });
              Navigator.pop(context);
            },
            child: const Text("Save"),
          ),
        ],
      ),
    );
  }

  void _showEditCategoriesDialog() {
    final catController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text("Edit Categories"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 8,
                children: widget.medication.categories.map((cat) => Chip(
                  label: Text(cat),
                  onDeleted: () {
                    setState(() => widget.medication.categories.remove(cat));
                    setDialogState(() {});
                  },
                )).toList(),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: catController,
                decoration: InputDecoration(
                  labelText: "Add Category",
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.add),
                    onPressed: () {
                      if (catController.text.isNotEmpty) {
                        setState(() => widget.medication.categories.add(catController.text));
                        catController.clear();
                        setDialogState(() {});
                      }
                    },
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text("Done")),
          ],
        ),
      ),
    );
  }

  String _formatDosageQuantity(double quantity) {
    return quantity % 1 == 0 ? quantity.toInt().toString() : quantity.toString();
  }

  String _formatDuration(dynamic duration) {
    if (duration is Map) {
      if (duration['type'] == 'Ongoing') return 'Ongoing treatment';
      return "${duration['value']} ${duration['type']}";
    }
    return "Ongoing"; // Fallback
  }
}
