import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/app_localizations.dart';
import '../medicationModel.dart';
import 'addDescription.dart';
import 'confirmAdd.dart';

class MedDosagePage extends StatefulWidget {
  final Medication medication;
  final String? targetUserId;

  const MedDosagePage({super.key, required this.medication, this.targetUserId});

  @override
  State<MedDosagePage> createState() => _MedDosagePageState();
}

class _MedDosagePageState extends State<MedDosagePage> {
  final TextEditingController quantityCtrl = TextEditingController();
  bool _highDosageConfirmed = false;
  final TextEditingController descriptionCtrl = TextEditingController();

  final List<String> frequencies = [
    'Once daily',
    'Twice a day',
    '3 times a day',
    '4 times a day',
    'Every 4 hours',
    'Every 6 hours',
    'Every 8 hours',
    'Every 12 hours',
    'Weekly',
    'As needed',
  ];

  final Map<String, String> formToDefaultUnit = {
    'Tablet': 'tablet(s)',
    'Pill': 'tablet(s)',
    'Capsule': 'capsule(s)',
    'Liquid': 'ml',
    'Solution (fluid)': 'ml',
    'Syrup': 'ml',
    'Injection': 'ml',
    'Drops': 'drops',
    'Inhaler': 'puff(s)',
    'Spray': 'spray(s)',
    'Cream': 'application(s)',
    'Ointment': 'application(s)',
    'Powder': 'mg',
    'Patch': 'patch',
  };

  final Map<String, String> formToMealTiming = {
    'Tablet': 'After meal',
    'Pill': 'After meal',
    'Capsule': 'After meal',
    'Liquid': 'After meal',
    'Solution (fluid)': 'After meal',
    'Syrup': 'After meal',
    'Injection': 'Anytime',
    'Drops': 'Anytime',
    'Inhaler': 'Anytime',
    'Spray': 'Anytime',
    'Cream': 'Anytime',
    'Ointment': 'Anytime',
    'Powder': 'With meal',
    'Patch': 'Anytime',
  };

  final List<String> units = [
    'tablet(s)',
    'capsule(s)',
    'ml',
    'mg',
    'drops',
    'puff(s)',
    'spray(s)',
    'g',
    'tsp',
    'tbsp',
    'units',
    'inhalation(s)',
    'application(s)',
    'suppository',
    'piece(s)',
    'patch',
    'sachet(s)',
  ];

  final List<String> mealTimings = [
    'Before meal',
    'After meal',
    'With meal',
    'On empty stomach',
    'Before bedtime',
    'Anytime',
  ];

  // Duration options (now will auto-calculate end date)
  final List<String> durationOptions = [
    '3 days',
    '5 days',
    '1 week',
    '2 weeks',
    '3 weeks',
    '4 weeks (1 month)',
    '2 months',
    '3 months',
    '6 months',
    'Ongoing',
    'As prescribed',
    'Custom dates', // New option for custom start/end dates
  ];

  late String selectedFrequency;
  late String selectedUnit;
  late String selectedMealTiming;
  late String selectedDuration;
  bool isAutoMealTiming = false;

  // New variables for date selection
  DateTime? selectedStartDate;
  DateTime? selectedEndDate;
  bool showCustomDateFields = false;

  @override
  void initState() {
    super.initState();

    final form = widget.medication.dosageForm;
    selectedUnit = formToDefaultUnit[form] ?? 'mg';
    selectedMealTiming = _getAutoMealTiming();
    selectedFrequency = _normalizeFrequency(widget.medication.frequency.isNotEmpty
        ? widget.medication.frequency
        : frequencies.first);

    // Initialize duration - check if we have existing duration data
    if (widget.medication.duration != null && widget.medication.duration!.isNotEmpty) {
      _initializeDurationFromExisting();
    } else {
      selectedDuration = durationOptions[2]; // Default to "1 week"
      selectedStartDate = DateTime.now(); // Default start date to today
    }

    if (widget.medication.dosageQuantity > 0) {
      // Set initial value based on form type
      if (_shouldUseIntegerInput()) {
        quantityCtrl.text = widget.medication.dosageQuantity.toInt().toString();
      } else {
        quantityCtrl.text = widget.medication.dosageQuantity.toString();
      }
    }

    // Initialize dates based on selected duration
    _updateDatesBasedOnDuration();
  }

  void _initializeDurationFromExisting() {
    final duration = widget.medication.duration!;
    final String type = duration['type']?.toString() ?? '';
    final dynamic value = duration['value'];

    // Check if we have start date
    if (duration['startDate'] != null) {
      if (duration['startDate'] is Timestamp) {
        selectedStartDate = (duration['startDate'] as Timestamp).toDate();
      } else if (duration['startDate'] is DateTime) {
        selectedStartDate = duration['startDate'] as DateTime;
      } else if (duration['startDate'] is String) {
        selectedStartDate = DateTime.parse(duration['startDate'].toString());
      }
    } else {
      selectedStartDate = DateTime.now();
    }

    // Check if we have end date
    if (duration['endDate'] != null) {
      if (duration['endDate'] is Timestamp) {
        selectedEndDate = (duration['endDate'] as Timestamp).toDate();
      } else if (duration['endDate'] is DateTime) {
        selectedEndDate = duration['endDate'] as DateTime;
      } else if (duration['endDate'] is String) {
        selectedEndDate = DateTime.parse(duration['endDate'].toString());
      }
    }

    // Convert existing duration to dropdown value
    if (type == 'ongoing') {
      selectedDuration = 'Ongoing';
    } else if (type == 'as prescribed') {
      selectedDuration = 'As prescribed';
    } else if (value != null && type.isNotEmpty) {
      final int? intValue = value is int ? value : int.tryParse(value.toString());
      if (intValue != null) {
        switch (type) {
          case 'days':
            selectedDuration = '$intValue days';
            break;
          case 'weeks':
            selectedDuration = '$intValue week${intValue > 1 ? "s" : ""}';
            break;
          case 'months':
            selectedDuration = '$intValue month${intValue > 1 ? "s" : ""}';
            break;
          default:
            selectedDuration = durationOptions[2];
        }
      }
    }

    // If we have both dates, show custom fields
    if (selectedStartDate != null && selectedEndDate != null) {
      showCustomDateFields = true;
      selectedDuration = 'Custom dates';
    }
  }

  String _normalizeFrequency(String frequency) {
    final lowerFreq = frequency.toLowerCase();

    if (lowerFreq.contains('twice') ||
        lowerFreq.contains('2 times') ||
        lowerFreq == 'twice daily') {
      return 'Twice a day';
    } else if (lowerFreq.contains('three') ||
        lowerFreq.contains('3 times') ||
        lowerFreq == 'three times daily') {
      return '3 times a day';
    } else if (lowerFreq.contains('four') ||
        lowerFreq.contains('4 times') ||
        lowerFreq == 'four times daily') {
      return '4 times a day';
    } else if (lowerFreq.contains('once') || lowerFreq == 'once daily') {
      return 'Once daily';
    } else if (lowerFreq.contains('weekly')) {
      return 'Weekly';
    } else if (lowerFreq.contains('as needed') || lowerFreq.contains('prn')) {
      return 'As needed';
    } else if (lowerFreq.contains('every 4')) {
      return 'Every 4 hours';
    } else if (lowerFreq.contains('every 6')) {
      return 'Every 6 hours';
    } else if (lowerFreq.contains('every 8')) {
      return 'Every 8 hours';
    } else if (lowerFreq.contains('every 12')) {
      return 'Every 12 hours';
    }

    for (var freq in frequencies) {
      if (frequency.toLowerCase() == freq.toLowerCase()) {
        return freq;
      }
    }

    return frequencies.first;
  }

  String _getAutoMealTiming() {
    final form = widget.medication.dosageForm;

    if (widget.medication.requiresMeal != null) {
      isAutoMealTiming = true;
      if (widget.medication.requiresMeal == true) {
        return 'After meal';
      } else {
        return 'Anytime';
      }
    }

    if (widget.medication.databaseEntry != null) {
      final requiresMealFromEntry = widget.medication.databaseEntry!['requiresMeal'];
      if (requiresMealFromEntry == true) {
        isAutoMealTiming = true;
        return 'After meal';
      } else if (requiresMealFromEntry == false) {
        isAutoMealTiming = true;
        return 'Anytime';
      }
    }

    final medSpecificTiming = _getMedicationSpecificTiming();
    if (medSpecificTiming.isNotEmpty) {
      isAutoMealTiming = true;
      return medSpecificTiming;
    }

    isAutoMealTiming = true;
    return formToMealTiming[form] ?? 'After meal';
  }

  String _getMedicationSpecificTiming() {
    final medName = widget.medication.name.toLowerCase();
    final genericName = widget.medication.genericName?.toLowerCase() ?? '';
    final searchText = '$medName $genericName';

    final withFoodMeds = [
      'metformin', 'ibuprofen', 'aspirin', 'naproxen', 'diclofenac',
      'prednisone', 'doxycycline', 'tetracycline', 'levothyroxine',
      'iron', 'calcium', 'vitamin d', 'omeprazole', 'pantoprazole',
      'esomeprazole', 'atorvastatin', 'simvastatin', 'lovastatin',
      'celecoxib', 'meloxicam', 'piroxicam'
    ];

    final emptyStomachMeds = [
      'thyroxine', 'alendronate', 'risedronate', 'ibandronate',
      'ciprofloxacin', 'levofloxacin', 'moxifloxacin',
      'ampicillin', 'penicillin v', 'rifampin', 'isoniazid'
    ];

    final beforeBedMeds = [
      'simvastatin', 'pravastatin', 'lovastatin',
      'trazodone', 'doxepin', 'amitriptyline',
      'quetiapine', 'olanzapine', 'zolpidem'
    ];

    if (emptyStomachMeds.any((med) => searchText.contains(med))) {
      return 'On empty stomach';
    } else if (withFoodMeds.any((med) => searchText.contains(med))) {
      return 'With meal';
    } else if (beforeBedMeds.any((med) => searchText.contains(med))) {
      return 'Before bedtime';
    }

    return '';
  }

  void _updateDatesBasedOnDuration() {
    if (selectedDuration == 'Custom dates' || showCustomDateFields) {
      return; // Don't auto-calculate for custom dates
    }

    // Default start date to today if not set
    if (selectedStartDate == null) {
      selectedStartDate = DateTime.now();
    }

    final startDate = selectedStartDate!;

    if (selectedDuration == 'Ongoing' || selectedDuration == 'As prescribed') {
      selectedEndDate = null;
    } else {
      // Parse duration from string
      final parts = selectedDuration.split(' ');
      if (parts.length >= 2) {
        final int? value = int.tryParse(parts[0]);
        final String unit = parts[1].toLowerCase();

        if (value != null) {
          switch (unit) {
            case 'days':
              selectedEndDate = startDate.add(Duration(days: value));
              break;
            case 'week':
            case 'weeks':
              selectedEndDate = startDate.add(Duration(days: value * 7));
              break;
            case 'month':
            case 'months':
              selectedEndDate = DateTime(startDate.year, startDate.month + value, startDate.day);
              break;
            default:
              selectedEndDate = null;
          }
        }
      }
    }
  }

  void saveToMedication() {
    // Parse the quantity based on form type
    if (_shouldUseIntegerInput()) {
      widget.medication.dosageQuantity = (int.tryParse(quantityCtrl.text) ?? 0).toDouble();
    } else {
      widget.medication.dosageQuantity = double.tryParse(quantityCtrl.text) ?? 0.0;
    }

    widget.medication.dosageUnit = selectedUnit;
    widget.medication.frequency = selectedFrequency;
    widget.medication.mealTiming = selectedMealTiming;

    // Store duration as a more detailed map
    if (showCustomDateFields) {
      // Save custom dates
      widget.medication.duration = {
        'startDate': selectedStartDate,
        'endDate': selectedEndDate,
        'type': 'custom',
        'value': null,
      };
    } else if (selectedDuration == 'Ongoing') {
      widget.medication.duration = {
        'startDate': selectedStartDate,
        'endDate': null,
        'type': 'ongoing',
        'value': null,
      };
    } else if (selectedDuration == 'As prescribed') {
      widget.medication.duration = {
        'startDate': selectedStartDate,
        'endDate': null,
        'type': 'as prescribed',
        'value': null,
      };
    } else {
      // Parse standard duration
      final parts = selectedDuration.split(' ');
      if (parts.length >= 2) {
        final int? value = int.tryParse(parts[0]);
        String unit = parts[1].toLowerCase();

        // Normalize unit
        if (unit == 'week' || unit == 'weeks') unit = 'weeks';
        if (unit == 'month' || unit == 'months') unit = 'months';
        if (unit == 'day' || unit == 'days') unit = 'days';

        // Remove " (1 month)" from "4 weeks (1 month)"
        if (selectedDuration.contains('(')) {
          unit = 'weeks'; // Always weeks for this case
        }

        widget.medication.duration = {
          'startDate': selectedStartDate,
          'endDate': selectedEndDate,
          'type': unit,
          'value': value ?? 1,
        };
      }
    }
  }

  String? _getMealTimingRecommendation() {
    if (!isAutoMealTiming) return null;

    if (widget.medication.requiresMeal == true) {
      return AppLocalizations.of(context)!.translate('recommend_with_food');
    } else if (widget.medication.requiresMeal == false) {
      return AppLocalizations.of(context)!.translate('recommend_anytime');
    }

    if (widget.medication.databaseEntry != null) {
      final requiresMeal = widget.medication.databaseEntry!['requiresMeal'];
      if (requiresMeal == true) {
        return AppLocalizations.of(context)!.translate('recommend_with_food');
      } else if (requiresMeal == false) {
        return AppLocalizations.of(context)!.translate('recommend_anytime');
      }
    }

    final medSpecificTiming = _getMedicationSpecificTiming();
    if (medSpecificTiming.isNotEmpty) {
      switch (medSpecificTiming) {
        case 'On empty stomach':
          return AppLocalizations.of(context)!.translate('common_empty_stomach');
        case 'With meal':
          return AppLocalizations.of(context)!.translate('common_with_food');
        case 'Before bedtime':
          return AppLocalizations.of(context)!.translate('common_before_bed');
      }
    }

    final form = widget.medication.dosageForm;
    final formTiming = formToMealTiming[form];
    if (formTiming != null) {
      return "${AppLocalizations.of(context)!.translate('form_suggestion_prefix')}: $formTiming";
    }

    return null;
  }

  Future<void> _selectDate(BuildContext context, bool isStartDate) async {
    final initialDate = isStartDate
        ? selectedStartDate ?? DateTime.now()
        : selectedEndDate ?? (selectedStartDate ?? DateTime.now());

    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF2E96B2),
              onPrimary: Colors.white,
              onSurface: Colors.black,
            ),
            textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(
                textStyle: const TextStyle(
                  fontSize: 22, // Larger "OK" and "CANCEL"
                  fontWeight: FontWeight.bold,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 12),
                backgroundColor: Colors.grey.shade200,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                foregroundColor: const Color(0xFF2E96B2), // Text color
              ),
            ),
            datePickerTheme: const DatePickerThemeData(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(20)),
              ),
              // We style buttons individually below, but this theme helps overall shape
              headerHelpStyle: TextStyle(fontSize: 24, fontWeight: FontWeight.bold), // "Select date" larger
              cancelButtonStyle: ButtonStyle(
                foregroundColor: MaterialStatePropertyAll(Colors.red),
                textStyle: MaterialStatePropertyAll(
                   TextStyle(fontSize: 20, fontWeight: FontWeight.bold)
                )
              ),
              confirmButtonStyle: ButtonStyle(
                backgroundColor: MaterialStatePropertyAll(Color(0xFF2E96B2)),
                foregroundColor: MaterialStatePropertyAll(Colors.white),
                 textStyle: MaterialStatePropertyAll(
                   TextStyle(fontSize: 20, fontWeight: FontWeight.bold)
                ),
                padding: MaterialStatePropertyAll(EdgeInsets.symmetric(horizontal: 20, vertical: 10)),
                shape: MaterialStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10))))
              )
            ),
            textTheme: const TextTheme(
              labelSmall: TextStyle(fontSize: 24, fontWeight: FontWeight.bold), // "Select date" larger
              headlineMedium: TextStyle(fontSize: 26, fontWeight: FontWeight.bold), // Selected date header
              headlineSmall: TextStyle(fontSize: 22), 
              bodyLarge: TextStyle(fontSize: 20), // Calendar days
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        if (isStartDate) {
          selectedStartDate = picked;
          // If we have an end date that's before the new start date, clear it
          if (selectedEndDate != null && selectedEndDate!.isBefore(picked)) {
            selectedEndDate = null;
          }
        } else {
          selectedEndDate = picked;
          // Ensure end date is not before start date
          if (selectedStartDate != null && picked.isBefore(selectedStartDate!)) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(AppLocalizations.of(context)!.translate('end_date_error')),
                backgroundColor: Colors.red,
              ),
            );
            selectedEndDate = selectedStartDate!.add(Duration(days: 1));
          }
        }

        // Update duration display
        if (selectedStartDate != null && selectedEndDate != null) {
          final difference = selectedEndDate!.difference(selectedStartDate!);
          if (difference.inDays < 7) {
            selectedDuration = '${difference.inDays} days';
          } else if (difference.inDays < 30) {
            final weeks = (difference.inDays / 7).round();
            selectedDuration = '$weeks week${weeks > 1 ? "s" : ""}';
          } else {
            final months = (difference.inDays / 30).round();
            selectedDuration = '$months month${months > 1 ? "s" : ""}';
          }
        }
      });
    }
  }

  String _formatDate(DateTime? date) {
    if (date == null) return 'Not set';
    return '${date.day}/${date.month}/${date.year}';
  }

  // Check if we should use integer input based on form type and selected unit
  bool _shouldUseIntegerInput() {
    final unit = selectedUnit.toLowerCase();
    if (unit.contains('application') ||
        unit.contains('tablet') ||
        unit.contains('capsule') ||
        unit.contains('pill') ||
        unit.contains('patch') ||
        unit.contains('suppository') ||
        unit.contains('piece')) {
      return true;
    }

    final form = widget.medication.dosageForm.toLowerCase();
    return form.contains('tablet') ||
        form.contains('pill') ||
        form.contains('capsule') ||
        form.contains('patch') ||
        form.contains('suppository') ||
        form.contains('piece');
  }

  @override
  Widget build(BuildContext context) {
    final mealTimingRecommendation = _getMealTimingRecommendation();
    final useIntegerInput = _shouldUseIntegerInput();

    return Scaffold(
      backgroundColor: const Color(0xFF2E96B2),
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 20,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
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
                  Text(
                    AppLocalizations.of(context)!.translate('dosage_details'),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    AppLocalizations.of(context)!.translate('dosage_details_subtitle'),
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.8),
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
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
                    child: Column(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 30,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Form display
                                Text(
                                  AppLocalizations.of(context)!.translate('medication_form'),
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.black87,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: Color(0xFF2E96B2).withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Color(0xFF2E96B2).withOpacity(0.3)),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        _getFormIcon(widget.medication.dosageForm),
                                        color: Color(0xFF2E96B2),
                                        size: 20,
                                      ),
                                      SizedBox(width: 12),
                                      Text(
                                        widget.medication.dosageForm,
                                        style: TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w500,
                                          color: Color(0xFF2E96B2),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 20),

                                // Dosage
                                _buildSectionTitle(AppLocalizations.of(context)!.translate('dosage')),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      flex: 2,
                                      child: _buildTextField(
                                        controller: quantityCtrl,
                                        hint: useIntegerInput ? AppLocalizations.of(context)!.translate('dosage_hint_int') : AppLocalizations.of(context)!.translate('dosage_hint_dec'),
                                        keyboardType: useIntegerInput ? TextInputType.number : TextInputType.numberWithOptions(decimal: true),
                                        isIntegerInput: useIntegerInput,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      flex: 3,
                                      child: _buildDropdown(
                                        value: selectedUnit,
                                        items: _getFilteredUnits(),
                                        onChanged: (value) => setState(
                                              () => selectedUnit = value!,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 25),

                                // Frequency
                                _buildSectionTitle(AppLocalizations.of(context)!.translate('frequency')),
                                const SizedBox(height: 10),
                                _buildDropdown(
                                  value: selectedFrequency,
                                  items: frequencies,
                                  onChanged: (value) => setState(
                                        () => selectedFrequency = value!,
                                  ),
                                ),
                                const SizedBox(height: 25),

                                // Meal Timing
                                _buildSectionTitle(AppLocalizations.of(context)!.translate('when_to_take')),
                                if (mealTimingRecommendation != null)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Text(
                                      mealTimingRecommendation,
                                      style: TextStyle(
                                        fontSize: 16,
                                        color: Color(0xFF2E96B2),
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                  ),
                                const SizedBox(height: 10),
                                _buildDropdown(
                                  value: selectedMealTiming,
                                  items: mealTimings,
                                  onChanged: (value) {
                                    setState(() {
                                      selectedMealTiming = value!;
                                      isAutoMealTiming = false;
                                    });
                                  },
                                ),
                                const SizedBox(height: 25),

                                // Duration with date selection
                                _buildSectionTitle(AppLocalizations.of(context)!.translate('duration_label')),
                                const SizedBox(height: 10),

                                // Duration dropdown
                                _buildDropdown(
                                  value: selectedDuration,
                                  items: durationOptions,
                                  onChanged: (value) {
                                    setState(() {
                                      selectedDuration = value!;
                                      showCustomDateFields = (value == 'Custom dates');
                                      _updateDatesBasedOnDuration();
                                    });
                                  },
                                ),

                                // Start Date selection (always visible)
                                const SizedBox(height: 16),
                                _buildSectionTitle(AppLocalizations.of(context)!.translate('start_date_label')),
                                const SizedBox(height: 8),
                                _buildDatePicker(
                                  context: context,
                                  date: selectedStartDate,
                                  label: AppLocalizations.of(context)!.translate('select_start_date'),
                                  onTap: () => _selectDate(context, true),
                                ),

                                // Custom dates section (only for custom dates)
                                if (showCustomDateFields) ...[
                                  const SizedBox(height: 16),
                                  _buildSectionTitle(AppLocalizations.of(context)!.translate('end_date_label')),
                                  const SizedBox(height: 8),
                                  _buildDatePicker(
                                    context: context,
                                    date: selectedEndDate,
                                    label: AppLocalizations.of(context)!.translate('select_end_date'),
                                    onTap: () => _selectDate(context, false),
                                  ),
                                ] else if (selectedEndDate != null) ...[
                                  const SizedBox(height: 16),
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Color(0xFF2E96B2).withOpacity(0.1),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: Color(0xFF2E96B2).withOpacity(0.3)),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.calendar_today,
                                          color: Color(0xFF2E96B2),
                                          size: 18,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                AppLocalizations.of(context)!.translate('calculated_end_date'),
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  color: Colors.grey[600],
                                                ),
                                              ),
                                              Text(
                                                _formatDate(selectedEndDate),
                                                style: TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w600,
                                                  color: Color(0xFF2E96B2),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],

                                // Show date range summary
                                if (selectedStartDate != null && (selectedEndDate != null || selectedDuration == 'Ongoing' || selectedDuration == 'As prescribed')) ...[
                                  const SizedBox(height: 16),
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Color(0xFFF59E0B).withOpacity(0.1),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.info_outline,
                                          color: Color(0xFFF59E0B),
                                          size: 18,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            selectedEndDate == null
                                                ? AppLocalizations.of(context)!.translate('starting_from_no_end').replaceFirst('{startDate}', _formatDate(selectedStartDate))
                                                : "${selectedDuration != 'Custom dates' ? AppLocalizations.of(context)!.translate('duration_summary').replaceFirst('{duration}', _getLocalizedLabel(selectedDuration)) : AppLocalizations.of(context)!.translate('custom_duration')}\n${_formatDate(selectedStartDate)} - ${_formatDate(selectedEndDate)}",
                                            style: TextStyle(
                                              fontSize: 14,
                                              color: Colors.grey[700],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],

                                const SizedBox(height: 30),
                              ],
                            ),
                          ),
                        ),
                        SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: SizedBox(
                              width: double.infinity,
                              child: ElevatedButton(
                                onPressed: () {
                                  if (quantityCtrl.text.isEmpty) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(AppLocalizations.of(context)!.translate('error_enter_dosage_quantity')),
                                        backgroundColor: Colors.red,
                                      ),
                                    );
                                    return;
                                  }

                                  // Validate integer input for tablet/capsule forms
                                  if (useIntegerInput) {
                                    final value = int.tryParse(quantityCtrl.text);
                                    if (value == null || value <= 0) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(AppLocalizations.of(context)!.translate('error_valid_whole_number').replaceAll('{form}', widget.medication.dosageForm ?? '')),
                                          backgroundColor: Colors.red,
                                        ),
                                      );
                                      return;
                                    }

                                    // Logical validation based on unit
                                    double maxLimit = 10.0;
                                    String unit = selectedUnit.toLowerCase();
                                    
                                    if (unit.contains('tablet') || unit.contains('capsule') || 
                                        unit.contains('pill') || unit.contains('patch') || 
                                        unit.contains('suppository') || unit.contains('sachet') ||
                                        unit.contains('application')) {
                                      maxLimit = 5.0;
                                    } else if (unit == 'mg' || unit == 'units' || unit == 'iu') {
                                      maxLimit = 2000.0; // mg can be high (e.g. 1000mg)
                                    } else if (unit == 'ml') {
                                      maxLimit = 100.0; // Liquid volume
                                    } else if (unit == 'g') {
                                      maxLimit = 50.0; // Grams (powders/creams)
                                    } else if (unit.contains('drop')) {
                                      maxLimit = 30.0;
                                    } else if (unit.contains('puff') || unit.contains('spray') || unit.contains('inhalation')) {
                                      maxLimit = 10.0;
                                    } else if (unit == 'tsp') {
                                      maxLimit = 10.0;
                                    } else if (unit == 'tbsp') {
                                      maxLimit = 5.0;
                                    }

                                    if (value > maxLimit && !_highDosageConfirmed) {
                                      // Show warning about high dosage
                                      _showHighDosageWarning(value, unit);
                                      return;
                                    }
                                  } else {
                                    // Validate decimal input for other forms
                                    final value = double.tryParse(quantityCtrl.text);
                                    if (value == null || value <= 0) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(AppLocalizations.of(context)!.translate('error_valid_positive_number')),
                                          backgroundColor: Colors.red,
                                        ),
                                      );
                                      return;
                                    }

                                    // Logical validation based on unit
                                    double maxLimit = 10.0;
                                    String unit = selectedUnit.toLowerCase();
                                    
                                    if (unit.contains('tablet') || unit.contains('capsule')) {
                                      maxLimit = 5.0;
                                    } else if (unit == 'mg' || unit == 'units' || unit == 'iu') {
                                      maxLimit = 2000.0;
                                    } else if (unit == 'ml') {
                                      maxLimit = 100.0;
                                    } else if (unit == 'g') {
                                      maxLimit = 50.0;
                                    } else if (unit.contains('drop')) {
                                      maxLimit = 30.0;
                                    } else if (unit.contains('puff') || unit.contains('spray') || unit.contains('inhalation')) {
                                      maxLimit = 10.0;
                                    }

                                    if (value > maxLimit && !_highDosageConfirmed) {
                                      // Show warning about high dosage
                                      _showHighDosageWarning(value, unit);
                                      return;
                                    }
                                  }

                                  if (selectedStartDate == null) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(AppLocalizations.of(context)!.translate('error_select_start_date')),
                                        backgroundColor: Colors.red,
                                      ),
                                    );
                                    return;
                                  }

                                  if (showCustomDateFields && selectedEndDate != null && selectedEndDate!.isBefore(selectedStartDate!)) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(AppLocalizations.of(context)!.translate('error_end_date_before_start')),
                                          backgroundColor: Colors.red,
                                        ),
                                      );
                                    return;
                                  }

                                  if (showCustomDateFields && selectedEndDate == null) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Please select an end date for custom duration'),
                                        backgroundColor: Colors.red,
                                      ),
                                    );
                                    return;
                                  }

                                  saveToMedication();
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => MedDescriptionPage(
                                        medication: widget.medication,
                                        targetUserId: widget.targetUserId,
                                      ),
                                    ),
                                  );
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF2E96B2),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                child: Text(
                                  AppLocalizations.of(context)!.translate('next'),
                                  style: const TextStyle(
                                    fontSize: 18,
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

  );
  }

  void _showHighDosageWarning(num value, String unit) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.warning_amber_rounded,
                color: Colors.orange,
                size: 40,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              AppLocalizations.of(context)!.translate('high_dosage_warning'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                height: 1.2,
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                AppLocalizations.of(context)!.translate('error_unusually_high_dosage')
                    .replaceAll('{value}', value.toString())
                    .replaceAll('{unit}', unit),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey[700],
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        actionsAlignment: MainAxisAlignment.spaceEvenly,
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        actions: [
          ElevatedButton(
            onPressed: () {
              setState(() {
                _highDosageConfirmed = true;
              });
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.grey,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              elevation: 0,
            ),
            child: Text(
              AppLocalizations.of(context)!.translate('confirm'),
              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2E96B2),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              elevation: 0,
            ),
            child: Text(
              AppLocalizations.of(context)!.translate('edit'),
              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: Colors.black87,
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    TextInputType? keyboardType,
    bool isIntegerInput = false,
  }) {
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      alignment: Alignment.centerLeft,
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        style: const TextStyle(fontSize: 18),
        decoration: InputDecoration(
          hintText: hint,
          border: InputBorder.none,
          // Remove vertical padding or keep it small since we use Center/Alignment
          contentPadding: EdgeInsets.zero, 
          isDense: true,
        ),
        inputFormatters: isIntegerInput
            ? [FilteringTextInputFormatter.digitsOnly]
            : [],
      ),
    );
  }

  String _getLocalizedLabel(String key) {
    if (!mounted) return key;
    final loc = AppLocalizations.of(context);
    if (loc == null) return key;

    final Map<String, String> map = {
      // Frequencies
      'Once daily': loc.translate('freq_once_daily'),
      'Twice a day': loc.translate('freq_twice_day'),
      '3 times a day': loc.translate('freq_3_times_day'),
      '4 times a day': loc.translate('freq_4_times_day'),
      'Every 4 hours': loc.translate('freq_every_4_hours'),
      'Every 6 hours': loc.translate('freq_every_6_hours'),
      'Every 8 hours': loc.translate('freq_every_8_hours'),
      'Every 12 hours': loc.translate('freq_every_12_hours'),
      'Weekly': loc.translate('freq_weekly'),
      'As needed': loc.translate('freq_as_needed'),

      // Units
      'tablet(s)': loc.translate('unit_tablet'),
      'capsule(s)': loc.translate('unit_capsule'),
      'ml': loc.translate('unit_ml'),
      'mg': loc.translate('unit_mg'),
      'drops': loc.translate('unit_drops'),
      'puff(s)': loc.translate('unit_puff'),
      'spray(s)': loc.translate('unit_spray'),
      'g': loc.translate('unit_g'),
      'tsp': loc.translate('unit_tsp'),
      'tbsp': loc.translate('unit_tbsp'),
      'units': loc.translate('unit_units'),
      'inhalation(s)': loc.translate('unit_inhalation'),
      'application(s)': loc.translate('unit_application'),
      'suppository': loc.translate('unit_suppository'),
      'piece(s)': loc.translate('unit_piece'),
      'patch': loc.translate('unit_patch'),
      'sachet(s)': loc.translate('unit_sachet'),

      // Meal Timings
      'Before meal': loc.translate('timing_before_meal'),
      'After meal': loc.translate('timing_after_meal'),
      'With meal': loc.translate('timing_with_meal'),
      'On empty stomach': loc.translate('timing_empty_stomach'),
      'Before bedtime': loc.translate('timing_before_bedtime'),
      'Anytime': loc.translate('timing_anytime'),

      // Durations
      '3 days': loc.translate('dur_3_days'),
      '5 days': loc.translate('dur_5_days'),
      '1 week': loc.translate('dur_1_week'),
      '2 weeks': loc.translate('dur_2_weeks'),
      '3 weeks': loc.translate('dur_3_weeks'),
      '4 weeks (1 month)': loc.translate('dur_4_weeks'),
      '2 months': loc.translate('dur_2_months'),
      '3 months': loc.translate('dur_3_months'),
      '6 months': loc.translate('dur_6_months'),
      'Ongoing': loc.translate('dur_ongoing'),
      'As prescribed': loc.translate('dur_as_prescribed'),
      'Custom dates': loc.translate('dur_custom_dates'),
    };

    return map[key] ?? key;
  }

  Widget _buildDropdown({
    required String value,
    required List<String> items,
    required Function(String?) onChanged,
  }) {
    final safeValue = items.contains(value) ? value : items.first;

    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: safeValue,
          isExpanded: true,
          dropdownColor: Colors.white,
          borderRadius: BorderRadius.circular(15),
          items: items
              .map((item) => DropdownMenuItem(
            value: item,
              child: Text(
                _getLocalizedLabel(item),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                color: Colors.black87,
              ),
            ),
          ))
              .toList(),
          onChanged: (newValue) {
            if (newValue != null) {
              onChanged(newValue);
            }
          },
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: Color(0xFF2E96B2),
          ),
          iconSize: 32,
          elevation: 4,
          style: const TextStyle(
            color: Colors.black87,
            fontSize: 18,
          ),
        ),
      ),
    );
  }

  Widget _buildDatePicker({
    required BuildContext context,
    required DateTime? date,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 60,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Row(
          children: [
            Icon(
              Icons.calendar_today,
              color: Color(0xFF2E96B2),
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                date != null ? _formatDate(date) : label,
                style: TextStyle(
                  fontSize: 18,
                  color: date != null ? Colors.black87 : Colors.grey,
                ),
              ),
            ),
            Icon(
              Icons.arrow_drop_down,
              color: Colors.grey.shade600,
            ),
          ],
        ),
      ),
    );
  }

  List<String> _getFilteredUnits() {
    final form = widget.medication.dosageForm.toLowerCase();

    if (form.contains('tablet') || form.contains('pill')) {
      return ['tablet(s)', 'mg', 'g'];
    } else if (form.contains('capsule')) {
      return ['capsule(s)', 'mg', 'g'];
    } else if (form.contains('liquid') || form.contains('syrup') || form.contains('solution')) {
      return ['ml', 'tsp', 'tbsp', 'mg'];
    } else if (form.contains('injection')) {
      return ['ml', 'mg', 'units'];
    } else if (form.contains('drops')) {
      return ['drops', 'ml'];
    } else if (form.contains('inhaler')) {
      return ['puff(s)', 'inhalation(s)'];
    } else if (form.contains('spray')) {
      return ['spray(s)', 'puff(s)'];
    } else if (form.contains('cream') || form.contains('ointment')) {
      return ['application(s)', 'g', 'mg'];
    } else if (form.contains('powder')) {
      return ['mg', 'g', 'sachet(s)'];
    } else if (form.contains('patch')) {
      return ['patch', 'mg'];
    } else if (form.contains('suppository')) {
      return ['mg', 'suppository', 'piece(s)'];
    }

    return units;
  }

  IconData _getFormIcon(String form) {
    final formLower = form.toLowerCase();

    if (formLower.contains('tablet') || formLower.contains('pill')) {
      return Icons.medication;
    } else if (formLower.contains('capsule')) {
      return Icons.medication_liquid;
    } else if (formLower.contains('liquid') || formLower.contains('syrup') || formLower.contains('solution')) {
      return Icons.liquor;
    } else if (formLower.contains('injection')) {
      return Icons.medical_services;
    } else if (formLower.contains('drops')) {
      return Icons.water_drop;
    } else if (formLower.contains('inhaler')) {
      return Icons.air;
    } else if (formLower.contains('spray')) {
      return Icons.water;
    } else if (formLower.contains('cream') || formLower.contains('ointment')) {
      return Icons.square;
    } else if (formLower.contains('powder')) {
      return Icons.grain;
    } else if (formLower.contains('patch')) {
      return Icons.grid_view;
    } else {
      return Icons.medical_services_outlined;
    }
  }
}