import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'SOSLiveMapScreen.dart';
import '../services/app_localizations.dart';
import '../ReminderModule/safetyNet.dart';

class NotificationsScreen extends StatefulWidget {
  final bool showActiveOnly; // true = show active SOS + unread, false = show inactive SOS + read
  
  const NotificationsScreen({
    super.key,
    this.showActiveOnly = true, // Default to showing active/unread notifications
  });

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final Color primaryColor = const Color(0xFF2E96B2);
  String _selectedRange = 'all'; // all, 7d, 30d

  Stream<QuerySnapshot<Map<String, dynamic>>> _notificationStream() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return const Stream.empty();
    }

    return FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('notifications')
        .orderBy('timestamp', descending: true)
        .snapshots();
  }

  // Filter and sort notifications
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _processNotifications(
      List<QueryDocumentSnapshot<Map<String, dynamic>>> notifications) {
    List<QueryDocumentSnapshot<Map<String, dynamic>>> filtered = notifications;

    // Filter based on showActiveOnly flag
    if (widget.showActiveOnly) {
      // Show: Active SOS alerts + Unread notifications from other modules
      filtered = notifications.where((doc) {
        final data = doc.data();
        final isRead = data['read'] ?? false;
        final type = data['type'] ?? 'general';
        final sosData = data['sosData'] as Map<String, dynamic>?;
        final sosStatus = sosData?['status'] as String?;
        final status = data['status'] ?? 'active';
        
        // For SOS alerts: only show if status is 'active'
        if (type == 'sos_alert') {
          return sosStatus == 'active';
        }
        
        // For other notifications: only show if unread
        // OR if it's an active medication alert (even if read, show active ones)
        if (!isRead) return true;
        if (type == 'medication_missed' && status == 'active') return true;
        
        return false;
      }).toList();
    } else {
      // Show: Inactive SOS alerts + Read notifications from other modules
      filtered = notifications.where((doc) {
        final data = doc.data();
        final isRead = data['read'] ?? false;
        final type = data['type'] ?? 'general';
        final sosData = data['sosData'] as Map<String, dynamic>?;
        final sosStatus = sosData?['status'] as String?;
        final status = data['status'] ?? 'active';
        
        // For SOS alerts: only show if status is 'inactive'
        if (type == 'sos_alert') {
          return sosStatus == 'inactive';
        }
        
        // For other notifications: only show if read
        // OR if it's a resolved medication alert
        if (isRead) return true;
        if (type == 'medication_missed' && status != 'active') return true;
        
        return false;
      }).toList();
    }

    // Apply date range filter when selected (for history view)
    if (_selectedRange != 'all') {
      final now = DateTime.now();
      filtered = filtered.where((doc) {
        final data = doc.data();
        final ts = data['timestamp'] as Timestamp?;
        if (ts == null) return false;
        final dt = ts.toDate();
        if (_selectedRange == '7d') {
          return dt.isAfter(now.subtract(const Duration(days: 7)));
        }
        if (_selectedRange == '30d') {
          return dt.isAfter(now.subtract(const Duration(days: 30)));
        }
        return true;
      }).toList();
    }

    // Sort: Active SOS alerts always on top, then active medication alerts, then by timestamp
    filtered.sort((a, b) {
      final aData = a.data();
      final bData = b.data();
      
      final aType = aData['type'] ?? 'general';
      final bType = bData['type'] ?? 'general';
      
      final aSosData = aData['sosData'] as Map<String, dynamic>?;
      final bSosData = bData['sosData'] as Map<String, dynamic>?;
      
      final aSosStatus = aSosData?['status'] as String?;
      final bSosStatus = bSosData?['status'] as String?;
      
      final aIsActiveSOS = aType == 'sos_alert' && aSosStatus == 'active';
      final bIsActiveSOS = bType == 'sos_alert' && bSosStatus == 'active';
      
      final aIsActiveMedication = aType == 'medication_missed' && (aData['status'] ?? 'active') == 'active';
      final bIsActiveMedication = bType == 'medication_missed' && (bData['status'] ?? 'active') == 'active';
      
      // Active SOS alerts always come first
      if (aIsActiveSOS && !bIsActiveSOS) return -1;
      if (!aIsActiveSOS && bIsActiveSOS) return 1;
      
      // Then active medication alerts
      if (aIsActiveMedication && !bIsActiveMedication && !bIsActiveSOS) return -1;
      if (!aIsActiveMedication && bIsActiveMedication && !aIsActiveSOS) return 1;
      
      // Then sort by timestamp (already sorted by Firestore, but maintain order)
      final aTimestamp = aData['timestamp'] as Timestamp?;
      final bTimestamp = bData['timestamp'] as Timestamp?;
      
      if (aTimestamp != null && bTimestamp != null) {
        return bTimestamp.compareTo(aTimestamp); // Descending
      }
      
      return 0;
    });

    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(AppLocalizations.of(context)!.translate('notifications_title')),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        actions: [
          // Only show history toggle if viewing active notifications
          // If viewing history, show a button to go back to active notifications
          if (widget.showActiveOnly)
            IconButton(
              icon: Icon(Icons.history_outlined, color: Colors.white),
              tooltip: AppLocalizations.of(context)!.translate('show_history') ?? 'Show history',
              onPressed: () {
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(
                    builder: (_) => NotificationsScreen(showActiveOnly: false),
                  ),
                );
              },
            )
          else
            IconButton(
              icon: Icon(Icons.notifications_active, color: Colors.white),
              tooltip: AppLocalizations.of(context)!.translate('show_active_notifications') ?? 'Show active notifications',
              onPressed: () {
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(
                    builder: (_) => NotificationsScreen(showActiveOnly: true),
                  ),
                );
              },
            ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.filter_alt, color: Colors.white),
            tooltip: 'Filter by date range',
            onSelected: (value) {
              setState(() {
                _selectedRange = value;
              });
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'all',
                child: Text('All time'),
              ),
              const PopupMenuItem(
                value: '7d',
                child: Text('Past 7 days'),
              ),
              const PopupMenuItem(
                value: '30d',
                child: Text('Past 30 days'),
              ),
            ],
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _notificationStream(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(
              child: CircularProgressIndicator(color: primaryColor),
            );
          }

          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.notifications_off,
                      size: 80, color: Colors.grey[400]),
                  const SizedBox(height: 16),
                  Text(
                    AppLocalizations.of(context)!.translate('no_notifications'),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey[700],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    AppLocalizations.of(context)!.translate('new_alerts_msg'),
                    style: TextStyle(color: Colors.grey[500]),
                  ),
                ],
              ),
            );
          }

          final allNotifications = snapshot.data!.docs;
          final notifications = _processNotifications(allNotifications);

          // History banner and range chips (only show when viewing history)
          final modeBanner = !widget.showActiveOnly
              ? Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  color: const Color(0xFFE9F6FB),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.history, color: Color(0xFF2E96B2)),
                          const SizedBox(width: 8),
                          Text(
                            AppLocalizations.of(context)!.translate('notification_history') ?? 'Notification History',
                            style: TextStyle(
                              color: Colors.grey[800],
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          _buildRangeChip('all', 'All time'),
                          _buildRangeChip('7d', 'Past 7 days'),
                          _buildRangeChip('30d', 'Past 30 days'),
                        ],
                      ),
                    ],
                  ),
                )
              : const SizedBox.shrink();

          if (notifications.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    widget.showActiveOnly ? Icons.inbox_outlined : Icons.notifications_off,
                    size: 80,
                    color: Colors.grey[400],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    widget.showActiveOnly
                        ? AppLocalizations.of(context)!.translate('no_unread_notifications') ?? 'No unread notifications'
                        : AppLocalizations.of(context)!.translate('no_notifications') ?? 'No notifications',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey[700],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.showActiveOnly
                        ? AppLocalizations.of(context)!.translate('all_caught_up') ?? 'All caught up! No unread notifications or active SOS alerts.'
                        : AppLocalizations.of(context)!.translate('no_history_notifications') ?? 'No notification history available.',
                    style: TextStyle(color: Colors.grey[500]),
                  ),
                ],
              ),
            );
          }

          return Column(
            children: [
              if (!widget.showActiveOnly) modeBanner,
              Expanded(
                child: ListView.builder(
            itemCount: notifications.length,
            itemBuilder: (context, index) {
              final doc = notifications[index];
              final data = doc.data();
              final isRead = data['read'] ?? false;
              final type = data['type'] ?? 'general';
              final title = data['title'] ?? 'Notification';
              final body = data['body'] ?? '';
              final timestamp = data['timestamp'] is Timestamp
                  ? (data['timestamp'] as Timestamp).toDate()
                  : null;

              // Get SOS status for styling
              final sosData = data['sosData'] as Map<String, dynamic>?;
              final sosStatus = sosData?['status'] as String?;
              final isSOSActive = type == 'sos_alert' && sosStatus == 'active';
              final isSOSInactive = type == 'sos_alert' && sosStatus == 'inactive';
              
              // Update title for inactive SOS alerts
              final displayTitle = isSOSInactive 
                  ? '$title (${AppLocalizations.of(context)!.translate('resolved')})' 
                  : title;

              // Check for Alert Medication Missed
              if (type == 'medication_missed') {
                return _buildCriticalMedicationCard(doc, data);
              }

              return InkWell(
                onTap: () => _markAsRead(doc.id),
                child: Container(
                  decoration: BoxDecoration(
                    color: isSOSInactive 
                        ? Colors.grey[50] 
                        : (isRead ? Colors.white : const Color(0xFFE9F6FB)),
                    border: Border(
                      left: BorderSide(
                        color: isSOSInactive
                            ? Colors.grey[400]!
                            : (isRead ? Colors.transparent : Colors.red),
                        width: 4,
                      ),
                    ),
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8),
                    leading: _leadingIcon(type, isRead),
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            displayTitle,
                            style: TextStyle(
                              fontWeight:
                                  isRead ? FontWeight.w600 : FontWeight.bold,
                              color: isSOSInactive ? Colors.grey[600] : null,
                            ),
                          ),
                        ),
                        // Status badge for SOS alerts
                        if (type == 'sos_alert' && data['sosData'] != null)
                          _buildSOSStatusBadge(data['sosData']),
                      ],
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (body.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4, bottom: 6),
                            child: Text(
                              isSOSInactive 
                                  ? AppLocalizations.of(context)!.translate('sos_resolved_msg')
                                  : body,
                              style: TextStyle(
                                color: isSOSInactive ? Colors.grey[600] : null,
                                fontStyle: isSOSInactive ? FontStyle.italic : null,
                              ),
                            ),
                          ),
                        if (timestamp != null)
                          Text(
                            _formatDateTime(timestamp),
                            style: TextStyle(
                              color: Colors.grey[600],
                              fontSize: 12,
                            ),
                          ),
                        // Status indicator for SOS alerts
                        if (type == 'sos_alert' && data['sosData'] != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4, bottom: 4),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.info_outline,
                                  size: 14,
                                  color: Colors.grey[600],
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${AppLocalizations.of(context)!.translate('status_format').replaceAll('{status}', '')}${_getSOSStatusText(data['sosData'], context)}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: _getSOSStatusColor(data['sosData']),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (type == 'sos_alert' &&
                            data['sosData'] != null)
                          Builder(
                            builder: (context) {
                              final sosData = data['sosData'] as Map<String, dynamic>?;
                              final location = sosData?['location'];
                              final lastLocationUpdate = data['lastLocationUpdate'];
                              final locationUpdatedAt = sosData?['lastLocationUpdate'] ?? 
                                                       sosData?['locationUpdatedAt'];
                              final sosStatusInBuilder = sosData?['status'] as String?;
                              final isInactive = sosStatusInBuilder == 'inactive';
                              
                              if (location != null) {
                                return Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // Location update indicator (only show for active alerts)
                                      if (locationUpdatedAt != null && !isInactive)
                                        Padding(
                                          padding: const EdgeInsets.only(bottom: 4),
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.my_location,
                                                size: 12,
                                                color: Colors.green,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                AppLocalizations.of(context)!.translate('location_updated_ago')
                                                    .replaceAll('{timeAgo}', _formatTimeAgo(locationUpdatedAt, context)),
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: Colors.green[700],
                                                  fontStyle: FontStyle.italic,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      // View location buttons (wrap to avoid overflow)
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        children: [
                                          TextButton.icon(
                                            onPressed: () {
                                              print('Opening location in external maps: $location');
                                              if (location is Map<String, dynamic>) {
                                                _openLocation(location);
                                              } else {
                                                _showError(AppLocalizations.of(context)!.translate('error_invalid_coordinates'));
                                              }
                                            },
                                            icon: Icon(
                                              Icons.map_outlined,
                                              color: isInactive ? Colors.grey : primaryColor,
                                            ),
                                            style: TextButton.styleFrom(
                                              foregroundColor: isInactive 
                                                  ? Colors.grey 
                                                  : primaryColor,
                                            ),
                                            label: Text(
                                              isInactive 
                                                  ? AppLocalizations.of(context)!.translate('open_last_known_maps')
                                                  : AppLocalizations.of(context)!.translate('open_in_maps'),
                                            ),
                                          ),
                                          if (sosData?['sosId'] != null)
                                            TextButton.icon(
                                              onPressed: () {
                                                final sosId = sosData!['sosId'] as String;
                                                final senderName = sosData['userName'] as String? ?? 'User';
                                                Navigator.of(context).push(
                                                  MaterialPageRoute(
                                                    builder: (_) => SOSLiveMapScreen(
                                                      sosId: sosId,
                                                      senderName: senderName,
                                                    ),
                                                  ),
                                                );
                                              },
                                              icon: Icon(
                                                Icons.location_searching,
                                                color: isInactive ? Colors.grey : primaryColor,
                                              ),
                                              style: TextButton.styleFrom(
                                                foregroundColor: isInactive 
                                                    ? Colors.grey 
                                                    : primaryColor,
                                              ),
                                              label: Text(
                                                isInactive 
                                                    ? AppLocalizations.of(context)!.translate('live_map_last_known')
                                                    : AppLocalizations.of(context)!.translate('live_map'),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              }
                              return const SizedBox.shrink();
                            },
                          ),
                      ],
                    ),
                    trailing: isRead
                        ? null
                        : Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              color: Colors.red,
                              shape: BoxShape.circle,
                            ),
                          ),
                  ),
                ),
              );
            },
                  ),
                ),
              ],
            );
        },
      ),
    );
  }

  Widget _leadingIcon(String type, bool isRead) {
    final baseColor = isRead ? Colors.grey : primaryColor;
    switch (type) {
      case 'sos_alert':
        return CircleAvatar(
          backgroundColor: Colors.red.withOpacity(0.12),
          child: const Icon(Icons.emergency, color: Colors.red),
        );
      default:
        return CircleAvatar(
          backgroundColor: baseColor.withOpacity(0.12),
          child: Icon(Icons.notifications, color: baseColor),
        );
    }
  }

  Widget _buildRangeChip(String value, String label) {
    final isSelected = _selectedRange == value;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      selectedColor: primaryColor.withOpacity(0.15),
      labelStyle: TextStyle(
        color: isSelected ? primaryColor : Colors.grey[800],
        fontWeight: FontWeight.w600,
      ),
      onSelected: (_) {
        setState(() {
          _selectedRange = value;
        });
      },
    );
  }

  Widget _buildSOSStatusBadge(Map<String, dynamic> sosData) {
    final status = sosData['status'] as String? ?? 'unknown';
    final isActive = status == 'active';
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isActive ? Colors.red.withOpacity(0.1) : Colors.grey.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isActive ? Colors.red : Colors.grey,
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: isActive ? Colors.red : Colors.grey,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            isActive 
                ? AppLocalizations.of(context)!.translate('sos_status_active')
                : AppLocalizations.of(context)!.translate('sos_status_inactive'),
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: isActive ? Colors.red : Colors.grey[700],
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }

  String _getSOSStatusText(Map<String, dynamic> sosData, BuildContext context) {
    final status = sosData['status'] as String? ?? 'unknown';
    switch (status) {
      case 'active':
        return AppLocalizations.of(context)!.translate('active_emergency');
      case 'inactive':
        return AppLocalizations.of(context)!.translate('resolved');
      default:
        return AppLocalizations.of(context)!.translate('unknown');
    }
  }

  Color _getSOSStatusColor(Map<String, dynamic> sosData) {
    final status = sosData['status'] as String? ?? 'unknown';
    switch (status) {
      case 'active':
        return Colors.red;
      case 'inactive':
        return Colors.grey[700]!;
      default:
        return Colors.grey;
    }
  }

  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.day}/${dateTime.month}/${dateTime.year} '
        '${dateTime.hour.toString().padLeft(2, '0')}:'
        '${dateTime.minute.toString().padLeft(2, '0')}';
  }

  String _formatTimeAgo(dynamic timestamp, BuildContext context) {
    try {
      DateTime updateTime;
      if (timestamp is Timestamp) {
        updateTime = timestamp.toDate();
      } else if (timestamp is String) {
        updateTime = DateTime.parse(timestamp);
      } else {
        return AppLocalizations.of(context)!.translate('recently');
      }
      
      final now = DateTime.now();
      final difference = now.difference(updateTime);
      final suffix = AppLocalizations.of(context)!.translate('ago_suffix');
      
      if (difference.inSeconds < 60) {
        return '${difference.inSeconds}${AppLocalizations.of(context)!.translate('seconds_short')} $suffix';
      } else if (difference.inMinutes < 60) {
        return '${difference.inMinutes}${AppLocalizations.of(context)!.translate('minutes_short')} $suffix';
      } else if (difference.inHours < 24) {
        return '${difference.inHours}${AppLocalizations.of(context)!.translate('hours_short')} $suffix';
      } else {
        return '${difference.inDays}${AppLocalizations.of(context)!.translate('days_short')} $suffix';
      }
    } catch (e) {
      return AppLocalizations.of(context)!.translate('recently');
    }
  }

  Future<void> _markAsRead(String docId) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('notifications')
        .doc(docId)
        .update({'read': true});
  }

  Future<void> _resolveMedicationAlert(String docId) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('notifications')
          .doc(docId)
          .update({
        'status': 'resolved',
        'read': true,
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Alert marked as resolved"), backgroundColor: Colors.green),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
    }
  }

  Future<void> _openLocation(Map<String, dynamic> location) async {
    try {
      print('_openLocation called with: $location');
      
      // Handle different location data formats
      dynamic lat = location['latitude'];
      dynamic lng = location['longitude'];
      
      print('Extracted lat: $lat, lng: $lng');
      
      // If location is stored as a nested map or different structure
      if (lat == null || lng == null) {
        print('Lat/Lng null, checking for nested location...');
        // Try alternative structure
        if (location.containsKey('location')) {
          final nestedLocation = location['location'];
          if (nestedLocation is Map) {
            lat = nestedLocation['latitude'];
            lng = nestedLocation['longitude'];
            print('Found nested location - lat: $lat, lng: $lng');
          }
        }
      }
      
      if (lat == null || lng == null) {
        print('Location data is missing');
        _showError(AppLocalizations.of(context)!.translate('error_location_missing'));
        return;
      }
      
      // Convert to double if needed
      final latitude = lat is double ? lat : double.tryParse(lat.toString());
      final longitude = lng is double ? lng : double.tryParse(lng.toString());
      
      print('Parsed coordinates - latitude: $latitude, longitude: $longitude');
      
      if (latitude == null || longitude == null) {
        print('Invalid location coordinates');
        _showError(AppLocalizations.of(context)!.translate('error_invalid_coordinates'));
        return;
      }
      
      // Try multiple URL formats in order of preference
      final urlFormats = [
        // Google Maps web URL
        'https://www.google.com/maps/search/?api=1&query=$latitude,$longitude',
        // Google Maps app URL
        'https://maps.google.com/?q=$latitude,$longitude',
        // Geo URL (works on Android)
        'geo:$latitude,$longitude?q=$latitude,$longitude',
        // Alternative geo format
        'geo:0,0?q=$latitude,$longitude',
      ];
      
      bool launched = false;
      
      for (final urlString in urlFormats) {
        try {
          print('Trying URL: $urlString');
          final uri = Uri.parse(urlString);
          
          // Try to launch directly without checking canLaunchUrl first
          // canLaunchUrl can be unreliable on some devices
          try {
            launched = await launchUrl(
              uri,
              mode: LaunchMode.externalApplication,
            );
            if (launched) {
              print('Successfully launched: $urlString');
              break;
            }
          } catch (e) {
            print('Failed to launch $urlString: $e');
            // Try with platform default mode
            try {
              launched = await launchUrl(
                uri,
                mode: LaunchMode.platformDefault,
              );
              if (launched) {
                print('Successfully launched with platformDefault: $urlString');
                break;
              }
            } catch (e2) {
              print('Failed with platformDefault: $e2');
            }
          }
        } catch (e) {
          print('Error parsing/launching $urlString: $e');
          continue;
        }
      }
      
      if (!launched) {
        print('All URL formats failed');
        _showError(AppLocalizations.of(context)!.translate('error_open_maps'));
      }
    } catch (e, stackTrace) {
      print('Error opening location: $e');
      print('Stack trace: $stackTrace');
      _showError('Failed to open location: ${e.toString()}');
    }
  }
  
  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 3),
      ),
    );
  }
  Widget _buildCriticalMedicationCard(QueryDocumentSnapshot doc, Map<String, dynamic> data) {
    final status = data['status'] ?? 'active';
    final isActive = status == 'active';
    final timestamp = (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now();

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: isActive ? 4 : 1,
      color: isActive ? Colors.red.shade50 : Colors.grey.shade50,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: isActive ? Colors.red : Colors.grey.shade300),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: isActive ? Colors.red : Colors.grey),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isActive ? "MISSED MEDICATION" : "Resolved Alert",
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: isActive ? Colors.red[800] : Colors.grey[700]
                    ),
                  ),
                ),
                Text(
                  "${timestamp.hour}:${timestamp.minute.toString().padLeft(2, '0')}",
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(data['body'] ?? "Patient missed a dose.", style: const TextStyle(fontSize: 15)),

            if (isActive) ...[
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => _resolveMedicationAlert(doc.id),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                  child: const Text("Mark as Resolved"),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

