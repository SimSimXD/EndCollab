import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

class OneSignalService {
  static String? _appId;
  static String? _restApiKey;
  static bool _initialized = false;

  // Initialize OneSignal
  static Future<void> initialize({
    required String appId,
    required String restApiKey,
  }) async {
    _appId = appId;
    _restApiKey = restApiKey;

    try {
      // Initialize OneSignal SDK (v5 API)
      OneSignal.initialize(appId);
      print('✅ [OneSignal] Initialized with App ID: $appId');

      // Request notification permission
      OneSignal.Notifications.requestPermission(true);
      print('✅ [OneSignal] Permission requested');

      // Wait a bit for initialization
      await Future.delayed(Duration(milliseconds: 500));

      // Get and save player ID
      await _savePlayerIdToFirestore();

      // Listen for subscription changes
      OneSignal.User.pushSubscription.addObserver((state) {
        print('📱 [OneSignal] Subscription changed');
        // Save player ID when subscription changes
        _savePlayerIdToFirestore();
      });

      // Handle notification opened (when user taps notification)
      OneSignal.Notifications.addClickListener((event) {
        print('📱 [OneSignal] Notification clicked');
        _handleNotificationTap(event);
      });

      _initialized = true;
      print('✅ [OneSignal] Service initialized successfully');
    } catch (e) {
      print('❌ [OneSignal] Initialization error: $e');
      rethrow;
    }
  }

  // Save OneSignal Player ID to Firestore
  static Future<void> _savePlayerIdToFirestore() async {
    try {
      // Get push subscription ID (Player ID)
      final pushSubscription = OneSignal.User.pushSubscription;
      final playerId = pushSubscription.id;

      if (playerId != null && playerId.isNotEmpty) {
        final user = FirebaseAuth.instance.currentUser;
        if (user != null) {
          await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .update({
            'onesignalPlayerId': playerId,
            'onesignalPlayerIdUpdated': FieldValue.serverTimestamp(),
          });
          print('✅ [OneSignal] Player ID saved: $playerId');
        } else {
          print('⚠️ [OneSignal] No user logged in, cannot save Player ID');
        }
      } else {
        print('⚠️ [OneSignal] Player ID not available yet');
      }
    } catch (e) {
      print('❌ [OneSignal] Error saving Player ID: $e');
    }
  }

  // Handle notification tap
  static void _handleNotificationTap(OSNotificationClickEvent event) {
    try {
      final notification = event.notification;
      final data = notification.additionalData;
      
      if (data != null) {
        final type = data['type'] as String?;
        if (type == 'sos_alert') {
          final sosId = data['sosId'] as String?;
          final senderName = data['senderName'] as String? ?? 'User';
          
          print('🚨 [OneSignal] SOS alert tapped - SOS ID: $sosId');
          // Navigation will be handled by your app's navigation system
        }
      }
    } catch (e) {
      print('❌ [OneSignal] Error handling notification tap: $e');
    }
  }

  // Get user's OneSignal Player ID from Firestore
  static Future<String?> getUserPlayerId(String userId) async {
    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .get();

      if (userDoc.exists) {
        final data = userDoc.data();
        final playerId = data?['onesignalPlayerId'] as String?;
        if (playerId != null && playerId.isNotEmpty) {
          print('✅ [OneSignal] Found Player ID for user $userId');
          return playerId;
        }
      }
      return null;
    } catch (e) {
      print('❌ [OneSignal] Error getting Player ID: $e');
      return null;
    }
  }

  // Send push notification via OneSignal REST API
  static Future<void> sendNotification({
    required List<String> playerIds,
    required String title,
    required String body,
    required Map<String, String> data,
  }) async {
    if (!_initialized || _restApiKey == null) {
      throw Exception('OneSignal not initialized. Call initialize() first.');
    }

    if (playerIds.isEmpty) {
      print('⚠️ [OneSignal] No player IDs provided');
      return;
    }

    try {
      final url = Uri.parse('https://onesignal.com/api/v1/notifications');

      // OneSignal REST API v1 requires REST API Key in Authorization header
      // Format: Authorization: Basic <REST_API_KEY>
      // Note: OneSignal REST API Key should be used directly (not base64 encoded)
      final headers = {
        'Content-Type': 'application/json',
        'Authorization': 'Basic $_restApiKey',
      };

      final payload = {
        'app_id': _appId,
        'include_player_ids': playerIds,
        'headings': {'en': title},
        'contents': {'en': body},
        'data': data,
        'priority': 10, // High priority
        'android_channel_id': 'sos_alert_channel',
        'ios_sound': 'default',
        'android_sound': 'default',
        'android_accent_color': 'FF0000', // Red for emergency
        'ios_badgeType': 'Increase',
        'ios_badgeCount': 1,
      };

      print('📤 [OneSignal] Sending notification:');
      print('   - Player IDs: ${playerIds.length}');
      print('   - Title: $title');
      print('   - Body: $body');

      final response = await http.post(
        url,
        headers: headers,
        body: jsonEncode(payload),
      );

      if (response.statusCode == 200) {
        final responseData = jsonDecode(response.body);
        print('✅ [OneSignal] Notification sent successfully');
        print('   - ID: ${responseData['id']}');
        print('   - Recipients: ${responseData['recipients']}');
      } else {
        print('❌ [OneSignal] Error sending notification: ${response.statusCode}');
        print('   - Response: ${response.body}');
        throw Exception('Failed to send notification: ${response.statusCode}');
      }
    } catch (e) {
      print('❌ [OneSignal] Error: $e');
      rethrow;
    }
  }

  // Check if OneSignal is initialized
  static bool get isInitialized => _initialized;
}
