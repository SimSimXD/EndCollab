import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'SOSLiveMapScreen.dart';
import 'NotificationsScreen.dart';

// Top-level FlutterLocalNotificationsPlugin instance for background handler
FlutterLocalNotificationsPlugin? _backgroundLocalNotificationsPlugin;

// Top-level function for background message handling (MUST be top-level)
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  print('📨 [FCM Background] Message received: ${message.messageId}');
  print('   - Title: ${message.notification?.title}');
  print('   - Body: ${message.notification?.body}');
  print('   - Data: ${message.data}');
  
  // Initialize local notifications plugin if not already initialized
  if (_backgroundLocalNotificationsPlugin == null) {
    _backgroundLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();
    
    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    
    const InitializationSettings initializationSettings = InitializationSettings(
      android: initializationSettingsAndroid,
    );
    
    // Create Android notification channel for SOS alerts
    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      'sos_alert_channel',
      'SOS Alerts',
      description: 'Emergency SOS alert notifications - Critical alerts with sound and vibration',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    );
    
    await _backgroundLocalNotificationsPlugin!
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
    
    await _backgroundLocalNotificationsPlugin!.initialize(initializationSettings);
    print('✅ [FCM Background] Local notifications initialized');
  }
  
  // Show notification even when app is closed
  if (message.notification != null || message.data['type'] == 'sos_alert') {
    final AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'sos_alert_channel',
      'SOS Alerts',
      channelDescription: 'Emergency SOS alert notifications',
      importance: Importance.max,
      priority: Priority.high,
      ticker: 'ticker',
      playSound: true,
      enableVibration: true,
      vibrationPattern: Int64List.fromList(const [0, 1000, 500, 1000]),
      colorized: true,
      color: const Color(0xFFFF0000), // Red color for emergency
      styleInformation: const BigTextStyleInformation(''),
      icon: '@mipmap/ic_launcher',
      largeIcon: const DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
    );
    
    final NotificationDetails platformDetails = NotificationDetails(
      android: androidDetails,
    );
    
    final sosId = message.data['sosId'] ?? '';
    final senderName = message.data['senderName'] ?? 'User';
    
    await _backgroundLocalNotificationsPlugin!.show(
      DateTime.now().millisecondsSinceEpoch.remainder(100000),
      message.notification?.title ?? '🚨 EMERGENCY SOS',
      message.notification?.body ?? 'A family member needs help!',
      platformDetails,
      payload: sosId.isNotEmpty ? '$sosId|$senderName' : null,
    );
    
    print('✅ [FCM Background] Notification shown');
  }
}

class FirebaseMessagingService {
  final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  late FlutterLocalNotificationsPlugin _localNotificationsPlugin;
  static GlobalKey<NavigatorState>? navigatorKey;

  Future<void> initialize() async {
    print('🔔 [FCM] Starting FCM initialization...');
    
    // Register background message handler FIRST (MUST be top-level, called before other handlers)
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    print('✅ [FCM] Background message handler registered');

    // Request notification permissions
    NotificationSettings settings = await _firebaseMessaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );

    print('📱 [FCM] Notification permission status: ${settings.authorizationStatus}');
    print('   - Alert: ${settings.alert}');
    print('   - Badge: ${settings.badge}');
    print('   - Sound: ${settings.sound}');

    // Get FCM token immediately
    String? token = await _firebaseMessaging.getToken();
    if (token != null) {
      print("🔑 [FCM] FCM Token obtained: $token");
      // Try to save immediately if user is already logged in
      await _saveTokenToFirestore(token);
    } else {
      print("⚠️ [FCM] FCM Token is null!");
    }

    // Listen for token refresh (important for long-running apps)
    _firebaseMessaging.onTokenRefresh.listen((newToken) {
      print("🔄 [FCM] FCM Token refreshed: $newToken");
      _saveTokenToFirestore(newToken);
    });

    // Listen for auth state changes to save token when user logs in
    _auth.authStateChanges().listen((User? user) {
      if (user != null) {
        print('👤 [FCM] User logged in, ensuring FCM token is saved');
        _ensureTokenSaved();
      }
    });

    // Initialize local notifications (for showing notifications when app is in foreground)
    await _initializeLocalNotifications();
    print('✅ [FCM] Local notifications initialized');

    // Handle foreground messages (app is open and visible)
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      print('📨 [FCM] Foreground message received!');
      _handleForegroundMessage(message);
    });

    // Handle when app is in background but user taps notification
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      print('📨 [FCM] App opened from background notification');
      _handleMessageOpenedApp(message);
    });

    // Handle when app is terminated and user taps notification
    FirebaseMessaging.instance.getInitialMessage().then((RemoteMessage? message) {
      if (message != null) {
        print('📨 [FCM] App opened from terminated state');
        _handleInitialMessage(message);
      }
    });

    print('✅ [FCM] FCM initialization complete - ready to receive notifications!');
  }

  // Ensure FCM token is saved to Firestore (called after login)
  Future<void> _ensureTokenSaved() async {
    try {
      String? token = await _firebaseMessaging.getToken();
      if (token != null) {
        await _saveTokenToFirestore(token);
      }
    } catch (e) {
      print('❌ [FCM] Error ensuring token is saved: $e');
    }
  }

  // Public method to ensure token is saved (can be called from anywhere)
  Future<void> ensureTokenSaved() async {
    await _ensureTokenSaved();
  }

  Future<void> _saveTokenToFirestore(String token) async {
    User? user = _auth.currentUser;
    if (user != null) {
      try {
        await _firestore.collection('users').doc(user.uid).update({
          'fcmToken': token,
          'fcmTokenUpdated': FieldValue.serverTimestamp(),
        });
        print('✅ [FCM] Token saved to Firestore for user: ${user.uid}');
        print('   - Token: $token');
      } catch (e) {
        print('❌ [FCM] Error saving token to Firestore: $e');
      }
    } else {
      print('⚠️ [FCM] No user logged in, cannot save token');
    }
  }

  Future<void> _initializeLocalNotifications() async {
    const AndroidInitializationSettings initializationSettingsAndroid =
    AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings initializationSettings = InitializationSettings(
      android: initializationSettingsAndroid,
    );

    _localNotificationsPlugin = FlutterLocalNotificationsPlugin();
    
    // Create Android notification channel for SOS alerts
    // This channel MUST have Importance.max to show heads-up notifications with sound/vibration
    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      'sos_alert_channel',
      'SOS Alerts',
      description: 'Emergency SOS alert notifications - Critical alerts with sound and vibration',
      importance: Importance.max, // CRITICAL: Must be max for heads-up notifications
      playSound: true,
      enableVibration: true,
      showBadge: true,
    );

    await _localNotificationsPlugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);

    await _localNotificationsPlugin.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        // Handle notification tap
        print('Notification tapped: ${response.payload}');
        _handleNotificationTap(response.payload);
      },
    );
  }

  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    print('📨 [FCM] ========== FOREGROUND MESSAGE RECEIVED ==========');
    print('   - Title: ${message.notification?.title}');
    print('   - Body: ${message.notification?.body}');
    print('   - Data: ${message.data}');
    print('   - Message ID: ${message.messageId}');
    print('   - From: ${message.from}');
    print('   - Sent Time: ${message.sentTime}');
    print('==================================================');

    // Show local notification so user sees it even when app is open
    await _showLocalNotification(message);
  }

  Future<void> _showLocalNotification(RemoteMessage message) async {
    // Use the channel ID that matches the created channel
    // Use CareCompanion app icon for notifications
    final AndroidNotificationDetails androidPlatformChannelSpecifics =
    AndroidNotificationDetails(
      'sos_alert_channel', // Must match channel ID
      'SOS Alerts',
      channelDescription: 'Emergency SOS alert notifications',
      importance: Importance.max,
      priority: Priority.high,
      ticker: 'ticker',
      playSound: true,
      enableVibration: true,
      vibrationPattern: Int64List.fromList(const [0, 1000, 500, 1000]),
      colorized: true,
      color: Colors.red,
      styleInformation: const BigTextStyleInformation(''),
      icon: '@mipmap/ic_launcher', // Use CareCompanion app icon as small icon
      largeIcon: const DrawableResourceAndroidBitmap('@mipmap/ic_launcher'), // Full-color app icon
    );

    final NotificationDetails platformChannelSpecifics = NotificationDetails(
      android: androidPlatformChannelSpecifics,
    );

    // Extract SOS ID from data
    final sosId = message.data['sosId'] ?? '';
    final senderName = message.data['senderName'] ?? 'User';

    await _localNotificationsPlugin.show(
      DateTime.now().millisecondsSinceEpoch.remainder(100000),
      message.notification?.title ?? '🚨 EMERGENCY SOS',
      message.notification?.body ?? 'A family member needs help!',
      platformChannelSpecifics,
      payload: sosId.isNotEmpty ? '$sosId|$senderName' : null,
    );
  }

  void _handleMessageOpenedApp(RemoteMessage message) {
    print('App opened from background: ${message.data}');
    _navigateToSOSScreen(message);
  }

  void _handleInitialMessage(RemoteMessage? message) {
    if (message != null) {
      print('App opened from terminated state: ${message.data}');
      _navigateToSOSScreen(message);
    }
  }

  void _handleNotificationTap(String? payload) {
    if (payload == null || payload.isEmpty) return;
    
    final parts = payload.split('|');
    if (parts.length >= 2) {
      final sosId = parts[0];
      final senderName = parts[1];
      _navigateToSOSMap(sosId, senderName);
    }
  }

  void _navigateToSOSScreen(RemoteMessage message) {
    final sosId = message.data['sosId'] ?? '';
    final senderName = message.data['senderName'] ?? 'User';
    
    if (sosId.isNotEmpty) {
      _navigateToSOSMap(sosId, senderName);
    } else {
      // Navigate to notifications screen if no SOS ID
      _navigateToNotifications();
    }
  }

  void _navigateToSOSMap(String sosId, String senderName) {
    if (navigatorKey?.currentState == null) {
      print('Navigator key not set, cannot navigate');
      return;
    }

    // Navigate to SOS Live Map Screen
    navigatorKey!.currentState!.push(
      MaterialPageRoute(
        builder: (_) => SOSLiveMapScreen(
          sosId: sosId,
          senderName: senderName,
        ),
      ),
    );
  }

  void _navigateToNotifications() {
    if (navigatorKey?.currentState == null) {
      print('Navigator key not set, cannot navigate');
      return;
    }

    navigatorKey!.currentState!.push(
      MaterialPageRoute(
        builder: (_) => NotificationsScreen(),
      ),
    );
  }
}