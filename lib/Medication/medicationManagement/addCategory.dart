import 'package:flutter/material.dart';
import '../../services/app_localizations.dart';
import '../medicationModel.dart';
import 'addDosage.dart';

class MedCategoryPage extends StatefulWidget {
  final Medication medication;
  final String? suggestedCategory;
  final String? targetUserId;

  const MedCategoryPage({
    super.key,
    required this.medication,
    this.suggestedCategory,
    this.targetUserId,
  });

  @override
  State<MedCategoryPage> createState() => _MedCategoryPageState();
}

class _MedCategoryPageState extends State<MedCategoryPage> {
  final TextEditingController searchCtrl = TextEditingController();

  List<String> categories = [
    'Supplement',
    'Morning',
    'Allergy',
    'Diabetes',
    'Pain Relief',
    'Antibiotics',
    'Heart & BP',
    'Gastrointestinal',
    'Vitamins',
    'Mental Health',
    'Respiratory',
    'Skin Care',
    'Sleep Aid',
    'Fever',
    'Infection',
    'Antifungal',
    'Other'
  ];
  List<String> filteredCategories = [];
  List<String> selectedCategories = [];

  @override
  void initState() {
    super.initState();
    filteredCategories = List.from(categories);
    _handleSuggestedCategory();

    searchCtrl.addListener(() {
      final query = searchCtrl.text.toLowerCase();
      setState(() {
        filteredCategories = categories
            .where((cat) => cat.toLowerCase().contains(query))
            .toList();
      });
    });
  }

  void _handleSuggestedCategory() {
    // 1. First, preserve any categories already attached to the medication object
    if (widget.medication.categories.isNotEmpty) {
      for (final cat in widget.medication.categories) {
        if (categories.contains(cat) && !selectedCategories.contains(cat)) {
          selectedCategories.add(cat);
        } else if (!categories.contains(cat)) {
          // If it's a custom category already saved on the med, add it to our list
          categories.insert(0, cat);
          selectedCategories.add(cat);
        }
      }
    }

    // 2. Process the suggestedCategory from AI/OCR
    if (widget.suggestedCategory != null && widget.suggestedCategory!.isNotEmpty) {
      String suggested = widget.suggestedCategory!.trim();
      String lowerSuggested = suggested.toLowerCase();
      bool matchFound = false;

      // A. Try Exact Match (Case Insensitive)
      for (var cat in categories) {
        if (cat.toLowerCase() == lowerSuggested) {
          if (!selectedCategories.contains(cat)) selectedCategories.add(cat);
          matchFound = true;
          break;
        }
      }

      // B. Smart Synonym/Keyword Mapping
      if (!matchFound) {
        final Map<String, String> synonymMap = {
          'analgesic': 'Pain Relief',
          'pain': 'Pain Relief',
          'headache': 'Pain Relief',
          'fever': 'Fever', 
          'pyrexia': 'Fever',
          'high blood pressure': 'Heart & BP',
          'hypertension': 'Heart & BP',
          'cardio': 'Heart & BP',
          'heart': 'Heart & BP',
          'cholesterol': 'Heart & BP',
          'statin': 'Heart & BP',
          'antibiotic': 'Antibiotics',
          'bacterial': 'Antibiotics',
          'infection': 'Infection',
          'viral': 'Other', // Or Virus if you had it
          'fungal': 'Antifungal',
          'yeast': 'Antifungal',
          'sugar': 'Diabetes',
          'diabetic': 'Diabetes',
          'insulin': 'Diabetes',
          'glucose': 'Diabetes',
          'vitamin': 'Vitamins',
          'mineral': 'Supplement',
          'dietary': 'Supplement',
          'supplement': 'Supplement',
          'gut': 'Gastrointestinal',
          'stomach': 'Gastrointestinal',
          'acid': 'Gastrointestinal',
          'reflux': 'Gastrointestinal',
          'digestion': 'Gastrointestinal',
          'sleep': 'Sleep Aid',
          'insomnia': 'Sleep Aid',
          'skin': 'Skin Care',
          'dermatolog': 'Skin Care',
          'rash': 'Skin Care',
          'itch': 'Skin Care',
          'allergy': 'Allergy',
          'allergic': 'Allergy',
          'hay fever': 'Allergy',
          'antihistamine': 'Allergy',
          'mood': 'Mental Health',
          'depression': 'Mental Health',
          'anxiety': 'Mental Health',
          'lung': 'Respiratory',
          'breath': 'Respiratory',
          'asthma': 'Respiratory',
          'cough': 'Respiratory',
        };

        // Check synonyms
        for (final entry in synonymMap.entries) {
          if (lowerSuggested.contains(entry.key)) {
            final targetCat = entry.value;
            if (categories.contains(targetCat)) {
              if (!selectedCategories.contains(targetCat)) selectedCategories.add(targetCat);
              matchFound = true;
              break; // Stop after first good match
            }
          }
        }
        
        // C. Check containment (e.g. "Vitamin C" contains "Vitamin" -> maps to "Vitamins")
        // Be careful: "Anti-viral" contains "al" -> no. "Multivitamin" contains "vitamin".
        if (!matchFound) {
           // Check if existing category name is essentially inside the suggested one
           // e.g. Suggested: "Multivitamins", Cat: "Vitamins" -> Match
           for (var cat in categories) {
             // Skip generic "Other"
             if (cat == 'Other') continue;
             
             // Check if "Vitamins" related to "Vitamin C" (Singularize basic check)
             String rootCat = cat.toLowerCase();
             if (rootCat.endsWith('s')) rootCat = rootCat.substring(0, rootCat.length - 1); // Vitamin(s)

             if (lowerSuggested.contains(rootCat)) {
                if (!selectedCategories.contains(cat)) selectedCategories.add(cat);
                matchFound = true;
                break;
             }
           }
        }
      }

      // D. Fallback: If still no match, THEN add as new category
      if (!matchFound) {
        // Just double check we didn't miss it (e.g. already in list but failed match)
        if (!categories.contains(suggested)) {
           categories.insert(0, suggested);
           filteredCategories = List.from(categories);
        }
        if (!selectedCategories.contains(suggested)) {
          selectedCategories.add(suggested);
        }
      }
    }

    // 3. Fallback Auto-Detect from Name (Scan failsafe)
    // If we still have no categories selected, try to guess from the Medication Name
    if (selectedCategories.isEmpty) {
      final name = widget.medication.name.toLowerCase();
      
      // Re-use logic for name matching
      // ... (Implementation of name matching similar to original but using our robust map logic above if desired, 
      //      or keeping the simple list for specific drugs)
      _autoDetectFromName(name);
    }
    
    // 4. Update Filtered List
    filteredCategories = List.from(categories);
    
    // Sort selected to top
    if (selectedCategories.isNotEmpty) {
      for (final category in selectedCategories.reversed) {
        if (categories.contains(category)) {
          categories.remove(category);
          categories.insert(0, category);
        }
      }
      filteredCategories = List.from(categories);
    }
  }

  void _autoDetectFromName(String name) {
     // Simple keyword scanner for common meds if AI category failed
      final categoryMapping = {
        'diabet': 'Diabetes',
        'insulin': 'Diabetes',
        'metformin': 'Diabetes',
        'pain': 'Pain Relief',
        'paracetamol': 'Pain Relief',
        'ibuprofen': 'Pain Relief',
        'aspirin': 'Pain Relief',
        'antibiot': 'Antibiotics',
        'amoxicillin': 'Antibiotics',
        'penicillin': 'Antibiotics',
        'allerg': 'Allergy',
        'antihistamine': 'Allergy',
        'vitamin': 'Vitamins',
        'supplement': 'Supplement',
        'pressure': 'Heart & BP',
        'hypertension': 'Heart & BP',
        'stomach': 'Gastrointestinal',
        'omeprazole': 'Gastrointestinal',
        'fungal': 'Antifungal',
        'cream': 'Skin Care',
      };

      for (final entry in categoryMapping.entries) {
        if (name.contains(entry.key)) {
          if (categories.contains(entry.value) && !selectedCategories.contains(entry.value)) {
            selectedCategories.add(entry.value);
            // Don't break, might multiple apply
          }
        }
      }
  }

  void _addNewCategory(String newCategory) {
    if (newCategory.isNotEmpty && !categories.contains(newCategory)) {
      setState(() {
        categories.insert(0, newCategory);
        filteredCategories = List.from(categories);
        searchCtrl.text = '';

        if (!selectedCategories.contains(newCategory)) {
          selectedCategories.add(newCategory);
        }
      });
    } else if (newCategory.isNotEmpty && categories.contains(newCategory)) {
      if (!selectedCategories.contains(newCategory)) {
        setState(() {
          selectedCategories.add(newCategory);
        });
      }
    }
  }

  void _toggleCategory(String category) {
    setState(() {
      if (selectedCategories.contains(category)) {
        selectedCategories.remove(category);
      } else {
        selectedCategories.add(category);
      }
    });
  }

  void _goNext() {
    widget.medication.categories = selectedCategories;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MedDosagePage(
          medication: widget.medication,
          targetUserId: widget.targetUserId,
        ),
      ),
    );
  }

  Widget buildList() {
    final query = searchCtrl.text.trim();
    final hasQuery = query.isNotEmpty;

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: filteredCategories.length + (hasQuery ? 1 : 0),
      itemBuilder: (context, index) {
        // If we have a query and this is the first item, show the "add" option
        if (hasQuery && index == 0) {
          final shouldShowAddOption = filteredCategories.isEmpty ||
              !filteredCategories.any((cat) => cat.toLowerCase() == query.toLowerCase());

          if (shouldShowAddOption) {
            return InkWell(
              onTap: () => _addNewCategory(query),
              child: Column(
                children: [
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Color(0xFF2E96B2).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.add_circle,
                        color: Color(0xFF2E96B2),
                        size: 20,
                      ),
                    ),
                    title: Row(
                      children: [
                        Text(
                          'Add "$query"',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                            color: Color(0xFF2E96B2),
                          ),
                        ),
                        SizedBox(width: 8),
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.green.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: Colors.green),
                          ),
                          child: Text(
                            AppLocalizations.of(context)!.translate('new_label'),
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.green.shade800,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    subtitle: Text(
                      AppLocalizations.of(context)!.translate('tap_to_create_category'),
                      style: TextStyle(
                        fontSize: 16,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ),
                  Divider(
                    color: Colors.grey.shade300,
                    thickness: 1,
                    height: 20,
                  ),
                ],
              ),
            );
          }
        }

        // Adjust index for category items (offset by 1 if we showed the add option)
        final categoryIndex = hasQuery ? index - 1 : index;
        final title = filteredCategories[categoryIndex];
        final isSelected = selectedCategories.contains(title);
        final bool isSuggested = widget.suggestedCategory == title;

        return InkWell(
          onTap: () => _toggleCategory(title),
          child: Column(
            children: [
              ListTile(
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Color(0xFF2E96B2).withOpacity(0.1)
                        : Colors.grey.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.category,
                    color: isSelected ? Color(0xFF2E96B2) : Colors.grey,
                    size: 20,
                  ),
                ),
                title: Row(
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        color: isSelected ? Color(0xFF2E96B2) : Colors.black,
                      ),
                    ),
                    if (isSuggested) ...[
                      SizedBox(width: 8),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.amber.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: Colors.amber),
                        ),
                        child: Text(
                          AppLocalizations.of(context)!.translate('suggested'),
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.amber.shade800,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                trailing: isSelected
                    ? Icon(Icons.check_circle, color: Color(0xFF2E96B2))
                    : Icon(Icons.circle_outlined, color: Colors.grey),
              ),
              Divider(
                color: Colors.grey.shade300,
                thickness: 1,
                height: 20,
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF2E96B2),
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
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
                      // Invisible container to balance the row and center the text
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
                    AppLocalizations.of(context)!.translate('taking_for'),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    AppLocalizations.of(context)!.translate('select_one_or_more_categories'),
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.9),
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // White container for content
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
              child: Padding(
                padding: const EdgeInsets.only(top: 20),
                child: Column(
                  children: [
                    // Search box
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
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
                            const Icon(Icons.search, color: Colors.grey),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: searchCtrl,
                                style: const TextStyle(fontSize: 18),
                                decoration: InputDecoration(
                                  hintText: AppLocalizations.of(context)!.translate('search_add_custom'),
                                  border: InputBorder.none,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    // Category list
                    Expanded(child: buildList()),
                    // Next button
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: selectedCategories.isNotEmpty ? _goNext : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2E96B2),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: Text(
                            AppLocalizations.of(context)!.translate('next'),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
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
}