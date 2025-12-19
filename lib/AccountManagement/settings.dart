import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/text_size_provider.dart';
import '../services/language_provider.dart';
import '../services/accessibility_provider.dart';
import '../services/app_localizations.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late String _selectedLanguage;

  final List<String> _languages = ["English", "Chinese", "Malay"];

  @override
  void initState() {
    super.initState();
    // Initialize _selectedLanguage based on the current provider state
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final languageProvider = Provider.of<LanguageProvider>(context, listen: false);
      setState(() {
         _selectedLanguage = _getLanguageFromCode(languageProvider.currentLocale.languageCode);
      });
    });
    // Default fallback locally if needed before frame callback, though late requires assignment
    _selectedLanguage = "English"; // Temporary initial value
  }

  String _getLanguageFromCode(String code) {
    switch (code) {
      case 'zh': return "Chinese";
      case 'ms': return "Malay";
      default: return "English";
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Color(0xFF2E96B2)),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          AppLocalizations.of(context)!.translate('settings_title'),
          style: const TextStyle(
            color: Colors.black,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildAccessibilitySection(context),
            const SizedBox(height: 30),
            _buildLanguageSection(context),
          ],
        ),
      ),
    );
  }

  Widget _buildAccessibilitySection(BuildContext context) {
    return Consumer2<TextSizeProvider, AccessibilityProvider>(
      builder: (context, textSizeProvider, accessibilityProvider, child) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.accessibility_new,
                    color: Color(0xFF2E96B2),
                    size: 24,
                  ),
                  SizedBox(width: 12),
                  Text(
                    AppLocalizations.of(context)!.translate('accessibility_section'),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: Colors.black,
                    ),
                  ),
                ],
              ),
            ),

            // Font Size Slider Card
            Container(
              margin: const EdgeInsets.symmetric(vertical: 4),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.06),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        AppLocalizations.of(context)!.translate('font_size_title'),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1A1A1A),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2E96B2).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          "${(textSizeProvider.textScaleFactor * 100).toInt()}%",
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF2E96B2),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      const Icon(Icons.text_fields, size: 18, color: Colors.grey),
                      Expanded(
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            activeTrackColor: const Color(0xFF2E96B2),
                            inactiveTrackColor: const Color(0xFF2E96B2).withOpacity(0.1),
                            thumbColor: const Color(0xFF2E96B2),
                            overlayColor: const Color(0xFF2E96B2).withOpacity(0.2),
                            trackHeight: 6,
                            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
                          ),
                          child: Slider(
                            value: textSizeProvider.textScaleFactor,
                            min: 0.8,
                            max: 1.4,
                            divisions: 6,
                            onChanged: (value) {
                              textSizeProvider.setTextScaleFactor(value);
                            },
                          ),
                        ),
                      ),
                      const Icon(Icons.text_fields, size: 28, color: Colors.grey),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // High Contrast Mode Toggle
            Container(
              margin: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.06),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                activeColor: const Color(0xFF2E96B2),
                title: Text(
                  AppLocalizations.of(context)!.translate('high_contrast_title'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
                subtitle: Text(
                  AppLocalizations.of(context)!.translate('high_contrast_subtitle'),
                  style: const TextStyle(fontSize: 14, color: Colors.grey),
                ),
                value: accessibilityProvider.highContrast,
                onChanged: (val) {
                  accessibilityProvider.setHighContrast(val);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text("High Contrast Mode ${val ? 'Enabled' : 'Disabled'}"),
                      duration: const Duration(seconds: 1),
                    ),
                  );
                },
              ),
            ),

            const SizedBox(height: 16),

            // Eye Protection Mode Toggle
            Container(
              margin: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.06),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                activeColor: const Color(0xFF2E96B2),
                title: Text(
                  AppLocalizations.of(context)!.translate('eye_protection_title'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
                subtitle: Text(
                  AppLocalizations.of(context)!.translate('eye_protection_subtitle'),
                  style: const TextStyle(fontSize: 14, color: Colors.grey),
                ),
                value: accessibilityProvider.eyeProtection,
                onChanged: (val) {
                  accessibilityProvider.setEyeProtection(val);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text("Eye Protection Mode ${val ? 'Enabled' : 'Disabled'}"),
                      duration: const Duration(seconds: 1),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildLanguageSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Row(
            children: [
              Icon(
                Icons.language,
                color: Color(0xFF2E96B2),
                size: 24,
              ),
              SizedBox(width: 12),
              Text(
                AppLocalizations.of(context)!.translate('language_section'),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: Colors.black,
                ),
              ),
            ],
          ),
        ),

        // Language Selector
        Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            title: Text(
              AppLocalizations.of(context)!.translate('app_language_title'),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1A1A1A),
              ),
            ),
            subtitle: Text(
              _selectedLanguage,
              style: const TextStyle(fontSize: 14, color: Colors.grey),
            ),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey),
            onTap: _showLanguageDialog,
          ),
        ),
      ],
    );
  }

  void _showLanguageDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(AppLocalizations.of(context)!.translate('select_language_dialog')),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: _languages.length,
              itemBuilder: (context, index) {
                final lang = _languages[index];
                return RadioListTile<String>(
                  title: Text(lang),
                  value: lang,
                  groupValue: _selectedLanguage,
                  activeColor: const Color(0xFF2E96B2),
                  onChanged: (String? value) {
                    if (value != null) {
                      setState(() => _selectedLanguage = value);
                      Provider.of<LanguageProvider>(context, listen: false).setLocale(value);
                      Navigator.pop(context);
                    }
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(AppLocalizations.of(context)!.translate('cancel')),
            ),
          ],
        );
      },
    );
  }
}
