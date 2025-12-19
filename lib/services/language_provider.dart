import 'package:flutter/material.dart';

import 'package:shared_preferences/shared_preferences.dart';

class LanguageProvider with ChangeNotifier {
  Locale _currentLocale = const Locale('en', 'US');

  Locale get currentLocale => _currentLocale;

  LanguageProvider() {
    _loadSavedLanguage();
  }

  Future<void> _loadSavedLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    final String? languageCode = prefs.getString('language_code');

    if (languageCode != null) {
      if (languageCode == 'zh') {
        _currentLocale = const Locale('zh', 'CN');
      } else if (languageCode == 'es') {
        _currentLocale = const Locale('es', 'ES');
      } else if (languageCode == 'ms') {
        _currentLocale = const Locale('ms', 'MY');
      } else if (languageCode == 'ta') {
        _currentLocale = const Locale('ta', 'IN');
      } else {
        _currentLocale = const Locale('en', 'US');
      }
      notifyListeners();
    }
  }

  Future<void> setLocale(String languageName) async {
    final prefs = await SharedPreferences.getInstance();
    String codeToSave = 'en';

    if (languageName == 'Chinese') {
      _currentLocale = const Locale('zh', 'CN');
      codeToSave = 'zh';
    } else if (languageName == 'Spanish') {
      _currentLocale = const Locale('es', 'ES');
      codeToSave = 'es';
    } else if (languageName == 'Malay') {
      _currentLocale = const Locale('ms', 'MY');
      codeToSave = 'ms';
    } else if (languageName == 'Tamil') {
      _currentLocale = const Locale('ta', 'IN');
      codeToSave = 'ta';
    } else {
      _currentLocale = const Locale('en', 'US');
      codeToSave = 'en';
    }
    
    await prefs.setString('language_code', codeToSave);
    notifyListeners();
  }
}
