import 'dart:async';
import 'package:care_companion/Medication/medicationManagement/scanMedication.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '../../database/medication_database.dart';
import '../../services/ai_medication_service.dart';
import '../../services/app_localizations.dart';
import '../../services/enhanced_medication_service.dart';
import '../medicationModel.dart';
import 'addCategory.dart';
import 'addForm.dart';
import 'package:provider/provider.dart';
import '../../services/text_size_provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AddMedicationNamePage extends StatefulWidget {
  final String? targetUserId;

  const AddMedicationNamePage({super.key, this.targetUserId});

  @override
  State<AddMedicationNamePage> createState() => _AddMedicationNamePageState();
}

class _AddMedicationNamePageState extends State<AddMedicationNamePage> {
  final TextEditingController searchCtrl = TextEditingController();
  List<MedicationDatabaseEntry> searchResults = [];
  Timer? _debounce;
  bool isLoading = true;
  bool _isProcessingImage = false;
  String errorMessage = '';
  bool showManualAddOption = false;
  String _lastSearchQuery = '';
  Set<String> _existingMedicationNames = {};

  // OCR Service
  late final MedicationOCRService _ocrService;

  @override
  void initState() {
    super.initState();
    _ocrService = MedicationOCRService();
    _initializeData();
    searchCtrl.addListener(_onSearchChanged);

    // DEBUG LOGGING ON START
    WidgetsBinding.instance.addPostFrameCallback((_) async {
       // ... (debug code)
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    searchCtrl.removeListener(_onSearchChanged);
    searchCtrl.dispose();
    _ocrService.dispose();
    super.dispose();
  }

  Future<void> _initializeData() async {
    await _fetchExistingMedications();
    await _loadPopularMedications();
  }

  Future<void> _fetchExistingMedications() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      final userId = widget.targetUserId ?? user.uid;

      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('medications')
          .get();

      setState(() {
        _existingMedicationNames = snapshot.docs
            .map((doc) => (doc.data()['name'] as String?)?.trim().toLowerCase() ?? "")
            .where((name) => name.isNotEmpty)
            .toSet();
      });
    } catch (e) {
      print("Error fetching existing medications: $e");
    }
  }

  // Load popular medications from local database
  Future<void> _loadPopularMedications() async {
    setState(() => isLoading = true);
    try {
      final results = await EnhancedMedicationService.searchMedications("");
      var databaseEntries = results.map((map) => MedicationDatabaseEntry.fromMap(map)).toList();

      // No filtering here, UI will check _existingMedicationNames to show 'Added' status
      databaseEntries.sort((a, b) {
        bool isAddedA = _existingMedicationNames.contains(a.name.trim().toLowerCase());
        bool isAddedB = _existingMedicationNames.contains(b.name.trim().toLowerCase());
        if (isAddedA == isAddedB) return 0;
        return isAddedA ? 1 : -1;
      });

      setState(() {
        searchResults = databaseEntries;
        isLoading = false;
        showManualAddOption = false;
      });
    } catch (e) {
      setState(() {
        isLoading = false;
        errorMessage = AppLocalizations.of(context)!.translate('failed_load_meds');
      });
    }
  }

  Future<void> _performSearch(String query) async {
    _lastSearchQuery = query;

    setState(() {
      isLoading = true;
      errorMessage = '';
      searchResults = [];
    });

    try {
      // Use local database for INSTANT relevant results when typing
      final results = await EnhancedMedicationService.searchMedications(query);

      if (query != _lastSearchQuery) return;

      var databaseEntries = results.map((map) => MedicationDatabaseEntry.fromMap(map)).toList();
      
      // No filtering here, UI will check _existingMedicationNames to show 'Added' status
      databaseEntries.sort((a, b) {
        bool isAddedA = _existingMedicationNames.contains(a.name.trim().toLowerCase());
        bool isAddedB = _existingMedicationNames.contains(b.name.trim().toLowerCase());
        if (isAddedA == isAddedB) return 0;
        return isAddedA ? 1 : -1;
      });

      setState(() {
        searchResults = databaseEntries;
        isLoading = false;
        showManualAddOption = databaseEntries.isEmpty;
      });

      // If no local results found, automatically trigger AI smart search
      if (databaseEntries.isEmpty && query.length >= 2) {
        await _performAISearch();
      }
    } catch (e) {
      print("Search error: $e");
      setState(() {
        searchResults = [];
        isLoading = false;
        errorMessage = AppLocalizations.of(context)!.translate('search_failed');
        showManualAddOption = true;
      });
    }
  }

  Future<void> _performAISearch() async {
    final query = searchCtrl.text.trim();
    if (query.isEmpty) return;

    setState(() {
      isLoading = true;
    });

    try {
      final results = await AiMedicationService.smartSearch(query);

      if (results.isEmpty) {
        setState(() {
          isLoading = false;
          errorMessage = AppLocalizations.of(context)!.translate('med_not_found_format').replaceFirst('{searchQuery}', query);
        });
        return;
      }

      var databaseEntries = results.map((map) => MedicationDatabaseEntry.fromMap(map)).toList();

      // No filtering here, UI will check _existingMedicationNames to show 'Added' status
      databaseEntries.sort((a, b) {
        bool isAddedA = _existingMedicationNames.contains(a.name.trim().toLowerCase());
        bool isAddedB = _existingMedicationNames.contains(b.name.trim().toLowerCase());
        if (isAddedA == isAddedB) return 0;
        return isAddedA ? 1 : -1;
      });

      setState(() {
        searchResults = databaseEntries;
        isLoading = false;
        showManualAddOption = false;
      });
    } catch (e) {
      setState(() {
        isLoading = false;
        errorMessage = AppLocalizations.of(context)!.translate('ai_service_busy');
      });
    }
  }

  void _onSearchChanged() {
    if (_debounce?.isActive ?? false) _debounce!.cancel();

    _debounce = Timer(const Duration(milliseconds: 500), () async {
      final query = searchCtrl.text.trim();

      if (query.isEmpty) {
        await _loadPopularMedications();
        return;
      }

      await _performSearch(query);
    });
  }

  // ==================== CAMERA INTEGRATION ====================

  Future<void> _handleCameraScan() async {
    print("=== STARTING CAMERA SCAN ===");
    setState(() => _isProcessingImage = true);

    try {
      // Show loading dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: Row(
            children: [
              const CircularProgressIndicator(color: Color(0xFF2E96B2)),
              const SizedBox(width: 15),
              Expanded(
                child: Text(AppLocalizations.of(context)!.translate('processing_image')),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(AppLocalizations.of(context)!.translate('analyzing_label')),
              SizedBox(height: 10),
              Text(
                AppLocalizations.of(context)!.translate('scan_instruction'),
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
        ),
      );

      // Process image - IMPORTANT: Check for null result
      print("Calling detectAndSearchMedication...");
      final results = await _ocrService.detectAndSearchMedication();

      // Check if user cancelled (returns null)
      if (results == null) {
        print("Camera scan was cancelled by user");
        if (context.mounted) Navigator.of(context).pop(); // Close loading dialog
        setState(() => _isProcessingImage = false);
        return; // Just return without showing any dialog
      }

      print("Camera scan returned ${results.length} results");

      // Close loading dialog
      if (context.mounted) Navigator.of(context).pop();

      if (results.isEmpty) {
        print("No results found from camera");
        _showNoResultsDialog();
      } else {
        print("AI detected ${results.length} medications - showing results dialog");
        
        // Show the results dialog instead of auto-navigating
        _showOCRResultsDialog(results);
      }
    } catch (e) {
      print("Camera scan ERROR: $e");

      // Check if context is still valid before popping
      if (context.mounted) {
        Navigator.of(context).pop();

        final errorString = e.toString();

        // Check for specific error types
        if (errorString.contains('AI_QUOTA_EXCEEDED')) {
          _showErrorDialog(
            AppLocalizations.of(context)!.translate('camera_error_daily_limit'),
            AppLocalizations.of(context)!.translate('camera_error_daily_limit_desc')
          );
        } else if (errorString.contains('AI_NETWORK_ERROR')) {
          _showErrorDialog(
            AppLocalizations.of(context)!.translate('camera_error_connection'),
            AppLocalizations.of(context)!.translate('camera_error_connection_desc')
          );
        } else if (errorString.contains('AI_AUTH_ERROR')) {
          _showErrorDialog(
            AppLocalizations.of(context)!.translate('camera_error_service'),
            AppLocalizations.of(context)!.translate('camera_error_service_desc')
          );
        } else if (errorString.contains('AI_SERVER_BUSY')) {
          _showErrorDialog(
            AppLocalizations.of(context)!.translate('camera_error_overloaded'),
            AppLocalizations.of(context)!.translate('camera_error_overloaded_desc')
          );
        } else if (errorString.contains('AI_GENERIC_ERROR')) {
          _showErrorDialog(
            AppLocalizations.of(context)!.translate('camera_error_scan_failed'),
            AppLocalizations.of(context)!.translate('camera_error_scan_failed_desc')
          );
        } else if (!errorString.toLowerCase().contains('cancel')) {
          // Unknown error that's not a cancellation
          _showErrorDialog(AppLocalizations.of(context)!.translate('unknown_error'), AppLocalizations.of(context)!.translate('scan_failed_generic'));
        } else {
          // Cancellation - just log it
          print("Camera operation was cancelled: $e");
        }
      }
    } finally {
      setState(() => _isProcessingImage = false);
    }
  }

  void _showOCRResultsDialog(List<Map<String, dynamic>> results) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        titlePadding: EdgeInsets.only(top: 8, left: 24, right: 24, bottom: 8),
        contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        actionsPadding: EdgeInsets.all(20),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: 20),
            Row(
              children: [
                const Icon(Icons.camera_alt, color: Color(0xFF2E96B2), size: 24),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context)!.translate('detected_meds'),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                    softWrap: true,
                  ),
                ),
              ],
            ),
            SizedBox(height: 8),
            Align(
              alignment: Alignment.topRight,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: Color(0xFF2E96B2).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  AppLocalizations.of(context)!.translate('found_count').replaceFirst('{count}', '${results.length}'),
                  style: TextStyle(
                    color: const Color(0xFF2E96B2),
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          ],
        ),
        // ... rest of your content stays the same
        content: Container(
          width: double.maxFinite,
          constraints: BoxConstraints(maxHeight: 400),
          child: results.isEmpty
              ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline, size: 60, color: Colors.grey[400]),
                SizedBox(height: 16),
                Text(
                  AppLocalizations.of(context)!.translate('no_meds_detected'),
                  style: const TextStyle(fontSize: 16),
                ),
              ],
            ),
          )
              : ListView.builder(
            shrinkWrap: true,
            itemCount: results.length,
            itemBuilder: (context, index) {
              final med = results[index];
              final confidence = med['matchConfidence'] ?? 0.0;
              final matchType = med['matchType'] ?? 'unknown';

              return Card(
                margin: EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: _getCategoryColor(med['category'] ?? 'Other'),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      _getCategoryIcon(med['category'] ?? 'Other'),
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    med['name']?.toString() ?? 'Unknown',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 2),
                      if ((med['genericName']?.toString() ?? '') != '')
                        Text(
                          med['genericName']?.toString() ?? '',
                          style: const TextStyle(fontSize: 14),
                        ),
                      SizedBox(height: 4),
                      Row(
                        children: [
                          _buildConfidenceBadge(confidence),
                          SizedBox(width: 8),
                          _buildMatchTypeBadge(matchType),
                        ],
                      ),
                    ],
                  ),
                  trailing: Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () {
                    Navigator.pop(context);
                    final entry = MedicationDatabaseEntry.fromMap(med);
                    _navigateToAddForm(entry, null, ocrResults: results);
                  },
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context)!.translate('cancel')),
          ),
          if (results.isNotEmpty)
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _showManualAddDialog();
              },
              child: Text(AppLocalizations.of(context)!.translate('add_manually')),
            ),
        ],
      ),
    );
  }

  Widget _buildConfidenceBadge(double confidence) {
    Color color;
    String text;

    if (confidence >= 0.9) {
      color = Colors.green;
      text = AppLocalizations.of(context)!.translate('match_high');
    } else if (confidence >= 0.7) {
      color = Colors.orange;
      text = AppLocalizations.of(context)!.translate('match_medium');
    } else if (confidence >= 0.5) {
      color = Colors.blue;
      text = AppLocalizations.of(context)!.translate('match_low');
    } else {
      color = Colors.grey;
      text = AppLocalizations.of(context)!.translate('match_very_low');
    }

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color),
      ),
      child: Text(
        '$text ${(confidence * 100).toInt()}%',
        style: TextStyle(
          fontSize: 10,
          color: color,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildMatchTypeBadge(String matchType) {
    final Map<String, Map<String, dynamic>> matchTypeConfig = {
      'exact': {'label': AppLocalizations.of(context)!.translate('match_exact'), 'color': Colors.green},
      'contains': {'label': AppLocalizations.of(context)!.translate('match_partial'), 'color': Colors.blue},
      'partial': {'label': AppLocalizations.of(context)!.translate('match_partial'), 'color': Colors.blue},
      'fuzzy': {'label': AppLocalizations.of(context)!.translate('match_similar'), 'color': Colors.orange},
      'fallback': {'label': AppLocalizations.of(context)!.translate('match_fallback'), 'color': Colors.grey},
      'test': {'label': 'Test', 'color': Colors.purple},
      'unknown': {'label': AppLocalizations.of(context)!.translate('match_unknown'), 'color': Colors.grey},
    };

    final config = matchTypeConfig[matchType] ?? matchTypeConfig['unknown']!;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: config['color'].withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: config['color']),
      ),
      child: Text(
        config['label'],
        style: TextStyle(
          fontSize: 10,
          color: config['color'],
        ),
      ),
    );
  }

  void _showNoResultsDialog() {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        elevation: 4,
        child: Container(
          width: MediaQuery.of(context).size.width * 0.85,
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Icon & Title
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.search_off,
                  size: 40,
                  color: Colors.orange,
                ),
              ),

              SizedBox(height: 20),

              // Title
              Text(
                AppLocalizations.of(context)!.translate('no_meds_found_title'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[800],
                ),
                textAlign: TextAlign.center,
              ),

              SizedBox(height: 12),

              // Description
              Text(
                AppLocalizations.of(context)!.translate('no_meds_found_desc'),
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey[600],
                ),
                textAlign: TextAlign.center,
              ),

              SizedBox(height: 24),

              // Options Grid
              Column(
                children: [
                  // Manual Add Button
                  Container(
                    width: double.infinity,
                    margin: EdgeInsets.only(bottom: 12),
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        _showManualAddDialog();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Color(0xFF2E96B2),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: Color(0xFF2E96B2), width: 1.5),
                        ),
                        padding: EdgeInsets.symmetric(vertical: 16, horizontal: 20),
                        elevation: 0,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add_circle_outline, size: 20),
                          SizedBox(width: 10),
                          Text(
                            AppLocalizations.of(context)!.translate('add_manually'),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Retry Camera Button
                  Container(
                    width: double.infinity,
                    margin: EdgeInsets.only(bottom: 12),
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _handleCameraScan();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Color(0xFF2E96B2),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: EdgeInsets.symmetric(vertical: 16, horizontal: 20),
                        elevation: 2,
                        shadowColor: Color(0xFF2E96B2).withOpacity(0.3),
                      ),
                      icon: Icon(Icons.camera_alt, size: 20),
                      label: Text(
                        AppLocalizations.of(context)!.translate('try_camera_again'),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),

                  // Scanning Tips Section
                  SizedBox(height: 16),
                  Container(
                    padding: EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.grey[50],
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey[200]!),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.tips_and_updates_outlined, size: 16, color: Colors.orange[700]),
                            SizedBox(width: 8),
                            Text(
                              AppLocalizations.of(context)!.translate('scanning_tips'),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: Colors.grey[800],
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 8),
                        _buildTipItem(Icons.wb_sunny_outlined, AppLocalizations.of(context)!.translate('tip_lighting')),
                        SizedBox(height: 4),
                        _buildTipItem(Icons.crop_free, AppLocalizations.of(context)!.translate('tip_frame')),
                        SizedBox(height: 4),
                        _buildTipItem(Icons.blur_off, AppLocalizations.of(context)!.translate('tip_steady')),
                      ],
                    ),
                  ),
                ],
              ),

              SizedBox(height: 8),

              // Cancel Button
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  AppLocalizations.of(context)!.translate('cancel'),
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTipItem(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 14, color: Colors.grey[500]),
        SizedBox(width: 8),
        Text(
          text,
          style: TextStyle(fontSize: 12, color: Colors.grey[700]),
        ),
      ],
    );
  }

// Helper method for test buttons
  Widget _buildTestButton(String text, Color color) {
    return ElevatedButton(
      onPressed: () {
        Navigator.pop(context);
        _testWithText(text);
      },
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        elevation: 1,
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12),
      ),
    );
  }

  Future<void> _testWithText(String text) async {
    setState(() => _isProcessingImage = true);

    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: Text(AppLocalizations.of(context)!.translate('test_ocr_title'), style: const TextStyle(fontSize: 20)),
          content: Text(AppLocalizations.of(context)!.translate('test_ocr_content').replaceFirst('{text}', text), style: const TextStyle(fontSize: 16)),
        ),
      );

      print("=== TESTING WITH TEXT: $text ===");
      final results = await _ocrService.testWithText("$text 4mg tablet");

      Navigator.of(context).pop(); // Close test dialog

      if (results.isEmpty) {
        _showErrorDialog(
          AppLocalizations.of(context)!.translate('test_failed_title'),
          AppLocalizations.of(context)!.translate('test_failed_content').replaceFirst('{text}', text)
        );
      } else {
        _showOCRResultsDialog(results);
      }
    } catch (e) {
      Navigator.of(context).pop();
      _showErrorDialog(
        AppLocalizations.of(context)!.translate('test_error_title'),
        AppLocalizations.of(context)!.translate('test_error_content').replaceFirst('{error}', e.toString())
      );
    } finally {
      setState(() => _isProcessingImage = false);
    }
  }

  void _showErrorDialog(String title, String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: Container(
          constraints: BoxConstraints(maxWidth: 340),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 20,
                offset: Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(height: 28),

              // Icon with background
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.error_outline_rounded,
                  color: Colors.red.shade600,
                  size: 48,
                ),
              ),

              SizedBox(height: 20),

              // Title
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey[900],
                    letterSpacing: -0.5,
                  ),
                ),
              ),

              SizedBox(height: 16),

              // Message
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: RichText(
                  textAlign: TextAlign.center,
                  text: TextSpan(
                    style: TextStyle(
                      fontSize: 18,
                      color: Colors.grey[700],
                      height: 1.6,
                    ),
                    children: _buildMessageSpans(message),
                  ),
                ),
              ),

              SizedBox(height: 28),

              // Button
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Color(0xFF2E96B2),
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: Text(
                      AppLocalizations.of(context)!.translate('got_it'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
              ),

              SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  List<TextSpan> _buildMessageSpans(String message) {
    final spans = <TextSpan>[];

    // Split by newlines and handle each line
    final lines = message.split('\n');

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];

      // Check for phrases to make bold
      final limitReachedEn = 'Daily Limit Reached';
      final limitReachedLocal = AppLocalizations.of(context)!.translate('camera_error_daily_limit');
      final connectionErrorEn = 'Connection Error';
      final connectionErrorLocal = AppLocalizations.of(context)!.translate('camera_error_connection');
      final scanFailedEn = 'Could not read the label';
      final scanFailedLocal = AppLocalizations.of(context)!.translate('camera_error_scan_failed');

      if (line.contains('daily usage limit reached') ||
          line.contains(limitReachedEn) ||
          line.contains(limitReachedLocal)) {
        spans.add(TextSpan(
          text: line,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.grey[900],
          ),
        ));
      } else if (line.contains('No internet connection') ||
                 line.contains(connectionErrorEn) ||
                 line.contains(connectionErrorLocal)) {
        spans.add(TextSpan(
          text: line,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.grey[900],
          ),
        ));
      } else if (line.contains(scanFailedEn) ||
                 line.contains(scanFailedLocal) ||
                 line.contains(AppLocalizations.of(context)!.translate('camera_error_scan_failed_desc'))) {
        spans.add(TextSpan(
          text: line,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.grey[900],
          ),
        ));
      } else {
        spans.add(TextSpan(text: line));
      }

      // Add newline if not last line
      if (i < lines.length - 1) {
        spans.add(TextSpan(text: '\n'));
      }
    }

    return spans;
  }

  // ==================== EXISTING METHODS ====================

  Future<void> _navigateToAddForm(
    MedicationDatabaseEntry? entry,
    String? customName,
    {List<Map<String, dynamic>>? ocrResults, String? suggestedCategory}
  ) async {
    Medication medication;
    String? preSelectedForm;
    List<String>? availableForms;
    String? finalSuggestedCategory = suggestedCategory;

    // --- DUPLICATE CHECK START ---
    final String nameToCheck = entry?.name ?? customName ?? searchCtrl.text.trim();
    if (nameToCheck.isNotEmpty) {
      bool exists = await _checkIfMedicationExists(nameToCheck);
      if (exists) {
        if (mounted) _showDuplicateWarning(nameToCheck);
        return;
      }
    }
    // --- DUPLICATE CHECK END ---

    if (entry != null) {
      medication = Medication.fromDatabaseEntry(entry);
      preSelectedForm = entry.defaultDosage.form;
      availableForms = entry.dosageOptions.map((opt) => opt.form).toSet().toList();
      // Use entry's category if no suggestedCategory was provided
      finalSuggestedCategory = suggestedCategory ?? entry.category;
    } else {
      final name = customName ?? searchCtrl.text.trim();
      medication = Medication(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        name: name,
        genericName: name,
        dosageQuantity: 1,
        dosageUnit: 'mg',
        dosageForm: 'Tablet',
        frequency: 'Once daily',
        mealTiming: 'After meal',
        duration: {'value': 0, 'type': 'Ongoing'},
        stock: 0,
        refillThreshold: 10,
        categories: ['Other'],
        intakeHistory: [],
        description: '',
        icon: null,
        color: null,
        imagePath: '',
        dataSource: 'manual',
      );
      preSelectedForm = null;
      availableForms = null;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MedFormPage(
          medication: medication,
          preSelectedForm: preSelectedForm,
          availableForms: availableForms,
          targetUserId: widget.targetUserId,
        ),
      ),
    ).then((value) {
      if (!mounted) return;

      // Only handle return if this page is the current active page.
      // this prevents showing the dialog if the user has successfully completed the flow
      // and we are navigating to Home (which removes this route).
      if (ModalRoute.of(context)?.isCurrent != true) return;

      if (value != null && value is Medication) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => MedCategoryPage(
              medication: value,
              suggestedCategory: finalSuggestedCategory,
              targetUserId: widget.targetUserId,
            ),
          ),
        );
      } else {
        // User cancelled/went back. If we have previous OCR results, show them again.
        if (ocrResults != null) {
          _showOCRResultsDialog(ocrResults);
        }
      }
    });
  }

  void _showManualAddDialog() {
    final controller = TextEditingController(text: searchCtrl.text);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.edit_note, color: Color(0xFF2E96B2), size: 26),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                AppLocalizations.of(context)!.translate('add_custom_med_title'),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
                softWrap: true,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(AppLocalizations.of(context)!.translate('enter_med_name'), style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 17),
            TextField(
              controller: controller,
              autofocus: true,
              style: const TextStyle(fontSize: 16),
              decoration: InputDecoration(
                hintText: AppLocalizations.of(context)!.translate('custom_med_hint'),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context)!.translate('cancel'), style: const TextStyle(fontSize: 16)),
          ),
          ElevatedButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                Navigator.pop(context);
                _navigateToAddForm(null, controller.text.trim());
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2E96B2)),
            child: Text(AppLocalizations.of(context)!.translate('add'), style: const TextStyle(color: Colors.white, fontSize: 18)),
          ),
        ],
      ),
    );
  }

  // Check if medication already exists in Firestore
  Future<bool> _checkIfMedicationExists(String name) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return false;

      final normalizedName = name.trim().toLowerCase();

      final userId = widget.targetUserId ?? user.uid;

      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('medications')
          .get();

      for (var doc in snapshot.docs) {
        final existingName = (doc.data()['name'] as String?)?.trim().toLowerCase();
        if (existingName == normalizedName) {
          return true;
        }
      }
      return false;
    } catch (e) {
      print("Error checking for duplicate medication: $e");
      return false;
    }
  }

  void _showDuplicateWarning(String name) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: Container(
          width: MediaQuery.of(context).size.width * 0.85,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.15),
                blurRadius: 25,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Error Icon
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.orange.shade700,
                  size: 56,
                ),
              ),
              const SizedBox(height: 24),

              // Title
              Text(
                AppLocalizations.of(context)!.translate('medication_exists_title'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1F1F1F),
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 16),

              // Message with Bold Name
              RichText(
                textAlign: TextAlign.center,
                text: TextSpan(
                  style: TextStyle(
                    fontSize: 17,
                    color: Colors.grey[700],
                    height: 1.5,
                  ),
                  children: [
                    TextSpan(
                      text: AppLocalizations.of(context)!.translate('medication_exists_msg')
                          .split('{name}')[0],
                    ),
                    TextSpan(
                      text: name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        color: Colors.black,
                      ),
                    ),
                    TextSpan(
                      text: AppLocalizations.of(context)!.translate('medication_exists_msg')
                          .split('{name}').length > 1
                          ? AppLocalizations.of(context)!.translate('medication_exists_msg')
                          .split('{name}')[1]
                          : "",
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // Action Button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2E96B2),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 4,
                    shadowColor: const Color(0xFF2E96B2).withOpacity(0.4),
                  ),
                  child: Text(
                    AppLocalizations.of(context)!.translate('ok').toUpperCase(),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==================== BUILD METHOD ====================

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
                    children: [
                      // Back Button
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
                            )
                          ],
                        ),
                        child: IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.arrow_back_ios_new, color: Color(0xFF2E96B2), size: 28),
                        ),
                      ),
                      const SizedBox(width: 20), // Explicit space between button and title
                      // Title
                      Expanded(
                        child: Text(
                          AppLocalizations.of(context)!.translate('add_medication_title'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 25,
                            fontWeight: FontWeight.bold,
                          ),
                          overflow: TextOverflow.visible,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),
                   Text(AppLocalizations.of(context)!.translate('what_med_to_add'), style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 5),
                ],
              ),
            ),
          ),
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
                padding: const EdgeInsets.only(top: 20),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade300),
                          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4, offset: const Offset(0, 2))],
                        ),
                        child: Row(
                          children: [
                             const Icon(Icons.search, color: Colors.grey, size: 27),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: searchCtrl,
                                style: const TextStyle(fontSize: 18),
                                decoration: InputDecoration(
                                  hintText: AppLocalizations.of(context)!.translate('search_med_hint'),
                                  border: InputBorder.none,
                                ),
                              ),
                            ),
                            if (searchCtrl.text.isNotEmpty)
                              IconButton(
                                onPressed: () {
                                  searchCtrl.clear();
                                  _loadPopularMedications();
                                },
                                icon: const Icon(Icons.clear, color: Colors.grey, size: 24),
                              ),
                            IconButton(
                              onPressed: _isProcessingImage ? null : _handleCameraScan,
                              icon: _isProcessingImage
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Icon(Icons.camera_alt, color: Color(0xFF2E96B2), size: 24),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (isLoading)
                      const Expanded(child: Center(child: CircularProgressIndicator()))
                    else if (errorMessage.isNotEmpty)
                      Expanded(
                        child: Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.error_outline, size: 60, color: Colors.grey[400]),
                              const SizedBox(height: 16),
                              Text(errorMessage, style: TextStyle(color: Colors.grey[600], fontSize: 18)),
                              const SizedBox(height: 20),
                              ElevatedButton(
                                onPressed: _showManualAddDialog,
                                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2E96B2)),
                                 child: Text(AppLocalizations.of(context)!.translate('add_manually'), style: const TextStyle(fontSize: 18)),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      Expanded(
                        child: searchResults.isEmpty
                            ? _buildEmptyState()
                            : ListView.separated(
                                padding: const EdgeInsets.symmetric(horizontal: 20),
                                itemCount: searchResults.length + (searchCtrl.text.isNotEmpty ? 1 : 0),
                                itemBuilder: (context, index) {
                                  if (index < searchResults.length) {
                                    return _buildMedicationCard(searchResults[index]);
                                  } else {
                                    return _buildManualAddListItem();
                                  }
                                },
                                separatorBuilder: (context, index) => Divider(
                                  color: Colors.grey.shade300,
                                  thickness: 1,
                                  height: 20,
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

  // DEBUG TESTS - UPDATED FOR AI



  Widget _buildMedicationCard(MedicationDatabaseEntry entry) {
    bool isAdded = _existingMedicationNames.contains(entry.name.trim().toLowerCase());

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 8),
      enabled: !isAdded, // Optional: disable interaction if added
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: isAdded ? Colors.grey : _getCategoryColor(entry.category),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          isAdded ? Icons.check : _getCategoryIcon(entry.category),
          color: Colors.white,
          size: 20,
        ),
      ),
      title: RichText(
        text: TextSpan(
          style: TextStyle(color: isAdded ? Colors.grey : Colors.black, fontSize: 22),
          children: [
            TextSpan(text: entry.name, style: const TextStyle(fontWeight: FontWeight.bold)),
            if (entry.genericName.isNotEmpty && entry.genericName.toLowerCase() != entry.name.toLowerCase())
              TextSpan(
                text: ' (${entry.genericName})',
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  color: Colors.grey[600],
                   fontSize: 16,
                ),
              ),
          ],
        ),
      ),
      trailing: isAdded 
        ? Text(AppLocalizations.of(context)!.translate('added'), style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold))
        : const Icon(Icons.arrow_forward_ios, size: 16),
      onTap: isAdded ? null : () => _navigateToAddForm(entry, null),
    );
  }

  Widget _buildManualAddListItem() {
    final query = searchCtrl.text.trim();
    return ListTile(
      contentPadding: EdgeInsets.symmetric(vertical: 12),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.grey[50],
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.grey[200]!),
        ),
        child: const Icon(
          Icons.add_circle_outline,
          color: Color(0xFF2E96B2),
          size: 24,
        ),
      ),
      title: Text(
        AppLocalizations.of(context)!.translate('add_manually_option').replaceFirst('{query}', query),
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 18,
          color: Color(0xFF2E96B2),
        ),
      ),
      subtitle: Text(AppLocalizations.of(context)!.translate('manual_add_hint'), style: const TextStyle(fontSize: 14)),
      trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Color(0xFF2E96B2)),
      onTap: _showManualAddDialog,
    );
  }



  Widget _buildEmptyState() {
    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Icon Section
          Container(
            padding: EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.grey[50],
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.medication_outlined,
              size: 70,
              color: Colors.grey[400],
            ),
          ),

          const SizedBox(height: 24),

          // Title Section
          Text(
            AppLocalizations.of(context)!.translate('no_results_found'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: Colors.grey[800],
            ),
          ),

          const SizedBox(height: 12),

          // Description Section
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              AppLocalizations.of(context)!.translate('med_not_found_format').replaceFirst('{searchQuery}', searchCtrl.text),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.4,
                color: Colors.grey[600],
              ),
            ),
          ),

          SizedBox(height: 32),

          // Actions Section
          Column(
            children: [
              if (searchCtrl.text.isNotEmpty) ...[
                // Manual Add Button for specific search
                Container(
                  width: double.infinity,
                  margin: EdgeInsets.only(bottom: 12),
                  child: ElevatedButton(
                    onPressed: _showManualAddDialog,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Color(0xFF2E96B2),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: EdgeInsets.symmetric(vertical: 16),
                      elevation: 1,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add, size: 20),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            AppLocalizations.of(context)!.translate('add_custom_med_format').replaceFirst('{searchQuery}', searchCtrl.text),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                SizedBox(height: 16),
              ],

              // Camera Button
              Container(
                width: double.infinity,
                margin: EdgeInsets.only(bottom: 12),
                child: ElevatedButton(
                  onPressed: _isProcessingImage ? null : _handleCameraScan,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF2E96B2),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: const BorderSide(color: Color(0xFF2E96B2), width: 1.5),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                    elevation: 0,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_isProcessingImage)
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFF2E96B2),
                          ),
                        )
                      else
                        const Icon(
                          Icons.camera_alt,
                          size: 22,
                        ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          _isProcessingImage
                              ? AppLocalizations.of(context)!.translate('processing')
                              : AppLocalizations.of(context)!.translate('scan_medication'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Color _getCategoryColor(String category) {
    switch (category) {
      case 'Pain Relief': return Colors.red;
      case 'Antibiotics': return Colors.blue;
      case 'Diabetes': return Colors.green;
      case 'Heart & BP': return Colors.purple;
      case 'Allergy': return Colors.orange;
      case 'Gastrointestinal': return Colors.brown;
      case 'Vitamins': return Colors.teal;
      case 'Antifungal': return Colors.yellow.shade700;
      case 'Cholesterol': return Colors.pink;
      case 'Thyroid': return Colors.cyan;
      case 'Topical / Skin': return Colors.deepPurple;
      default: return Color(0xFF2E96B2);
    }
  }

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'Pain Relief': return Icons.healing;
      case 'Antibiotics': return Icons.vaccines;
      case 'Diabetes': return Icons.water_drop;
      case 'Heart & BP': return Icons.favorite;
      case 'Allergy': return Icons.air;
      case 'Gastrointestinal': return Icons.emoji_food_beverage;
      case 'Vitamins': return Icons.energy_savings_leaf;
      case 'Antifungal': return Icons.grass;
      case 'Cholesterol': return Icons.monitor_heart;
      case 'Thyroid': return Icons.health_and_safety;
      case 'Topical / Skin': return Icons.brush;
      default: return Icons.medication;
    }
  }
}