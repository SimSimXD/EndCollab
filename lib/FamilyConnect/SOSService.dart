import 'dart:async';
import 'package:geolocator/geolocator.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import '../services/onesignal_service.dart';

class SOSService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseMessaging _fcm = FirebaseMessaging.instance;
  
  // Location tracking
  StreamSubscription<Position>? _locationSubscription;
  String? _activeSOSId;
  Map<String, dynamic>? _lastKnownLocation;
  Timer? _locationUpdateTimer;

  // Initialize FCM for current user
  Future<void> initializeFCM() async {
    try {
      // Request permission
      NotificationSettings settings = await _fcm.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      print('Notification permission: ${settings.authorizationStatus}');

      // Get FCM token
      String? token = await _fcm.getToken();
      if (token != null) {
        print("FCM Token: $token");
        await _saveFCMTokenToFirestore(token);
      }

      // Listen for token refresh
      _fcm.onTokenRefresh.listen((newToken) {
        print("FCM Token refreshed: $newToken");
        _saveFCMTokenToFirestore(newToken);
      });

    } catch (e) {
      print("Error initializing FCM: $e");
      rethrow;
    }
  }

  // Save FCM token to Firestore
  Future<void> _saveFCMTokenToFirestore(String token) async {
    User? user = _auth.currentUser;
    if (user != null) {
      await _firestore.collection('users').doc(user.uid).update({
        'fcmToken': token,
        'fcmTokenUpdated': FieldValue.serverTimestamp(),
      });
    }
  }

  // Request location permissions with better error handling
  Future<bool> _requestLocationPermission() async {
    try {
      // First check if location services are enabled
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw Exception('Location services are disabled');
      }

      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          throw Exception('Location permission denied');
        }
      }

      if (permission == LocationPermission.deniedForever) {
        throw Exception('Location permission permanently denied. Please enable in app settings.');
      }

      return permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always;
    } catch (e) {
      print("Error requesting location permission: $e");
      rethrow;
    }
  }

  // Get current location with better error handling
  Future<Map<String, dynamic>?> getCurrentLocation() async {
    try {
      bool hasPermission = await _requestLocationPermission();
      if (!hasPermission) {
        return null;
      }

      // Get current position with timeout
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 10), // Add timeout
      );

      final location = {
        'latitude': position.latitude,
        'longitude': position.longitude,
        'timestamp': DateTime.now().toIso8601String(),
        'accuracy': position.accuracy,
        'altitude': position.altitude,
        'heading': position.heading,
        'speed': position.speed,
      };
      
      // Store as last known location
      _lastKnownLocation = location;
      
      return location;
    } catch (e) {
      print("Error getting location: $e");
      // Return last known location if available
      if (_lastKnownLocation != null) {
        print("Using last known location");
        return _lastKnownLocation;
      }
      rethrow;
    }
  }

  // Get last known location (fallback when GPS fails)
  Future<Map<String, dynamic>?> getLastKnownLocation() async {
    try {
      bool hasPermission = await _requestLocationPermission();
      if (!hasPermission) {
        return _lastKnownLocation;
      }

      // Try to get last known position
      Position? position = await Geolocator.getLastKnownPosition();
      
      if (position != null) {
        final location = {
          'latitude': position.latitude,
          'longitude': position.longitude,
          'timestamp': DateTime.now().toIso8601String(),
          'accuracy': position.accuracy,
          'altitude': position.altitude,
          'heading': position.heading,
          'speed': position.speed,
          'isLastKnown': true, // Flag to indicate this is last known, not current
        };
        
        _lastKnownLocation = location;
        return location;
      }
      
      // Return stored last known location if available
      return _lastKnownLocation;
    } catch (e) {
      print("Error getting last known location: $e");
      return _lastKnownLocation;
    }
  }

  // Send SOS alert to all connections
  Future<void> sendSOSAlert() async {
    try {
      User? user = _auth.currentUser;
      if (user == null) {
        throw Exception('User not logged in');
      }

      final String userId = user.uid;

      // Get current location, fallback to last known if fails
      Map<String, dynamic>? location = await getCurrentLocation();
      
      if (location == null) {
        // Try to get last known location
        print("Current location failed, trying last known location...");
        location = await getLastKnownLocation();
        
        if (location == null) {
          throw Exception('Could not get location or last known location');
        }
        print("Using last known location for SOS");
      }

      // Get user data
      DocumentSnapshot userDoc = await _firestore
          .collection('users')
          .doc(userId)
          .get();

      if (!userDoc.exists) {
        throw Exception('User data not found');
      }

      Map<String, dynamic> userData = userDoc.data() as Map<String, dynamic>;
      String userName = userData['UserName'] ?? 'User';
      String userPhone = userData['phone'] ?? '';

      // Create SOS data
      Map<String, dynamic> sosData = {
        'userId': userId,
        'userName': userName,
        'userPhone': userPhone,
        'location': location,
        'timestamp': FieldValue.serverTimestamp(),
        'status': 'active',
        'message': 'Emergency SOS activated!',
      };

      // Store SOS alert in database
      String sosId = _firestore.collection('sosAlerts').doc().id;
      _activeSOSId = sosId;
      sosData['sosId'] = sosId;
      
      await _firestore.collection('sosAlerts').doc(sosId).set(sosData);

      // Also store in user's SOS history
      await _firestore.collection('users').doc(userId).collection('sosHistory').doc(sosId).set(sosData);

      // Get all connections to notify
      print("📱 [SOS] Notifying connections for user: $userId ($userName)");
      await _notifyConnections(userId, userName, sosData);

      // Start continuous location tracking
      _startLocationTracking(sosId, userId, userName);

      print("SOS alert sent successfully");
    } catch (e) {
      print("Error sending SOS: $e");
      rethrow;
    }
  }

  // Notify all connections about SOS
  Future<void> _notifyConnections(
      String userId,
      String userName,
      Map<String, dynamic> sosData
      ) async {
    try {
      // Get all elderly connections
      final elderlySnapshot = await _firestore
          .collection('users')
          .doc(userId)
          .collection('elderlyConnections')
          .get();

      // Get all caregiver connections
      final caregiverSnapshot = await _firestore
          .collection('users')
          .doc(userId)
          .collection('caregiverConnections')
          .get();

      // Combine all connections
      List<String> allConnectionIds = [];

      // Get connection IDs from elderlyConnections
      // The document ID should be the user ID, but also check the elderlyUserId field as fallback
      for (var doc in elderlySnapshot.docs) {
        final docData = doc.data();
        // Use elderlyUserId field if available, otherwise use document ID
        final connectionId = docData['elderlyUserId'] as String? ?? doc.id;
        allConnectionIds.add(connectionId);
        print("   - Elderly connection: doc.id=${doc.id}, elderlyUserId=${docData['elderlyUserId']}, using=$connectionId");
      }

      // Get connection IDs from caregiverConnections
      // The document ID should be the user ID, but also check the caregiverUserId field as fallback
      for (var doc in caregiverSnapshot.docs) {
        final docData = doc.data();
        // Use caregiverUserId field if available, otherwise use document ID
        final connectionId = docData['caregiverUserId'] as String? ?? doc.id;
        allConnectionIds.add(connectionId);
        print("   - Caregiver connection: doc.id=${doc.id}, caregiverUserId=${docData['caregiverUserId']}, using=$connectionId");
      }

      // Remove duplicates
      allConnectionIds = allConnectionIds.toSet().toList();

      print("📱 [SOS] Connection IDs to notify: ${allConnectionIds.length}");
      print("   - Connection IDs: $allConnectionIds");

      // Send notification to each connection
      for (String connectionId in allConnectionIds) {
        await _sendSOSNotificationToUser(connectionId, userName, sosData);
      }

      // Send PUSH NOTIFICATIONS to all connections
      await _sendPushNotificationsToAllConnections(allConnectionIds, userName, sosData);

      // Store notifications sent
      await _firestore.collection('users').doc(userId).update({
        'lastSOSTimestamp': FieldValue.serverTimestamp(),
        'lastSOSRecipients': allConnectionIds,
      });

    } catch (e) {
      print("Error notifying connections: $e");
    }
  }

  // Send push notifications to all connections
  Future<void> _sendPushNotificationsToAllConnections(
      List<String> connectionIds,
      String senderName,
      Map<String, dynamic> sosData,
      ) async {
    try {
      // Try OneSignal first, fallback to Cloud Functions
      bool useOneSignal = false;
      
      print("📱 [SOS] Checking OneSignal availability...");
      
      // Check if OneSignal is available
      try {
        // Import OneSignalService at top of file
        // ignore: avoid_slow_async_io
        final oneSignalService = await _checkOneSignalAvailable();
        useOneSignal = oneSignalService;
        print("📱 [SOS] OneSignal available: $useOneSignal");
      } catch (e) {
        print("⚠️ [SOS] OneSignal not available, using Cloud Functions");
        print("   - Error: $e");
      }

      if (useOneSignal) {
        print("📱 [SOS] Using OneSignal for notifications");
        // Use OneSignal
        await _sendPushNotificationsViaOneSignal(
          connectionIds: connectionIds,
          senderName: senderName,
          sosData: sosData,
        );
      } else {
        print("📱 [SOS] Using Cloud Functions (FCM) for notifications");
        // Use Cloud Functions (existing method)
        List<String> fcmTokens = [];

        // Get FCM tokens for all connections
        for (String connectionId in connectionIds) {
          String? token = await _getUserFCMToken(connectionId);
          if (token != null && token.isNotEmpty) {
            fcmTokens.add(token);
          }
        }

        if (fcmTokens.isNotEmpty) {
          // Get the actual SOS ID from sosData
          final sosId = sosData['sosId'] as String? ?? '';
          
          print("📱 [SOS] Preparing to send push notifications:");
          print("   - SOS ID: $sosId");
          print("   - Sender: $senderName");
          print("   - FCM tokens found: ${fcmTokens.length}");
          
          // Send push notification via Cloud Function
          await _sendPushNotificationViaCloudFunction(
            tokens: fcmTokens,
            title: '🚨 EMERGENCY SOS: $senderName',
            body: '$senderName has activated an emergency SOS! Tap to view location.',
            data: {
              'type': 'sos_alert',
              'sosId': sosId, // Use actual SOS ID
              'senderName': senderName,
              'senderUserId': sosData['userId'] as String? ?? '',
              'latitude': (sosData['location'] as Map<String, dynamic>?)?['latitude']?.toString() ?? '0',
              'longitude': (sosData['location'] as Map<String, dynamic>?)?['longitude']?.toString() ?? '0',
              'timestamp': DateTime.now().toIso8601String(),
            },
          );

          print("✅ [SOS] Push notification request completed for ${fcmTokens.length} devices");
        } else {
          print("⚠️ [SOS] No FCM tokens found for connections");
          print("   - Connection IDs: $connectionIds");
          print("   - Make sure receivers have logged in and initialized FCM");
        }
      }

    } catch (e) {
      print("Error sending push notifications: $e");
    }
  }

  // Check if OneSignal is available
  Future<bool> _checkOneSignalAvailable() async {
    return OneSignalService.isInitialized;
  }

  // Send push notifications via OneSignal
  Future<void> _sendPushNotificationsViaOneSignal({
    required List<String> connectionIds,
    required String senderName,
    required Map<String, dynamic> sosData,
  }) async {
    try {
      if (connectionIds.isEmpty) {
        print("⚠️ [SOS] No connections to notify");
        return;
      }

      final sosId = sosData['sosId'] as String? ?? '';
      
      print("📱 [SOS] Starting OneSignal notification process:");
      print("   - Total connections: ${connectionIds.length}");
      print("   - Connection IDs (External User IDs): $connectionIds");
      print("   - SOS ID: $sosId");
      print("   - Sender: $senderName");
      
      // Use External User IDs (Firebase User IDs) directly
      // No need to look up Player IDs - External User IDs work directly!
      await OneSignalService.sendNotification(
        externalUserIds: connectionIds, // Use Firebase User IDs directly
        title: '🚨 EMERGENCY SOS: $senderName',
        body: '$senderName has activated an emergency SOS! Tap to view location.',
        data: {
          'type': 'sos_alert',
          'sosId': sosId,
          'senderName': senderName,
          'senderUserId': sosData['userId'] as String? ?? '',
          'latitude': (sosData['location'] as Map<String, dynamic>?)?['latitude']?.toString() ?? '0',
          'longitude': (sosData['location'] as Map<String, dynamic>?)?['longitude']?.toString() ?? '0',
          'timestamp': DateTime.now().toIso8601String(),
        },
      );

      print("✅ [SOS] OneSignal notification sent to ${connectionIds.length} connection(s)");
    } catch (e, stackTrace) {
      print("❌ [SOS] Error sending OneSignal notifications: $e");
      print("   - Stack trace: $stackTrace");
      // Fallback to Cloud Functions
      throw e;
    }
  }

  // Get user's FCM token from Firestore
  Future<String?> _getUserFCMToken(String userId) async {
    try {
      DocumentSnapshot userDoc = await _firestore
          .collection('users')
          .doc(userId)
          .get();

      if (userDoc.exists) {
        Map<String, dynamic> data = userDoc.data() as Map<String, dynamic>;
        final token = data['fcmToken'] as String?;
        if (token != null && token.isNotEmpty) {
          print("✅ [SOS] Found FCM token for user $userId");
          return token;
        } else {
          print("⚠️ [SOS] No FCM token found for user $userId");
        }
      } else {
        print("⚠️ [SOS] User document not found: $userId");
      }
      return null;
    } catch (e) {
      print("❌ [SOS] Error getting FCM token for $userId: $e");
      return null;
    }
  }

  // Send SOS notification to a specific user (store in Firestore)
  Future<void> _sendSOSNotificationToUser(
      String targetUserId,
      String senderName,
      Map<String, dynamic> sosData
      ) async {
    try {
      // Create notification data
      Map<String, dynamic> notificationData = {
        'type': 'sos_alert',
        'title': 'EMERGENCY: SOS Alert from $senderName',
        'body': '$senderName has activated an emergency SOS. Tap to view location.',
        'senderUserId': sosData['userId'],
        'senderName': senderName,
        'sosData': sosData,
        'timestamp': FieldValue.serverTimestamp(),
        'read': false,
      };

      // Store notification in target user's notifications
      await _firestore
          .collection('users')
          .doc(targetUserId)
          .collection('notifications')
          .add(notificationData);

    } catch (e) {
      print("Error sending notification to $targetUserId: $e");
    }
  }

  // Send push notification using Cloud Function
  Future<void> _sendPushNotificationViaCloudFunction({
    required List<String> tokens,
    required String title,
    required String body,
    required Map<String, String> data,
  }) async {
    try {
      print("📤 [SOS] Queuing push notification:");
      print("   - Tokens count: ${tokens.length}");
      print("   - Title: $title");
      print("   - Body: $body");
      print("   - Data: $data");
      
      // Call Cloud Function to send notifications
      final docRef = await _firestore.collection('pushNotificationsQueue').add({
        'tokens': tokens,
        'title': title,
        'body': body,
        'data': data,
        'timestamp': FieldValue.serverTimestamp(),
        'status': 'pending',
      });

      print("✅ [SOS] Push notification queued successfully!");
      print("   - Queue document ID: ${docRef.id}");
      print("   - Tokens: ${tokens.join(', ')}");
    } catch (e) {
      print("❌ [SOS] Error queuing push notification: $e");
      print("   - Stack trace: ${StackTrace.current}");
    }
  }

  // Start continuous location tracking for active SOS
  void _startLocationTracking(String sosId, String userId, String userName) {
    // Stop any existing tracking
    _stopLocationTracking();
    
    // Request background location permission for continuous tracking
    _requestLocationPermission().then((hasPermission) {
      if (!hasPermission) {
        print("Location permission not granted for continuous tracking");
        return;
      }
      
      // Start location stream with high accuracy
      _locationSubscription = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5, // Update every 5 meters for emergencies
        ),
      ).listen(
        (Position position) {
          // Update location
          final location = {
            'latitude': position.latitude,
            'longitude': position.longitude,
            'timestamp': DateTime.now().toIso8601String(),
            'accuracy': position.accuracy,
            'altitude': position.altitude,
            'heading': position.heading,
            'speed': position.speed,
          };
          
          _lastKnownLocation = location;
          _updateLocationInFirestore(sosId, userId, userName, location);
        },
        onError: (error) {
          print("Location stream error: $error");
          // Try to use last known location
          getLastKnownLocation().then((lastLocation) {
            if (lastLocation != null && sosId == _activeSOSId) {
              _updateLocationInFirestore(sosId, userId, userName, lastLocation);
            }
          });
        },
      );
      
      print("Started continuous location tracking for SOS: $sosId");
      
      // Also set up a timer to periodically update location even if stream fails
      _locationUpdateTimer = Timer.periodic(
        const Duration(seconds: 10), // Update every 10 seconds for emergencies
        (timer) async {
          if (sosId != _activeSOSId) {
            timer.cancel();
            return;
          }
          
          try {
            final currentLocation = await getCurrentLocation();
            if (currentLocation != null) {
              _updateLocationInFirestore(sosId, userId, userName, currentLocation);
            } else {
              // Try last known location
              final lastLocation = await getLastKnownLocation();
              if (lastLocation != null) {
                _updateLocationInFirestore(sosId, userId, userName, lastLocation);
              }
            }
          } catch (e) {
            print("Error in periodic location update: $e");
          }
        },
      );
    });
  }

  // Stop location tracking
  void _stopLocationTracking() {
    _locationSubscription?.cancel();
    _locationSubscription = null;
    _locationUpdateTimer?.cancel();
    _locationUpdateTimer = null;
    _activeSOSId = null;
    print("Stopped location tracking");
  }

  // Update location in Firestore and notify connections
  Future<void> _updateLocationInFirestore(
    String sosId,
    String userId,
    String userName,
    Map<String, dynamic> location,
  ) async {
    try {
      // Update SOS alert with latest (current) location only
      await _firestore.collection('sosAlerts').doc(sosId).update({
        'location': location,
        'lastLocationUpdate': FieldValue.serverTimestamp(),
        'locationUpdatedAt': DateTime.now().toIso8601String(),
      });
      
      // Update user's last known location
      await _firestore.collection('users').doc(userId).update({
        'lastKnownLocation': location,
        'lastLocationUpdate': FieldValue.serverTimestamp(),
      });
      
      // Notify all connections about location update
      await _notifyConnectionsOfLocationUpdate(userId, userName, sosId, location);
      
      print("Location updated for SOS: $sosId");
    } catch (e) {
      print("Error updating location in Firestore: $e");
    }
  }

  // Notify connections about location update
  Future<void> _notifyConnectionsOfLocationUpdate(
    String userId,
    String userName,
    String sosId,
    Map<String, dynamic> location,
  ) async {
    try {
      // Get all connections
      final elderlySnapshot = await _firestore
          .collection('users')
          .doc(userId)
          .collection('elderlyConnections')
          .get();

      final caregiverSnapshot = await _firestore
          .collection('users')
          .doc(userId)
          .collection('caregiverConnections')
          .get();

      List<String> allConnectionIds = [];
      for (var doc in elderlySnapshot.docs) {
        allConnectionIds.add(doc.id);
      }
      for (var doc in caregiverSnapshot.docs) {
        allConnectionIds.add(doc.id);
      }
      allConnectionIds = allConnectionIds.toSet().toList();

      // Update notifications for each connection with latest location
      for (String connectionId in allConnectionIds) {
        // Find the most recent SOS notification for this user
        final notificationsSnapshot = await _firestore
            .collection('users')
            .doc(connectionId)
            .collection('notifications')
            .where('type', isEqualTo: 'sos_alert')
            .where('senderUserId', isEqualTo: userId)
            .orderBy('timestamp', descending: true)
            .limit(1)
            .get();

        if (notificationsSnapshot.docs.isNotEmpty) {
          final notificationDoc = notificationsSnapshot.docs.first;
          final notificationData = notificationDoc.data();
          
          // Update the sosData with latest location
          if (notificationData['sosData'] != null) {
            final sosData = Map<String, dynamic>.from(notificationData['sosData']);
            sosData['location'] = location;
            sosData['lastLocationUpdate'] = DateTime.now().toIso8601String();
            
            await notificationDoc.reference.update({
              'sosData': sosData,
              'lastLocationUpdate': FieldValue.serverTimestamp(),
            });
          }
        }
      }

      // Send push notification with location update
      List<String> fcmTokens = [];
      for (String connectionId in allConnectionIds) {
        String? token = await _getUserFCMToken(connectionId);
        if (token != null && token.isNotEmpty) {
          fcmTokens.add(token);
        }
      }

      if (fcmTokens.isNotEmpty) {
        await _sendPushNotificationViaCloudFunction(
          tokens: fcmTokens,
          title: '📍 Location Update: $userName',
          body: '$userName\'s location has been updated. Tap to view.',
          data: {
            'type': 'sos_location_update',
            'sosId': sosId,
            'senderName': userName,
            'senderUserId': userId,
            'latitude': location['latitude'].toString(),
            'longitude': location['longitude'].toString(),
            'timestamp': DateTime.now().toIso8601String(),
          },
        );
      }
    } catch (e) {
      print("Error notifying connections of location update: $e");
    }
  }

  // Cancel SOS alert
  Future<void> cancelSOSAlert(String sosId) async {
    try {
      User? user = _auth.currentUser;
      if (user == null) return;

      // Stop location tracking
      if (_activeSOSId == sosId) {
        _stopLocationTracking();
      }

      await _firestore.collection('sosAlerts').doc(sosId).update({
        'status': 'inactive',
        'cancelledAt': FieldValue.serverTimestamp(),
      });

      // Also update in user's SOS history
      await _firestore.collection('users')
          .doc(user.uid)
          .collection('sosHistory')
          .doc(sosId)
          .update({
        'status': 'inactive',
        'cancelledAt': FieldValue.serverTimestamp(),
      });

      // Update all notifications for this SOS alert
      await _updateNotificationsForCancelledSOS(user.uid, sosId);

    } catch (e) {
      print("Error cancelling SOS: $e");
    }
  }

  // Update notifications when SOS is cancelled
  Future<void> _updateNotificationsForCancelledSOS(String userId, String sosId) async {
    try {
      // Get all connections
      final elderlySnapshot = await _firestore
          .collection('users')
          .doc(userId)
          .collection('elderlyConnections')
          .get();

      final caregiverSnapshot = await _firestore
          .collection('users')
          .doc(userId)
          .collection('caregiverConnections')
          .get();

      List<String> allConnectionIds = [];
      for (var doc in elderlySnapshot.docs) {
        allConnectionIds.add(doc.id);
      }
      for (var doc in caregiverSnapshot.docs) {
        allConnectionIds.add(doc.id);
      }
      allConnectionIds = allConnectionIds.toSet().toList();

      // Update notifications for each connection
      for (String connectionId in allConnectionIds) {
        final notificationsSnapshot = await _firestore
            .collection('users')
            .doc(connectionId)
            .collection('notifications')
            .where('type', isEqualTo: 'sos_alert')
            .where('senderUserId', isEqualTo: userId)
            .get();

        for (var notificationDoc in notificationsSnapshot.docs) {
          final notificationData = notificationDoc.data();
          final sosData = notificationData['sosData'] as Map<String, dynamic>?;
          
          // Check if this notification is for the cancelled SOS
          if (sosData != null && sosData['sosId'] == sosId) {
            // Update sosData status
            final updatedSosData = Map<String, dynamic>.from(sosData);
            updatedSosData['status'] = 'inactive';
            updatedSosData['cancelledAt'] = DateTime.now().toIso8601String();
            
            await notificationDoc.reference.update({
              'sosData': updatedSosData,
            });
          }
        }
      }
    } catch (e) {
      print("Error updating notifications for cancelled SOS: $e");
    }
  }
  
  // Cleanup method to call when service is disposed
  void dispose() {
    _stopLocationTracking();
  }

  // Get active SOS alerts for current user
  Stream<QuerySnapshot> getActiveSOSAlerts() {
    User? user = _auth.currentUser;
    if (user == null) {
      return const Stream.empty();
    }

    return _firestore
        .collection('sosAlerts')
        .where('userId', isEqualTo: user.uid)
        .where('status', isEqualTo: 'active')
        .orderBy('timestamp', descending: true)
        .limit(1)
        .snapshots();
  }

  // Check if user has any active SOS
  Future<bool> hasActiveSOS() async {
    User? user = _auth.currentUser;
    if (user == null) return false;

    final snapshot = await _firestore
        .collection('sosAlerts')
        .where('userId', isEqualTo: user.uid)
        .where('status', isEqualTo: 'active')
        .limit(1)
        .get();

    return snapshot.docs.isNotEmpty;
  }

  // Resume location tracking for active SOS (called when app reopens)
  Future<void> resumeLocationTrackingIfActive() async {
    try {
      User? user = _auth.currentUser;
      if (user == null) return;

      // Don't resume if tracking is already active
      if (_activeSOSId != null && _locationSubscription != null) {
        print("Location tracking already active, skipping resume");
        return;
      }

      // Check if there's an active SOS
      final snapshot = await _firestore
          .collection('sosAlerts')
          .where('userId', isEqualTo: user.uid)
          .where('status', isEqualTo: 'active')
          .orderBy('timestamp', descending: true)
          .limit(1)
          .get();

      if (snapshot.docs.isNotEmpty) {
        final sosDoc = snapshot.docs.first;
        final sosId = sosDoc.id;
        
        // Get user data
        DocumentSnapshot userDoc = await _firestore
            .collection('users')
            .doc(user.uid)
            .get();
        
        if (userDoc.exists) {
          Map<String, dynamic> userData = userDoc.data() as Map<String, dynamic>;
          String userName = userData['UserName'] ?? 'User';
          
          // Resume location tracking
          print("Resuming location tracking for active SOS: $sosId");
          _activeSOSId = sosId;
          _startLocationTracking(sosId, user.uid, userName);
        }
      }
    } catch (e) {
      print("Error resuming location tracking: $e");
    }
  }
}