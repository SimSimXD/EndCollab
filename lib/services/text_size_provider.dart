import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class TextSizeProvider with ChangeNotifier {
  // Increased default from 1.0 to 1.2 (20% larger) for elderly users
  double _textScaleFactor = 1.2;
  static const String _prefKey = 'text_scale_factor';

  TextSizeProvider() {
    _loadFromPrefs();
    _initAuthListener();
  }

  void _initAuthListener() {
    FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null) {
        _syncFromCloud();
      } else {
        _resetToDefaults();
      }
    });
  }

  void _resetToDefaults() {
    _textScaleFactor = 1.2; // Default for elderly
    notifyListeners();
  }

  double get textScaleFactor => _textScaleFactor;

  Future<void> _loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    // Default to 1.2 if no preference is saved (better for elderly users)
    _textScaleFactor = prefs.getDouble(_prefKey) ?? 1.2;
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
          if (settings.containsKey('textScaleFactor')) {
            final cloudVal = (settings['textScaleFactor'] as num).toDouble();
            if (cloudVal != _textScaleFactor) {
              _textScaleFactor = cloudVal;
              notifyListeners();

              final prefs = await SharedPreferences.getInstance();
              await prefs.setDouble(_prefKey, cloudVal);
            }
          }
        }
      }
    } catch (e) {
      print("Error syncing text size from cloud: $e");
    }
  }

  Future<void> setTextScaleFactor(double factor) async {
    _textScaleFactor = factor;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_prefKey, factor);
    notifyListeners();

    _updateCloud(factor);
  }

  Future<void> _updateCloud(double factor) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'settings': {
          'textScaleFactor': factor
        }
      }, SetOptions(merge: true));
    } catch (e) {
      print("Error updating text size to cloud: $e");
    }
  }
}
