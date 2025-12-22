import 'dart:convert';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:flutter/foundation.dart';

class AiMedicationService {
  // IMPORTANT: The user should provide their own API key here
  static const String _apiKey = 'AIzaSyD6FfDRriJ-J1G9sQ6UvGejXaENEm-fyJY';
  
  static final _model = GenerativeModel(
    model: 'gemini-2.5-flash', // Using stable 1.5 flash for high reliability
    apiKey: _apiKey,
  );

  /// Search for a medication using AI when local/API results are insufficient.
  /// Returns a structured map compatible with MedicationDatabaseEntry.
  static Future<List<Map<String, dynamic>>> smartSearch(String query) async {
    if (_apiKey.startsWith('REPLACE') || _apiKey.isEmpty) {
      if (kDebugMode) print('AI Search skipped: No API Key');
      return [];
    }

    try {
      final prompt = '''
      You are a specialized medical assistant. Search for information about the medication high-lighted below.
      
      Medication Query: "$query"
      
      Return a JSON array of medications matching this query. 
      IMPORTANT: Always identify the Generic Name correctly. For example, if searching for "Tamiflu", the genericName should be "Oseltamivir". If searching for "Panadol", genericName is "Paracetamol".
      
      Even if the name is slightly misspelled, provide the most likely intended medication.
      
      Each object must follow this format:
      {
        "name": "Brand Name",
        "genericName": "Generic Name",
        "category": "e.g., Pain Relief, Cardiovascular, etc.",
        "description": "Brief description of the medication.",
        "commonUses": ["Use 1", "Use 2"],
        "defaultDosage": {
          "strength": "e.g., 500 mg",
          "form": "e.g., Tablet, Capsule, Liquid",
          "unit": "e.g., mg, ml"
        },
        "dosageOptions": [
          {"strength": "500 mg", "form": "Tablet", "unit": "mg"},
          {"strength": "250 mg", "form": "Tablet", "unit": "mg"}
        ],
        "frequencyOptions": ["Once daily", "Twice daily", "As needed"],
        "requiresMeal": true/false,
        "source": "ai_generated"
      }
      
      Return ONLY the raw JSON array. No markdown, no explanation.
      ''';

      final content = [Content.text(prompt)];
      final response = await _model.generateContent(content);
      
      if (response.text == null) return [];
      
      // Clean the response (remove ```json and ```)
      String cleanJson = response.text!.replaceAll('```json', '').replaceAll('```', '').trim();
      
      final List<dynamic> decoded = json.decode(cleanJson);
      return List<Map<String, dynamic>>.from(decoded);
    } catch (e) {
      if (kDebugMode) print('AI Search Error: $e');
      return [];
    }
  }

  /// Use AI to extract medication information from raw OCR text.
  static Future<List<Map<String, dynamic>>> extractMedicationFromOcr(String ocrText) async {
    if (_apiKey.startsWith('REPLACE') || _apiKey.isEmpty) {
      throw Exception('AI_API_KEY_MISSING');
    }

    try {
      final prompt = '''
      Analyze the raw OCR text extracted from a medication label and identify the medication(s) mentioned.
      The text might be messy, out of order, or contain unrelated information like pharmacy names, patient names, or barcodes.
      
      Raw OCR Text:
      "$ocrText"
      
      Task:
      1. Identify the primary medication name (Brand or Generic).
      2. If it's a brand name, find the generic equivalent.
      3. Extract the strength (e.g., 500mg, 10mg/5ml).
      4. Identify the form (e.g., Tablet, Capsule, Liquid).
      
      Return a JSON array of objects. Even if you only find one medication, return it as an array.
      If NO medication is found, return an empty array [].
      
      Format:
      {
        "name": "Brand Name",
        "genericName": "Generic Name",
        "category": "Medical category",
        "description": "Short description",
        "commonUses": ["Use 1", "Use 2"],
        "defaultDosage": {
          "strength": "e.g., 500 mg",
          "form": "e.g., Tablet",
          "unit": "mg"
        },
        "dosageOptions": [
          {"strength": "...", "form": "...", "unit": "..."}
        ],
        "frequencyOptions": ["Once daily", "..."],
        "requiresMeal": true/false,
        "source": "ocr_ai_analysis"
      }
      
      Return ONLY raw JSON. No markdown.
      ''';

      final content = [Content.text(prompt)];
      final response = await _model.generateContent(content);
      
      if (response.text == null) {
        // API returned but no text - likely empty result
        return [];
      }
      
      String cleanJson = response.text!.replaceAll('```json', '').replaceAll('```', '').trim();
      if (cleanJson.isEmpty) return [];
      
      final dynamic decoded = json.decode(cleanJson);
      if (decoded is List) {
        return List<Map<String, dynamic>>.from(decoded);
      } else if (decoded is Map) {
        return [Map<String, dynamic>.from(decoded)];
      }
      return [];
    } catch (e) {
      final errorMsg = e.toString().toLowerCase();
      
      // Check for specific API errors
      if (errorMsg.contains('quota') || 
          errorMsg.contains('limit') || 
          errorMsg.contains('429') ||
          errorMsg.contains('resource exhausted')) {
        if (kDebugMode) print('AI OCR Analysis Error: API quota exceeded');
        throw Exception('AI_QUOTA_EXCEEDED: The AI service has reached its usage limit. Please try again later.');
      } else if (errorMsg.contains('api key') || 
                 errorMsg.contains('unauthorized') || 
                 errorMsg.contains('401')) {
        if (kDebugMode) print('AI OCR Analysis Error: Invalid API key');
        throw Exception('AI_AUTH_ERROR: AI service authentication failed.');
      } else if (errorMsg.contains('network') || 
                 errorMsg.contains('connection')) {
        if (kDebugMode) print('AI OCR Analysis Error: Network issue');
        throw Exception('AI_NETWORK_ERROR: Network connection failed. Check your internet.');
      } else if (errorMsg.contains('overloaded') || 
                 errorMsg.contains('unavailable') || 
                 errorMsg.contains('503')) {
        if (kDebugMode) print('AI OCR Analysis Error: Server overloaded');
        throw Exception('AI_SERVER_BUSY: The AI server is currently too busy to handle this request. Please try again in a few seconds.');
      }
      
      // Generic error - could be JSON parsing or other issues
      if (kDebugMode) print('AI OCR Analysis Error: $e');
      throw Exception('AI_GENERIC_ERROR: Unable to analyze the image. Please try again.');
    }
  }

  /// Check if the AI service is ready for use (API key check)
  static bool get isReady => _apiKey != 'AIzaSyD6FfDRriJ-J1G9sQ6UvGejXaENEm-fyJY';
}
