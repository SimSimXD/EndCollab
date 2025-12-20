import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AccessibilityProvider with ChangeNotifier {
  bool _eyeProtection = false;

  bool get eyeProtection => _eyeProtection;

  AccessibilityProvider() {
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _eyeProtection = prefs.getBool('eye_protection') ?? false;
    notifyListeners();
  }

  Future<void> setEyeProtection(bool value) async {
    _eyeProtection = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('eye_protection', value);
    notifyListeners();
  }


}
