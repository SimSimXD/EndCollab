import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AccessibilityProvider with ChangeNotifier {
  bool _eyeProtection = false;
  bool _highContrast = false;

  bool get eyeProtection => _eyeProtection;
  bool get highContrast => _highContrast;

  AccessibilityProvider() {
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _eyeProtection = prefs.getBool('eye_protection') ?? false;
    _highContrast = prefs.getBool('high_contrast') ?? false;
    notifyListeners();
  }

  Future<void> setEyeProtection(bool value) async {
    _eyeProtection = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('eye_protection', value);
    notifyListeners();
  }

  Future<void> setHighContrast(bool value) async {
    _highContrast = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('high_contrast', value);
    notifyListeners();
  }
}
