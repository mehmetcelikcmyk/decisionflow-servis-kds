import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:http/http.dart' as http;
import 'package:http/retry.dart';
import 'package:latlong2/latlong.dart';

import '../models/kds_models.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';
import 'google_maps_pin_factory.dart';

class PickedStopLocation {
  const PickedStopLocation({
    required this.stopName,
    required this.lat,
    required this.lng,
  });

  final String stopName;
  final double lat;
  final double lng;
}

Future<PickedStopLocation?> showMapStopPickerSheet({
  required BuildContext context,
  required KdsController controller,
  String initialStopName = 'İbrahimli 2. Bölge',
  double initialLat = 37.0792,
  double initialLng = 37.3298,
  TileProvider? tileProvider,
}) {
  return showModalBottomSheet<PickedStopLocation>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => _MapStopPickerSheet(
      controller: controller,
      initialStopName: initialStopName,
      initialLat: initialLat,
      initialLng: initialLng,
      tileProvider: tileProvider,
    ),
  );
}

class _MapStopPickerSheet extends StatefulWidget {
  const _MapStopPickerSheet({
    required this.controller,
    required this.initialStopName,
    required this.initialLat,
    required this.initialLng,
    this.tileProvider,
  });

  final KdsController controller;
  final String initialStopName;
  final double initialLat;
  final double initialLng;
  final TileProvider? tileProvider;

  @override
  State<_MapStopPickerSheet> createState() => _MapStopPickerSheetState();
}

class _MapStopPickerSheetState extends State<_MapStopPickerSheet> {
  final MapController _mapController = MapController();
  gmaps.GoogleMapController? _googleMapController;
  bool _useNativeGoogleMap = false;

  late final TextEditingController _nameController;
  late final TileProvider _tileProvider;
  late final bool _ownsProvider;

  late double _lat;
  late double _lng;
  double? _gpsAccuracy;
  bool _readingGps = false;

  @override
  void initState() {
    super.initState();
    _lat = widget.initialLat;
    _lng = widget.initialLng;
    _nameController = TextEditingController(text: widget.initialStopName);
    _ownsProvider = widget.tileProvider == null;
    _tileProvider = widget.tileProvider ??
        NetworkTileProvider(
          httpClient: RetryClient(http.Client(), retries: 0),
          silenceExceptions: true,
        );

    if (widget.tileProvider == null) {
      final cached = NativeMapsConfig.cachedHasKey;
      if (cached == true) {
        _useNativeGoogleMap = true;
      } else if (cached == null) {
        NativeMapsConfig.hasGoogleMapsKey().then((hasKey) {
          if (!mounted || !hasKey) return;
          setState(() => _useNativeGoogleMap = true);
        });
      }
    }
  }

  @override
  void dispose() {
    _googleMapController?.dispose();
    _nameController.dispose();
    if (_ownsProvider) {
      _tileProvider.dispose();
    }
    super.dispose();
  }

  void _moveCamera(double lat, double lng, double zoom) {
    if (_useNativeGoogleMap) {
      _googleMapController?.animateCamera(
        gmaps.CameraUpdate.newLatLngZoom(gmaps.LatLng(lat, lng), zoom),
      );
      return;
    }
    try {
      _mapController.move(LatLng(lat, lng), zoom);
    } catch (_) {}
  }

  Future<void> _useDeviceGps() async {
    setState(() => _readingGps = true);
    final fix = await widget.controller.readSingleFreshGps();
    if (!mounted) return;
    setState(() => _readingGps = false);

    if (fix == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('GPS konumu alınamadı.')),
      );
      return;
    }

    setState(() {
      _lat = fix.point.lat;
      _lng = fix.point.lng;
      _gpsAccuracy = fix.accuracy;
      if (_nameController.text.trim().isEmpty) {
        _nameController.text = 'Mevcut Konum Durağı';
      }
    });
    _moveCamera(_lat, _lng, 15.5);
  }

  void _selectPreset(StopPresetModel preset) {
    setState(() {
      _lat = preset.lat;
      _lng = preset.lng;
      _nameController.text = preset.label;
      _gpsAccuracy = null;
    });
    _moveCamera(_lat, _lng, 15.0);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.82,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 12, 8),
              child: Row(
                children: [
                  const Icon(
                    Icons.pin_drop_rounded,
                    color: AppTheme.primaryBlue,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Durak Konumu Seç',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('stop_picker_name_field'),
                      controller: _nameController,
                      decoration: InputDecoration(
                        labelText: 'Durak veya mahalle adı',
                        isDense: true,
                        prefixIcon: const Icon(Icons.place_outlined, size: 20),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    key: const Key('stop_picker_gps_button'),
                    onPressed: _readingGps ? null : _useDeviceGps,
                    icon: _readingGps
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location_rounded, size: 18),
                    label: const Text('GPS'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 36,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                itemCount: gaziantepStopPresets.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (_, idx) {
                  final p = gaziantepStopPresets[idx];
                  final selected =
                      (_lat - p.lat).abs() < 1e-4 && (_lng - p.lng).abs() < 1e-4;
                  return ChoiceChip(
                    label: Text(p.label, style: const TextStyle(fontSize: 12)),
                    selected: selected,
                    onSelected: (_) => _selectPreset(p),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(
                    children: [
                      if (_useNativeGoogleMap)
                        gmaps.GoogleMap(
                          initialCameraPosition: gmaps.CameraPosition(
                            target: gmaps.LatLng(_lat, _lng),
                            zoom: 14.8,
                          ),
                          myLocationEnabled: true,
                          myLocationButtonEnabled: false,
                          zoomControlsEnabled: false,
                          mapToolbarEnabled: false,
                          buildingsEnabled: true,
                          onMapCreated: (ctrl) => _googleMapController = ctrl,
                          onTap: (pt) {
                            setState(() {
                              _lat = pt.latitude;
                              _lng = pt.longitude;
                              _gpsAccuracy = null;
                            });
                          },
                          markers: <gmaps.Marker>{
                            gmaps.Marker(
                              markerId: const gmaps.MarkerId('selected_stop'),
                              position: gmaps.LatLng(_lat, _lng),
                            ),
                          },
                        )
                      else
                        FlutterMap(
                          mapController: _mapController,
                          options: MapOptions(
                            initialCenter: LatLng(_lat, _lng),
                            initialZoom: 14.4,
                            onTap: (_, pt) {
                              setState(() {
                                _lat = pt.latitude;
                                _lng = pt.longitude;
                                _gpsAccuracy = null;
                              });
                            },
                          ),
                          children: [
                            TileLayer(
                              urlTemplate:
                                  'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}@2x.png',
                              subdomains: const ['a', 'b', 'c', 'd'],
                              userAgentPackageName:
                                  'com.decisionflow.guvenservis',
                              retinaMode: true,
                              tileProvider: _tileProvider,
                            ),
                            MarkerLayer(
                              markers: [
                                Marker(
                                  point: LatLng(_lat, _lng),
                                  width: 48,
                                  height: 48,
                                  alignment: Alignment.topCenter,
                                  child: const Icon(
                                    Icons.location_on_rounded,
                                    size: 44,
                                    color: AppTheme.emergencyRed,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      Positioned(
                        left: 10,
                        bottom: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppTheme.cardBorder),
                          ),
                          child: Text(
                            _gpsAccuracy != null
                                ? '${_lat.toStringAsFixed(5)}, ${_lng.toStringAsFixed(5)} • ±${_gpsAccuracy!.toStringAsFixed(0)} m'
                                : '${_lat.toStringAsFixed(5)}, ${_lng.toStringAsFixed(5)}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: FilledButton(
                key: const Key('stop_picker_confirm_button'),
                onPressed: () {
                  final clean = _nameController.text.trim().isEmpty
                      ? 'Seçilen Ev Durağı'
                      : _nameController.text.trim();
                  Navigator.of(context).pop(
                    PickedStopLocation(
                      stopName: clean,
                      lat: _lat,
                      lng: _lng,
                    ),
                  );
                },
                child: const Text('Durağı Onayla'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
