import 'package:flutter/material.dart';
import '../../services/app_localizations.dart';
import 'addCategory.dart';
import '../medicationModel.dart';

class MedFormPage extends StatefulWidget {
  final Medication medication;
  final String? preSelectedForm; // Form from database (if any)
  final List<String>? availableForms; // Available forms from database
  final String? targetUserId;

  const MedFormPage({
    super.key,
    required this.medication,
    this.preSelectedForm,
    this.availableForms,
    this.targetUserId,
  });

  @override
  State<MedFormPage> createState() => _MedFormPageState();
}

class _MedFormPageState extends State<MedFormPage> {
  final TextEditingController searchCtrl = TextEditingController();

  // Original list of forms
  List<String> baseForms = ['Pill', 'Injection', 'Solution (fluid)', 'Syrup', 'Tablet'];

  // Combined forms: base + database forms (if any)
  List<String> get allForms {
    final forms = List<String>.from(baseForms);

    // Add forms from database if available
    if (widget.availableForms != null) {
      for (var form in widget.availableForms!) {
        if (!forms.contains(form)) {
          forms.add(form);
        }
      }
    }

    return forms;
  }

  List<String> filteredForms = [];
  String? _selectedForm;
  bool _isManualEntry = false;

  @override
  void initState() {
    super.initState();

    // Check if this is manual entry (no database forms)
    _isManualEntry = widget.availableForms == null || widget.availableForms!.isEmpty;

    // Set initial selected form
    if (widget.preSelectedForm != null && widget.preSelectedForm!.isNotEmpty) {
      _selectedForm = widget.preSelectedForm;
    }

    filteredForms = List.from(allForms);

    // Listen to search changes
    searchCtrl.addListener(() {
      final query = searchCtrl.text.toLowerCase();
      setState(() {
        filteredForms = allForms
            .where((form) => form.toLowerCase().contains(query))
            .toList();
      });
    });
  }

  // Add new form and show success message
  void _addNewForm(String newForm) {
    if (newForm.isNotEmpty && !allForms.contains(newForm)) {
      setState(() {
        baseForms.add(newForm);
        filteredForms = List.from(allForms);
        _selectedForm = newForm;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.translate('added_success_format').replaceAll('{item}', newForm)),
          duration: const Duration(seconds: 2),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  // Navigate to next page with selected form
  void _navigateToNextPage(String selectedForm) {
    // Update medication with selected form
    widget.medication.dosageForm = selectedForm;

    // Navigate to MedCategoryPage
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MedCategoryPage(
          medication: widget.medication, // Use widget.medication, not medication
          suggestedCategory: widget.medication.categories.isNotEmpty
              ? widget.medication.categories.first
              : null,
          targetUserId: widget.targetUserId,
        ),
      ),
    );
  }

  // Build list with matching icons
  Widget buildList() {
    final query = searchCtrl.text.trim();

    // Map each form to a matching icon
    Map<String, IconData> formIcons = {
      'Pill': Icons.local_hospital,
      'Injection': Icons.healing,
      'Solution (fluid)': Icons.science,
      'Syrup': Icons.local_drink,
      'Tablet': Icons.medication,
    };

    if (query.isNotEmpty && filteredForms.isEmpty) {
      // No match, show option to add new
      return ListTile(
        leading: const Icon(Icons.add),
        title: Text(AppLocalizations.of(context)!.translate('add_item_format').replaceAll('{item}', query)),
        onTap: () => _addNewForm(query),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: filteredForms.length,
      itemBuilder: (context, index) {
        final form = filteredForms[index];
        final icon = formIcons[form] ?? Icons.medical_services_outlined;

        // Check if this form is from database
        final isFromDatabase = widget.availableForms?.contains(form) ?? false;
        final isAutoSelected = widget.preSelectedForm == form;

        return Column(
          children: [
            ListTile(
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
              leading: Icon(
                icon,
                color: isAutoSelected ? Color(0xFF2E96B2) : Colors.grey,
                size: isAutoSelected ? 28 : 24,
              ),
              title: Row(
                children: [
                  Flexible(
                    child: Text(
                      form,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: isAutoSelected ? FontWeight.bold : FontWeight.normal,
                        color: isAutoSelected ? Color(0xFF2E96B2) : Colors.black,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 2,
                    ),
                  ),
                  SizedBox(width: 8),
                  if (isAutoSelected)
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.amber.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: Colors.amber),
                      ),
                      child: Text(
                        AppLocalizations.of(context)!.translate('auto_filled'),
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.amber.shade800,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
              trailing: isAutoSelected
                  ? Icon(Icons.check, color: Color(0xFF2E96B2))
                  : null,
              onTap: () {
                _navigateToNextPage(form);
              },
            ),
            Divider(
              color: Colors.grey.shade300,
              thickness: 1,
              height: 20,
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          // Blue Header Background
          Container(
            height: 250,
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF2E96B2), Color(0xFF3AA8C6)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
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
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              child: Text(
                                widget.medication.name,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 26, // Slightly reduced to fit better
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          // Invisible placeholder for alignment balance
                          Opacity(
                            opacity: 0,
                            child: Container(
                              padding: const EdgeInsets.all(5),
                              width: 48, // approximate width of the back button container
                              child: const Icon(Icons.arrow_back_ios_new, size: 28),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Text(
                        AppLocalizations.of(context)!.translate('wizard_form_title'),
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        widget.preSelectedForm != null
                            ? AppLocalizations.of(context)!.translate('wizard_form_subtitle_auto')
                            : AppLocalizations.of(context)!.translate('wizard_form_subtitle'),
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.8),
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),

                // White container
                Expanded(
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(30),
                        topRight: Radius.circular(30),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 30),
                      child: Column(
                        children: [
                          // Search bar
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.grey.shade300),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.05),
                                    blurRadius: 4,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.search,
                                    color: _isManualEntry ? Colors.grey : Color(0xFF2E96B2),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: searchCtrl,
                                      decoration: InputDecoration(
                                        hintText: _isManualEntry
                                            ? AppLocalizations.of(context)!.translate('search_hint')
                                            : AppLocalizations.of(context)!.translate('search_add_custom'),
                                        border: InputBorder.none,
                                        hintStyle: TextStyle(color: Colors.grey[500]),
                                      ),
                                    ),
                                  ),
                                  if (searchCtrl.text.isNotEmpty)
                                    IconButton(
                                      onPressed: () {
                                        searchCtrl.clear();
                                        setState(() {
                                          filteredForms = List.from(allForms);
                                        });
                                      },
                                      icon: Icon(Icons.clear, size: 20, color: Colors.grey[500]),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),

                          // Form list
                          Expanded(child: buildList()),
                        ],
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
  }
}