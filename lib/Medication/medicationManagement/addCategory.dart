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
    // 0. Sanitize incoming categories from previous screens
    // If "Dietary Supplement" or similar was already added to the medication, fix it here.
    if (widget.medication.categories.isNotEmpty) {
       final List<String> sanitizedParams = [];
       for (var cat in widget.medication.categories) {
          String lowerCat = cat.toLowerCase();
          if (lowerCat.contains('supplement') && !lowerCat.contains('vitamin')) {
              // Convert "Dietary Supplement" -> "Supplement"
              if (!sanitizedParams.contains('Supplement')) sanitizedParams.add('Supplement');
          } else {
              sanitizedParams.add(cat);
          }
       }
       widget.medication.categories = sanitizedParams;
    }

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
      
      // HARD REDIRECT: If it's a supplement (but not vitamin), force it to be "Supplement"
      // This safeguards against "Dietary Supplement" being treated as a new category
      if (lowerSuggested.contains('supplement') && !lowerSuggested.contains('vitamin')) {
         suggested = 'Supplement';
         lowerSuggested = 'supplement';
      }

      bool matchFound = false;

      // A. Try Exact Match (Case Insensitive)
      for (var cat in categories) {
        if (cat.toLowerCase() == lowerSuggested) {
          if (!selectedCategories.contains(cat)) selectedCategories.add(cat);
          matchFound = true;
          break;
        }
      }

      // B. Smart Synonym/Keyword Mapping with Priority
      if (!matchFound) {
        // Priority 1: Check for vitamin-specific terms first (more specific)
        final Map<String, String> vitaminMap = {
          'vitamin': 'Vitamins',
          'vitamins': 'Vitamins',
          'multivitamin': 'Vitamins',
          'multivitamins': 'Vitamins',
          'vitamin supplement': 'Vitamins',
          'vitamin supplements': 'Vitamins',
          'mineral': 'Vitamins',
          'b-complex': 'Vitamins',
          'vitamin a': 'Vitamins',
          'vitamin b': 'Vitamins',
          'vitamin c': 'Vitamins',
          'vitamin d': 'Vitamins',
          'vitamin e': 'Vitamins',
          'vitamin k': 'Vitamins',
          'folic acid': 'Vitamins',
          'calcium': 'Vitamins',
          'iron': 'Vitamins',
          'zinc': 'Vitamins',
          'magnesium': 'Vitamins',
        };

        // Check vitamin-specific terms first
        for (final entry in vitaminMap.entries) {
          if (lowerSuggested == entry.key || lowerSuggested.contains(entry.key)) {
            final targetCat = entry.value;
            if (categories.contains(targetCat)) {
              if (!selectedCategories.contains(targetCat)) selectedCategories.add(targetCat);
              matchFound = true;
              break;
            }
          }
        }

        // Priority 2: General supplement mapping (only if not vitamin-related)
        if (!matchFound) {
          final Map<String, String> supplementMap = {
            'dietary supplement': 'Supplement',
            'nutritional supplement': 'Supplement',
            'protein': 'Supplement',
            'fiber': 'Supplement',
            'omega': 'Supplement',
            'fish oil': 'Supplement',
            'probiotic': 'Supplement',
            'supplement': 'Supplement',
            'supplements': 'Supplement',
            'dietary': 'Supplement',
          };

          for (final entry in supplementMap.entries) {
            if (lowerSuggested == entry.key || lowerSuggested.contains(entry.key)) {
              final targetCat = entry.value;
              if (categories.contains(targetCat)) {
                if (!selectedCategories.contains(targetCat)) selectedCategories.add(targetCat);
                matchFound = true;
                break;
              }
            }
          }
        }

        // Priority 3: Other medical categories
        if (!matchFound) {
          final Map<String, String> medicalMap = {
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
            'viral': 'Other',
            'fungal': 'Antifungal',
            'yeast': 'Antifungal',
            'sugar': 'Diabetes',
            'diabetic': 'Diabetes',
            'insulin': 'Diabetes',
            'glucose': 'Diabetes',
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

          for (final entry in medicalMap.entries) {
            if (lowerSuggested == entry.key || lowerSuggested.contains(entry.key)) {
              final targetCat = entry.value;
              if (categories.contains(targetCat)) {
                if (!selectedCategories.contains(targetCat)) selectedCategories.add(targetCat);
                matchFound = true;
                break;
              }
            }
          }
        }
        
        // C. Check containment (e.g. "Vitamin C" contains "Vitamin" -> maps to "Vitamins")
        if (!matchFound) {
           for (var cat in categories) {
             if (cat == 'Other') continue;
             
             String rootCat = cat.toLowerCase();
             if (rootCat.endsWith('s')) rootCat = rootCat.substring(0, rootCat.length - 1);

             if (lowerSuggested.contains(rootCat)) {
                if (!selectedCategories.contains(cat)) selectedCategories.add(cat);
                matchFound = true;
                break;
             }
           }
        }
      }

      // D. Fallback: Last ditch check before creating new category
      if (!matchFound) {
        // If it contains "supplement" but wasn't caught above, force map to 'Supplement'
        // This handles cases like "Dietary Supplement", "Nutritional Supplement" etc.
        if (lowerSuggested.contains('supplement') || lowerSuggested.contains('dietary')) {
           final target = 'Supplement';
           // Force use 'Supplement' category. If it doesn't exist/was deleted, re-add it.
           // This prevents creating "Dietary Supplement" as a new category.
           if (!categories.contains(target)) {
              categories.insert(0, target);
              filteredCategories = List.from(categories);
           }
           if (!selectedCategories.contains(target)) {
             selectedCategories.add(target);
           }
           matchFound = true;
        }
      }

      // E. Creation: If REALLY no match, THEN add as new category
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
      String lowerName = name.toLowerCase();
      
      // 1. Check for Vitamins first (Priority 1)
      bool isVitamin = false;
      final vitaminTerms = [
        'vitamin', 'multivitamin', 'mineral', 'calcium', 'iron', 
        'zinc', 'magnesium', 'b-complex', 'folic acid'
      ];
      
      for (var term in vitaminTerms) {
        if (lowerName.contains(term)) {
           if (categories.contains('Vitamins') && !selectedCategories.contains('Vitamins')) {
             selectedCategories.add('Vitamins');
           }
           isVitamin = true;
           break; 
        }
      }

      // 2. Check for Medical/Other terms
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
        'pressure': 'Heart & BP',
        'hypertension': 'Heart & BP',
        'stomach': 'Gastrointestinal',
        'omeprazole': 'Gastrointestinal',
        'fungal': 'Antifungal',
        'cream': 'Skin Care',
      };

      for (final entry in categoryMapping.entries) {
        if (lowerName.contains(entry.key)) {
          if (categories.contains(entry.value) && !selectedCategories.contains(entry.value)) {
            selectedCategories.add(entry.value);
          }
        }
      }
      
      // 3. Check for Supplement ONLY if not a Vitamin (Priority 2)
      if (!isVitamin) {
         final supplementTerms = [
           'supplement', 'protein', 'fiber', 'probiotic', 
           'fish oil', 'omega', 'dietary'
         ];
         for (var term in supplementTerms) {
            if (lowerName.contains(term)) {
               if (categories.contains('Supplement') && !selectedCategories.contains('Supplement')) {
                 selectedCategories.add('Supplement');
                 break; 
               }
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
                        Flexible(
                          child: Text(
                            'Add "$query"',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                              color: Color(0xFF2E96B2),
                            ),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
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

        final categoryIndex = hasQuery ? index - 1 : index;
        final title = filteredCategories[categoryIndex];
        final isSelected = selectedCategories.contains(title);
        
        // Smart Check for "Suggested" badge
        // Handles cases where AI suggests "Dietary Supplement" but we mapped it to "Supplement"
        bool isSuggested = widget.suggestedCategory == title;
        if (!isSuggested && widget.suggestedCategory != null) {
           final lowerSuggested = widget.suggestedCategory!.toLowerCase();
           if (title == 'Supplement' && lowerSuggested.contains('supplement') && !lowerSuggested.contains('vitamin')) {
             isSuggested = true;
           } else if (title == 'Vitamins' && lowerSuggested.contains('vitamin')) {
             isSuggested = true;
           }
        }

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
                    Flexible(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          color: isSelected ? Color(0xFF2E96B2) : Colors.black,
                        ),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 2,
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