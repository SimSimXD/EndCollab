import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';

class SOSLiveMapScreen extends StatefulWidget {
  final String sosId;
  final String senderName;

  const SOSLiveMapScreen({
    super.key,
    required this.sosId,
    required this.senderName,
  });

  @override
  State<SOSLiveMapScreen> createState() => _SOSLiveMapScreenState();
}

class _SOSLiveMapScreenState extends State<SOSLiveMapScreen> {
  final Color primaryColor = const Color(0xFF2E96B2);
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  LatLng? _receiverLatLng;
  bool _receiverPermissionDenied = false;

  // Routing state
  List<LatLng> _routePoints = [];
  bool _isRouting = false;
  LatLng? _lastRouteFrom;
  LatLng? _lastRouteTo;

  @override
  void initState() {
    super.initState();
    _getReceiverLocation();
  }

  Future<void> _getReceiverLocation() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever ||
          permission == LocationPermission.denied) {
        setState(() => _receiverPermissionDenied = true);
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      setState(() {
        _receiverLatLng = LatLng(position.latitude, position.longitude);
      });
    } catch (e) {
      debugPrint('[SOSLiveMap] Receiver location error: $e');
      setState(() => _receiverPermissionDenied = true);
    }
  }

  // Fetch a driving route using OSRM (open-source, no key). Note: demo server is best-effort.
  Future<void> _fetchRoute(LatLng from, LatLng to) async {
    // Avoid refetching the same route repeatedly
    if (_lastRouteFrom == from && _lastRouteTo == to) return;

    setState(() {
      _isRouting = true;
      _lastRouteFrom = from;
      _lastRouteTo = to;
      _routePoints = [];
    });

    try {
      final url =
          'https://router.project-osrm.org/route/v1/driving/${from.longitude},${from.latitude};${to.longitude},${to.latitude}?overview=full&geometries=geojson';
      final resp = await http.get(Uri.parse(url));
      if (resp.statusCode == 200) {
        final data = resp.body;
        // Parse minimal to avoid extra deps
        // Expect: {"routes":[{"geometry":{"coordinates":[[lon,lat],...]}}], ...}
        final coords = _extractCoordinates(data);
        if (coords.isNotEmpty) {
          setState(() {
            _routePoints = coords;
          });
        }
      } else {
        debugPrint('[SOSLiveMap] Route request failed: ${resp.statusCode}');
      }
    } catch (e) {
      debugPrint('[SOSLiveMap] Route error: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isRouting = false;
        });
      }
    }
  }

  // Lightweight JSON extractor for OSRM geojson coordinates without adding new deps
  List<LatLng> _extractCoordinates(String body) {
    try {
      // Very small ad-hoc parse to avoid full JSON decode for large strings
      final start = body.indexOf('coordinates');
      if (start == -1) return [];
      final bracketStart = body.indexOf('[', start);
      final bracketEnd = body.indexOf(']]]', bracketStart);
      if (bracketStart == -1 || bracketEnd == -1) return [];
      final coordsStr = body.substring(bracketStart, bracketEnd + 3);
      final parts = coordsStr
          .replaceAll('[', '')
          .replaceAll(']', '')
          .split(',')
          .map((e) => e.trim())
          .toList();
      final pts = <LatLng>[];
      for (int i = 0; i + 1 < parts.length; i += 2) {
        final lon = double.tryParse(parts[i]);
        final lat = double.tryParse(parts[i + 1]);
        if (lat != null && lon != null) {
          pts.add(LatLng(lat, lon));
        }
      }
      return pts;
    } catch (e) {
      debugPrint('[SOSLiveMap] Parse route error: $e');
      return [];
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Live Location - ${widget.senderName}'),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _firestore.collection('sosAlerts').doc(widget.sosId).snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.hasData || !snapshot.data!.exists) {
            return Center(
              child: Text(
                'No SOS data found.',
                style: TextStyle(color: Colors.grey[600]),
              ),
            );
          }
          final data = snapshot.data!.data();
          if (data == null) {
            return Center(
              child: Text(
                'No SOS data found.',
                style: TextStyle(color: Colors.grey[600]),
              ),
            );
          }

          final location = data['location'] as Map<String, dynamic>?;
          final history = data['locationHistory'] as List<dynamic>?;

          LatLng? latest;
          bool isLastKnown = false;

          // Prefer live location
          if (location != null &&
              location['latitude'] != null &&
              location['longitude'] != null) {
            latest = LatLng(
              (location['latitude'] as num).toDouble(),
              (location['longitude'] as num).toDouble(),
            );
            isLastKnown = location['isLastKnown'] == true;
          }

          // Fallback to last history point
          if (latest == null && history != null && history.isNotEmpty) {
            for (final entry in history.reversed) {
              if (entry is Map<String, dynamic> &&
                  entry['latitude'] != null &&
                  entry['longitude'] != null) {
                latest = LatLng(
                  (entry['latitude'] as num).toDouble(),
                  (entry['longitude'] as num).toDouble(),
                );
                isLastKnown = entry['isLastKnown'] == true;
                break;
              }
            }
          }

          if (latest == null) {
            return Center(
              child: Text(
                'Waiting for location update...',
                style: TextStyle(color: Colors.grey[600]),
              ),
            );
          }

          // Build history polyline
          final historyPointsLoc = <LatLng>[];
          if (history != null && history.isNotEmpty) {
            for (final entry in history) {
              if (entry is Map<String, dynamic> &&
                  entry['latitude'] != null &&
                  entry['longitude'] != null) {
                historyPointsLoc.add(
                  LatLng(
                    (entry['latitude'] as num).toDouble(),
                    (entry['longitude'] as num).toDouble(),
                  ),
                );
              }
            }
          }

          // Build history poly
          final historyPoints = <LatLng>[];
          if (history != null && history.isNotEmpty) {
            for (final entry in history) {
              if (entry is Map<String, dynamic> &&
                  entry['latitude'] != null &&
                  entry['longitude'] != null) {
                historyPoints.add(
                  LatLng(
                    (entry['latitude'] as num).toDouble(),
                    (entry['longitude'] as num).toDouble(),
                  ),
                );
              }
            }
          }

          // Build markers: sender (blue), receiver (red with floating label)
          final markers = <Marker>[
            Marker(
              point: latest,
              width: 40,
              height: 40,
              child: const Icon(
                Icons.location_on,
                color: Colors.blue,
                size: 40,
              ),
            ),
          ];

          if (_receiverLatLng != null) {
            markers.add(
              Marker(
                point: _receiverLatLng!,
                width: 80,
                height: 60,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.15),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Text(
                        'You',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.red,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Icon(
                      Icons.person_pin_circle,
                      color: Colors.red,
                      size: 32,
                    ),
                  ],
                ),
              ),
            );
          }

          // Kick off route fetch when we have both ends (from sender to receiver)
          if (_receiverLatLng != null) {
            _fetchRoute(latest, _receiverLatLng!);
          }

          return Stack(
            children: [
              FlutterMap(
                options: MapOptions(
                  initialCenter: latest,
                  initialZoom: 16,
                  keepAlive: true,
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                    subdomains: const ['a', 'b', 'c'],
                    userAgentPackageName: 'com.example.care_companion',
                  ),
                  MarkerLayer(markers: markers),
                  if (historyPointsLoc.length > 1)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: historyPointsLoc,
                          color: primaryColor,
                          strokeWidth: 4,
                        ),
                      ],
                    ),
                  if (_routePoints.length > 1)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: _routePoints,
                          color: Colors.redAccent,
                          strokeWidth: 4,
                        ),
                      ],
                    ),
                ],
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 24,
                child: Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 4,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Icon(
                          isLastKnown
                              ? Icons.location_searching
                              : Icons.my_location,
                          color: isLastKnown ? Colors.orange : Colors.green,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _receiverPermissionDenied
                                ? 'Live location updates are active. Receiver location not shared (permission).'
                                : isLastKnown
                                    ? 'Showing last known location. Device may be offline.'
                                    : 'Live location updates are active.',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey[800],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}


