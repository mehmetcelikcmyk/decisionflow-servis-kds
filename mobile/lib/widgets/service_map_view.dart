import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:http/http.dart' as http;
import 'package:http/retry.dart';
import 'package:latlong2/latlong.dart';

import '../models/kds_models.dart';
import '../theme/app_theme.dart';
import 'google_maps_pin_factory.dart';
import 'map_marker_pins.dart';

/// Harita rota görselleştirme modu.
enum MapRouteMode {
  /// Normal öğrenci toplama rotası.
  normal,

  /// Yol engeli veya senaryo karşılaştırması sonrası alternatif rota.
  alternative,

  /// Acil durum hastane yönlendirme rotası.
  emergency,
}

/// Rota çizgisi üzerindeki yön oku örnek noktası.
class RouteDirectionArrowSample {
  const RouteDirectionArrowSample({
    required this.lat,
    required this.lng,
    required this.bearingDegrees,
    this.isPrimaryLeg = true,
  });

  final double lat;
  final double lng;
  final double bearingDegrees;
  final bool isPrimaryLeg;
}

/// Harita yakınlaştırma (zoom) düzeyine göre orantılı çizgi kalınlığı, ok boyutu ve ok aralığı.
class RouteZoomVisualStyle {
  const RouteZoomVisualStyle({
    required this.quantizedZoom,
    required this.activeCoreWidthDp,
    required this.activeCasingWidthDp,
    required this.upcomingCoreWidthDp,
    required this.upcomingCasingWidthDp,
    required this.primaryArrowSizeDp,
    required this.secondaryArrowSizeDp,
    required this.primarySpacingMeters,
    required this.secondarySpacingMeters,
    required this.avoidPinRadiusMeters,
    required this.visibleRadiusMeters,
  });

  final double quantizedZoom;
  final int activeCoreWidthDp;
  final int activeCasingWidthDp;
  final int upcomingCoreWidthDp;
  final int upcomingCasingWidthDp;
  final double primaryArrowSizeDp;
  final double secondaryArrowSizeDp;
  final double primarySpacingMeters;
  final double secondarySpacingMeters;
  final double avoidPinRadiusMeters;
  final double visibleRadiusMeters;
}

/// Resmi Google Maps SDK destekli ve güvenli yedek katmanlı hibrit servis haritası bileşeni.
class ServiceMapView extends StatefulWidget {
  const ServiceMapView({
    super.key,
    required this.busLocation,
    required this.driverPlate,
    required this.school,
    required this.students,
    required this.orderedStopIds,
    required this.skippedStudentIds,
    required this.boardedStudentIds,
    required this.hospitals,
    required this.activePolyline,
    this.previousPolyline = const [],
    this.completedTrailPolyline = const [],
    this.fadePassedRoute = true,
    this.blockedPoints = const [],
    this.routeMode = MapRouteMode.normal,
    this.nextPendingStudentId,
    this.recommendedHospitalId,
    this.selectedMarkerId,
    this.deviceGpsLocation,
    this.deviceGpsAccuracyMeters,
    this.highlightedStudentId,
    this.pickerPinLocation,
    this.showHospitals = true,
    this.satelliteEnabled = false,
    this.trafficEnabled = true,
    this.routeCandidates = const [],
    this.selectedRouteCandidateId,
    this.onSelectRouteCandidate,
    this.mapPadding = const EdgeInsets.fromLTRB(0, 76, 0, 174),
    this.cameraRequest,
    this.mapController,
    this.tileProvider,
    this.initialCenter = defaultGaziantepCenter,
    this.initialZoom = 13.0,
    this.onMapTap,
    this.onMapLongPress,
    this.onBusTap,
    this.onSchoolTap,
    this.onStudentTap,
    this.onHospitalTap,
    this.onBlockedPointTap,
  });

  /// Gaziantep pilot bölgesi merkez koordinatı.
  static const LatLng defaultGaziantepCenter = LatLng(37.0715, 37.3525);

  /// İki koordinat arasındaki mesafeyi metre cinsinden hesaplar.
  static double haversineMeters(LatLng a, LatLng b) {
    const earthRadius = 6371000.0;
    final dLat = (b.latitude - a.latitude) * (math.pi / 180.0);
    final dLng = (b.longitude - a.longitude) * (math.pi / 180.0);
    final sinLat = math.sin(dLat / 2);
    final sinLng = math.sin(dLng / 2);
    final h = sinLat * sinLat +
        math.cos(a.latitude * (math.pi / 180.0)) *
            math.cos(b.latitude * (math.pi / 180.0)) *
            sinLng *
            sinLng;
    return 2 * earthRadius * math.atan2(math.sqrt(h), math.sqrt(1 - h));
  }

  /// İki koordinat arasındaki kuzey referanslı saat yönü pusula açısını (0..360) hesaplar.
  static double bearingDegrees(LatLng from, LatLng to) {
    final phi1 = from.latitude * (math.pi / 180.0);
    final phi2 = to.latitude * (math.pi / 180.0);
    final dLambda = (to.longitude - from.longitude) * (math.pi / 180.0);
    final y = math.sin(dLambda) * math.cos(phi2);
    final x = math.cos(phi1) * math.sin(phi2) -
        math.sin(phi1) * math.cos(phi2) * math.cos(dLambda);
    return (math.atan2(y, x) * (180.0 / math.pi) + 360.0) % 360.0;
  }

  /// Yakınlaştırma (zoom) değerine göre rota kalınlığını, ok boyutunu ve metre cinsinden
  /// ok sıklığını ekran oranını sabit tutacak biçimde hesaplar.
  static RouteZoomVisualStyle zoomStyleFor(double zoom) {
    final clamped = zoom.clamp(10.5, 19.5);
    final quantized = (clamped * 4.0).round() / 4.0;
    // t: zoom 11.5 -> 0.0, zoom 15.0 -> 0.5, zoom 18.5 -> 1.0
    final t = ((quantized - 11.5) / 7.0).clamp(0.0, 1.0);

    // Gaziantep enleminde (37.07°) 1 mantıksal pikselin (dp) sahadaki metre karşılığı
    final metersPerDp =
        156543.03 * math.cos(37.0715 * (math.pi / 180.0)) / math.pow(2.0, quantized);

    final activeCore = (4.2 + 6.8 * t).round(); // 4 dp .. 11 dp
    final activeCasing =
        activeCore + (2.8 + 1.4 * t).round(); // 7 dp .. 15 dp
    final upcomingCore = (3.0 + 4.5 * t).round(); // 3 dp .. 8 dp
    final upcomingCasing = upcomingCore + (2.0 + 1.0 * t).round();

    // Ok boyutu her zoom seviyesinde rota çekirdeğiyle birebir aynı oranda (yaklaşık 1.18x) kalır
    final primaryArrowDp =
        ((activeCore * 1.18) * 2.0).round() / 2.0; // 5.0 dp .. 13.0 dp
    final secondaryArrowDp =
        ((upcomingCore * 1.12) * 2.0).round() / 2.0; // 3.5 dp .. 9.0 dp

    // Ekranda oklar arası mesafe her zoom düzeyinde sabit ~48 dp görünür
    final primarySpacing = (metersPerDp * 48.0).clamp(11.0, 2600.0);
    final secondarySpacing = (metersPerDp * 74.0).clamp(22.0, 3600.0);
    final avoidRadius = (metersPerDp * 21.0).clamp(10.0, 460.0);
    final visibleRadius = (metersPerDp * 920.0).clamp(220.0, 42000.0);

    return RouteZoomVisualStyle(
      quantizedZoom: quantized,
      activeCoreWidthDp: activeCore,
      activeCasingWidthDp: activeCasing,
      upcomingCoreWidthDp: upcomingCore,
      upcomingCasingWidthDp: upcomingCasing,
      primaryArrowSizeDp: primaryArrowDp,
      secondaryArrowSizeDp: secondaryArrowDp,
      primarySpacingMeters: primarySpacing,
      secondarySpacingMeters: secondarySpacing,
      avoidPinRadiusMeters: avoidRadius,
      visibleRadiusMeters: visibleRadius,
    );
  }

  /// Rota poligonu boyunca düz cadde kesimlerine tam hizalı yön okları örnekler.
  static List<RouteDirectionArrowSample> sampleRouteDirectionArrows(
    List<LatLng> points, {
    double initialOffsetMeters = 40.0,
    double nearZoneMeters = 1800.0,
    double nearSpacingMeters = 85.0,
    double farSpacingMeters = 340.0,
    List<LatLng> avoidPoints = const [],
    double avoidRadiusMeters = 22.0,
    LatLng? viewportCenter,
    double? viewportRadiusMeters,
    bool isPrimaryLeg = true,
    int maxArrows = 56,
  }) {
    if (points.length < 2 || maxArrows <= 0) return const [];

    final samples = <RouteDirectionArrowSample>[];
    var cumMeters = 0.0;
    var nextTargetMeters = initialOffsetMeters;
    final minStraightMeters = math.min(6.5, nearSpacingMeters * 0.42);

    for (var i = 0; i < points.length - 1; i++) {
      if (samples.length >= maxArrows) break;
      final a = points[i];
      final b = points[i + 1];
      final segMeters = haversineMeters(a, b);
      if (segMeters < 0.5) continue;

      final segEndMeters = cumMeters + segMeters;

      // Yüksek yakınlaştırmada ekran görüş alanı dışındaki uzak segmentleri hızlıca atla
      if (viewportCenter != null && viewportRadiusMeters != null) {
        final distA = haversineMeters(a, viewportCenter);
        if (distA > viewportRadiusMeters + segMeters) {
          cumMeters = segEndMeters;
          if (nextTargetMeters < cumMeters) {
            final step = cumMeters <= nearZoneMeters
                ? nearSpacingMeters
                : farSpacingMeters;
            final jumps = ((cumMeters - nextTargetMeters) / step).ceil();
            nextTargetMeters += math.max(1, jumps) * step;
          }
          continue;
        }
      }

      // Çok kısa kavşak kırılmalarında ok koymak yerine düz cadde kesimini bekle
      if (segMeters < minStraightMeters) {
        if (nextTargetMeters < segEndMeters) {
          nextTargetMeters = segEndMeters + minStraightMeters * 0.45;
        }
        cumMeters = segEndMeters;
        continue;
      }

      final segBearing = bearingDegrees(a, b);
      final edgePad = math.min(3.2, segMeters * 0.28);
      while (nextTargetMeters <= segEndMeters - edgePad * 0.6 &&
          samples.length < maxArrows) {
        final rawLocal = nextTargetMeters - cumMeters;
        final clampedLocal =
            rawLocal.clamp(edgePad, math.max(edgePad, segMeters - edgePad));
        final t = (clampedLocal / segMeters).clamp(0.0, 1.0);
        final samplePt = LatLng(
          a.latitude + (b.latitude - a.latitude) * t,
          a.longitude + (b.longitude - a.longitude) * t,
        );

        final outsideViewport = viewportCenter != null &&
            viewportRadiusMeters != null &&
            haversineMeters(samplePt, viewportCenter) > viewportRadiusMeters;

        var collidesWithPin = false;
        if (!outsideViewport) {
          for (final pin in avoidPoints) {
            if (haversineMeters(samplePt, pin) < avoidRadiusMeters) {
              collidesWithPin = true;
              break;
            }
          }
        }

        final step = nextTargetMeters <= nearZoneMeters
            ? nearSpacingMeters
            : farSpacingMeters;

        if (outsideViewport) {
          nextTargetMeters += step;
        } else if (collidesWithPin) {
          nextTargetMeters += math.max(step * 0.45, avoidRadiusMeters * 0.8);
        } else {
          samples.add(
            RouteDirectionArrowSample(
              lat: samplePt.latitude,
              lng: samplePt.longitude,
              bearingDegrees: segBearing,
              isPrimaryLeg: isPrimaryLeg,
            ),
          );
          nextTargetMeters += step;
        }
      }

      cumMeters = segEndMeters;
    }

    return samples;
  }

  final GeoPointModel busLocation;
  final String driverPlate;
  final SchoolModel school;
  final List<StudentModel> students;
  final List<int> orderedStopIds;
  final Set<int> skippedStudentIds;
  final Set<int> boardedStudentIds;
  final List<HospitalModel> hospitals;

  final List<List<double>> activePolyline;
  final List<List<double>> previousPolyline;
  final List<List<double>> completedTrailPolyline;
  final bool fadePassedRoute;

  final List<BlockedPointModel> blockedPoints;
  final MapRouteMode routeMode;
  final int? nextPendingStudentId;
  final int? recommendedHospitalId;
  final String? selectedMarkerId;
  final GeoPointModel? deviceGpsLocation;
  final double? deviceGpsAccuracyMeters;
  final int? highlightedStudentId;
  final GeoPointModel? pickerPinLocation;
  final bool showHospitals;
  final bool satelliteEnabled;
  final bool trafficEnabled;
  final List<RouteCandidateModel> routeCandidates;
  final String? selectedRouteCandidateId;
  final void Function(String candidateId)? onSelectRouteCandidate;
  final EdgeInsets mapPadding;
  final ValueListenable<MapCameraRequest?>? cameraRequest;
  final MapController? mapController;
  final TileProvider? tileProvider;
  final LatLng initialCenter;
  final double initialZoom;

  final void Function(LatLng point)? onMapTap;
  final void Function(LatLng point)? onMapLongPress;
  final VoidCallback? onBusTap;
  final VoidCallback? onSchoolTap;
  final void Function(StudentModel student)? onStudentTap;
  final void Function(HospitalModel hospital)? onHospitalTap;
  final void Function(int index, BlockedPointModel point)? onBlockedPointTap;

  @override
  State<ServiceMapView> createState() => _ServiceMapViewState();
}

class _ServiceMapViewState extends State<ServiceMapView> {
  late final TileProvider _effectiveTileProvider;
  late final bool _ownsTileProvider;

  bool _useNativeGoogleMap = false;
  gmaps.GoogleMapController? _googleMapController;
  Set<gmaps.Marker> _googleMarkers = const <gmaps.Marker>{};
  int _markerBuildGen = 0;

  late double _activeRenderZoom;
  late LatLng _activeRenderCenter;
  late double _latestCameraZoom;
  late LatLng _latestCameraCenter;

  @override
  void initState() {
    super.initState();
    _activeRenderZoom = widget.initialZoom;
    _activeRenderCenter = widget.initialCenter;
    _latestCameraZoom = widget.initialZoom;
    _latestCameraCenter = widget.initialCenter;
    _ownsTileProvider = widget.tileProvider == null;
    _effectiveTileProvider = widget.tileProvider ??
        NetworkTileProvider(
          httpClient: RetryClient(http.Client(), retries: 0),
          silenceExceptions: true,
        );

    widget.cameraRequest?.addListener(_handleExternalCameraRequest);

    if (widget.tileProvider == null) {
      final cached = NativeMapsConfig.cachedHasKey;
      if (cached == true) {
        _useNativeGoogleMap = true;
        _rebuildGoogleMarkers();
      } else if (cached == null) {
        NativeMapsConfig.hasGoogleMapsKey().then((hasKey) {
          if (!mounted || !hasKey) return;
          setState(() => _useNativeGoogleMap = true);
          _rebuildGoogleMarkers();
        });
      }
    }
  }

  @override
  void didUpdateWidget(covariant ServiceMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cameraRequest != widget.cameraRequest) {
      oldWidget.cameraRequest?.removeListener(_handleExternalCameraRequest);
      widget.cameraRequest?.addListener(_handleExternalCameraRequest);
    }
    if (_useNativeGoogleMap) {
      _rebuildGoogleMarkers();
    }
  }

  @override
  void dispose() {
    widget.cameraRequest?.removeListener(_handleExternalCameraRequest);
    _googleMapController?.dispose();
    if (_ownsTileProvider) {
      _effectiveTileProvider.dispose();
    }
    super.dispose();
  }

  void _handleExternalCameraRequest() {
    final req = widget.cameraRequest?.value;
    if (req == null) return;
    _latestCameraZoom = req.zoom;
    _latestCameraCenter = LatLng(req.lat, req.lng);
    _activeRenderZoom = req.zoom;
    _activeRenderCenter = _latestCameraCenter;

    final ctrl = _googleMapController;
    if (_useNativeGoogleMap) {
      setState(() {});
      _rebuildGoogleMarkers();
      if (ctrl != null) {
        ctrl.animateCamera(
          gmaps.CameraUpdate.newCameraPosition(
            gmaps.CameraPosition(
              target: gmaps.LatLng(req.lat, req.lng),
              zoom: req.zoom,
              tilt: req.tilt,
              bearing: req.bearing,
            ),
          ),
        );
      }
    }
  }

  void _handleGoogleCameraMove(gmaps.CameraPosition position) {
    _latestCameraZoom = position.zoom;
    _latestCameraCenter =
        LatLng(position.target.latitude, position.target.longitude);

    final currentStyle = ServiceMapView.zoomStyleFor(_activeRenderZoom);
    final zoomChangedEnough =
        (position.zoom - _activeRenderZoom).abs() >= 0.25;
    final pannedEnough = ServiceMapView.haversineMeters(
          _latestCameraCenter,
          _activeRenderCenter,
        ) >=
        currentStyle.visibleRadiusMeters * 0.36;

    if (zoomChangedEnough || pannedEnough) {
      _activeRenderZoom = position.zoom;
      _activeRenderCenter = _latestCameraCenter;
      setState(() {});
      _rebuildGoogleMarkers();
    }
  }

  void _handleGoogleCameraIdle() {
    final currentStyle = ServiceMapView.zoomStyleFor(_activeRenderZoom);
    final zoomDiff = (_latestCameraZoom - _activeRenderZoom).abs();
    final panDiff = ServiceMapView.haversineMeters(
      _latestCameraCenter,
      _activeRenderCenter,
    );
    if (zoomDiff >= 0.08 || panDiff >= currentStyle.visibleRadiusMeters * 0.14) {
      _activeRenderZoom = _latestCameraZoom;
      _activeRenderCenter = _latestCameraCenter;
      setState(() {});
      _rebuildGoogleMarkers();
    }
  }

  List<LatLng> _toLatLngList(List<List<double>> coords) {
    return coords
        .where((pt) => pt.length >= 2)
        .map((pt) => LatLng(pt[0], pt[1]))
        .toList();
  }

  List<gmaps.LatLng> _toGoogleLatLngList(List<LatLng> pts) {
    return pts.map((p) => gmaps.LatLng(p.latitude, p.longitude)).toList();
  }

  Color get _activeRouteColor {
    switch (widget.routeMode) {
      case MapRouteMode.emergency:
        return AppTheme.emergencyRed;
      case MapRouteMode.alternative:
        return widget.blockedPoints.isNotEmpty
            ? AppTheme.primaryBlue
            : AppTheme.warningAmber;
      case MapRouteMode.normal:
        return AppTheme.primaryBlue;
    }
  }

  Color get _activeRouteCasingColor {
    switch (widget.routeMode) {
      case MapRouteMode.emergency:
        return const Color(0xFF8C1D18);
      case MapRouteMode.alternative:
        return widget.blockedPoints.isNotEmpty
            ? const Color(0xFF174EA6)
            : const Color(0xFF92400E);
      case MapRouteMode.normal:
        return const Color(0xFF174EA6);
    }
  }

  double _distSq(LatLng a, LatLng b) {
    final dLat = a.latitude - b.latitude;
    final dLng = a.longitude - b.longitude;
    return dLat * dLat + dLng * dLng;
  }

  LatLng _projectOntoSegment(LatLng a, LatLng b, LatLng p) {
    final abLat = b.latitude - a.latitude;
    final abLng = b.longitude - a.longitude;
    final abLenSq = abLat * abLat + abLng * abLng;
    if (abLenSq < 1e-12) return a;
    final t = (((p.latitude - a.latitude) * abLat) +
            ((p.longitude - a.longitude) * abLng)) /
        abLenSq;
    final clampedT = t.clamp(0.0, 1.0);
    return LatLng(
      a.latitude + abLat * clampedT,
      a.longitude + abLng * clampedT,
    );
  }

  ({List<LatLng> passed, List<LatLng> remaining}) _splitRouteAtBus(
    List<LatLng> points,
    LatLng bus,
  ) {
    if (points.length < 2) {
      return (passed: const [], remaining: points);
    }

    if (_distSq(points.first, bus) < 1e-8) {
      return (passed: const [], remaining: points);
    }

    var bestSegIndex = 0;
    var bestProj = points.first;
    var bestDistSq = double.infinity;

    for (var i = 0; i < points.length - 1; i++) {
      final proj = _projectOntoSegment(points[i], points[i + 1], bus);
      final dSq = _distSq(proj, bus);
      if (dSq < bestDistSq) {
        bestDistSq = dSq;
        bestSegIndex = i;
        bestProj = proj;
      }
    }

    if (bestSegIndex == 0 && _distSq(bestProj, points.first) < 1e-8) {
      return (passed: const [], remaining: points);
    }

    final passed = <LatLng>[
      ...points.sublist(0, bestSegIndex + 1),
      bestProj,
    ];
    final remaining = <LatLng>[
      bestProj,
      ...points.sublist(bestSegIndex + 1),
    ];
    return (passed: passed, remaining: remaining);
  }

  /// Aktif sefer sırasında kalan rotayı "sıradaki hedef durağa giden aktif etap" ve
  /// "sonraki duraklara devam eden gelecek etaplar" olarak ikiye ayırır.
  /// Böylece aynı mahallede farklı duraklar için dönen sokaklar birbirine karışmaz.
  ({List<LatLng> currentLeg, List<LatLng> upcomingLegs})
      _splitRemainingAtNextStop(List<LatLng> remaining) {
    if (remaining.length < 3 ||
        widget.routeCandidates.isNotEmpty ||
        widget.routeMode == MapRouteMode.emergency ||
        widget.nextPendingStudentId == null) {
      return (currentLeg: remaining, upcomingLegs: const []);
    }

    final stIdx =
        widget.students.indexWhere((s) => s.id == widget.nextPendingStudentId);
    if (stIdx == -1) {
      return (currentLeg: remaining, upcomingLegs: const []);
    }
    final targetPt =
        LatLng(widget.students[stIdx].lat, widget.students[stIdx].lng);

    // Rota üzerinde hedef durağın yakınına (<= 190m) ilk giriş noktasındaki yerel minimumu bul
    int? bestSegIdx;
    LatLng? bestProj;
    var bestMeters = double.infinity;
    var enteredZone = false;

    for (var i = 0; i < remaining.length - 1; i++) {
      final proj = _projectOntoSegment(remaining[i], remaining[i + 1], targetPt);
      final dMeters = ServiceMapView.haversineMeters(proj, targetPt);
      if (dMeters <= 190.0) {
        enteredZone = true;
        if (dMeters < bestMeters) {
          bestMeters = dMeters;
          bestSegIdx = i;
          bestProj = proj;
        }
      } else if (enteredZone && dMeters > 260.0) {
        // İlk geçiş tamamlandı; dönüş kolundaki başka bir yakınsamayı alma
        break;
      }
    }

    if (bestSegIdx == null ||
        bestProj == null ||
        bestSegIdx >= remaining.length - 2) {
      return (currentLeg: remaining, upcomingLegs: const []);
    }

    final currentLeg = <LatLng>[
      ...remaining.sublist(0, bestSegIdx + 1),
      bestProj,
    ];
    final upcomingLegs = <LatLng>[
      bestProj,
      ...remaining.sublist(bestSegIdx + 1),
    ];

    if (currentLeg.length < 2 || upcomingLegs.length < 2) {
      return (currentLeg: remaining, upcomingLegs: const []);
    }
    return (currentLeg: currentLeg, upcomingLegs: upcomingLegs);
  }

  /// Aktif rota üzerindeki yön oklarını güncel zoom ölçeğine göre üretir.
  ({
    List<RouteDirectionArrowSample> arrows,
    Color primaryCasingColor,
    Color secondaryCasingColor,
    RouteZoomVisualStyle zoomStyle,
  }) _computeActiveRouteArrows() {
    final zoomStyle = ServiceMapView.zoomStyleFor(_activeRenderZoom);
    final activePoints = _toLatLngList(widget.activePolyline);
    if (activePoints.length < 2) {
      return (
        arrows: const [],
        primaryCasingColor: _activeRouteCasingColor,
        secondaryCasingColor: const Color(0xFF1E3A8A),
        zoomStyle: zoomStyle,
      );
    }

    final busLatLng = LatLng(widget.busLocation.lat, widget.busLocation.lng);
    final shouldSplit =
        widget.fadePassedRoute && widget.routeMode != MapRouteMode.emergency;
    final split = shouldSplit
        ? _splitRouteAtBus(activePoints, busLatLng)
        : (passed: const <LatLng>[], remaining: activePoints);

    if (split.remaining.length < 2) {
      return (
        arrows: const [],
        primaryCasingColor: _activeRouteCasingColor,
        secondaryCasingColor: const Color(0xFF1E3A8A),
        zoomStyle: zoomStyle,
      );
    }

    RouteCandidateModel? selectedCandidate;
    if (widget.routeCandidates.isNotEmpty &&
        widget.routeMode != MapRouteMode.emergency) {
      final idx = widget.routeCandidates
          .indexWhere((c) => c.id == widget.selectedRouteCandidateId);
      selectedCandidate = idx != -1
          ? widget.routeCandidates[idx]
          : widget.routeCandidates.firstWhere(
              (c) => c.isRecommended,
              orElse: () => widget.routeCandidates.first,
            );
    }

    final isEmergency = widget.routeMode == MapRouteMode.emergency;
    final primaryCasing = selectedCandidate != null && !isEmergency
        ? selectedCandidate.casingColor
        : _activeRouteCasingColor;

    final avoidPins = <LatLng>[
      busLatLng,
      LatLng(widget.school.lat, widget.school.lng),
      for (final s in widget.students)
        if (!widget.skippedStudentIds.contains(s.id)) LatLng(s.lat, s.lng),
      if (widget.recommendedHospitalId != null)
        for (final h in widget.hospitals)
          if (h.id == widget.recommendedHospitalId) LatLng(h.lat, h.lng),
    ];

    final legs = _splitRemainingAtNextStop(split.remaining);
    final spacing = zoomStyle.primarySpacingMeters;
    final secSpacing = zoomStyle.secondarySpacingMeters;

    final primaryArrows = ServiceMapView.sampleRouteDirectionArrows(
      legs.currentLeg,
      initialOffsetMeters: math.max(12.0, spacing * 0.55),
      nearZoneMeters: 50000.0,
      nearSpacingMeters: spacing,
      farSpacingMeters: spacing,
      avoidPoints: avoidPins,
      avoidRadiusMeters: zoomStyle.avoidPinRadiusMeters,
      viewportCenter: _activeRenderCenter,
      viewportRadiusMeters: zoomStyle.visibleRadiusMeters,
      isPrimaryLeg: true,
      maxArrows: legs.upcomingLegs.isNotEmpty ? 42 : 56,
    );

    final secondaryArrows = legs.upcomingLegs.length >= 2
        ? ServiceMapView.sampleRouteDirectionArrows(
            legs.upcomingLegs,
            initialOffsetMeters: math.max(18.0, secSpacing * 0.55),
            nearZoneMeters: 50000.0,
            nearSpacingMeters: secSpacing,
            farSpacingMeters: secSpacing,
            avoidPoints: avoidPins,
            avoidRadiusMeters: zoomStyle.avoidPinRadiusMeters,
            viewportCenter: _activeRenderCenter,
            viewportRadiusMeters: zoomStyle.visibleRadiusMeters,
            isPrimaryLeg: false,
            maxArrows: 30,
          )
        : const <RouteDirectionArrowSample>[];

    return (
      arrows: [...secondaryArrows, ...primaryArrows],
      primaryCasingColor: primaryCasing,
      secondaryCasingColor: const Color(0xFF1E3A8A),
      zoomStyle: zoomStyle,
    );
  }

  // ---------------------------------------------------------------------------
  // RESMİ GOOGLE MAPS SDK ROTA ÇİZİMLERİ (Çift katmanlı Google Navigation stili)
  // ---------------------------------------------------------------------------
  Set<gmaps.Polyline> _buildGooglePolylines() {
    final polylines = <gmaps.Polyline>{};
    final zoomStyle = ServiceMapView.zoomStyleFor(_activeRenderZoom);
    final oldPoints = _toLatLngList(widget.previousPolyline);
    final activePoints = _toLatLngList(widget.activePolyline);
    final extraTrailPoints = _toLatLngList(widget.completedTrailPolyline);
    final busLatLng = LatLng(widget.busLocation.lat, widget.busLocation.lng);

    if (oldPoints.length >= 2) {
      polylines.add(
        gmaps.Polyline(
          polylineId: const gmaps.PolylineId('previous_route'),
          points: _toGoogleLatLngList(oldPoints),
          width: 5,
          color: AppTheme.oldRouteGrey,
          patterns: <gmaps.PatternItem>[
            gmaps.PatternItem.dash(22),
            gmaps.PatternItem.gap(14),
          ],
          startCap: gmaps.Cap.roundCap,
          endCap: gmaps.Cap.roundCap,
          jointType: gmaps.JointType.round,
          zIndex: 2,
        ),
      );
    }

    if (widget.fadePassedRoute &&
        widget.routeMode != MapRouteMode.emergency &&
        extraTrailPoints.length >= 2) {
      polylines.add(
        gmaps.Polyline(
          polylineId: const gmaps.PolylineId('completed_trail'),
          points: _toGoogleLatLngList(extraTrailPoints),
          width: 5,
          color: AppTheme.passedRouteFaded.withValues(alpha: 0.78),
          startCap: gmaps.Cap.roundCap,
          endCap: gmaps.Cap.roundCap,
          jointType: gmaps.JointType.round,
          zIndex: 4,
        ),
      );
    }

    // 0) Sefer oncesi KDS alternatif aday rotalar:
    //    Alt katmandan uste dogru artan puan sirasiyla ve farkli kalinliklarla cizilir.
    //    Boylece ortak cadde kesimlerinde ust uste binseler bile tum katman renkleri gorunur,
    //    secili/onerilen KDS rotasi ise daima en ust katmanda yer alir.
    RouteCandidateModel? selectedCandidate;
    if (widget.routeCandidates.isNotEmpty &&
        widget.routeMode != MapRouteMode.emergency) {
      final unselected = <RouteCandidateModel>[];
      for (final c in widget.routeCandidates) {
        if (c.id == widget.selectedRouteCandidateId) {
          selectedCandidate = c;
        } else {
          unselected.add(c);
        }
      }
      selectedCandidate ??= widget.routeCandidates.firstWhere(
        (c) => c.isRecommended,
        orElse: () => widget.routeCandidates.first,
      );
      unselected.sort((a, b) => a.kdsScore.compareTo(b.kdsScore));

      for (var idx = 0; idx < unselected.length; idx++) {
        final cand = unselected[idx];
        final pts = _toLatLngList(cand.polyline);
        if (pts.length < 2) continue;
        // En alt katman daha genis, orta katman ara kalinlikta, secili ust rota ise zoom ile orantili
        final widthPx = idx == 0
            ? zoomStyle.activeCasingWidthDp + 6
            : zoomStyle.activeCasingWidthDp + 2;
        final zLayer = idx == 0 ? 6 : 8;
        polylines.add(
          gmaps.Polyline(
            polylineId: gmaps.PolylineId('kds_candidate_${cand.id}'),
            points: _toGoogleLatLngList(pts),
            width: widthPx,
            color: cand.color.withValues(alpha: idx == 0 ? 0.68 : 0.82),
            startCap: gmaps.Cap.roundCap,
            endCap: gmaps.Cap.roundCap,
            jointType: gmaps.JointType.round,
            zIndex: zLayer,
            consumeTapEvents: widget.onSelectRouteCandidate != null,
            onTap: () => widget.onSelectRouteCandidate?.call(cand.id),
          ),
        );
      }
    }

    if (activePoints.length >= 2) {
      final shouldSplit =
          widget.fadePassedRoute && widget.routeMode != MapRouteMode.emergency;
      final split = shouldSplit
          ? _splitRouteAtBus(activePoints, busLatLng)
          : (passed: const <LatLng>[], remaining: activePoints);

      if (split.passed.length >= 2) {
        polylines.add(
          gmaps.Polyline(
            polylineId: const gmaps.PolylineId('passed_route'),
            points: _toGoogleLatLngList(split.passed),
            width: 5,
            color: AppTheme.passedRouteFaded.withValues(alpha: 0.78),
            startCap: gmaps.Cap.roundCap,
            endCap: gmaps.Cap.roundCap,
            jointType: gmaps.JointType.round,
            zIndex: 5,
          ),
        );
      }

      if (split.remaining.length >= 2) {
        final isEmergency = widget.routeMode == MapRouteMode.emergency;
        final legs = _splitRemainingAtNextStop(split.remaining);

        // 1) Sıradaki duraktan sonraki gelecek etaplar: daha açık gök mavisi (karışıklığı önler)
        if (legs.upcomingLegs.length >= 2) {
          final upcomingGPts = _toGoogleLatLngList(legs.upcomingLegs);
          polylines.add(
            gmaps.Polyline(
              polylineId: const gmaps.PolylineId('upcoming_legs_casing'),
              points: upcomingGPts,
              width: zoomStyle.upcomingCasingWidthDp,
              color: const Color(0xFF1E3A8A).withValues(alpha: 0.34),
              startCap: gmaps.Cap.roundCap,
              endCap: gmaps.Cap.roundCap,
              jointType: gmaps.JointType.round,
              zIndex: 9,
            ),
          );
          polylines.add(
            gmaps.Polyline(
              polylineId: const gmaps.PolylineId('upcoming_legs_core'),
              points: upcomingGPts,
              width: zoomStyle.upcomingCoreWidthDp,
              color: const Color(0xFF60A5FA).withValues(alpha: 0.72),
              startCap: gmaps.Cap.roundCap,
              endCap: gmaps.Cap.roundCap,
              jointType: gmaps.JointType.round,
              zIndex: 10,
            ),
          );
        }

        // 2) Şu an gidilen birincil aktif etap (veya seçili KDS rotası): zoom ile orantılı ana çizgi
        final gPts = _toGoogleLatLngList(legs.currentLeg);
        final topCasingColor = selectedCandidate != null && !isEmergency
            ? selectedCandidate.casingColor
            : _activeRouteCasingColor;
        final coreColor = isEmergency
            ? const Color(0xFFEA4335)
            : (selectedCandidate != null
                ? selectedCandidate.color
                : (widget.routeMode == MapRouteMode.alternative &&
                        widget.blockedPoints.isEmpty
                    ? AppTheme.warningAmber
                    : const Color(0xFF1A73E8)));

        polylines.add(
          gmaps.Polyline(
            polylineId: const gmaps.PolylineId('active_route_casing'),
            points: gPts,
            width: zoomStyle.activeCasingWidthDp,
            color: topCasingColor,
            startCap: gmaps.Cap.roundCap,
            endCap: gmaps.Cap.roundCap,
            jointType: gmaps.JointType.round,
            zIndex: 11,
          ),
        );

        polylines.add(
          gmaps.Polyline(
            polylineId: const gmaps.PolylineId('active_route_core'),
            points: gPts,
            width: zoomStyle.activeCoreWidthDp,
            color: coreColor,
            startCap: gmaps.Cap.roundCap,
            endCap: gmaps.Cap.roundCap,
            jointType: gmaps.JointType.round,
            zIndex: 12,
          ),
        );
      }
    }

    return polylines;
  }

  Set<gmaps.Circle> _buildGoogleCircles() {
    final gps = widget.deviceGpsLocation;
    if (gps == null) return const <gmaps.Circle>{};
    final radiusMeters = (widget.deviceGpsAccuracyMeters ?? 15.0).clamp(8.0, 120.0);
    return <gmaps.Circle>{
      gmaps.Circle(
        circleId: const gmaps.CircleId('device_gps_accuracy'),
        center: gmaps.LatLng(gps.lat, gps.lng),
        radius: radiusMeters,
        fillColor: const Color(0xFF4285F4).withValues(alpha: 0.14),
        strokeColor: const Color(0xFF1A73E8).withValues(alpha: 0.35),
        strokeWidth: 1,
        zIndex: 1,
      ),
    };
  }

  Future<void> _rebuildGoogleMarkers() async {
    final gen = ++_markerBuildGen;
    final nextMarkers = <gmaps.Marker>{};

    // 0. Rota gidiş yönü okları (zoom düzeyiyle birebir aynı oranda büyüyüp küçülen flat chevronlar)
    final arrowBundle = _computeActiveRouteArrows();
    if (arrowBundle.arrows.isNotEmpty) {
      final primaryArrowIcon =
          await GoogleMapsPinFactory.routeDirectionArrowPin(
        casingColor: arrowBundle.primaryCasingColor,
        isPrimary: true,
        sizeDp: arrowBundle.zoomStyle.primaryArrowSizeDp,
      );
      final secondaryArrowIcon =
          await GoogleMapsPinFactory.routeDirectionArrowPin(
        casingColor: arrowBundle.secondaryCasingColor,
        isPrimary: false,
        sizeDp: arrowBundle.zoomStyle.secondaryArrowSizeDp,
      );

      for (var i = 0; i < arrowBundle.arrows.length; i++) {
        final sample = arrowBundle.arrows[i];
        nextMarkers.add(
          gmaps.Marker(
            markerId: gmaps.MarkerId('route_dir_arrow_$i'),
            position: gmaps.LatLng(sample.lat, sample.lng),
            icon: sample.isPrimaryLeg ? primaryArrowIcon : secondaryArrowIcon,
            anchor: const Offset(0.5, 0.5),
            flat: true,
            rotation: sample.bearingDegrees,
            zIndexInt: sample.isPrimaryLeg ? 14 : 11,
            consumeTapEvents: false,
          ),
        );
      }
    }

    // 1. Öğrenci durakları
    for (final student in widget.students) {
      final isSkipped = widget.skippedStudentIds.contains(student.id);
      final orderIdx = widget.orderedStopIds.indexOf(student.id);
      final order = (!isSkipped && orderIdx >= 0) ? orderIdx + 1 : null;
      final isBoarded =
          !isSkipped && widget.boardedStudentIds.contains(student.id);
      final isNext = !isSkipped && widget.nextPendingStudentId == student.id;

      final icon = await GoogleMapsPinFactory.studentStopPin(
        order: order,
        isSkipped: isSkipped,
        isBoarded: isBoarded,
        isNext: isNext,
        hasHealthAlert: student.hasHealthAlert,
      );

      nextMarkers.add(
        gmaps.Marker(
          markerId: gmaps.MarkerId('student_${student.id}'),
          position: gmaps.LatLng(student.lat, student.lng),
          icon: icon,
          anchor: const Offset(0.5, 0.5),
          zIndexInt: isSkipped ? 15 : (isNext ? 22 : 18),
          consumeTapEvents: true,
          onTap: () => widget.onStudentTap?.call(student),
        ),
      );
    }

    // 2. Hastaneler
    if (widget.showHospitals) {
      for (final hospital in widget.hospitals) {
        final isTarget = widget.recommendedHospitalId == hospital.id;
        final icon = await GoogleMapsPinFactory.hospitalPin(isTarget: isTarget);
        nextMarkers.add(
          gmaps.Marker(
            markerId: gmaps.MarkerId('hospital_${hospital.id}'),
            position: gmaps.LatLng(hospital.lat, hospital.lng),
            icon: icon,
            anchor: const Offset(0.5, 0.5),
            zIndexInt: isTarget ? 23 : 16,
            consumeTapEvents: true,
            onTap: () => widget.onHospitalTap?.call(hospital),
          ),
        );
      }
    }

    // 3. Okul
    final schoolIcon = await GoogleMapsPinFactory.schoolPin();
    nextMarkers.add(
      gmaps.Marker(
        markerId: const gmaps.MarkerId('school'),
        position: gmaps.LatLng(widget.school.lat, widget.school.lng),
        icon: schoolIcon,
        anchor: const Offset(0.5, 0.65),
        zIndexInt: 19,
        consumeTapEvents: true,
        onTap: () => widget.onSchoolTap?.call(),
      ),
    );

    // 4. Yol engelleri
    for (var i = 0; i < widget.blockedPoints.length; i++) {
      final obs = widget.blockedPoints[i];
      final icon = await GoogleMapsPinFactory.obstaclePin(
        isHeavyTraffic: obs.isHeavyTraffic,
      );
      nextMarkers.add(
        gmaps.Marker(
          markerId: gmaps.MarkerId('obstacle_$i'),
          position: gmaps.LatLng(obs.lat, obs.lng),
          icon: icon,
          anchor: const Offset(0.5, 0.5),
          zIndexInt: 21,
          consumeTapEvents: true,
          onTap: () => widget.onBlockedPointTap?.call(i, obs),
        ),
      );
    }

    // 5. Servis aracı
    final busIcon = await GoogleMapsPinFactory.busPin(
      plate: widget.driverPlate,
      isEmergency: widget.routeMode == MapRouteMode.emergency,
    );
    nextMarkers.add(
      gmaps.Marker(
        markerId: const gmaps.MarkerId('bus'),
        position: gmaps.LatLng(widget.busLocation.lat, widget.busLocation.lng),
        icon: busIcon,
        anchor: const Offset(0.5, 0.65),
        zIndexInt: 25,
        consumeTapEvents: true,
        onTap: () => widget.onBusTap?.call(),
      ),
    );

    // 6. Seçici iğnesi
    if (widget.pickerPinLocation != null) {
      nextMarkers.add(
        gmaps.Marker(
          markerId: const gmaps.MarkerId('picker_pin'),
          position: gmaps.LatLng(
            widget.pickerPinLocation!.lat,
            widget.pickerPinLocation!.lng,
          ),
          zIndexInt: 26,
        ),
      );
    }

    if (!mounted || gen != _markerBuildGen) return;
    setState(() => _googleMarkers = nextMarkers);
  }

  // ---------------------------------------------------------------------------
  // YEDEK VE TEST KATMANI (Google Navigation çift bordürlü FlutterMap)
  // ---------------------------------------------------------------------------
  List<Polyline> _buildPolylines() {
    final lines = <Polyline>[];
    final oldPoints = _toLatLngList(widget.previousPolyline);
    final activePoints = _toLatLngList(widget.activePolyline);
    final extraTrailPoints = _toLatLngList(widget.completedTrailPolyline);
    final busLatLng = LatLng(widget.busLocation.lat, widget.busLocation.lng);

    if (oldPoints.length >= 2) {
      lines.add(
        Polyline(
          points: oldPoints,
          strokeWidth: 4.5,
          color: AppTheme.oldRouteGrey,
          strokeCap: StrokeCap.round,
          strokeJoin: StrokeJoin.round,
          pattern: StrokePattern.dashed(segments: const [12, 8]),
        ),
      );
    }

    if (widget.fadePassedRoute &&
        widget.routeMode != MapRouteMode.emergency &&
        extraTrailPoints.length >= 2) {
      lines.add(
        Polyline(
          points: extraTrailPoints,
          strokeWidth: 4.8,
          color: AppTheme.passedRouteFaded.withValues(alpha: 0.72),
          borderStrokeWidth: 1.4,
          borderColor: const Color(0xFF64748B).withValues(alpha: 0.5),
          strokeCap: StrokeCap.round,
          strokeJoin: StrokeJoin.round,
        ),
      );
    }

    // Yedek katmanda da gercek calisma modunda (tileProvider == null) KDS katmanlarini sirayla ciz
    RouteCandidateModel? selectedFallbackCandidate;
    if (widget.tileProvider == null &&
        widget.routeCandidates.isNotEmpty &&
        widget.routeMode != MapRouteMode.emergency) {
      final unselected = <RouteCandidateModel>[];
      for (final c in widget.routeCandidates) {
        if (c.id == widget.selectedRouteCandidateId) {
          selectedFallbackCandidate = c;
        } else {
          unselected.add(c);
        }
      }
      selectedFallbackCandidate ??= widget.routeCandidates.firstWhere(
        (c) => c.isRecommended,
        orElse: () => widget.routeCandidates.first,
      );
      unselected.sort((a, b) => a.kdsScore.compareTo(b.kdsScore));

      for (var idx = 0; idx < unselected.length; idx++) {
        final cand = unselected[idx];
        final pts = _toLatLngList(cand.polyline);
        if (pts.length < 2) continue;
        lines.add(
          Polyline(
            points: pts,
            strokeWidth: idx == 0 ? 11.5 : 8.4,
            color: cand.color.withValues(alpha: idx == 0 ? 0.65 : 0.80),
            strokeCap: StrokeCap.round,
            strokeJoin: StrokeJoin.round,
          ),
        );
      }
    }

    if (activePoints.length >= 2) {
      final shouldSplit =
          widget.fadePassedRoute && widget.routeMode != MapRouteMode.emergency;
      final split = shouldSplit
          ? _splitRouteAtBus(activePoints, busLatLng)
          : (passed: const <LatLng>[], remaining: activePoints);

      if (split.passed.length >= 2) {
        lines.add(
          Polyline(
            points: split.passed,
            strokeWidth: 4.8,
            color: AppTheme.passedRouteFaded.withValues(alpha: 0.72),
            borderStrokeWidth: 1.4,
            borderColor: const Color(0xFF64748B).withValues(alpha: 0.5),
            strokeCap: StrokeCap.round,
            strokeJoin: StrokeJoin.round,
          ),
        );
      }

      if (split.remaining.length >= 2) {
        if (widget.tileProvider == null) {
          final legs = _splitRemainingAtNextStop(split.remaining);
          if (legs.upcomingLegs.length >= 2) {
            lines.add(
              Polyline(
                points: legs.upcomingLegs,
                strokeWidth: 4.0,
                color: const Color(0xFF60A5FA).withValues(alpha: 0.72),
                borderStrokeWidth: 1.4,
                borderColor: const Color(0xFF1E3A8A).withValues(alpha: 0.34),
                strokeCap: StrokeCap.round,
                strokeJoin: StrokeJoin.round,
              ),
            );
          }
          lines.add(
            Polyline(
              points: legs.currentLeg,
              strokeWidth:
                  widget.routeMode == MapRouteMode.emergency ? 6.2 : 5.4,
              color: selectedFallbackCandidate != null
                  ? selectedFallbackCandidate.color
                  : _activeRouteColor,
              borderStrokeWidth:
                  widget.routeMode == MapRouteMode.emergency ? 2.8 : 2.3,
              borderColor: selectedFallbackCandidate != null
                  ? selectedFallbackCandidate.casingColor
                  : _activeRouteCasingColor,
              strokeCap: StrokeCap.round,
              strokeJoin: StrokeJoin.round,
            ),
          );
        } else {
          lines.add(
            Polyline(
              points: split.remaining,
              strokeWidth:
                  widget.routeMode == MapRouteMode.emergency ? 6.2 : 5.2,
              color: selectedFallbackCandidate != null
                  ? selectedFallbackCandidate.color
                  : _activeRouteColor,
              borderStrokeWidth:
                  widget.routeMode == MapRouteMode.emergency ? 2.8 : 2.2,
              borderColor: selectedFallbackCandidate != null
                  ? selectedFallbackCandidate.casingColor
                  : _activeRouteCasingColor,
              strokeCap: StrokeCap.round,
              strokeJoin: StrokeJoin.round,
            ),
          );
        }
      }
    }

    return lines;
  }

  List<Marker> _buildMarkers() {
    final markers = <Marker>[];

    // Yedek katmanda da rota gidiş yönü oklarını zoom ölçeğine göre çiz
    final arrowBundle = _computeActiveRouteArrows();
    var taggedFirstPrimary = false;
    for (var i = 0; i < arrowBundle.arrows.length; i++) {
      final sample = arrowBundle.arrows[i];
      final size = sample.isPrimaryLeg
          ? arrowBundle.zoomStyle.primaryArrowSizeDp + 2.0
          : arrowBundle.zoomStyle.secondaryArrowSizeDp + 2.0;
      final borderCol = sample.isPrimaryLeg
          ? arrowBundle.primaryCasingColor
          : arrowBundle.secondaryCasingColor;
      final isFirstPrimary = sample.isPrimaryLeg && !taggedFirstPrimary;
      if (isFirstPrimary) taggedFirstPrimary = true;
      markers.add(
        Marker(
          point: LatLng(sample.lat, sample.lng),
          width: size,
          height: size,
          child: IgnorePointer(
            child: Transform.rotate(
              angle: sample.bearingDegrees * (math.pi / 180.0),
              child: Icon(
                Icons.navigation_rounded,
                key: isFirstPrimary
                    ? const Key('route_direction_arrow_0')
                    : null,
                size: size - 2,
                color: Colors.white,
                shadows: [
                  Shadow(
                    color: borderCol,
                    blurRadius: 3,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    for (final student in widget.students) {
      if (!widget.skippedStudentIds.contains(student.id)) continue;
      markers.add(
        Marker(
          point: LatLng(student.lat, student.lng),
          width: 38,
          height: 38,
          child: Center(
            child: StudentStopMarkerPin(
              studentId: student.id,
              stopOrder: null,
              isSkipped: true,
              isBoarded: false,
              isNextStop: false,
              hasHealthAlert: student.hasHealthAlert,
              isSelected: widget.selectedMarkerId == 'student_${student.id}',
              onTap: () => widget.onStudentTap?.call(student),
            ),
          ),
        ),
      );
    }

    for (final student in widget.students) {
      if (widget.skippedStudentIds.contains(student.id)) continue;
      final orderIdx = widget.orderedStopIds.indexOf(student.id);
      final order = orderIdx >= 0 ? orderIdx + 1 : null;
      final isBoarded = widget.boardedStudentIds.contains(student.id);
      final isNext = widget.nextPendingStudentId == student.id;

      markers.add(
        Marker(
          point: LatLng(student.lat, student.lng),
          width: 42,
          height: 42,
          child: Center(
            child: StudentStopMarkerPin(
              studentId: student.id,
              stopOrder: order,
              isSkipped: false,
              isBoarded: isBoarded,
              isNextStop: isNext,
              hasHealthAlert: student.hasHealthAlert,
              isSelected: widget.selectedMarkerId == 'student_${student.id}',
              onTap: () => widget.onStudentTap?.call(student),
            ),
          ),
        ),
      );
    }

    if (widget.showHospitals) {
      for (final hospital in widget.hospitals) {
        final isTarget = widget.recommendedHospitalId == hospital.id;
        markers.add(
          Marker(
            point: LatLng(hospital.lat, hospital.lng),
            width: isTarget ? 44 : 38,
            height: isTarget ? 44 : 38,
            child: Center(
              child: HospitalMarkerPin(
                hospitalId: hospital.id,
                isRecommendedTarget: isTarget,
                isSelected:
                    widget.selectedMarkerId == 'hospital_${hospital.id}',
                onTap: () => widget.onHospitalTap?.call(hospital),
              ),
            ),
          ),
        );
      }
    }

    markers.add(
      Marker(
        point: LatLng(widget.school.lat, widget.school.lng),
        width: 56,
        height: 60,
        alignment: Alignment.topCenter,
        child: SchoolMarkerPin(
          isSelected: widget.selectedMarkerId == 'school',
          onTap: () => widget.onSchoolTap?.call(),
        ),
      ),
    );

    for (var i = 0; i < widget.blockedPoints.length; i++) {
      final obstacle = widget.blockedPoints[i];
      markers.add(
        Marker(
          point: LatLng(obstacle.lat, obstacle.lng),
          width: 42,
          height: 42,
          child: Center(
            child: BlockedPointMarkerPin(
              index: i,
              isHeavyTraffic: obstacle.isHeavyTraffic,
              isSelected: widget.selectedMarkerId == 'obstacle_$i',
              onTap: () => widget.onBlockedPointTap?.call(i, obstacle),
            ),
          ),
        ),
      );
    }

    if (widget.deviceGpsLocation != null) {
      final acc = (widget.deviceGpsAccuracyMeters ?? 12.0).clamp(6.0, 60.0);
      final haloDiameter = (acc * 2.1).clamp(44.0, 96.0);
      markers.add(
        Marker(
          point: LatLng(
            widget.deviceGpsLocation!.lat,
            widget.deviceGpsLocation!.lng,
          ),
          width: haloDiameter,
          height: haloDiameter,
          child: IgnorePointer(
            child: Center(
              child: Container(
                key: const Key('marker_device_gps_halo'),
                width: haloDiameter,
                height: haloDiameter,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF4285F4).withValues(alpha: 0.18),
                  border: Border.all(
                    color: const Color(0xFF4285F4).withValues(alpha: 0.42),
                    width: 1.2,
                  ),
                ),
                child: Center(
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF1A73E8),
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: [
                        BoxShadow(
                          color:
                              const Color(0xFF1A73E8).withValues(alpha: 0.45),
                          blurRadius: 8,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    markers.add(
      Marker(
        point: LatLng(widget.busLocation.lat, widget.busLocation.lng),
        width: 78,
        height: 62,
        alignment: Alignment.topCenter,
        child: BusMarkerPin(
          plate: widget.driverPlate,
          isEmergency: widget.routeMode == MapRouteMode.emergency,
          isSelected: widget.selectedMarkerId == 'bus',
          onTap: () => widget.onBusTap?.call(),
        ),
      ),
    );

    if (widget.pickerPinLocation != null) {
      markers.add(
        Marker(
          point: LatLng(
            widget.pickerPinLocation!.lat,
            widget.pickerPinLocation!.lng,
          ),
          width: 48,
          height: 48,
          alignment: Alignment.topCenter,
          child: const Icon(
            Icons.location_on_rounded,
            size: 44,
            color: Color(0xFFD93025),
          ),
        ),
      );
    }

    return markers;
  }

  @override
  Widget build(BuildContext context) {
    if (_useNativeGoogleMap) {
      return gmaps.GoogleMap(
        key: const Key('decisionflow_google_map'),
        initialCameraPosition: gmaps.CameraPosition(
          target: gmaps.LatLng(
            widget.initialCenter.latitude,
            widget.initialCenter.longitude,
          ),
          zoom: widget.initialZoom,
        ),
        mapType: widget.satelliteEnabled
            ? gmaps.MapType.hybrid
            : gmaps.MapType.normal,
        trafficEnabled: widget.trafficEnabled,
        buildingsEnabled: true,
        indoorViewEnabled: false,
        myLocationEnabled: false,
        myLocationButtonEnabled: false,
        zoomControlsEnabled: false,
        mapToolbarEnabled: false,
        compassEnabled: true,
        tiltGesturesEnabled: true,
        rotateGesturesEnabled: true,
        padding: widget.mapPadding,
        polylines: _buildGooglePolylines(),
        markers: _googleMarkers,
        circles: _buildGoogleCircles(),
        onMapCreated: (ctrl) {
          _googleMapController = ctrl;
        },
        onCameraMove: _handleGoogleCameraMove,
        onCameraIdle: _handleGoogleCameraIdle,
        onTap: (pt) =>
            widget.onMapTap?.call(LatLng(pt.latitude, pt.longitude)),
        onLongPress: (pt) =>
            widget.onMapLongPress?.call(LatLng(pt.latitude, pt.longitude)),
      );
    }

    return FlutterMap(
      key: const Key('decisionflow_flutter_map'),
      mapController: widget.mapController,
      options: MapOptions(
        initialCenter: widget.initialCenter,
        initialZoom: widget.initialZoom,
        minZoom: 10.5,
        maxZoom: 18.5,
        backgroundColor: const Color(0xFFE8EEF5),
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
        onPositionChanged: (camera, hasGesture) {
          _latestCameraZoom = camera.zoom;
          _latestCameraCenter = camera.center;
          final currentStyle = ServiceMapView.zoomStyleFor(_activeRenderZoom);
          if ((camera.zoom - _activeRenderZoom).abs() >= 0.25 ||
              ServiceMapView.haversineMeters(
                    camera.center,
                    _activeRenderCenter,
                  ) >=
                  currentStyle.visibleRadiusMeters * 0.38) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              setState(() {
                _activeRenderZoom = camera.zoom;
                _activeRenderCenter = camera.center;
              });
            });
          }
        },
        onTap: (_, point) => widget.onMapTap?.call(point),
        onLongPress: (_, point) => widget.onMapLongPress?.call(point),
      ),
      children: [
        TileLayer(
          urlTemplate: widget.satelliteEnabled
              ? 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'
              : 'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}@2x.png',
          subdomains:
              widget.satelliteEnabled ? const [] : const ['a', 'b', 'c', 'd'],
          userAgentPackageName: 'com.decisionflow.guvenservis',
          maxNativeZoom: widget.satelliteEnabled ? 18 : 19,
          retinaMode: !widget.satelliteEnabled,
          tileProvider: _effectiveTileProvider,
        ),
        PolylineLayer(
          polylines: _buildPolylines(),
        ),
        MarkerLayer(
          markers: _buildMarkers(),
        ),
      ],
    );
  }
}
