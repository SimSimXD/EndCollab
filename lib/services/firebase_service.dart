import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../Medication/medicationModel.dart';
import '../database/medication_database.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

class FirebaseService {
  static Future<void> saveMedicationToFirebase(Medication med, {String? targetUserId}) async {
    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception("No user logged in");

      // Use targetUserId if available, otherwise use current user's UID
      final userId = targetUserId ?? user.uid;

      final medsCollection = FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('medications');

      // Convert medication to map
      final medMap = med.toMap();

      // Ensure databaseEntry is properly serialized
      if (med.databaseEntry != null) {
        medMap['databaseEntry'] = med.databaseEntry;
      }

      await medsCollection.doc(med.id).set(medMap);
      print("Medication saved for user ${user.uid}");
    } catch (e, s) {
      print("Error saving medication: $e");
      print(s);
      rethrow;
    }
  }

  static Stream<List<Medication>> getMedicationsStream({String? userId}) {
    final User? user = FirebaseAuth.instance.currentUser;
    if (user == null) return Stream.value([]);
    
    final targetId = userId ?? user.uid;

    final medsCollection = FirebaseFirestore.instance
        .collection('users')
        .doc(targetId)
        .collection('medications');

    return medsCollection.snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data();
        
        List<DateTime> intakeHistory = [];
        if (data['intakeHistory'] != null) {
          final timestamps = data['intakeHistory'] as List<dynamic>;
          intakeHistory = timestamps.map((ts) {
            if (ts is Timestamp) {
              return ts.toDate();
            }
            return DateTime.now();
          }).toList();
        }

        final medication = Medication.fromMap(data, doc.id);
        medication.intakeHistory = intakeHistory;
        return medication;
      }).toList();
    });
  }

  static Future<List<Medication>> getMedicationsFromFirebase({String? userId}) async {
    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception("No user logged in");
      
      final targetId = userId ?? user.uid;

      final medsCollection = FirebaseFirestore.instance
          .collection('users')
          .doc(targetId)
          .collection('medications');

      final snapshot = await medsCollection.get();

      return snapshot.docs.map((doc) {
        final data = doc.data();

        // Convert intakeHistory timestamps back to DateTime
        List<DateTime> intakeHistory = [];
        if (data['intakeHistory'] != null) {
          final timestamps = data['intakeHistory'] as List<dynamic>;
          intakeHistory = timestamps.map((ts) {
            if (ts is Timestamp) {
              return ts.toDate();
            }
            return DateTime.now();
          }).toList();
        }

        // Create medication from map
        final medication = Medication.fromMap(data, doc.id);

        // Set the intake history
        medication.intakeHistory = intakeHistory;

        // Convert databaseEntry back to MedicationDatabaseEntry if needed
        if (medication.databaseEntry != null) {
          try {
            // You can optionally convert it back to MedicationDatabaseEntry object
            // For now, we keep it as a Map
          } catch (e) {
            print("Error converting databaseEntry: $e");
          }
        }

        return medication;
      }).toList();
    } catch (e, s) {
      print("Error fetching medications: $e");
      print(s);
      return [];
    }
  }

  // New method to save medication from database entry
  static Future<void> saveMedicationFromDatabaseEntry(
      MedicationDatabaseEntry entry,
      ) async {
    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception("No user logged in");

      // Create medication from database entry
      final medication = Medication.fromDatabaseEntry(entry);

      // Save to Firebase
      await saveMedicationToFirebase(medication);

      print("Medication from database saved: ${entry.name}");
    } catch (e, s) {
      print("Error saving medication from database: $e");
      print(s);
      rethrow;
    }
  }

  // Update medication in Firebase
  static Future<void> updateMedicationInFirebase(Medication med) async {
    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception("No user logged in");

      final medsCollection = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('medications');

      final medMap = med.toMap();
      medMap['updatedAt'] = Timestamp.now();

      await medsCollection.doc(med.id).update(medMap);
      print("Medication updated for user ${user.uid}");
    } catch (e, s) {
      print("Error updating medication: $e");
      print(s);
      rethrow;
    }
  }

  // Delete medication from Firebase
  static Future<void> deleteMedicationFromFirebase(String medicationId) async {
    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception("No user logged in");

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('medications')
          .doc(medicationId)
          .delete();

      print("Medication deleted: $medicationId");
    } catch (e, s) {
      print("Error deleting medication: $e");
      print(s);
      rethrow;
    }
  }

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
// ========== SOS ALERT FUNCTIONS ==========

  Future<String> createSOSAlert({
    required String triggerType,
    required String severity,
    required String emergencyType,
    String? description,
    String? dependentId,
  }) async {
    try {
      final User? user = _auth.currentUser;
      if (user == null) throw Exception("No user logged in");

      final locationData = await _getCurrentLocation();
      String? address;
      if (locationData['coordinates'] != null) {
        address = await _getAddressFromCoordinates(
          locationData['coordinates']!['latitude']!,
          locationData['coordinates']!['longitude']!,
        );
      }

      final alertId = _firestore.collection('sos_alerts').doc().id;

      final alertData = {
        'triggerInfo': {
          'triggeredBy': user.uid,
          'triggeredAt': FieldValue.serverTimestamp(),
          'triggerType': triggerType,
          'deviceInfo': {
            'platform': await _getPlatformInfo(),
            'appVersion': '1.0.0',
            'locationEnabled': locationData['coordinates'] != null,
          },
        },
        'emergencyInfo': {
          'severity': severity,
          'emergencyType': emergencyType,
          'description': description ?? 'Emergency assistance needed',
          'dependentId': dependentId,
        },
        'locationData': locationData['coordinates'] != null ? {
          'coordinates': locationData['coordinates'],
          'address': address,
          'lastUpdated': FieldValue.serverTimestamp(),
        } : null,
        'status': 'active',
        'notifications': {
          'sentTo': [],
          'acknowledgedBy': [],
          'firstNotificationAt': null,
          'lastNotificationAt': null,
        },
        'timeline': [
          {
            'action': 'alert_triggered',
            'userId': user.uid,
            'timestamp': FieldValue.serverTimestamp(),
            'notes': 'SOS button pressed - ${_getTriggerNotes(triggerType)}',
          },
        ],
      };

      if (locationData['coordinates'] == null) {
        alertData.remove('locationData');
      }

      await _firestore.collection('sos_alerts').doc(alertId).set(alertData);
      await _notifyCaregivers(alertId, user.uid);

      print("SOS Alert created: $alertId");
      return alertId;
    } catch (e, s) {
      print("Error creating SOS alert: $e");
      print(s);
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _getCurrentLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw Exception('Location services are disabled');
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          throw Exception('Location permissions are denied');
        }
      }

      if (permission == LocationPermission.deniedForever) {
        throw Exception('Location permissions are permanently denied');
      }

      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 10),
      );

      return {
        'coordinates': {
          'latitude': position.latitude,
          'longitude': position.longitude,
          'accuracy': position.accuracy,
        }
      };
    } catch (e) {
      print("Error getting location: $e");
      return {'coordinates': null};
    }
  }

  Future<String?> _getAddressFromCoordinates(double lat, double lng) async {
    try {
      List<Placemark> placemarks = await placemarkFromCoordinates(lat, lng);
      if (placemarks.isNotEmpty) {
        Placemark place = placemarks.first;
        return '${place.street}, ${place.locality}, ${place.administrativeArea} ${place.postalCode}, ${place.country}';
      }
      return null;
    } catch (e) {
      print("Error getting address: $e");
      return null;
    }
  }

  Future<String> _getPlatformInfo() async {
    return 'Flutter';
  }

  String _getTriggerNotes(String triggerType) {
    switch (triggerType) {
      case 'manual':
        return 'User manually triggered SOS';
      case 'fall_detection':
        return 'Automatic fall detection triggered SOS';
      case 'medical_emergency':
        return 'Medical emergency detected';
      default:
        return 'Emergency situation detected';
    }
  }

  Future<void> _notifyCaregivers(String alertId, String triggeredBy) async {
    try {
      final caregiverConnections = await _firestore
          .collection('users')
          .doc(triggeredBy)
          .collection('caregiverConnections')
          .get();

      List<String> caregiverUserIds = [];
      for (var doc in caregiverConnections.docs) {
        caregiverUserIds.add(doc.id);
      }

      if (caregiverUserIds.isNotEmpty) {
        await _firestore.collection('sos_alerts').doc(alertId).update({
          'notifications.sentTo': caregiverUserIds,
          'notifications.firstNotificationAt': FieldValue.serverTimestamp(),
          'notifications.lastNotificationAt': FieldValue.serverTimestamp(),
        });

        await _sendPushNotifications(caregiverUserIds, alertId, triggeredBy);
      }

      print("Notified ${caregiverUserIds.length} caregivers about SOS alert: $alertId");
    } catch (e) {
      print("Error notifying caregivers: $e");
    }
  }

  Future<void> _sendPushNotifications(
      List<String> caregiverUserIds, String alertId, String triggeredBy) async {
    try {
      print("Would send push notifications to ${caregiverUserIds.length} caregivers");
    } catch (e) {
      print("Error sending push notifications: $e");
    }
  }

  Future<void> updateSOSAlertStatus(String alertId, String status, {String? resolutionNotes}) async {
    try {
      final User? user = _auth.currentUser;
      if (user == null) throw Exception("No user logged in");

      final updateData = {
        'status': status,
        'timeline': FieldValue.arrayUnion([
          {
            'action': 'status_updated',
            'userId': user.uid,
            'timestamp': FieldValue.serverTimestamp(),
            'notes': 'Status changed to $status',
          }
        ]),
      };

      if (status == 'resolved' && resolutionNotes != null) {
        updateData['responseInfo.resolutionNotes'] = resolutionNotes;
        updateData['responseInfo.resolvedBy'] = user.uid;
        updateData['responseInfo.resolvedAt'] = FieldValue.serverTimestamp();
      } else if (status == 'responding') {
        updateData['responseInfo.firstResponder'] = user.uid;
        updateData['responseInfo.respondedAt'] = FieldValue.serverTimestamp();
      }

      await _firestore.collection('sos_alerts').doc(alertId).update(updateData);
      print("SOS Alert $alertId status updated to: $status");
    } catch (e, s) {
      print("Error updating SOS alert status: $e");
      print(s);
      rethrow;
    }
  }

  Stream<QuerySnapshot> getActiveSOSAlerts() {
    final User? user = _auth.currentUser;
    if (user == null) throw Exception("No user logged in");

    return _firestore
        .collection('sos_alerts')
        .where('triggerInfo.triggeredBy', isEqualTo: user.uid)
        .where('status', whereIn: ['active', 'responding'])
        .snapshots();
  }

  Stream<QuerySnapshot> getCaregiverSOSAlerts() {
    final User? user = _auth.currentUser;
    if (user == null) throw Exception("No user logged in");

    return _firestore
        .collection('sos_alerts')
        .where('notifications.sentTo', arrayContains: user.uid)
        .where('status', whereIn: ['active', 'responding'])
        .snapshots();
  }

}