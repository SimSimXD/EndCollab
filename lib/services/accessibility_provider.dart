import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AccessibilityProvider with ChangeNotifier {
  bool _eyeProtection = false;

  bool get eyeProtection => _eyeProtection;

  AccessibilityProvider() {
    _loadSettings();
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
    _eyeProtection = false;
    notifyListeners();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _eyeProtection = prefs.getBool('eye_protection') ?? false;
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
          if (settings.containsKey('eyeProtection')) {
            final cloudVal = settings['eyeProtection'] as bool;
            if (cloudVal != _eyeProtection) {
               _eyeProtection = cloudVal;
               notifyListeners();
               
               final prefs = await SharedPreferences.getInstance();
               await prefs.setBool('eye_protection', cloudVal);
            }
          }
        }
      }
    } catch (e) {
      print("Error syncing eye protection from cloud: $e");
    }
  }

  Future<void> setEyeProtection(bool value) async {
    _eyeProtection = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('eye_protection', value);
    notifyListeners();

    _updateCloud(value);
  }

  Future<void> _updateCloud(bool value) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'settings': {
          'eyeProtection': value
        }
      }, SetOptions(merge: true));
    } catch (e) {
       print("Error updating eye protection to cloud: $e");
    }
  }
}
