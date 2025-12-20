import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class LanguageProvider with ChangeNotifier {
  Locale _currentLocale = const Locale('en', 'US');

  Locale get currentLocale => _currentLocale;

  LanguageProvider() {
    _loadSavedLanguage();
    _initAuthListener();
  }

  void _initAuthListener() {
    FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null) {
        // User logged in, sync their specific settings
        _syncFromCloud();
      } else {
        // User logged out, reset to default (optional, but good for privacy/reset)
        _resetToDefaults();
      }
    });
  }

  void _resetToDefaults() {
     _currentLocale = const Locale('en', 'US');
     notifyListeners();
  }

  Future<void> _loadSavedLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    final String? languageCode = prefs.getString('language_code');

    if (languageCode != null) {
      _setLocaleFromCode(languageCode);
    }
  }

  void _setLocaleFromCode(String  code) {
      if (code == 'zh') {
        _currentLocale = const Locale('zh', 'CN');
      } else if (code == 'es') {
        _currentLocale = const Locale('es', 'ES');
      } else if (code == 'ms') {
        _currentLocale = const Locale('ms', 'MY');
      } else if (code == 'ta') {
        _currentLocale = const Locale('ta', 'IN');
      } else {
        _currentLocale = const Locale('en', 'US');
      }
      notifyListeners();
  }

  Future<void> _syncFromCloud() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        if (data.containsKey('settings')) {
          final settings = data['settings'] as Map<String, dynamic>;
          if (settings.containsKey('language')) {
             final cloudLanguageCode = settings['language'] as String;
             _setLocaleFromCode(cloudLanguageCode);
             
             // Also update local prefs to match cloud
             final prefs = await SharedPreferences.getInstance();
             await prefs.setString('language_code', cloudLanguageCode);
          }
        }
      }
    } catch (e) {
      print("Error syncing language from cloud: $e");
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

    // Sync to cloud
    _updateCloud(codeToSave);
  }

  Future<void> _updateCloud(String languageCode) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'settings': {
          'language': languageCode
        }
      }, SetOptions(merge: true));
    } catch (e) {
      print("Error updating language to cloud: $e");
    }
  }
}
