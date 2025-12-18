// lib/services/enhanced_medication_service.dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:string_similarity/string_similarity.dart';
import 'package:fuzzywuzzy/fuzzywuzzy.dart' as fuzzy;
import 'ai_medication_service.dart';

class MedicationDatabaseService {
  // Singleton instance
  static final MedicationDatabaseService _instance = MedicationDatabaseService._internal();
  factory MedicationDatabaseService() => _instance;
  MedicationDatabaseService._internal();

  // Loaded medications from JSON
  List<Map<String, dynamic>> _medications = [];
  bool _isLoaded = false;

  // Initialize and load data
  Future<void> initialize() async {
    if (_isLoaded) return;

    try {
      final jsonString = await rootBundle.loadString('assets/medications.json');
      final List<dynamic> jsonList = json.decode(jsonString);

      _medications = jsonList.map((item) {
        return Map<String, dynamic>.from(item);
      }).toList();

      _isLoaded = true;
      if (kDebugMode) {
        print('✅ Loaded ${_medications.length} medications from JSON database');
      }
    } catch (e) {
      if (kDebugMode) {
        print('❌ Error loading medication database: $e');
      }
      _medications = [];
    }
  }

  // Search medications
  List<Map<String, dynamic>> searchMedications(String query, {bool fuzzySearch = false}) {
    if (query.isEmpty) {
      // Return popular medications (first 10)
      return _medications.take(10).toList();
    }

    final lowerQuery = query.toLowerCase();
    final results = <Map<String, dynamic>>[];

    for (var medication in _medications) {
      final name = medication['name']?.toString().toLowerCase() ?? '';
      final generic = medication['genericName']?.toString().toLowerCase() ?? '';
      
      // Traditional substring search
      if (name.contains(lowerQuery) || generic.contains(lowerQuery)) {
        results.add(medication);
      } 
      // Add fuzzy search if enabled
      else if (fuzzySearch && lowerQuery.length >= 4) {
        final nameSim = StringSimilarity.compareTwoStrings(name, lowerQuery);
        final genSim = StringSimilarity.compareTwoStrings(generic, lowerQuery);
        
        if (nameSim > 0.7 || genSim > 0.7) {
          results.add(medication);
        }
      }
    }

    // Sort by relevance (exact matches first)
    results.sort((a, b) {
      final aName = a['name']?.toString().toLowerCase() ?? '';
      final bName = b['name']?.toString().toLowerCase() ?? '';
      final aGeneric = a['genericName']?.toString().toLowerCase() ?? '';
      final bGeneric = b['genericName']?.toString().toLowerCase() ?? '';

      // High priority for exact name match
      if (aName == lowerQuery) return -1;
      if (bName == lowerQuery) return 1;

      // Priority for name starting with query
      if (aName.startsWith(lowerQuery) != bName.startsWith(lowerQuery)) {
        return aName.startsWith(lowerQuery) ? -1 : 1;
      }
      
      // Priority for generic starting with query
      if (aGeneric.startsWith(lowerQuery) != bGeneric.startsWith(lowerQuery)) {
        return aGeneric.startsWith(lowerQuery) ? -1 : 1;
      }

      return aName.compareTo(bName);
    });

    return results;
  }

  // Get medication by name
  Map<String, dynamic>? getMedicationByName(String name) {
    final lowerName = name.toLowerCase();

    for (var medication in _medications) {
      final medName = medication['name']?.toString().toLowerCase() ?? '';
      final genericName = medication['genericName']?.toString().toLowerCase() ?? '';

      if (medName == lowerName || genericName == lowerName) {
        return medication;
      }
    }

    return null;
  }

  // Get medications by category
  List<Map<String, dynamic>> getMedicationsByCategory(String category) {
    final lowerCategory = category.toLowerCase();
    return _medications
        .where((med) => (med['category']?.toString().toLowerCase() ?? '') == lowerCategory)
        .toList();
  }

  // Get all categories
  List<String> getAllCategories() {
    final categories = <String>{};
    for (var medication in _medications) {
      final category = medication['category']?.toString();
      if (category != null) {
        categories.add(category);
      }
    }
    return categories.toList()..sort();
  }

  // Get popular medications (first 15)
  List<Map<String, dynamic>> getPopularMedications() {
    return _medications.take(15).toList();
  }

  // Get all medications
  List<Map<String, dynamic>> getAllMedications() {
    return List.from(_medications);
  }

  // Check if database is loaded
  bool get isLoaded => _isLoaded;

  // Get medication count
  int get count => _medications.length;
}

class EnhancedMedicationService {
  // JSON database service
  static final MedicationDatabaseService _databaseService = MedicationDatabaseService();

  // Your existing local medications
  static final List<Map<String, dynamic>> _localMedications = [
    {
      'name': 'Panadol',
      'genericName': 'Paracetamol',
      'dosageOptions': [
        {'strength': '500 mg', 'form': 'Tablet', 'unit': 'mg'},
        {'strength': '250 mg', 'form': 'Tablet', 'unit': 'mg'},
      ],
      'defaultDosage': {'strength': '500 mg', 'form': 'Tablet', 'unit': 'mg'},
      'category': 'Pain Relief',
      'commonUses': ['Headache', 'Fever', 'Pain'],
      'frequencyOptions': ['As needed', 'Every 4-6 hours'],
      'commonDosage': '500 mg every 4-6 hours',
      'requiresMeal': false,
      'source': 'local',
    },
    {
      'name': 'Chlorpheniramine',
      'genericName': 'Chlorpheniramine Maleate',
      'dosageOptions': [
        {'strength': '4 mg', 'form': 'Tablet', 'unit': 'mg'},
      ],
      'defaultDosage': {'strength': '4 mg', 'form': 'Tablet', 'unit': 'mg'},
      'category': 'Allergy',
      'commonUses': ['Allergies'],
      'frequencyOptions': ['Every 4-6 hours'],
      'commonDosage': '4 mg every 4-6 hours',
      'requiresMeal': false,
      'source': 'local',
    },
    {
      'name': 'Ibuprofen',
      'genericName': 'Ibuprofen',
      'dosageOptions': [
        {'strength': '200 mg', 'form': 'Tablet', 'unit': 'mg'},
        {'strength': '400 mg', 'form': 'Tablet', 'unit': 'mg'},
      ],
      'defaultDosage': {'strength': '200 mg', 'form': 'Tablet', 'unit': 'mg'},
      'category': 'Pain Relief',
      'commonUses': ['Pain', 'Inflammation', 'Fever'],
      'frequencyOptions': ['Every 6-8 hours'],
      'commonDosage': '200-400 mg every 6-8 hours',
      'requiresMeal': true,
      'source': 'local',
    },
    {
      'name': 'Amoxicillin',
      'genericName': 'Amoxicillin',
      'dosageOptions': [
        {'strength': '250 mg', 'form': 'Capsule', 'unit': 'mg'},
        {'strength': '500 mg', 'form': 'Capsule', 'unit': 'mg'},
      ],
      'defaultDosage': {'strength': '250 mg', 'form': 'Capsule', 'unit': 'mg'},
      'category': 'Antibiotics',
      'commonUses': ['Bacterial Infections'],
      'frequencyOptions': ['Every 8 hours'],
      'commonDosage': '250-500 mg every 8 hours',
      'requiresMeal': false,
      'source': 'local',
    },
    {
      'name': 'Metformin',
      'genericName': 'Metformin',
      'dosageOptions': [
        {'strength': '500 mg', 'form': 'Tablet', 'unit': 'mg'},
        {'strength': '850 mg', 'form': 'Tablet', 'unit': 'mg'},
      ],
      'defaultDosage': {'strength': '500 mg', 'form': 'Tablet', 'unit': 'mg'},
      'category': 'Diabetes',
      'commonUses': ['Type 2 Diabetes'],
      'frequencyOptions': ['Twice daily'],
      'commonDosage': '500 mg twice daily',
      'requiresMeal': true,
      'source': 'local',
    },
    {
      'name': 'Aspirin',
      'genericName': 'Acetylsalicylic Acid',
      'dosageOptions': [
        {'strength': '81 mg', 'form': 'Tablet', 'unit': 'mg'},
        {'strength': '325 mg', 'form': 'Tablet', 'unit': 'mg'},
      ],
      'defaultDosage': {'strength': '81 mg', 'form': 'Tablet', 'unit': 'mg'},
      'category': 'Pain Relief',
      'commonUses': ['Pain', 'Fever', 'Heart Protection'],
      'frequencyOptions': ['Once daily', 'As needed'],
      'commonDosage': '81-325 mg as needed',
      'requiresMeal': true,
      'source': 'local',
    },
    {
      'name': 'Cetirizine',
      'genericName': 'Cetirizine',
      'dosageOptions': [
        {'strength': '10 mg', 'form': 'Tablet', 'unit': 'mg'},
        {'strength': '5 mg/5ml', 'form': 'Syrup', 'unit': 'ml'},
      ],
      'defaultDosage': {'strength': '10 mg', 'form': 'Tablet', 'unit': 'mg'},
      'category': 'Allergy',
      'commonUses': ['Allergies', 'Hay Fever'],
      'frequencyOptions': ['Once daily'],
      'commonDosage': '10 mg once daily',
      'requiresMeal': false,
      'source': 'local',
    },
    {
      'name': 'Omeprazole',
      'genericName': 'Omeprazole',
      'dosageOptions': [
        {'strength': '20 mg', 'form': 'Capsule', 'unit': 'mg'},
        {'strength': '40 mg', 'form': 'Capsule', 'unit': 'mg'},
      ],
      'defaultDosage': {'strength': '20 mg', 'form': 'Capsule', 'unit': 'mg'},
      'category': 'Gastrointestinal',
      'commonUses': ['Acid Reflux', 'GERD'],
      'frequencyOptions': ['Once daily'],
      'commonDosage': '20-40 mg once daily',
      'requiresMeal': true,
      'source': 'local',
    },
    {
      'name': 'Vitamin D',
      'genericName': 'Cholecalciferol',
      'dosageOptions': [
        {'strength': '1000 IU', 'form': 'Tablet', 'unit': 'IU'},
        {'strength': '2000 IU', 'form': 'Tablet', 'unit': 'IU'},
      ],
      'defaultDosage': {'strength': '1000 IU', 'form': 'Tablet', 'unit': 'IU'},
      'category': 'Vitamins',
      'commonUses': ['Vitamin D Deficiency'],
      'frequencyOptions': ['Once daily'],
      'commonDosage': '1000-2000 IU once daily',
      'requiresMeal': true,
      'source': 'local',
    },
    {
      'name': 'Simvastatin',
      'genericName': 'Simvastatin',
      'dosageOptions': [
        {'strength': '10 mg', 'form': 'Tablet', 'unit': 'mg'},
        {'strength': '20 mg', 'form': 'Tablet', 'unit': 'mg'},
        {'strength': '40 mg', 'form': 'Tablet', 'unit': 'mg'},
      ],
      'defaultDosage': {'strength': '20 mg', 'form': 'Tablet', 'unit': 'mg'},
      'category': 'Cholesterol',
      'commonUses': ['High Cholesterol'],
      'frequencyOptions': ['Once daily'],
      'commonDosage': '20-40 mg once daily',
      'requiresMeal': true,
      'source': 'local',
    },
    {
      'name': 'Levothyroxine',
      'genericName': 'Levothyroxine',
      'dosageOptions': [
        {'strength': '25 mcg', 'form': 'Tablet', 'unit': 'mcg'},
        {'strength': '50 mcg', 'form': 'Tablet', 'unit': 'mcg'},
        {'strength': '100 mcg', 'form': 'Tablet', 'unit': 'mcg'},
      ],
      'defaultDosage': {'strength': '50 mcg', 'form': 'Tablet', 'unit': 'mcg'},
      'category': 'Thyroid',
      'commonUses': ['Hypothyroidism'],
      'frequencyOptions': ['Once daily'],
      'commonDosage': '50-100 mcg once daily',
      'requiresMeal': false,
      'source': 'local',
    },
    {
      'name': 'Clotrimazole',
      'genericName': 'Clotrimazole',
      'dosageOptions': [
        {'strength': '1%', 'form': 'Cream', 'unit': 'g'},
        {'strength': '100 mg', 'form': 'Tablet', 'unit': 'mg'},
        {'strength': '1%', 'form': 'Solution', 'unit': 'ml'},
        {'strength': '1%', 'form': 'Lotion', 'unit': 'ml'},
      ],
      'defaultDosage': {'strength': '1%', 'form': 'Cream', 'unit': 'g'},
      'category': 'Antifungal',
      'commonUses': ['Fungal Infections', 'Athlete\'s Foot', 'Ringworm', 'Yeast Infections'],
      'frequencyOptions': ['Twice daily'],
      'commonDosage': 'Apply thin layer to affected area twice daily',
      'requiresMeal': false,
      'source': 'local',
      'notes': 'Topical antifungal cream',
    },
    {
      'name': 'Lotrimin',
      'genericName': 'Clotrimazole',
      'dosageOptions': [
        {'strength': '1%', 'form': 'Cream', 'unit': 'g'},
        {'strength': '1%', 'form': 'Spray', 'unit': 'ml'},
        {'strength': '1%', 'form': 'Solution', 'unit': 'ml'},
      ],
      'defaultDosage': {'strength': '1%', 'form': 'Cream', 'unit': 'g'},
      'category': 'Antifungal',
      'commonUses': ['Fungal Skin Infections', 'Jock Itch', 'Athlete\'s Foot'],
      'frequencyOptions': ['Twice daily'],
      'commonDosage': 'Apply to clean, dry area twice daily',
      'requiresMeal': false,
      'source': 'local',
      'notes': 'Brand name for clotrimazole cream',
    },
    {
      'name': 'Furosemide',
      'genericName': 'Furosemide',
      'dosageOptions': [
        {'strength': '20 mg', 'form': 'Tablet', 'unit': 'mg'},
        {'strength': '40 mg', 'form': 'Tablet', 'unit': 'mg'},
      ],
      'defaultDosage': {'strength': '40 mg', 'form': 'Tablet', 'unit': 'mg'},
      'category': 'Cardiovascular',
      'commonUses': ['Edema', 'Hypertension', 'Heart Failure'],
      'frequencyOptions': ['Once daily', 'Twice daily'],
      'commonDosage': '20-40 mg once daily',
      'requiresMeal': false,
      'source': 'local',
      'notes': 'Diuretic (water pill)',
    },
    {
      'name': 'Lasix',
      'genericName': 'Furosemide',
      'dosageOptions': [
        {'strength': '20 mg', 'form': 'Tablet', 'unit': 'mg'},
        {'strength': '40 mg', 'form': 'Tablet', 'unit': 'mg'},
      ],
      'defaultDosage': {'strength': '40 mg', 'form': 'Tablet', 'unit': 'mg'},
      'category': 'Cardiovascular',
      'commonUses': ['Edema', 'Hypertension', 'Heart Failure'],
      'frequencyOptions': ['Once daily', 'Twice daily'],
      'commonDosage': '20-40 mg once daily',
      'requiresMeal': false,
      'source': 'local',
      'notes': 'Brand name for Furosemide',
    },
    {
      'name': 'Tamiflu',
      'genericName': 'Oseltamivir',
      'dosageOptions': [
        {'strength': '30 mg', 'form': 'Capsule', 'unit': 'mg'},
        {'strength': '45 mg', 'form': 'Capsule', 'unit': 'mg'},
        {'strength': '75 mg', 'form': 'Capsule', 'unit': 'mg'},
      ],
      'defaultDosage': {'strength': '75 mg', 'form': 'Capsule', 'unit': 'mg'},
      'category': 'Antivirals',
      'commonUses': ['Influenza (Flu)', 'Flu Prevention'],
      'frequencyOptions': ['Twice daily for 5 days'],
      'commonDosage': '75 mg twice daily',
      'requiresMeal': true,
      'source': 'local',
    },
    {
      'name': 'Amlodipine',
      'genericName': 'Amlodipine Besylate',
      'dosageOptions': [
        {'strength': '5 mg', 'form': 'Tablet', 'unit': 'mg'},
        {'strength': '10 mg', 'form': 'Tablet', 'unit': 'mg'},
      ],
      'defaultDosage': {'strength': '5 mg', 'form': 'Tablet', 'unit': 'mg'},
      'category': 'Cardiovascular',
      'commonUses': ['Hypertension', 'Chest Pain (Angina)'],
      'frequencyOptions': ['Once daily'],
      'commonDosage': '5-10 mg once daily',
      'requiresMeal': false,
      'source': 'local',
    },
    {
      'name': 'Paracetamol',
      'genericName': 'Paracetamol',
      'dosageOptions': [
        {'strength': '500 mg', 'form': 'Tablet', 'unit': 'mg'},
      ],
      'defaultDosage': {'strength': '500 mg', 'form': 'Tablet', 'unit': 'mg'},
      'category': 'Pain Relief',
      'commonUses': ['Pain', 'Fever'],
      'frequencyOptions': ['Every 4-6 hours'],
      'commonDosage': '500 mg every 4-6 hours',
      'requiresMeal': false,
      'source': 'local',
    },
    {
      'name': 'Acetaminophen',
      'genericName': 'Acetaminophen',
      'dosageOptions': [
        {'strength': '500 mg', 'form': 'Tablet', 'unit': 'mg'},
      ],
      'defaultDosage': {'strength': '500 mg', 'form': 'Tablet', 'unit': 'mg'},
      'category': 'Pain Relief',
      'commonUses': ['Pain', 'Fever'],
      'frequencyOptions': ['Every 4-6 hours'],
      'commonDosage': '500 mg every 4-6 hours',
      'requiresMeal': false,
    },
    {
      'name': 'Xanax',
      'genericName': 'Alprazolam',
      'dosageOptions': [
        {'strength': '0.25 mg', 'form': 'Tablet', 'unit': 'mg'},
        {'strength': '0.5 mg', 'form': 'Tablet', 'unit': 'mg'},
        {'strength': '1 mg', 'form': 'Tablet', 'unit': 'mg'},
        {'strength': '2 mg', 'form': 'Tablet', 'unit': 'mg'},
      ],
      'defaultDosage': {'strength': '0.5 mg', 'form': 'Tablet', 'unit': 'mg'},
      'category': 'Anxiety / Sedative',
      'commonUses': ['Anxiety', 'Panic Disorders'],
      'frequencyOptions': ['Three times daily', 'As needed'],
      'commonDosage': '0.25-0.5 mg three times daily',
      'requiresMeal': false,
      'source': 'local',
      'notes': 'Alprazolam (brand name Xanax)',
    },
  ];

  // Cache for API results
  static final Map<String, Map<String, dynamic>> _cache = {};

  // Initialize the service
  static Future<void> initialize() async {
    await _databaseService.initialize();
  }

  // ==================== ENHANCED SEARCH FUNCTIONS ====================

  // Enhanced search combining all sources
  static Future<List<Map<String, dynamic>>> searchMedications(String query) async {
    final allResults = <Map<String, dynamic>>[];
    final lowerQuery = query.trim().toLowerCase();

    if (lowerQuery.isEmpty) {
      return _getPopularMedications();
    }

    // 1. Search in local medications (highest priority)
    for (var med in _localMedications) {
      if (_improvedMatchesSearch(med, lowerQuery)) {
        allResults.add(_formatMedicationForDisplay(med));
      }
    }

    // 2. Search in JSON database
    if (_databaseService.isLoaded) {
      final databaseResults = _databaseService.searchMedications(lowerQuery);
      for (var med in databaseResults) {
        // Avoid duplicates
        if (!_isDuplicate(allResults, med)) {
          allResults.add(_formatMedicationForDisplay(med));
        }
      }
    }

    // 4. Try fuzzy search if minimal results
    if (allResults.length < 3 && lowerQuery.length >= 3) {
      final fuzzyResults = _databaseService.searchMedications(lowerQuery, fuzzySearch: true);
      for (var med in fuzzyResults) {
        if (!_isDuplicate(allResults, med)) {
          allResults.add(_formatMedicationForDisplay(med));
        }
      }
    }

    // 5. Try API search as fallback
    // Only if we have few results AND no good prefix matches in local/database
    final hasGoodMatch = allResults.any((med) => 
        (med['name']?.toString().toLowerCase().startsWith(lowerQuery) ?? false) || 
        (med['genericName']?.toString().toLowerCase().startsWith(lowerQuery) ?? false));

    if (allResults.length < 5 && lowerQuery.length >= 3 && !hasGoodMatch) {
      try {
        final apiResults = await _searchRxNorm(lowerQuery);
        for (var apiMed in apiResults) {
          if (!_isDuplicate(allResults, apiMed)) {
            allResults.add(_formatMedicationForDisplay(apiMed));
          }
        }
      } catch (e) {
        // API failed, continue with what we have
        if (kDebugMode) {
          print('API search failed: $e');
        }
      }
    }

    // Final sorting with comprehensive scores
    allResults.sort((a, b) {
      final aName = a['name']?.toString().toLowerCase() ?? '';
      final bName = b['name']?.toString().toLowerCase() ?? '';
      final aGeneric = a['genericName']?.toString().toLowerCase() ?? '';
      final bGeneric = b['genericName']?.toString().toLowerCase() ?? '';

      int scoreA = _calculateEnhancedMatchScore(aName, aGeneric, lowerQuery);
      int scoreB = _calculateEnhancedMatchScore(bName, bGeneric, lowerQuery);

      if (scoreA != scoreB) return scoreB.compareTo(scoreA);
      
      // Tie-breaker: Prioritize local/database over API for better data quality
      final aSource = a['source']?.toString().toLowerCase() ?? '';
      final bSource = b['source']?.toString().toLowerCase() ?? '';
      
      final sourcePriority = {'local': 0, 'database': 1, 'json': 1, 'api': 2, 'api_approx': 3};
      final priorityA = sourcePriority[aSource] ?? 99;
      final priorityB = sourcePriority[bSource] ?? 99;
      
      if (priorityA != priorityB) return priorityA.compareTo(priorityB);
      
      return aName.compareTo(bName);
    });

    return _removeDuplicates(allResults).take(20).toList();
  }

  // NEW: Smart AI-powered search
  static Future<List<Map<String, dynamic>>> smartSearchAI(String query) async {
    return await AiMedicationService.smartSearch(query);
  }

  // Enhanced scoring method using string similarity
  static int _calculateEnhancedMatchScore(String name, String generic, String query) {
    int score = 0;

    // Normalize
    name = name.toLowerCase();
    generic = generic.toLowerCase();
    query = query.toLowerCase();

    // 1. Exact Matches (Highest Priority)
    if (name == query) return 1000;
    if (generic == query) return 900;

    // 2. Prefix Matches
    if (name.startsWith(query)) score += 500;
    else if (generic.startsWith(query)) score += 400;

    // 3. Substring Matches
    if (name.contains(query)) score += 200;
    else if (generic.contains(query)) score += 150;

    // 4. Fuzzy Similarity (Dice's Coefficient)
    double diceSim = StringSimilarity.compareTwoStrings(name, query);
    double genericSim = StringSimilarity.compareTwoStrings(generic, query);
    double bestSim = diceSim > genericSim ? diceSim : genericSim;

    if (bestSim > 0.85) score += 300;
    else if (bestSim > 0.7) score += 100;
    else if (bestSim > 0.5) score += 50;

    // 5. Partial Ratio (Levenshtein based - handles missing words/reordering)
    int partialRatio = fuzzy.partialRatio(name, query);
    if (partialRatio > 90) score += 100;

    return score;
  }

  // Check for duplicates
  static bool _isDuplicate(List<Map<String, dynamic>> results, Map<String, dynamic> med) {
    final medName = med['name']?.toString().toLowerCase() ?? '';
    return results.any((result) =>
    (result['name']?.toString().toLowerCase() ?? '') == medName);
  }

  // Get popular medications from all sources
  static List<Map<String, dynamic>> _getPopularMedications() {
    final popular = <Map<String, dynamic>>[];

    // Add local medications first
    popular.addAll(_localMedications.take(8));

    // Add from database
    if (_databaseService.isLoaded) {
      final databasePopular = _databaseService.getPopularMedications();
      for (var med in databasePopular) {
        if (popular.length >= 15) break;
        if (!_isDuplicate(popular, med)) {
          popular.add(_formatMedicationForDisplay(med));
        }
      }
    }

    return popular;
  }

  // Get medication details from any source
  static Future<Map<String, dynamic>> getMedicationDetails(String name) async {
    final lowerName = name.toLowerCase();

    // 1. Check cache first
    if (_cache.containsKey(lowerName)) {
      return _cache[lowerName]!;
    }

    // 2. Check local medications
    for (var med in _localMedications) {
      final medName = med['name']?.toString().toLowerCase() ?? '';
      final genericName = med['genericName']?.toString().toLowerCase() ?? '';

      if (medName == lowerName || genericName == lowerName) {
        // Cache the result
        _cache[lowerName] = med;
        return med;
      }
    }

    // 3. Check JSON database
    if (_databaseService.isLoaded) {
      final databaseMed = _databaseService.getMedicationByName(name);
      if (databaseMed != null) {
        _cache[lowerName] = databaseMed;
        return databaseMed;
      }
    }

    // 4. Try API for non-local medications
    try {
      final apiDetails = await _getAPIDetails(name);
      if (apiDetails.isNotEmpty) {
        // Cache the result
        _cache[lowerName] = apiDetails;
        return apiDetails;
      }
    } catch (e) {
      // Continue to basic medication
    }

    // 5. Return a basic structure if nothing found
    return _createBasicMedication(name);
  }

  // Get all categories from all sources
  static List<String> getCategories() {
    final categories = <String>{};

    // From local medications
    for (var med in _localMedications) {
      final category = med['category']?.toString();
      if (category != null) {
        categories.add(category);
      }
    }

    // From database
    if (_databaseService.isLoaded) {
      categories.addAll(_databaseService.getAllCategories());
    }

    categories.add('Other');
    return categories.toList()..sort();
  }

  // Get medications by category from all sources
  static List<Map<String, dynamic>> getMedicationsByCategory(String category) {
    final medications = <Map<String, dynamic>>[];
    final lowerCategory = category.toLowerCase();

    // From local
    for (var med in _localMedications) {
      if ((med['category']?.toString().toLowerCase() ?? '') == lowerCategory) {
        medications.add(_formatMedicationForDisplay(med));
      }
    }

    // From database
    if (_databaseService.isLoaded) {
      final databaseMeds = _databaseService.getMedicationsByCategory(category);
      for (var med in databaseMeds) {
        if (!_isDuplicate(medications, med)) {
          medications.add(_formatMedicationForDisplay(med));
        }
      }
    }

    return medications;
  }

  // ==================== HELPER METHODS ====================

  // Format medication for proper display
  static Map<String, dynamic> _formatMedicationForDisplay(Map<String, dynamic> med) {
    // Ensure the medication has proper 'unit' field instead of 'route'
    final formattedMed = Map<String, dynamic>.from(med);

    // Convert dosage options to use 'unit' instead of 'route'
    if (formattedMed['dosageOptions'] is List) {
      final List<dynamic> dosageOptions = formattedMed['dosageOptions'] as List<dynamic>;
      final convertedOptions = <Map<String, dynamic>>[];

      for (var option in dosageOptions) {
        if (option is Map) {
          final optionMap = Map<String, dynamic>.from(option);
          // Ensure 'unit' field exists
          if (!optionMap.containsKey('unit') && optionMap.containsKey('route')) {
            optionMap['unit'] = optionMap['route'];
          }
          convertedOptions.add(optionMap);
        }
      }

      formattedMed['dosageOptions'] = convertedOptions;
    }

    // Convert default dosage to use 'unit' instead of 'route'
    if (formattedMed['defaultDosage'] is Map) {
      final defaultMap = Map<String, dynamic>.from(formattedMed['defaultDosage']);
      if (!defaultMap.containsKey('unit') && defaultMap.containsKey('route')) {
        defaultMap['unit'] = defaultMap['route'];
      }
      formattedMed['defaultDosage'] = defaultMap;
    }

    return formattedMed;
  }

  // IMPROVED: Better matching logic
  static bool _improvedMatchesSearch(Map<String, dynamic> med, String query) {
    final name = med['name']?.toString().toLowerCase() ?? '';
    final generic = med['genericName']?.toString().toLowerCase() ?? '';
    final category = med['category']?.toString().toLowerCase() ?? '';
    final notes = med['notes']?.toString().toLowerCase() ?? '';

    // 1. Exact match
    if (name == query || generic == query) {
      return true;
    }

    // 2. Query starts with medication name or vice versa
    if (name.startsWith(query) || generic.startsWith(query) ||
        query.startsWith(name) || query.startsWith(generic)) {
      return true;
    }

    // 3. Check if query is contained anywhere
    if (name.contains(query) || generic.contains(query) ||
        category.contains(query) || notes.contains(query)) {
      return true;
    }

    // 4. Check if medication contains query
    final nameFirstWord = name.split(' ')[0];
    final genericFirstWord = generic.split(' ')[0];

    if (query.contains(nameFirstWord) || query.contains(genericFirstWord)) {
      return true;
    }

    // 5. Check for partial matches (e.g., "para" matches "paracetamol")
    if (_checkPartialMatch(name, query) || _checkPartialMatch(generic, query)) {
      return true;
    }

    // 7. Fuzzy match for typos (e.g., "xinax" matches "xanax")
    if (query.length >= 4) {
      final diceSim = StringSimilarity.compareTwoStrings(name, query);
      final genericSim = StringSimilarity.compareTwoStrings(generic, query);
      if (diceSim > 0.7 || genericSim > 0.7) {
        return true;
      }
    }

    return false;
  }

  // Helper: Check partial matches (e.g., "para" in "paracetamol")
  static bool _checkPartialMatch(String text, String query) {
    if (text.length < 3 || query.length < 2) return false;

    // Check if query is a prefix of any word in text
    final words = text.split(' ');
    for (var word in words) {
      if (word.startsWith(query)) {
        return true;
      }
    }

    // Check if query is a significant substring
    if (query.length >= 3) {
      for (var i = 0; i <= text.length - query.length; i++) {
        if (text.substring(i, i + query.length) == query) {
          return true;
        }
      }
    }

    return false;
  }

  // Helper: Check common medication abbreviations
  static bool _checkAbbreviations(String query, String name, String generic) {
    final abbreviationMap = {
      'para': ['paracetamol', 'acetaminophen'],
      'acet': ['acetaminophen', 'paracetamol', 'acetylsalicylic acid'],
      'ibu': ['ibuprofen'],
      'amox': ['amoxicillin', 'amoxicillin/clavulanate'],
      'metro': ['metronidazole'],
      'cet': ['cetirizine'],
      'omep': ['omeprazole'],
      'meta': ['metformin'],
      'asp': ['aspirin', 'acetylsalicylic acid'],
      'chlor': ['chlorpheniramine'],
      'vit': ['vitamin'],
      'd': ['vitamin d', 'cholecalciferol'],
      'pan': ['panadol'],
      'clot': ['clotrimazole'],
      'sim': ['simvastatin'],
      'levo': ['levothyroxine'],
      'ator': ['atorvastatin'],
      'aml': ['amlodipine'],
      'lisin': ['lisinopril'],
      'gab': ['gabapentin'],
      'vent': ['ventolin', 'salbutamol'],
      'salb': ['salbutamol'],
      'augment': ['augmentin', 'amoxicillin/clavulanate'],
    };

    if (abbreviationMap.containsKey(query)) {
      for (var fullName in abbreviationMap[query]!) {
        if (name.contains(fullName) || generic.contains(fullName)) {
          return true;
        }
      }
    }

    return false;
  }

  // Helper: Calculate match score for sorting
  static int _calculateMatchScore(String name, String generic, String query) {
    int score = 0;

    // Exact name match gets highest score
    if (name == query) score += 100;
    if (generic == query) score += 90;

    // Name starts with query
    if (name.startsWith(query)) score += 80;
    if (generic.startsWith(query)) score += 70;

    // Query contains name
    if (query.contains(name)) score += 60;
    if (query.contains(generic)) score += 50;

    // Name contains query
    if (name.contains(query)) score += 40;
    if (generic.contains(query)) score += 30;

    // Partial match
    if (_checkPartialMatch(name, query)) score += 20;
    if (_checkPartialMatch(generic, query)) score += 15;

    // Abbreviation match
    if (_checkAbbreviations(query, name, generic)) score += 10;

    return score;
  }

  static bool _matchesSearch(Map<String, dynamic> med, String query) {
    final name = med['name']?.toString().toLowerCase() ?? '';
    final generic = med['genericName']?.toString().toLowerCase() ?? '';
    final category = med['category']?.toString().toLowerCase() ?? '';
    final notes = med['notes']?.toString().toLowerCase() ?? '';

    return name.contains(query) ||
        generic.contains(query) ||
        category.contains(query) ||
        notes.contains(query);
  }

  static List<Map<String, dynamic>> _removeDuplicates(
      List<Map<String, dynamic>> medications) {
    final seen = <String>{};
    final unique = <Map<String, dynamic>>[];

    for (var med in medications) {
      final name = med['name']?.toString().toLowerCase() ?? '';
      if (name.isNotEmpty && !seen.contains(name)) {
        seen.add(name);
        unique.add(med);
      }
    }

    return unique;
  }

  static Future<List<Map<String, dynamic>>> _searchRxNorm(String query) async {
    try {
      final url = Uri.parse('https://rxnav.nlm.nih.gov/REST/drugs.json?name=$query');
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final drugGroup = data['drugGroup'];

        if (drugGroup != null && drugGroup['conceptGroup'] != null) {
          final results = <Map<String, dynamic>>[];

          for (var group in drugGroup['conceptGroup']) {
            if (group['conceptProperties'] != null) {
              for (var prop in group['conceptProperties']) {
                final medName = prop['name']?.toString() ?? '';
                final rxcui = prop['rxcui']?.toString() ?? '';

                if (medName.isNotEmpty) {
                  final parsedName = _parseMedicationName(medName);

                  results.add({
                    'name': parsedName['name'] ?? medName,
                    'genericName': parsedName['genericName'] ?? medName,
                    'dosageOptions': [
                      {
                        'strength': parsedName['strength'] ?? '?',
                        'form': parsedName['form'] ?? 'Tablet',
                        'unit': _getUnitFromForm(parsedName['form'] ?? 'Tablet'),
                      }
                    ],
                    'defaultDosage': {
                      'strength': parsedName['strength'] ?? '?',
                      'form': parsedName['form'] ?? 'Tablet',
                      'unit': _getUnitFromForm(parsedName['form'] ?? 'Tablet'),
                    },
                    'category': parsedName['category'] ?? 'Other',
                    'commonUses': _getCommonUsesForCategory(parsedName['category'] ?? 'Other'),
                    'frequencyOptions': _getFrequencyForForm(parsedName['form'] ?? 'Tablet'),
                    'commonDosage': _getCommonDosage(parsedName['form'] ?? 'Tablet'),
                    'requiresMeal': _requiresMeal(parsedName['name'] ?? '', parsedName['category'] ?? 'Other'),
                    'source': 'api',
                    'rxNormName': medName,
                    'rxcui': rxcui,
                  });
                }
              }
            }
          }

          return results.take(15).toList();
        }
      }

      // If drugs.json returned nothing, try approximate term search for better partial matching
      final approxUrl = Uri.parse('https://rxnav.nlm.nih.gov/REST/approximateTerm.json?term=$query&maxEntries=5');
      final approxResponse = await http.get(approxUrl);
      if (approxResponse.statusCode == 200) {
        final approxData = json.decode(approxResponse.body);
        final candidates = approxData['approximateGroup']?['candidate'];
        if (candidates != null && candidates is List && candidates.isNotEmpty) {
          final results = <Map<String, dynamic>>[];
          // Take the top candidate and get its groups
          final bestRxcui = candidates[0]['rxcui'];
          if (bestRxcui != null) {
            final detailUrl = Uri.parse('https://rxnav.nlm.nih.gov/REST/rxcui/$bestRxcui/properties.json');
            final detailResponse = await http.get(detailUrl);
            if (detailResponse.statusCode == 200) {
              final detailData = json.decode(detailResponse.body);
              final props = detailData['properties'];
              if (props != null) {
                final medName = props['name']?.toString() ?? '';
                if (medName.isNotEmpty) {
                   final parsedName = _parseMedicationName(medName);
                   results.add({
                    'name': parsedName['name'] ?? medName,
                    'genericName': parsedName['genericName'] ?? medName,
                    'dosageOptions': [
                      {
                        'strength': parsedName['strength'] ?? '?',
                        'form': parsedName['form'] ?? 'Tablet',
                        'unit': _getUnitFromForm(parsedName['form'] ?? 'Tablet'),
                      }
                    ],
                    'defaultDosage': {
                      'strength': parsedName['strength'] ?? '?',
                      'form': parsedName['form'] ?? 'Tablet',
                      'unit': _getUnitFromForm(parsedName['form'] ?? 'Tablet'),
                    },
                    'category': parsedName['category'] ?? 'Other',
                    'commonUses': _getCommonUsesForCategory(parsedName['category'] ?? 'Other'),
                    'frequencyOptions': _getFrequencyForForm(parsedName['form'] ?? 'Tablet'),
                    'commonDosage': _getCommonDosage(parsedName['form'] ?? 'Tablet'),
                    'requiresMeal': _requiresMeal(parsedName['name'] ?? '', parsedName['category'] ?? 'Other'),
                    'source': 'api_approx',
                    'rxNormName': medName,
                    'rxcui': bestRxcui,
                  });
                }
              }
            }
          }
          return results;
        }
      }
    } catch (e) {
      // Return empty list on error
    }

    return [];
  }

  // Helper function to determine unit from form
  static String _getUnitFromForm(String form) {
    final lowerForm = form.toLowerCase();

    if (lowerForm.contains('cream') ||
        lowerForm.contains('ointment') ||
        lowerForm.contains('lotion') ||
        lowerForm.contains('gel') ||
        lowerForm.contains('topical')) {
      return 'g';
    } else if (lowerForm.contains('tablet') || lowerForm.contains('capsule')) {
      return 'mg';
    } else if (lowerForm.contains('syrup') || lowerForm.contains('suspension')) {
      return 'ml';
    } else if (lowerForm.contains('solution') && !lowerForm.contains('topical')) {
      return 'ml';
    } else if (lowerForm.contains('inhaler')) {
      return 'puff';
    } else if (lowerForm.contains('drops')) {
      return 'drop';
    } else if (lowerForm.contains('suppository')) {
      return 'unit';
    }

    return 'mg';
  }

  // Helper for common uses
  static List<String> _getCommonUsesForCategory(String category) {
    final lowerCategory = category.toLowerCase();

    if (lowerCategory.contains('antifungal') || lowerCategory.contains('fungal')) {
      return ['Fungal Infections', 'Skin Infections', 'Athlete\'s Foot', 'Ringworm', 'Yeast Infections'];
    } else if (lowerCategory.contains('pain') || lowerCategory.contains('analgesic')) {
      return ['Pain', 'Fever', 'Inflammation', 'Headache', 'Arthritis'];
    } else if (lowerCategory.contains('antibiotic') || lowerCategory.contains('antibacterial')) {
      return ['Bacterial Infections'];
    } else if (lowerCategory.contains('allergy') || lowerCategory.contains('antihistamine')) {
      return ['Allergies', 'Hay Fever', 'Itching', 'Hives'];
    } else if (lowerCategory.contains('gastrointestinal') || lowerCategory.contains('acid')) {
      return ['Acid Reflux', 'GERD', 'Heartburn', 'Ulcers'];
    } else if (lowerCategory.contains('vitamin') || lowerCategory.contains('supplement')) {
      return ['Nutritional Deficiency', 'General Health'];
    } else if (lowerCategory.contains('cholesterol') || lowerCategory.contains('lipid')) {
      return ['High Cholesterol', 'Heart Health'];
    } else if (lowerCategory.contains('thyroid')) {
      return ['Hypothyroidism', 'Thyroid Disorders'];
    } else if (lowerCategory.contains('diabetes')) {
      return ['Type 2 Diabetes', 'Blood Sugar Control'];
    } else if (lowerCategory.contains('topical') || lowerCategory.contains('skin')) {
      return ['Skin Conditions', 'Topical Infections', 'Dermatological Issues'];
    }

    return ['As directed'];
  }

  // Helper for frequency
  static List<String> _getFrequencyForForm(String form) {
    final lowerForm = form.toLowerCase();

    if (lowerForm.contains('cream') ||
        lowerForm.contains('ointment') ||
        lowerForm.contains('lotion') ||
        lowerForm.contains('gel')) {
      return ['Twice daily', 'Once daily', 'Three times daily'];
    } else if (lowerForm.contains('tablet') || lowerForm.contains('capsule')) {
      return ['Once daily', 'Twice daily', 'Three times daily', 'Four times daily', 'As needed'];
    } else if (lowerForm.contains('inhaler') || lowerForm.contains('spray')) {
      return ['As needed', 'Twice daily', 'Four times daily'];
    }

    return ['Once daily', 'Twice daily', 'Three times daily'];
  }

  // Helper for common dosage
  static String _getCommonDosage(String form) {
    final lowerForm = form.toLowerCase();

    if (lowerForm.contains('cream') ||
        lowerForm.contains('ointment') ||
        lowerForm.contains('lotion')) {
      return 'Apply thin layer to affected area';
    } else if (lowerForm.contains('tablet') || lowerForm.contains('capsule')) {
      return 'Take as directed with water';
    } else if (lowerForm.contains('syrup') || lowerForm.contains('suspension')) {
      return 'Take as directed using measuring device';
    } else if (lowerForm.contains('inhaler')) {
      return 'Inhale as directed';
    } else if (lowerForm.contains('drops')) {
      return 'Apply drops as directed';
    }

    return 'Dosage as directed by physician';
  }

  // Helper for requiresMeal
  static bool _requiresMeal(String name, String category) {
    final lowerName = name.toLowerCase();
    final lowerCategory = category.toLowerCase();

    // Medications that require food
    if (lowerName.contains('metformin') ||
        lowerName.contains('ibuprofen') ||
        lowerName.contains('aspirin') ||
        lowerName.contains('naproxen') ||
        lowerName.contains('diclofenac') ||
        lowerName.contains('omeprazole') ||
        lowerName.contains('pantoprazole') ||
        lowerName.contains('esomeprazole') ||
        lowerCategory.contains('diabetes') ||
        lowerName.contains('vitamin') && (lowerName.contains('d') || lowerName.contains('iron') || lowerName.contains('calcium'))) {
      return true;
    }

    // Topical medications don't require meals
    if (lowerCategory.contains('topical') ||
        lowerCategory.contains('skin') ||
        lowerName.contains('cream') ||
        lowerName.contains('ointment') ||
        lowerName.contains('lotion')) {
      return false;
    }

    // Medications that should be on empty stomach
    if (lowerName.contains('levothyroxine') ||
        lowerName.contains('thyroxine') ||
        lowerName.contains('alendronate') ||
        lowerName.contains('risedronate') ||
        lowerName.contains('ciprofloxacin') ||
        lowerName.contains('levofloxacin')) {
      return false;
    }

    return false;
  }

  static Future<Map<String, dynamic>> _getAPIDetails(String name) async {
    try {
      // Try to get more details from RxNorm
      final url = Uri.parse('https://rxnav.nlm.nih.gov/REST/drugs.json?name=$name');
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final drugGroup = data['drugGroup'];

        if (drugGroup != null && drugGroup['conceptGroup'] != null) {
          // Find the most relevant result
          for (var group in drugGroup['conceptGroup']) {
            if (group['conceptProperties'] != null &&
                group['conceptProperties'].isNotEmpty) {

              final prop = group['conceptProperties'][0];
              final medName = prop['name']?.toString() ?? name;
              final parsedName = _parseMedicationName(medName);

              return {
                'name': parsedName['name'] ?? name,
                'genericName': parsedName['genericName'] ?? name,
                'dosageOptions': [
                  {
                    'strength': parsedName['strength'] ?? '?',
                    'form': parsedName['form'] ?? 'Tablet',
                    'unit': _getUnitFromForm(parsedName['form'] ?? 'Tablet'),
                  }
                ],
                'defaultDosage': {
                  'strength': parsedName['strength'] ?? '?',
                  'form': parsedName['form'] ?? 'Tablet',
                  'unit': _getUnitFromForm(parsedName['form'] ?? 'Tablet'),
                },
                'category': parsedName['category'] ?? 'Other',
                'commonUses': _getCommonUsesForCategory(parsedName['category'] ?? 'Other'),
                'frequencyOptions': _getFrequencyForForm(parsedName['form'] ?? 'Tablet'),
                'commonDosage': _getCommonDosage(parsedName['form'] ?? 'Tablet'),
                'requiresMeal': _requiresMeal(parsedName['name'] ?? '', parsedName['category'] ?? 'Other'),
                'source': 'api',
              };
            }
          }
        }
      }
    } catch (e) {
      // Return empty map on error
    }

    return {};
  }

  // Helper to parse medication name and extract details
  static Map<String, String> _parseMedicationName(String fullName) {
    final result = <String, String>{};
    final lowerName = fullName.toLowerCase();

    // Extract name (skip numeric prefixes like "12 Hour" or "24")
    final words = lowerName.split(' ');
    String name = words[0];
    
    // List of technical/junk words to skip when identifying the medication name
    final forbiddenWords = {
      'nda', 'anda', 'hr', 'hrs', 'hour', 'hours', 'usp', 'bp', 'ip', 'mg', 'g', 'ml', 'mcg',
      'extended', 'release', 'delayed', 'sustained', 'coated', 'film', 'oral', 'tablet', 'capsule'
    };
    
    for (var word in words) {
      // Remove special chars to check content
      String cleanWord = word.replaceAll(RegExp(r'[^\w]'), '').toLowerCase();
      
      // Skip if empty, starts with digit, is shorter than 2 chars, or is a forbidden technical word
      if (cleanWord.isNotEmpty && 
          !RegExp(r'^\d').hasMatch(cleanWord) && 
          cleanWord.length > 1 &&
          !forbiddenWords.contains(cleanWord)) {
        name = word;
        break;
      }
    }

    // Clean up name: remove non-word chars and digits
    // This ensures we don't get "Tab1" or "Name123"
    name = name.replaceAll(RegExp(r'[^\w\s]'), ''); // Keep spaces if we took multiple words? No, we took one word.
    name = name.replaceAll(RegExp(r'\d'), ''); // Remove digits
    
    // Capitalize first letter
    if (name.isNotEmpty) {
      name = name[0].toUpperCase() + name.substring(1).toLowerCase();
    }
    
    result['name'] = name;

    // Extract strength
    String? strength;
    final strengthPatterns = [
      RegExp(r'(\d+(\.\d+)?\s*(mg|g|mcg|IU|%|mL|ML|mg\/ml|mg\/g|mg\/mL|mcg\/mL)\b)', caseSensitive: false),
      RegExp(r'(\d+(\.\d+)?%)', caseSensitive: false),
    ];
    
    for (var pattern in strengthPatterns) {
      final match = pattern.firstMatch(lowerName);
      if (match != null) {
        strength = match.group(0);
        break;
      }
    }
    
    if (strength != null) {
      result['strength'] = strength;
    }

    // Form detection
    String form = 'Tablet';
    if (lowerName.contains('topical cream') ||
        (lowerName.contains('cream') && lowerName.contains('topical'))) {
      form = 'Cream';
    } else if (lowerName.contains('cream')) {
      form = 'Cream';
    } else if (lowerName.contains('ointment')) {
      form = 'Ointment';
    } else if (lowerName.contains('lotion')) {
      form = 'Lotion';
    } else if (lowerName.contains('solution')) {
      form = 'Solution';
    } else if (lowerName.contains('drops')) {
      form = 'Drops';
    } else if (lowerName.contains('syrup') || lowerName.contains('suspension')) {
      form = 'Syrup';
    } else if (lowerName.contains('capsule')) {
      form = 'Capsule';
    } else if (lowerName.contains('injection') || lowerName.contains('injectable')) {
      form = 'Injection';
    } else if (lowerName.contains('inhaler') || lowerName.contains('aerosol')) {
      form = 'Inhaler';
    } else if (lowerName.contains('spray')) {
      form = 'Spray';
    } else if (lowerName.contains('suppository')) {
      form = 'Suppository';
    }

    result['form'] = form;

    // Category detection
    String category = 'Other';
    final lowerMedName = name.toLowerCase();

    if (lowerName.contains('paracetamol') || lowerName.contains('acetaminophen') ||
        lowerName.contains('ibuprofen') || lowerName.contains('naproxen') ||
        lowerName.contains('aspirin') || lowerName.contains('diclofenac')) {
      category = 'Pain Relief';
    } else if (lowerName.contains('amoxicillin') || lowerName.contains('penicillin') ||
        lowerName.contains('cephalexin') || lowerName.contains('azithromycin') ||
        lowerName.contains('doxycycline') || lowerName.contains('ciprofloxacin')) {
      category = 'Antibiotics';
    } else if (lowerName.contains('metformin') || lowerName.contains('insulin') ||
        lowerName.contains('glipizide') || lowerName.contains('glyburide')) {
      category = 'Diabetes';
    } else if (lowerName.contains('cetirizine') || lowerName.contains('loratadine') ||
        lowerName.contains('fexofenadine') || lowerName.contains('antihistamine') ||
        lowerName.contains('chlorpheniramine') || lowerName.contains('diphenhydramine')) {
      category = 'Allergy';
    } else if (lowerName.contains('omeprazole') || lowerName.contains('pantoprazole') ||
        lowerName.contains('esomeprazole') || lowerName.contains('ranitidine')) {
      category = 'Gastrointestinal';
    } else if (lowerName.contains('vitamin') || lowerName.contains('calcium') ||
        lowerName.contains('iron') || lowerName.contains('magnesium')) {
      category = 'Vitamins';
    } else if (lowerName.contains('statin') || lowerName.contains('simvastatin') ||
        lowerName.contains('atorvastatin') || lowerName.contains('rosuvastatin')) {
      category = 'Cholesterol';
    } else if (lowerName.contains('thyroxine') || lowerName.contains('levothyroxine')) {
      category = 'Thyroid';
    } else if (lowerMedName.contains('clotrimazole') ||
        lowerMedName.contains('miconazole') ||
        lowerMedName.contains('ketoconazole') ||
        lowerName.contains('alprazolam') ||
        lowerName.contains('xanax') ||
        lowerName.contains('diazepam') ||
        lowerName.contains('lorazepam') ||
        lowerName.contains('antifungal')) {
      category = (lowerName.contains('clot') || lowerName.contains('azole')) ? 'Antifungal' : 'Anxiety / Sedative';
    } else if (lowerName.contains('cream') || lowerName.contains('ointment') ||
        lowerName.contains('lotion') || lowerName.contains('topical') ||
        lowerName.contains('gel')) {
      category = 'Topical / Skin';
    }

    result['category'] = category;
    
    // Use the cleaned name as the generic name, NOT the full string provided by the API
    // This stops "acetaminophen 250 MG..." from being set as the generic name
    result['genericName'] = name;

    return result;
  }

  static Map<String, dynamic> _createBasicMedication(String name) {
    return {
      'name': name,
      'genericName': name,
      'dosageOptions': [
        {'strength': '?', 'form': 'Tablet', 'unit': 'mg'},
      ],
      'defaultDosage': {'strength': '?', 'form': 'Tablet', 'unit': 'mg'},
      'category': 'Other',
      'commonUses': [],
      'frequencyOptions': ['Once daily', 'Twice daily', 'Three times daily'],
      'commonDosage': 'As directed',
      'requiresMeal': false,
      'source': 'basic',
    };
  }

  // ==================== DEBUG FUNCTIONS ====================

  static void printAllMedicationNames() {
    print("=== ALL MEDICATIONS IN DATABASE ===");
    print("Local medications: ${_localMedications.length}");

    if (_databaseService.isLoaded) {
      print("JSON database medications: ${_databaseService.count}");
      print("Total: ${_localMedications.length + _databaseService.count}");
    } else {
      print("Total: ${_localMedications.length} (JSON database not loaded)");
    }

    print("\nLocal medications:");
    for (var i = 0; i < _localMedications.length; i++) {
      final med = _localMedications[i];
      print("${i + 1}. ${med['name']} (${med['genericName']}) - ${med['category']}");
    }

    if (_databaseService.isLoaded) {
      print("\nJSON database sample (first 10):");
      final dbMeds = _databaseService.getAllMedications().take(10);
      var count = 1;
      for (var med in dbMeds) {
        print("${count++}. ${med['name']} (${med['genericName']}) - ${med['category']}");
      }
    }

    print("===================================");
  }

  static Future<void> testSearch(String query) async {
    print("=== TESTING SEARCH FOR: '$query' ===");
    final results = await searchMedications(query);
    print("Found ${results.length} results");
    for (var med in results) {
      print("  - ${med['name']} (${med['category']}) [${med['source']}]");
    }
    print("===================================");
  }

  // DEBUG: Test search matching
  static void debugSearchTest(String query) {
    final lowerQuery = query.toLowerCase();
    print("\n=== DEBUG SEARCH TEST: '$query' ===");

    int matches = 0;
    for (var med in _localMedications) {
      final name = med['name']?.toString() ?? '';
      final generic = med['genericName']?.toString() ?? '';

      final matchesTest = _improvedMatchesSearch(med, lowerQuery);

      if (matchesTest) {
        matches++;
        print("  ✓ MATCH: $name ($generic)");
      }
    }

    print("Local matches: $matches");

    if (_databaseService.isLoaded) {
      final dbMatches = _databaseService.searchMedications(query).length;
      print("Database matches: $dbMatches");
      print("Total matches: ${matches + dbMatches}");
    }

    print("===================================\n");
  }

  // Make sure getAllLocalMedicationNames() includes all names
  static List<String> getAllLocalMedicationNames() {
    final allNames = <String>{};
    for (var med in _localMedications) {
      final name = med['name']?.toString() ?? '';
      final genericName = med['genericName']?.toString() ?? '';

      if (name.isNotEmpty) allNames.add(name);
      if (genericName.isNotEmpty) allNames.add(genericName);
    }

    if (_databaseService.isLoaded) {
      final dbMeds = _databaseService.getAllMedications();
      for (var med in dbMeds) {
        final name = med['name']?.toString() ?? '';
        final genericName = med['genericName']?.toString() ?? '';

        if (name.isNotEmpty) allNames.add(name);
        if (genericName.isNotEmpty) allNames.add(genericName);
      }
    }

    return allNames.toList();
  }

  static void testMatching(String text) {
    print("=== TESTING MATCHING FOR TEXT ===");
    print("Text: '$text'");

    final lowerText = text.toLowerCase();
    final allNames = getAllLocalMedicationNames();

    print("Checking against ${allNames.length} medication names:");

    int matches = 0;
    for (var medication in allNames) {
      if (lowerText.contains(medication.toLowerCase()) ||
          medication.toLowerCase().contains(lowerText)) {
        matches++;
        print("  ✓ MATCH: '$medication' found in text");
      }
    }

    if (matches == 0) {
      print("  ✗ NO MATCHES FOUND");
    }

    print("===================================");
  }

  // Clear cache (useful for testing or memory management)
  static void clearCache() {
    _cache.clear();
  }

  // Check if a medication exists in local database
  static bool isLocalMedication(String name) {
    final lowerName = name.toLowerCase();
    return _localMedications.any((med) =>
    (med['name']?.toString().toLowerCase() ?? '') == lowerName ||
        (med['genericName']?.toString().toLowerCase() ?? '') == lowerName);
  }

  // Get similar medications (for suggestions)
  static List<String> getSimilarMedications(String name) {
    final lowerName = name.toLowerCase();
    final similar = <String>[];

    // Check for partial matches
    for (var med in _localMedications) {
      final medName = med['name']?.toString().toLowerCase() ?? '';
      final genericName = med['genericName']?.toString().toLowerCase() ?? '';

      if (medName.contains(lowerName) || genericName.contains(lowerName)) {
        similar.add(med['name'] as String);
      }
    }

    // Check database if loaded
    if (_databaseService.isLoaded) {
      final dbResults = _databaseService.searchMedications(name);
      for (var med in dbResults) {
        if (similar.length >= 10) break;
        final medName = med['name']?.toString() ?? '';
        if (!similar.contains(medName)) {
          similar.add(medName);
        }
      }
    }

    // Limit to 10 suggestions
    return similar.take(10).toList();
  }

  // Get medication statistics
  static Map<String, dynamic> getStatistics() {
    return {
      'localMedications': _localMedications.length,
      'databaseMedications': _databaseService.isLoaded ? _databaseService.count : 0,
      'totalCacheEntries': _cache.length,
      'databaseLoaded': _databaseService.isLoaded,
    };
  }
}