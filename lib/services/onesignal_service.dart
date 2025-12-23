import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:typed_data';

class OneSignalService {
  static String? _appId;
  static String? _restApiKey;
  static bool _initialized = false;

  // Set External User ID when user logs in (can be called multiple times)
  static Future<void> setExternalUserId(String userId) async {
    if (!_initialized) {
      print('⚠️ [OneSignal] Cannot set External User ID - OneSignal not initialized');
      return;
    }

    try {
      OneSignal.login(userId);
      print('✅ [OneSignal] External User ID set: $userId');
      print('   - This links the device to Firebase User ID: $userId');
      print('   - You can verify in OneSignal Dashboard → Audience → Subscriptions');
      print('   - Search for External User ID: $userId');
    } catch (e) {
      print('❌ [OneSignal] Error setting External User ID: $e');
    }
  }

  // Get current External User ID (for verification)
  static Future<String?> getCurrentExternalUserId() async {
    if (!_initialized) {
      return null;
    }

    try {
      // OneSignal SDK v5 doesn't directly expose External User ID
      // But we can check if user is logged in via Firebase
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        print('🔍 [OneSignal] Current Firebase User ID: ${user.uid}');
        print('   - External User ID should be: ${user.uid}');
        print('   - Verify in OneSignal Dashboard → Audience → Subscriptions');
        return user.uid;
      }
      return null;
    } catch (e) {
      print('❌ [OneSignal] Error getting External User ID: $e');
      return null;
    }
  }

  // Initialize OneSignal
  static Future<void> initialize({
    required String appId,
    required String restApiKey,
  }) async {
    _appId = appId;
    _restApiKey = restApiKey;
    
    // Validate REST API Key format
    if (_restApiKey == null || _restApiKey!.isEmpty) {
      print('❌ [OneSignal] REST API Key is empty!');
      throw Exception('REST API Key cannot be empty');
    }
    
    if (!_restApiKey!.startsWith('os_')) {
      print('⚠️ [OneSignal] REST API Key format warning:');
      print('   - Expected to start with "os_" or "os_v2_app_"');
      print('   - Current key starts with: ${_restApiKey!.substring(0, _restApiKey!.length > 10 ? 10 : _restApiKey!.length)}');
    }
    
    print('✅ [OneSignal] REST API Key validated');
    print('   - Key length: ${_restApiKey!.length}');
    print('   - Key preview: ${_restApiKey!.substring(0, _restApiKey!.length > 30 ? 30 : _restApiKey!.length)}...');

    try {
      // Initialize OneSignal SDK (v5 API)
      OneSignal.initialize(appId);
      print('✅ [OneSignal] Initialized with App ID: $appId');

      // Request notification permission
      OneSignal.Notifications.requestPermission(true);
      print('✅ [OneSignal] Permission requested');

      // Wait a bit for initialization
      await Future.delayed(Duration(milliseconds: 500));

      // Set External User ID (Firebase User ID) - this allows us to send notifications by user ID
      // instead of Player ID, which solves the Subscription ID vs OneSignal ID problem
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        try {
          OneSignal.login(user.uid);
          print('✅ [OneSignal] External User ID set: ${user.uid}');
        } catch (e) {
          print('⚠️ [OneSignal] Could not set External User ID: $e');
        }
      }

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

      // Listen for auth state changes to set External User ID when user logs in
      FirebaseAuth.instance.authStateChanges().listen((User? user) {
        if (user != null) {
          print('👤 [OneSignal] User logged in, setting External User ID');
          setExternalUserId(user.uid);
        } else {
          print('👤 [OneSignal] User logged out');
          // Optionally logout from OneSignal
          try {
            OneSignal.logout();
            print('✅ [OneSignal] Logged out from OneSignal');
          } catch (e) {
            print('⚠️ [OneSignal] Error logging out: $e');
          }
        }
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
      // In OneSignal SDK v5, pushSubscription.id gives us the Subscription ID
      // However, for REST API, we need the OneSignal ID (Player ID)
      // The SDK doesn't expose OneSignal ID directly, so we'll use Subscription ID
      // and note that manual update from dashboard may be needed
      String? playerId;
      
      try {
        final pushSubscription = OneSignal.User.pushSubscription;
        final subscriptionId = pushSubscription.id;
        if (subscriptionId != null && subscriptionId.isNotEmpty) {
          playerId = subscriptionId;
          print('✅ [OneSignal] Got Subscription ID: $playerId');
          print('   - Note: This is the Subscription ID');
          print('   - For REST API, you may need to use OneSignal ID from dashboard');
          print('   - Check OneSignal dashboard → Audience → Subscriptions');
          print('   - Look for "OneSignal ID" field (different from Subscription ID)');
        }
      } catch (e) {
        print('❌ [OneSignal] Could not get Subscription ID: $e');
      }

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
          print('✅ [OneSignal] Subscription ID saved to Firestore: $playerId');
          print('   - If REST API doesn\'t work, manually update with OneSignal ID from dashboard');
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
      print('🔍 [OneSignal] Looking up Player ID for user: $userId');
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .get();

      if (userDoc.exists) {
        final data = userDoc.data();
        final playerId = data?['onesignalPlayerId'] as String?;
        if (playerId != null && playerId.isNotEmpty) {
          print('✅ [OneSignal] Found Player ID for user $userId: $playerId');
          return playerId;
        } else {
          print('⚠️ [OneSignal] User $userId exists but no onesignalPlayerId field found');
          print('   - Available fields: ${data?.keys.toList()}');
        }
      } else {
        print('⚠️ [OneSignal] User document not found: $userId');
      }
      return null;
    } catch (e) {
      print('❌ [OneSignal] Error getting Player ID for user $userId: $e');
      return null;
    }
  }

  // Send push notification via OneSignal REST API
  // Can use either playerIds OR externalUserIds (Firebase User IDs)
  static Future<void> sendNotification({
    List<String>? playerIds,
    List<String>? externalUserIds,
    required String title,
    required String body,
    required Map<String, String> data,
  }) async {
    if (!_initialized) {
      throw Exception('OneSignal not initialized. Call initialize() first.');
    }
    
    if (_restApiKey == null || _restApiKey!.isEmpty) {
      throw Exception('OneSignal REST API Key not set. Check initialization.');
    }

    if ((playerIds == null || playerIds.isEmpty) && (externalUserIds == null || externalUserIds.isEmpty)) {
      print('⚠️ [OneSignal] No player IDs or external user IDs provided');
      return;
    }

    try {
      final url = Uri.parse('https://onesignal.com/api/v1/notifications');

      // OneSignal REST API v1 requires REST API Key in Authorization header
      // Format: Authorization: Key <REST_API_KEY>
      // NOT Basic Auth - just "Key" followed by the API key directly
      print('🔑 [OneSignal] Authorization header setup:');
      print('   - REST API Key is set: ${_restApiKey != null && _restApiKey!.isNotEmpty}');
      print('   - REST API Key length: ${_restApiKey?.length ?? 0}');
      print('   - REST API Key preview: ${_restApiKey?.substring(0, _restApiKey!.length > 30 ? 30 : _restApiKey!.length) ?? "null"}...');
      
      // OneSignal REST API v1 format: Authorization: Key <api_key>
      final headers = {
        'Content-Type': 'application/json',
        'Authorization': 'Key $_restApiKey',
      };
      
      print('   - Authorization header format: Key <api_key>');
      print('   - Authorization header preview: Key ${_restApiKey?.substring(0, _restApiKey!.length > 30 ? 30 : _restApiKey!.length) ?? "null"}...');

      // Extract sender name from data for group message
      final senderName = data['senderName'] ?? 'Someone';
      
      // Build payload - prefer external_user_ids if available (Firebase User IDs)
      // This works automatically for new users without needing Player IDs
      final payload = <String, dynamic>{
        'app_id': _appId,
      };
      
      // Use external_user_ids if provided (Firebase User IDs), otherwise use player_ids
      if (externalUserIds != null && externalUserIds.isNotEmpty) {
        payload['include_external_user_ids'] = externalUserIds;
        print('📤 [OneSignal] Using External User IDs: ${externalUserIds.length} users');
        print('   - External User IDs: $externalUserIds');
        print('   - App ID: $_appId');
      } else if (playerIds != null && playerIds.isNotEmpty) {
        payload['include_player_ids'] = playerIds;
        print('📤 [OneSignal] Using Player IDs: ${playerIds.length} devices');
        print('   - Player IDs: $playerIds');
      } else {
        print('❌ [OneSignal] ERROR: Neither externalUserIds nor playerIds provided!');
        throw Exception('No user IDs provided for notification');
      }
      
      payload.addAll({
        'headings': {'en': title},
        'contents': {'en': body},
        'data': data,
        
        // Android-specific settings for HEADS-UP BANNER notifications
        // These settings ensure the notification appears as a pop-up banner even when app is closed
        // Note: android_channel_id removed - OneSignal REST API doesn't support custom channels
        // The channel created in app code will be used when notification arrives on device
        'android_visibility': 1, // Public (1) - show on lockscreen
        'android_accent_color': 'FF0000', // Red for emergency
        'android_sound': 'default', // Use default notification sound
        'android_importance': 'max', // CRITICAL: Must be 'max' for heads-up banner notifications
        'priority': 10, // High priority (10 = immediate delivery, wakes device)
        'android_group': 'sos_alerts', // Group notifications
        'android_group_message': {'en': '$senderName needs help!'}, // Group message
        
        // iOS-specific settings for banner notifications
        'ios_sound': 'default',
        'ios_badgeType': 'Increase',
        'ios_badgeCount': 1,
      });

      print('📤 [OneSignal] Sending notification:');
      if (externalUserIds != null && externalUserIds.isNotEmpty) {
        print('   - External User IDs: ${externalUserIds.length}');
        print('   - External User IDs list: $externalUserIds');
      } else if (playerIds != null && playerIds.isNotEmpty) {
        print('   - Player IDs: ${playerIds.length}');
        print('   - Player IDs list: $playerIds');
      }
      print('   - Title: $title');
      print('   - Body: $body');
      print('   - Payload: ${jsonEncode(payload)}');

      final response = await http.post(
        url,
        headers: headers,
        body: jsonEncode(payload),
      );

      print('📥 [OneSignal] API Response:');
      print('   - Status Code: ${response.statusCode}');
      print('   - Response Body: ${response.body}');
      print('   - Response Headers: ${response.headers}');

      if (response.statusCode == 200) {
        final responseData = jsonDecode(response.body);
        print('✅ [OneSignal] Notification sent successfully');
        print('   - Notification ID: ${responseData['id']}');
        print('   - Recipients: ${responseData['recipients']}');
        
        // Check for errors in response
        if (responseData['errors'] != null) {
          print('   - ⚠️ Errors: ${responseData['errors']}');
          if (responseData['errors'] is Map) {
            final errors = responseData['errors'] as Map;
            if (errors.containsKey('invalid_external_user_ids')) {
              print('   - ❌ Invalid External User IDs: ${errors['invalid_external_user_ids']}');
              print('   - Check if External User IDs are set correctly in OneSignal dashboard');
            }
          }
        }
        
        // Check if notification was actually delivered
        if (responseData['recipients'] == null || responseData['recipients'] == 0) {
          print('   - ⚠️ WARNING: No recipients! Notification may not be delivered');
          print('   - Check OneSignal dashboard → Subscriptions for External User ID');
          print('   - Verify device is Subscribed (not Unsubscribed)');
        } else {
          print('   - ✅ Notification queued for ${responseData['recipients']} recipient(s)');
        }
      } else if (response.statusCode == 403) {
        print('❌ [OneSignal] 403 Forbidden - Authentication failed!');
        print('   - Response: ${response.body}');
        print('');
        print('🔧 TROUBLESHOOTING STEPS:');
        print('   1. Verify REST API Key in OneSignal Dashboard:');
        print('      - Go to Settings → Keys & IDs');
        print('      - Copy the "REST API Key" (not App ID)');
        print('      - Make sure it starts with "os_" or "os_v2_app_"');
        print('   2. Check if REST API Key is correct in main.dart:');
        print('      - Look for OneSignalService.initialize()');
        print('      - Verify restApiKey parameter matches dashboard');
        print('   3. REST API Key format:');
        print('      - Should be a long string starting with "os_"');
        print('      - Current key preview: ${_restApiKey?.substring(0, _restApiKey!.length > 30 ? 30 : _restApiKey!.length) ?? "null"}...');
        print('   4. If key is correct, check OneSignal account permissions');
        print('');
        
        // Parse error details
        try {
          final errorData = jsonDecode(response.body);
          if (errorData['errors'] != null) {
            print('   - Error details: ${errorData['errors']}');
          }
        } catch (e) {
          // Error response not JSON, just print raw
        }
        
        throw Exception('Failed to send notification: 403 Forbidden - Check REST API Key');
      } else {
        print('❌ [OneSignal] Error sending notification: ${response.statusCode}');
        print('   - Response: ${response.body}');
        
        // Parse error details
        try {
          final errorData = jsonDecode(response.body);
          if (errorData['errors'] != null) {
            print('   - Error details: ${errorData['errors']}');
          }
        } catch (e) {
          // Error response not JSON, just print raw
        }
        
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
