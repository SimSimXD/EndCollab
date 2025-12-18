import 'package:flutter/material.dart';

class LanguageProvider with ChangeNotifier {
  Locale _currentLocale = const Locale('en', 'US');

  Locale get currentLocale => _currentLocale;

  void setLocale(String languageCode) {
    if (languageCode == 'Chinese') {
      _currentLocale = const Locale('zh', 'CN');
    } else if (languageCode == 'Spanish') {
      _currentLocale = const Locale('es', 'ES');
    } else if (languageCode == 'Malay') {
      _currentLocale = const Locale('ms', 'MY');
    } else if (languageCode == 'Tamil') {
      _currentLocale = const Locale('ta', 'IN');
    } else {
      _currentLocale = const Locale('en', 'US');
    }
    notifyListeners();
  }
}
