import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:http/retry.dart';
import 'package:latlong2/latlong.dart';

import '../models/kds_models.dart';
import '../theme/app_theme.dart';
import 'map_marker_pins.dart';

/// Harita rota görselleştirme modu.
enum MapRouteMode {
  /// Normal öğrenci toplama rotası (canlı mavi).
  normal,

  /// Yol engeli veya senaryo karşılaştırması sonrası alternatif rota.
  alternative,

  /// Acil durum hastane yönlendirme rotası (canlı kırmızı).
  emergency,
}

/// Dışarıdan veri alan, durum yönetiminden bağımsız temiz OpenStreetMap harita bileşeni.
///
/// Katman sırası:
/// 1. [TileLayer] (OpenStreetMap)
/// 2. [PolylineLayer] (Eski kesikli gri rota ve yeni aktif karar destek rotası)
/// 3. [MarkerLayer] (Hastaneler, duraklar, okul, yol engelleri ve servis aracı)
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

  final GeoPointModel busLocation;
  final String driverPlate;
  final SchoolModel school;
  final List<StudentModel> students;
  final List<int> orderedStopIds;
  final Set<int> skippedStudentIds;
  final Set<int> boardedStudentIds;
  final List<HospitalModel> hospitals;

  /// API veya yerel KDS motorundan gelen `[lat, lng]` aktif rota koordinatları.
  final List<List<double>> activePolyline;

  /// Rota güncellendiğinde veya acil durumda arka planda kesikli gri çizilen eski rota.
  final List<List<double>> previousPolyline;

  /// Sefer sırasında daha önce geçilmiş sokak izi (rota orta yolda yenilense bile soluk görünür).
  final List<List<double>> completedTrailPolyline;

  /// True ise servis aracının gerisinde kalan yol Google Maps gibi soluk çizilir.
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

  @override
  void initState() {
    super.initState();
    _ownsTileProvider = widget.tileProvider == null;
    _effectiveTileProvider = widget.tileProvider ??
        NetworkTileProvider(
          httpClient: RetryClient(http.Client(), retries: 0),
          silenceExceptions: true,
        );
  }

  @override
  void dispose() {
    if (_ownsTileProvider) {
      _effectiveTileProvider.dispose();
    }
    super.dispose();
  }

  List<LatLng> _toLatLngList(List<List<double>> coords) {
    return coords
        .where((pt) => pt.length >= 2)
        .map((pt) => LatLng(pt[0], pt[1]))
        .toList();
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

  double _distSq(LatLng a, LatLng b) {
    final dLat = a.latitude - b.latitude;
    final dLng = a.longitude - b.longitude;
    return dLat * dLat + dLng * dLng;
  }

  /// Bir noktayı [a, b] yol segmenti üzerine dik izdüşürür.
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

  /// Aktif rotayı servisin bulunduğu noktadan ikiye böler:
  /// - `passed`: Servisin geçtiği yol (Google Maps gibi soluk renk)
  /// - `remaining`: Servisin önündeki kalan yol (canlı aktif renk)
  ({List<LatLng> passed, List<LatLng> remaining}) _splitRouteAtBus(
    List<LatLng> points,
    LatLng bus,
  ) {
    if (points.length < 2) {
      return (passed: const [], remaining: points);
    }

    // Araç hâlâ rotanın başlangıç noktasındaysa geçilen yol yok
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

  List<Polyline> _buildPolylines() {
    final lines = <Polyline>[];
    final oldPoints = _toLatLngList(widget.previousPolyline);
    final activePoints = _toLatLngList(widget.activePolyline);
    final extraTrailPoints = _toLatLngList(widget.completedTrailPolyline);
    final busLatLng = LatLng(widget.busLocation.lat, widget.busLocation.lng);

    // 1) Eski rota her zaman altta ve kesikli soluk gri çizilir
    if (oldPoints.length >= 2) {
      lines.add(
        Polyline(
          points: oldPoints,
          strokeWidth: 4.5,
          color: AppTheme.oldRouteGrey,
          pattern: StrokePattern.dashed(segments: const [12, 8]),
        ),
      );
    }

    // 2) Orta yolda rota değişse bile daha önce geçilmiş sokaklar soluk kalır
    if (widget.fadePassedRoute &&
        widget.routeMode != MapRouteMode.emergency &&
        extraTrailPoints.length >= 2) {
      lines.add(
        Polyline(
          points: extraTrailPoints,
          strokeWidth: 4.6,
          color: AppTheme.passedRouteFaded.withValues(alpha: 0.72),
          borderStrokeWidth: 1.2,
          borderColor: Colors.white.withValues(alpha: 0.45),
        ),
      );
    }

    // 3) Aktif karar destek rotası:
    //    Geçilen kısım Google Maps gibi soluk, kalan kısım canlı renkte çizilir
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
            strokeWidth: 4.6,
            color: AppTheme.passedRouteFaded.withValues(alpha: 0.72),
            borderStrokeWidth: 1.2,
            borderColor: Colors.white.withValues(alpha: 0.45),
          ),
        );
      }

      if (split.remaining.length >= 2) {
        lines.add(
          Polyline(
            points: split.remaining,
            strokeWidth: widget.routeMode == MapRouteMode.emergency ? 6.0 : 5.2,
            color: _activeRouteColor,
            borderStrokeWidth: 2.0,
            borderColor: Colors.white.withValues(alpha: 0.9),
          ),
        );
      }
    }

    return lines;
  }

  List<Marker> _buildMarkers() {
    final markers = <Marker>[];

    // 1. Atlanan öğrenci durakları (en altta kalsın ki aktif duraklar kapanmasın)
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

    // 2. Alınacak ve servise binmiş öğrenci durakları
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

    // 3. Hastaneler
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
                isSelected: widget.selectedMarkerId == 'hospital_${hospital.id}',
                onTap: () => widget.onHospitalTap?.call(hospital),
              ),
            ),
          ),
        );
      }
    }

    // 4. Okul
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

    // 5. Yol engelleri (yol kapalı / yoğun trafik)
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

    // 6. Gercek Telefon GPS Mavi Noktasi ve Dogruluk Halkasi (Google Haritalar tarzi)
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
                          color: const Color(0xFF1A73E8).withValues(alpha: 0.45),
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

    // 7. Servis aracı (en üstte)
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

    // 8. Durak konum secici ignesi (varsa)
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
        onTap: (_, point) => widget.onMapTap?.call(point),
        onLongPress: (_, point) => widget.onMapLongPress?.call(point),
      ),
      // Görevde tanımlanan katman sırası:
      // 1. TileLayer (OSM) -> 2. PolylineLayer (Eski ve Yeni Rota) -> 3. MarkerLayer (Duraklar ve Hastaneler)
      children: [
        TileLayer(
          urlTemplate:
              'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}@2x.png',
          subdomains: const ['a', 'b', 'c', 'd'],
          userAgentPackageName: 'com.decisionflow.guvenservis',
          maxNativeZoom: 19,
          retinaMode: true,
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
