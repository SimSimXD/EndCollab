import 'dart:async';
import 'dart:convert';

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
  StreamController<LatLng?>? _receiverLocationController;

  // Routing state
  List<LatLng> _routePoints = [];
  bool _isRouting = false;
  LatLng? _lastRouteFrom;
  LatLng? _lastRouteTo;
  DateTime? _lastRouteRequestedAt;
  final Distance _distance = const Distance();
  StreamSubscription<Position>? _receiverLocationSub;

  @override
  void initState() {
    super.initState();
    _receiverLocationController = StreamController<LatLng?>.broadcast();
    _startReceiverLocationTracking();
  }

  @override
  void dispose() {
    _receiverLocationSub?.cancel();
    _receiverLocationController?.close();
    super.dispose();
  }

  Future<void> _startReceiverLocationTracking() async {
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

      // Get current position immediately so the marker shows right away
      try {
        Position currentPosition = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
        );
        if (mounted && _receiverLocationController != null && !_receiverLocationController!.isClosed) {
          final latLng = LatLng(currentPosition.latitude, currentPosition.longitude);
          setState(() {
            _receiverLatLng = latLng;
          });
          _receiverLocationController!.add(latLng);
        }
      } catch (e) {
        debugPrint('[SOSLiveMap] Error getting current position: $e');
        // Continue with stream even if current position fails
      }

      // Start a continuous location stream for the receiver ("You")
      _receiverLocationSub?.cancel();
      _receiverLocationSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5, // update when user moves ~5 meters
        ),
      ).listen((position) {
        if (mounted && _receiverLocationController != null && !_receiverLocationController!.isClosed) {
          final latLng = LatLng(position.latitude, position.longitude);
          setState(() {
            _receiverLatLng = latLng;
          });
          _receiverLocationController!.add(latLng);
        }
      });
    } catch (e) {
      debugPrint('[SOSLiveMap] Receiver location error: $e');
      if (mounted) {
        setState(() => _receiverPermissionDenied = true);
      }
    }
  }

  // Decide when to refresh the route based on movement and time.
  void _maybeUpdateRoute(LatLng from, LatLng to) {
    if (_isRouting) return;

    final now = DateTime.now();
    // Throttle route requests to at most one every 8 seconds
    if (_lastRouteRequestedAt != null &&
        now.difference(_lastRouteRequestedAt!) < const Duration(seconds: 8)) {
      return;
    }

    // If we don't yet have a previous route, or either side moved more than 10 meters, recalc
    final movedSender = _lastRouteFrom == null ||
        _distance.as(LengthUnit.Meter, _lastRouteFrom!, from) > 10;
    final movedReceiver = _lastRouteTo == null ||
        _distance.as(LengthUnit.Meter, _lastRouteTo!, to) > 10;

    if (!movedSender && !movedReceiver) return;

    _lastRouteRequestedAt = now;
    _fetchRoute(from, to);
  }

  // Fetch a driving route using OSRM (which returns the fastest road route by default).
  Future<void> _fetchRoute(LatLng from, LatLng to) async {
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

  // Proper JSON extractor for OSRM geojson coordinates
  List<LatLng> _extractCoordinates(String body) {
    try {
      final json = jsonDecode(body) as Map<String, dynamic>;
      final routes = json['routes'] as List<dynamic>?;
      if (routes == null || routes.isEmpty) return [];

      final firstRoute = routes.first as Map<String, dynamic>;
      final geometry = firstRoute['geometry'] as Map<String, dynamic>?;
      if (geometry == null) return [];

      final coords = geometry['coordinates'] as List<dynamic>?;
      if (coords == null) return [];

      return coords.map((c) {
        final pair = c as List<dynamic>;
        final lon = (pair[0] as num).toDouble();
        final lat = (pair[1] as num).toDouble();
        return LatLng(lat, lon);
      }).toList();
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
        builder: (context, senderSnapshot) {
          // Also listen to receiver location stream to trigger rebuilds
          return StreamBuilder<LatLng?>(
            stream: _receiverLocationController?.stream,
            initialData: _receiverLatLng,
            builder: (context, receiverSnapshot) {
              final snapshot = senderSnapshot;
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

          if (latest == null) {
            return Center(
              child: Text(
                'Waiting for location update...',
                style: TextStyle(color: Colors.grey[600]),
              ),
            );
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

          // Use receiver location from stream snapshot if available, otherwise fallback to state
          final receiverLocation = receiverSnapshot.data ?? _receiverLatLng;
          
          if (receiverLocation != null) {
            markers.add(
              Marker(
                point: receiverLocation,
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
          if (receiverLocation != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _maybeUpdateRoute(latest!, receiverLocation);
            });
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
          );
        },
      ),
    );
  }
}


