import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TextSizeProvider with ChangeNotifier {
  // Increased default from 1.0 to 1.2 (20% larger) for elderly users
  double _textScaleFactor = 1.2;
  static const String _prefKey = 'text_scale_factor';

  TextSizeProvider() {
    _loadFromPrefs();
  }

  double get textScaleFactor => _textScaleFactor;

  Future<void> _loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    // Default to 1.2 if no preference is saved (better for elderly users)
    _textScaleFactor = prefs.getDouble(_prefKey) ?? 1.2;
    notifyListeners();
  }

  Future<void> setTextScaleFactor(double factor) async {
    _textScaleFactor = factor;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_prefKey, factor);
    notifyListeners();
  }
}
