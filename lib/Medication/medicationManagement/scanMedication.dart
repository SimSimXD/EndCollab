import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import '../../services/ai_medication_service.dart';

class MedicationOCRService {
  final TextRecognizer _textRecognizer;
  final ImagePicker _imagePicker;

  // Configuration
  static const bool _debugMode = true;

  MedicationOCRService()
      : _textRecognizer = TextRecognizer(script: TextRecognitionScript.latin),
        _imagePicker = ImagePicker();

  // ==================== CAMERA & IMAGE HANDLING ====================

  Future<XFile?> pickImageFromCamera() async {
    try {
      final file = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 90,
        maxWidth: 1600,
        maxHeight: 1200,
        preferredCameraDevice: CameraDevice.rear,
      );
      return file;
    } catch (e) {
      _debugPrint("Camera error: $e");
      rethrow;
    }
  }

  Future<String?> extractTextFromImage(File imageFile) async {
    try {
      final inputImage = InputImage.fromFile(imageFile);
      final recognizedText = await _textRecognizer.processImage(inputImage);

      if (recognizedText.blocks.isEmpty) {
        return null;
      }

      final textBlocks = recognizedText.blocks
          .where((block) => block.text.isNotEmpty)
          .map((block) => block.text)
          .toList();

      return textBlocks.join('\n');
    } catch (e) {
      _debugPrint("OCR extraction error: $e");
      rethrow;
    }
  }

  // ==================== TEST METHOD ====================

  Future<List<Map<String, dynamic>>> testWithText(String text) async {
    _debugPrint("=== TESTING WITH AI OCR (PURE): '$text' ===");
    
    // USE AI AS THE SOLE ENGINE
    final aiResults = await AiMedicationService.extractMedicationFromOcr(text);
    
    // Add metadata for consistent UI handling
    for (var res in aiResults) {
      res['matchConfidence'] = 0.99; // Pure AI recognition is high confidence
      res['matchType'] = 'pure_ai_ocr';
    }

    return aiResults;
  }

  // ==================== MAIN DETECTION PIPELINE ====================

  Future<List<Map<String, dynamic>>?> detectAndSearchMedication() async {
    try {
      _debugPrint("=== STARTING PURE AI DETECTION ===");
      final image = await pickImageFromCamera();
      if (image == null) return null;

      final rawText = await extractTextFromImage(File(image.path));
      if (rawText == null || rawText.isEmpty) {
        _debugPrint("No visible text found on label");
        return [];
      }

      _debugPrint("Label Text: $rawText");

      // Recognition happens entirely in the cloud via Gemini
      final aiResults = await AiMedicationService.extractMedicationFromOcr(rawText);
      
      _debugPrint("AI detected ${aiResults.length} medications");

      // Prepare results for UI
      for (var res in aiResults) {
        res['matchConfidence'] = 0.99;
        res['matchType'] = 'pure_ai_ocr';
        res['source'] = 'ai_vision_scan';
      }

      return aiResults;
    } catch (e) {
      _debugPrint("Recognition error: $e");
      
      // Check if this is an AI-specific error that should be shown to user
      final errorString = e.toString();
      if (errorString.contains('AI_QUOTA_EXCEEDED') ||
          errorString.contains('AI_NETWORK_ERROR') ||
          errorString.contains('AI_AUTH_ERROR') ||
          errorString.contains('AI_GENERIC_ERROR') ||
          errorString.contains('AI_API_KEY_MISSING')) {
        // Re-throw AI errors so they can be caught and displayed properly
        rethrow;
      }
      
      // For other errors (like camera/OCR errors), return empty
      return [];
    }
  }

  void _debugPrint(String message) {
    if (_debugMode) debugPrint("AI_SCAN: $message");
  }

  void dispose() {
    _textRecognizer.close();
  }
}