import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart';

class SOSNotificationsScreen extends StatefulWidget {
  const SOSNotificationsScreen({super.key});

  @override
  State<SOSNotificationsScreen> createState() => _SOSNotificationsScreenState();
}

class _SOSNotificationsScreenState extends State<SOSNotificationsScreen> {
  final Color primaryColor = const Color(0xFF2E96B2);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('SOS Alerts'),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(FirebaseAuth.instance.currentUser?.uid)
            .collection('notifications')
            .where('type', isEqualTo: 'sos_alert')
            .orderBy('timestamp', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(child: CircularProgressIndicator(color: primaryColor));
          }

          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.notifications_off, size: 80, color: Colors.grey[400]),
                  SizedBox(height: 20),
                  Text(
                    'No SOS Alerts',
                    style: TextStyle(
                      fontSize: 18,
                      color: Colors.grey[600],
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'You have no emergency alerts',
                    style: TextStyle(
                      color: Colors.grey[500],
                    ),
                  ),
                ],
              ),
            );
          }

          final notifications = snapshot.data!.docs;

          return ListView.builder(
            itemCount: notifications.length,
            itemBuilder: (context, index) {
              final doc = notifications[index];
              final data = doc.data() as Map<String, dynamic>;

              return _buildSOSNotificationCard(data, doc.id);
            },
          );
        },
      ),
    );
  }

  Widget _buildSOSNotificationCard(Map<String, dynamic> data, String docId) {
    final senderName = data['senderName'] ?? 'Unknown';
    final timestamp = data['timestamp'] != null
        ? (data['timestamp'] as Timestamp).toDate()
        : DateTime.now();
    final sosData = data['sosData'] as Map<String, dynamic>?;
    final isRead = data['read'] ?? false;

    return Card(
      margin: const EdgeInsets.all(12),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isRead ? Colors.grey[300]! : Colors.red,
          width: isRead ? 1 : 2,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.emergency,
                  color: Colors.red,
                  size: 24,
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'EMERGENCY: $senderName',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.red,
                    ),
                  ),
                ),
                if (!isRead)
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: Colors.red,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),

            SizedBox(height: 12),

            Text(
              'Emergency SOS activated',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),

            SizedBox(height: 8),

            Text(
              'Time: ${_formatDateTime(timestamp)}',
              style: TextStyle(
                color: Colors.grey[600],
                fontSize: 14,
              ),
            ),

            if (sosData != null && sosData['location'] != null) ...[
              SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: () => _openLocationInMaps(sosData['location']),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                ),
                icon: Icon(Icons.location_on),
                label: Text('View Location on Map'),
              ),
            ],

            SizedBox(height: 12),

            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => _markAsRead(docId),
                  child: Text(
                    'Mark as Read',
                    style: TextStyle(color: primaryColor),
                  ),
                ),
                SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () => _callEmergency(sosData?['userPhone']),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                  ),
                  child: Text('Call Emergency'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.day}/${dateTime.month}/${dateTime.year} ${dateTime.hour}:${dateTime.minute.toString().padLeft(2, '0')}';
  }

  void _openLocationInMaps(Map<String, dynamic>? location) async {
    if (location == null) return;

    final lat = location['latitude'];
    final lng = location['longitude'];
    final url = 'https://www.google.com/maps/search/?api=1&query=$lat,$lng';

    if (await canLaunchUrl(Uri.parse(url))) {
      await launchUrl(Uri.parse(url));
    }
  }

  void _markAsRead(String docId) async {
    await FirebaseFirestore.instance
        .collection('users')
        .doc(FirebaseAuth.instance.currentUser?.uid)
        .collection('notifications')
        .doc(docId)
        .update({'read': true});
  }

  void _callEmergency(String? phoneNumber) async {
    String url = phoneNumber != null
        ? 'tel:$phoneNumber'
        : 'tel:999';  // Default emergency number

    if (await canLaunchUrl(Uri.parse(url))) {
      await launchUrl(Uri.parse(url));
    }
  }
}