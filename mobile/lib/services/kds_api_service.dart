import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

import '../models/kds_models.dart';
import '../widgets/google_maps_pin_factory.dart';

/// DecisionFlow KDS API & Yerel Örnek Veri Servisi.
///
/// Canlı FastAPI sunucusu açık olduğunda (`useLiveBackend = true`) doğrudan
/// `docs/api_sozlesmesi.md` uç noktalarıyla haberleşir. Sunucu kapalıysa veya
/// örnek veri modu seçiliyse `assets/mock_responses.json` ve
/// `assets/gaziantep_seed.json` üzerinden birebir uyumlu yerel KDS/TOPSIS
/// hesaplaması yapar.
class KdsApiService {
  KdsApiService({
    this.baseUrl = const String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'https://sensor-areas-maintain-falling.trycloudflare.com',
    ),
    this.useLiveBackend = true,
    http.Client? client,
  }) : _client = client ?? http.Client();

  String baseUrl;
  bool useLiveBackend;
  final http.Client _client;

  static const double _fuelLitersPerKm = 0.12;
  static const double _boardingDwellMin = 0.7;
  static const Duration _timeout = Duration(seconds: 5);
  static const String _osrmBaseUrl =
      'https://router.project-osrm.org/route/v1/driving';
  static const String _osrmTableUrl =
      'https://router.project-osrm.org/table/v1/driving';

  final Map<String, List<List<double>>> _matrixCache = {};
  final Map<String, List<List<double>>> _distanceMatrixCache = {};

  Map<String, dynamic>? _cachedSeed;
  Map<String, dynamic>? _cachedMocks;

  Future<Map<String, dynamic>> _loadSeed() async {
    if (_cachedSeed != null) return _cachedSeed!;
    final raw = await rootBundle.loadString('assets/gaziantep_seed.json');
    _cachedSeed = jsonDecode(raw) as Map<String, dynamic>;
    return _cachedSeed!;
  }

  Future<Map<String, dynamic>> _loadMocks() async {
    if (_cachedMocks != null) return _cachedMocks!;
    final raw = await rootBundle.loadString('assets/mock_responses.json');
    _cachedMocks = jsonDecode(raw) as Map<String, dynamic>;
    return _cachedMocks!;
  }

  Future<InitialDataBundle> loadInitialData() async {
    final seed = await _loadSeed();
    final mocks = await _loadMocks();

    var defaultBus = GeoPointModel.fromJson(
      seed['default_bus_location'] as Map<String, dynamic>,
    );
    var school = SchoolModel.fromJson(seed['school'] as Map<String, dynamic>);
    var students = (seed['students'] as List<dynamic>)
        .map((e) => StudentModel.fromJson(e as Map<String, dynamic>))
        .toList();
    var hospitals = (seed['hospitals'] as List<dynamic>)
        .map((e) => HospitalModel.fromJson(e as Map<String, dynamic>))
        .toList();
    var notifications = _defaultSeedNotifications();
    var fromBackend = false;

    if (useLiveBackend) {
      try {
        final stRes = await _client
            .get(Uri.parse('$baseUrl/api/students'))
            .timeout(_timeout);
        final hsRes = await _client
            .get(Uri.parse('$baseUrl/api/hospitals'))
            .timeout(_timeout);
        final ntRes = await _client
            .get(Uri.parse('$baseUrl/api/notifications'))
            .timeout(_timeout);

        if (stRes.statusCode == 200 && hsRes.statusCode == 200) {
          final stJson = jsonDecode(stRes.body) as Map<String, dynamic>;
          final hsJson = jsonDecode(hsRes.body) as Map<String, dynamic>;
          if (stJson['default_bus_location'] is Map<String, dynamic>) {
            defaultBus = GeoPointModel.fromJson(
              stJson['default_bus_location'] as Map<String, dynamic>,
            );
          }
          school =
              SchoolModel.fromJson(stJson['school'] as Map<String, dynamic>);
          students = (stJson['students'] as List<dynamic>)
              .map((e) => StudentModel.fromJson(e as Map<String, dynamic>))
              .toList();
          hospitals = (hsJson['hospitals'] as List<dynamic>)
              .map((e) => HospitalModel.fromJson(e as Map<String, dynamic>))
              .toList();
          if (ntRes.statusCode == 200) {
            final ntList = jsonDecode(ntRes.body) as List<dynamic>;
            notifications = ntList
                .map(
                  (e) => NotificationItemModel.fromJson(
                    e as Map<String, dynamic>,
                  ),
                )
                .toList();
          }
          fromBackend = true;
        }
      } catch (_) {
        fromBackend = false;
      }
    }

    final activeIds =
        students.where((s) => s.attending).map((s) => s.id).toList();
    final initialRoute = await optimizeRoute(
      busLocation: defaultBus,
      school: school,
      allStudents: students,
      attendingStudentIds: activeIds,
    );
    final initialWhatIf = WhatIfResponse.fromJson(
      mocks['what_if_example'] as Map<String, dynamic>,
    );

    return InitialDataBundle(
      school: school,
      busLocation: defaultBus,
      students: students,
      hospitals: hospitals,
      initialRoute: initialRoute,
      initialWhatIf: initialWhatIf,
      notifications: notifications,
      fromBackend: fromBackend,
    );
  }

  Future<LiveServiceSnapshot?> registerDriverRemote({
    required String driverName,
    required String plate,
    required String driverPhone,
    required String pin,
    required int capacity,
    required SchoolModel school,
  }) async {
    if (!useLiveBackend) return null;
    try {
      final res = await _client
          .post(
            Uri.parse('$baseUrl/api/auth/driver/register'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'driver_name': driverName,
              'plate': plate,
              'driver_phone': driverPhone,
              'pin': pin,
              'capacity': capacity,
              'school': school.toJson(),
            }),
          )
          .timeout(_timeout);
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        final stList = (body['students'] as List<dynamic>? ?? const [])
            .map((e) => StudentModel.fromJson(e as Map<String, dynamic>))
            .toList();
        return LiveServiceSnapshot.fromServiceJson(
          body['service'] as Map<String, dynamic>,
          students: stList,
        );
      }
    } catch (_) {}
    return null;
  }

  Future<LiveServiceSnapshot?> loginDriverRemote({
    required String plateOrPhone,
    required String pin,
  }) async {
    if (!useLiveBackend) return null;
    try {
      final res = await _client
          .post(
            Uri.parse('$baseUrl/api/auth/driver/login'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'plate_or_phone': plateOrPhone,
              'pin': pin,
            }),
          )
          .timeout(_timeout);
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        final stList = (body['students'] as List<dynamic>? ?? const [])
            .map((e) => StudentModel.fromJson(e as Map<String, dynamic>))
            .toList();
        return LiveServiceSnapshot.fromServiceJson(
          body['service'] as Map<String, dynamic>,
          students: stList,
        );
      }
    } catch (_) {}
    return null;
  }

  Future<LiveServiceSnapshot?> lookupInviteCodeRemote(String inviteCode) async {
    if (!useLiveBackend) return null;
    try {
      final res = await _client
          .get(Uri.parse('$baseUrl/api/auth/invite/${Uri.encodeComponent(inviteCode)}'))
          .timeout(_timeout);
      if (res.statusCode == 200) {
        return LiveServiceSnapshot.fromServiceJson(
          jsonDecode(res.body) as Map<String, dynamic>,
        );
      }
    } catch (_) {}
    return null;
  }

  Future<({StudentModel student, LiveServiceSnapshot service})?>
      registerParentRemote({
    required String inviteCode,
    required String studentName,
    required String parentName,
    required String parentPhone,
    required String pin,
    required String stopName,
    required double lat,
    required double lng,
    required String bloodType,
    required List<String> healthTags,
    required String healthNote,
  }) async {
    if (!useLiveBackend) return null;
    try {
      final res = await _client
          .post(
            Uri.parse('$baseUrl/api/auth/parent/register'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'invite_code': inviteCode,
              'student_name': studentName,
              'parent_name': parentName,
              'parent_phone': parentPhone,
              'pin': pin,
              'stop_name': stopName,
              'lat': lat,
              'lng': lng,
              'blood_type': bloodType,
              'health_tags': healthTags,
              'health_note': healthNote,
            }),
          )
          .timeout(_timeout);
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        return (
          student: StudentModel.fromJson(body['student'] as Map<String, dynamic>),
          service: LiveServiceSnapshot.fromServiceJson(
            body['service'] as Map<String, dynamic>,
          ),
        );
      }
    } catch (_) {}
    return null;
  }

  Future<({StudentModel student, LiveServiceSnapshot service})?>
      loginParentRemote({
    required String phoneOrCode,
    required String pin,
  }) async {
    if (!useLiveBackend) return null;
    try {
      final res = await _client
          .post(
            Uri.parse('$baseUrl/api/auth/parent/login'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'phone_or_code': phoneOrCode,
              'pin': pin,
            }),
          )
          .timeout(_timeout);
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        return (
          student: StudentModel.fromJson(body['student'] as Map<String, dynamic>),
          service: LiveServiceSnapshot.fromServiceJson(
            body['service'] as Map<String, dynamic>,
          ),
        );
      }
    } catch (_) {}
    return null;
  }

  Future<StudentModel?> createStudentRemote({
    required String name,
    required String stopName,
    required double lat,
    required double lng,
    required String parentName,
    required String parentPhone,
    required String studentCode,
    String parentPin = '1234',
    int serviceId = 1,
  }) async {
    if (!useLiveBackend) return null;
    try {
      final res = await _client
          .post(
            Uri.parse('$baseUrl/api/students'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'name': name,
              'stop_name': stopName,
              'lat': lat,
              'lng': lng,
              'parent_name': parentName,
              'parent_phone': parentPhone,
              'student_code': studentCode,
              'parent_pin': parentPin,
              'service_id': serviceId,
            }),
          )
          .timeout(_timeout);
      if (res.statusCode == 200) {
        return StudentModel.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
      }
    } catch (_) {}
    return null;
  }

  Future<StudentModel?> updateStudentRemote(
    int studentId,
    Map<String, dynamic> fields,
  ) async {
    if (!useLiveBackend) return null;
    try {
      final res = await _client
          .patch(
            Uri.parse('$baseUrl/api/students/$studentId'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(fields),
          )
          .timeout(_timeout);
      if (res.statusCode == 200) {
        return StudentModel.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
      }
    } catch (_) {}
    return null;
  }

  Future<bool> deleteStudentRemote(int studentId) async {
    if (!useLiveBackend) return false;
    try {
      final res = await _client
          .delete(Uri.parse('$baseUrl/api/students/$studentId'))
          .timeout(_timeout);
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> pushBusGpsLocation({
    required int serviceId,
    required double lat,
    required double lng,
    double? accuracy,
    double? speedKmh,
    bool? isTripActive,
  }) async {
    if (!useLiveBackend) return false;
    try {
      final res = await _client
          .post(
            Uri.parse('$baseUrl/api/service/location'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'service_id': serviceId,
              'lat': lat,
              'lng': lng,
              'accuracy': accuracy,
              'speed_kmh': speedKmh,
              'is_trip_active': isTripActive,
            }),
          )
          .timeout(_timeout);
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<LiveServiceSnapshot?> fetchLiveServiceState(int serviceId) async {
    if (!useLiveBackend) return null;
    try {
      final res = await _client
          .get(Uri.parse('$baseUrl/api/service/live?service_id=$serviceId'))
          .timeout(_timeout);
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        final stList = (body['students'] as List<dynamic>? ?? const [])
            .map((e) => StudentModel.fromJson(e as Map<String, dynamic>))
            .toList();
        final ntList = (body['notifications'] as List<dynamic>? ?? const [])
            .map(
              (e) => NotificationItemModel.fromJson(e as Map<String, dynamic>),
            )
            .toList();
        return LiveServiceSnapshot.fromServiceJson(
          body['service'] as Map<String, dynamic>,
          students: stList,
          notifications: ntList,
        );
      }
    } catch (_) {}
    return null;
  }

  Future<bool> updateServiceSettingsRemote(
    int serviceId,
    Map<String, dynamic> payload,
  ) async {
    if (!useLiveBackend) return false;
    try {
      final res = await _client
          .patch(
            Uri.parse('$baseUrl/api/service/$serviceId'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(_timeout);
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> updateStudentAttendance(int studentId, bool attending) async {
    if (!useLiveBackend) return false;
    try {
      final res = await _client
          .patch(
            Uri.parse('$baseUrl/api/students/$studentId/attendance'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'attending': attending}),
          )
          .timeout(_timeout);
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<OptimizeRouteResult> optimizeRoute({
    required GeoPointModel busLocation,
    required SchoolModel school,
    required List<StudentModel> allStudents,
    required List<int> attendingStudentIds,
    List<BlockedPointModel> blockedPoints = const [],
    String optimizationGoal = 'time',
    double durationWeight = 0.45,
    double distanceWeight = 0.30,
    double trafficAvoidWeight = 0.25,
  }) async {
    if (useLiveBackend && optimizationGoal == 'time') {
      try {
        final res = await _client
            .post(
              Uri.parse('$baseUrl/api/route/optimize'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'bus_location': busLocation.toJson(),
                'attending_student_ids': attendingStudentIds,
                'blocked_points': blockedPoints.map((b) => b.toJson()).toList(),
                'optimization_goal': optimizationGoal,
                // Uygulamadaki güncel okul ve öğrenci listesi gönderilir. Böylece
                // sunucu veritabanındaki eski veriyle farklı bir rota çizmez.
                'school': school.toJson(),
                'students': allStudents.map((s) => s.toJson()).toList(),
              }),
            )
            .timeout(_timeout);
        if (res.statusCode == 200) {
          final parsed = OptimizeRouteResult.fromJson(
            jsonDecode(res.body) as Map<String, dynamic>,
          );
          if (parsed.stopEtaMinutes.isNotEmpty) return parsed;

          // Backend yanıtı durak bazlı ETA içermiyorsa gerçek yol mesafe oranıyla doldur
          final byId = {for (final s in allStudents) s.id: s};
          final rawSegs = <double>[];
          var prevLat = busLocation.lat;
          var prevLng = busLocation.lng;
          for (final id in parsed.orderedStopIds) {
            final st = byId[id];
            if (st == null) continue;
            rawSegs.add(math.max(_haversineKm(prevLat, prevLng, st.lat, st.lng), 0.15));
            prevLat = st.lat;
            prevLng = st.lng;
          }
          final toSchool =
              math.max(_haversineKm(prevLat, prevLng, school.lat, school.lng), 0.15);
          final sumSeg = rawSegs.fold<double>(0.0, (a, b) => a + b) + toSchool;
          final etaMap = <int, double>{};
          final distMap = <int, double>{};
          var cum = 0.0;
          var segIdx = 0;
          for (final id in parsed.orderedStopIds) {
            if (!byId.containsKey(id)) continue;
            cum += rawSegs[segIdx++];
            final ratio = sumSeg > 0 ? cum / sumSeg : 0.5;
            etaMap[id] = _round1(math.max(parsed.totalDurationMin * ratio, 1.0));
            distMap[id] = _round1(parsed.totalDistanceKm * ratio);
          }

          return OptimizeRouteResult(
            orderedStopIds: parsed.orderedStopIds,
            skippedStudentIds: parsed.skippedStudentIds,
            totalDistanceKm: parsed.totalDistanceKm,
            totalDurationMin: parsed.totalDurationMin,
            savedDurationMin: parsed.savedDurationMin,
            savedFuelLiters: parsed.savedFuelLiters,
            provider: parsed.provider,
            polyline: parsed.polyline,
            summaryText: parsed.summaryText,
            stopEtaMinutes: etaMap,
            stopDistanceKm: distMap,
          );
        }
      } catch (_) {
        // Yerel örnek hesaplamaya düş
      }
    }

    final attendingSet = attendingStudentIds.toSet();
    final skippedIds = allStudents
        .where((s) => !attendingSet.contains(s.id))
        .map((s) => s.id)
        .toList();

    final activeStudents =
        allStudents.where((s) => attendingSet.contains(s.id)).toList();
    final orderedActive = await _orderOptimalWithOsrmMatrix(
      busLocation,
      activeStudents,
      school: school,
      blockedPoints: blockedPoints,
      optimizationGoal: optimizationGoal,
      durationWeight: durationWeight,
      distanceWeight: distanceWeight,
      trafficAvoidWeight: trafficAvoidWeight,
    );

    // Gerçek yol/sokak güzergahı için durak + engel sapma ara noktalarını kur
    final waypoints = _buildWaypointsWithDetours(
      busLocation: busLocation,
      orderedStudents: orderedActive,
      school: school,
      blockedPoints: blockedPoints,
    );

    // Önce gerçek OpenStreetMap / OSRM yol ağından gerçek alternatif sokak rotalarını çek
    final osrmAlternatives =
        useLiveBackend ? await _fetchOsrmRouteAlternatives(waypoints) : const <_OsrmRouteData>[];
    final osrm = _selectOsrmAlternativeForGoal(osrmAlternatives, optimizationGoal);

    // Yoğun trafik engeli varsa gerçek yol süresine trafik gecikmesi yansıt
    final heavyTrafficDelayMin = blockedPoints
        .where((b) => b.isHeavyTraffic)
        .length * 2.5;

    final double totalDistanceKm;
    final double totalDurationMin;
    final String provider;
    final List<List<double>> polyline;
    final Map<int, double> stopEtaMinutes = {};
    final Map<int, double> stopDistanceKm = {};

    if (osrm != null && osrm.polyline.length >= 2) {
      provider = 'osrm';
      polyline = osrm.polyline;

      // OSRM bacaklarından (legs) her öğrenci durağı için gerçek yol süresi & mesafesi
      var cumDistKm = 0.0;
      var cumDurMin = 0.0;
      final legCount = math.min(osrm.legDistancesKm.length, waypoints.length - 1);
      final perLegTrafficDelay =
          legCount > 0 ? heavyTrafficDelayMin / legCount : 0.0;

      for (var i = 0; i < legCount; i++) {
        cumDistKm += osrm.legDistancesKm[i];
        cumDurMin += osrm.legDurationsMin[i] + perLegTrafficDelay;
        final targetStudentId = waypoints[i + 1].studentId;
        if (targetStudentId != null) {
          stopEtaMinutes[targetStudentId] = _round1(math.max(cumDurMin, 0.5));
          stopDistanceKm[targetStudentId] = _round1(cumDistKm);
          cumDurMin += _boardingDwellMin;
        }
      }

      totalDistanceKm = _round1(cumDistKm > 0 ? cumDistKm : osrm.distanceKm);
      totalDurationMin = _round1(
        cumDurMin > 0
            ? cumDurMin
            : osrm.durationMin +
                orderedActive.length * _boardingDwellMin +
                heavyTrafficDelayMin,
      );
    } else {
      // Çevrimdışı veya test ortamında yedek yol çarpanlı hesaplama
      provider = 'fallback_local';
      var cumDistKm = 0.0;
      var cumDurMin = 0.0;
      var prevLat = busLocation.lat;
      var prevLng = busLocation.lng;

      for (var i = 1; i < waypoints.length; i++) {
        final wp = waypoints[i];
        final segKm = _haversineKm(prevLat, prevLng, wp.lat, wp.lng) * 1.28;
        final segMin = (segKm / 28.0) * 60.0;
        cumDistKm += segKm;
        cumDurMin += segMin;
        if (wp.studentId != null) {
          stopEtaMinutes[wp.studentId!] = _round1(math.max(cumDurMin, 0.5));
          stopDistanceKm[wp.studentId!] = _round1(cumDistKm);
          cumDurMin += _boardingDwellMin;
        }
        prevLat = wp.lat;
        prevLng = wp.lng;
      }

      var obstacleExtraKm = 0.0;
      var obstacleExtraMin = 0.0;
      for (final blk in blockedPoints) {
        if (blk.isHeavyTraffic) {
          obstacleExtraKm += 0.45;
          obstacleExtraMin += 2.6;
        } else {
          obstacleExtraKm += 0.95;
          obstacleExtraMin += 3.2;
        }
      }

      totalDistanceKm = _round1(cumDistKm + obstacleExtraKm);
      totalDurationMin = _round1(cumDurMin + obstacleExtraMin);
      polyline = waypoints.map((w) => [w.lat, w.lng]).toList();
    }

    final String summary;
    if (blockedPoints.isNotEmpty) {
      summary =
          '${blockedPoints.length} yol engeli için gerçek yol ağı üzerinden alternatif rota hesaplandı '
          '(${totalDistanceKm.toStringAsFixed(1)} km, ${totalDurationMin.toStringAsFixed(1)} dk).';
    } else if (skippedIds.isEmpty) {
      summary =
          'Tüm ${activeStudents.length} öğrenci için ${school.name} gerçek yol güzergahı oluşturuldu '
          '(${totalDistanceKm.toStringAsFixed(1)} km, ${totalDurationMin.toStringAsFixed(1)} dk).';
    } else {
      summary =
          '${skippedIds.length} durak çıkarıldı, ${activeStudents.length} aktif öğrenci için '
          'daha kısa güzergah hesaplandı (${totalDistanceKm.toStringAsFixed(1)} km, '
          '${totalDurationMin.toStringAsFixed(1)} dk).';
    }

    return OptimizeRouteResult(
      orderedStopIds: orderedActive.map((s) => s.id).toList(),
      skippedStudentIds: skippedIds,
      totalDistanceKm: totalDistanceKm,
      totalDurationMin: totalDurationMin,
      savedDurationMin: 0.0,
      savedFuelLiters: 0.0,
      provider: provider,
      polyline: polyline,
      summaryText: summary,
      stopEtaMinutes: stopEtaMinutes,
      stopDistanceKm: stopDistanceKm,
    );
  }

  Future<EmergencyHospitalResponse> recommendEmergencyHospitals({
    required GeoPointModel busLocation,
    required List<HospitalModel> hospitals,
    required EmergencyType emergencyType,
    EmergencyWeights? weights,
  }) async {
    final activeWeights = weights ?? emergencyType.defaultWeights;

    if (useLiveBackend) {
      try {
        final res = await _client
            .post(
              Uri.parse('$baseUrl/api/emergency/hospital'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'bus_location': busLocation.toJson(),
                'emergency_type': emergencyType.apiValue,
                'weights': activeWeights.toJson(),
              }),
            )
            .timeout(_timeout);
        if (res.statusCode == 200) {
          return EmergencyHospitalResponse.fromJson(
            jsonDecode(res.body) as Map<String, dynamic>,
          );
        }
      } catch (_) {
        // Yerel TOPSIS hesaplamasına düş
      }
    }

    // Backend'deki kds_engine.py ile birebir aynı TOPSIS vektör normalizasyonu
    final baseRankings = computeLocalTopsis(
      busLocation: busLocation,
      hospitals: hospitals,
      emergencyType: emergencyType,
      weights: activeWeights,
    );

    // İlk 3 önerilen hastane için gerçek yol (OSRM) geometrisi ve sürüş süresini paralel çek
    final enriched = await Future.wait(
      baseRankings.asMap().entries.map((entry) async {
        final idx = entry.key;
        final item = entry.value;
        if (idx >= 3) return item;
        final hospIdx = hospitals.indexWhere((h) => h.id == item.hospitalId);
        if (hospIdx == -1) return item;
        return enrichHospitalRankingWithOsrm(
          busLocation: busLocation,
          hospital: hospitals[hospIdx],
          ranking: item,
        );
      }),
    );

    return EmergencyHospitalResponse(
      recommendedHospitalId: enriched.first.hospitalId,
      rankings: enriched,
    );
  }

  /// Seçili hastane için gerçek OpenStreetMap/OSRM sokak geometrisi ve yol süresini getirir.
  Future<HospitalRankingItem> enrichHospitalRankingWithOsrm({
    required GeoPointModel busLocation,
    required HospitalModel hospital,
    required HospitalRankingItem ranking,
  }) async {
    final osrm = await _fetchOsrmRoute([
      _RouteWaypoint(lat: busLocation.lat, lng: busLocation.lng),
      _RouteWaypoint(lat: hospital.lat, lng: hospital.lng),
    ]);
    if (osrm == null || osrm.polyline.length < 2) return ranking;
    return HospitalRankingItem(
      hospitalId: ranking.hospitalId,
      name: ranking.name,
      topsisScore: ranking.topsisScore,
      distanceKm: _round1(osrm.distanceKm),
      etaMin: _round1(math.max(osrm.durationMin, 1.5)),
      occupancyPercent: ranking.occupancyPercent,
      pediatricErScore: ranking.pediatricErScore,
      reason: ranking.reason,
      polyline: osrm.polyline,
    );
  }

  /// Sefer öncesi ve yeniden rotalama anı için tamamen gerçek matris ve OSRM yol ağı
  /// hesaplamalarına dayalı 3 KDS aday rotasını (En Hızlı, En Kısa, Ekonomik) üretir
  /// ve çok kriterli TOPSIS yakınlık katsayısıyla puanlar. Yapay sapma üretmez.
  Future<List<RouteCandidateModel>> evaluateRouteCandidates({
    required GeoPointModel busLocation,
    required SchoolModel school,
    required List<StudentModel> allStudents,
    required List<int> attendingStudentIds,
    List<BlockedPointModel> blockedPoints = const [],
    double durationWeight = 0.45,
    double distanceWeight = 0.30,
    double trafficAvoidWeight = 0.25,
  }) async {
    if (attendingStudentIds.isEmpty) return const [];

    final results = await Future.wait<OptimizeRouteResult>([
      optimizeRoute(
        busLocation: busLocation,
        school: school,
        allStudents: allStudents,
        attendingStudentIds: attendingStudentIds,
        blockedPoints: blockedPoints,
        optimizationGoal: 'time',
        durationWeight: durationWeight,
        distanceWeight: distanceWeight,
        trafficAvoidWeight: trafficAvoidWeight,
      ),
      optimizeRoute(
        busLocation: busLocation,
        school: school,
        allStudents: allStudents,
        attendingStudentIds: attendingStudentIds,
        blockedPoints: blockedPoints,
        optimizationGoal: 'distance',
        durationWeight: durationWeight,
        distanceWeight: distanceWeight,
        trafficAvoidWeight: trafficAvoidWeight,
      ),
      optimizeRoute(
        busLocation: busLocation,
        school: school,
        allStudents: allStudents,
        attendingStudentIds: attendingStudentIds,
        blockedPoints: blockedPoints,
        optimizationGoal: 'fuel',
        durationWeight: durationWeight,
        distanceWeight: distanceWeight,
        trafficAvoidWeight: trafficAvoidWeight,
      ),
    ]);

    const dieselTlPerLiter = 44.5;
    double calcFuel(OptimizeRouteResult r) {
      final freeMin = (r.totalDistanceKm / 35.0) * 60.0;
      final congMin = math.max(0.0, r.totalDurationMin - freeMin);
      return _round2(r.totalDistanceKm * _fuelLitersPerKm + congMin * 0.026);
    }

    final rawList = [
      (
        id: 'fastest',
        title: 'En Hızlı',
        res: results[0],
        fuel: calcFuel(results[0]),
        color: 0xFF1A73E8,
        casing: 0xFF174EA6,
      ),
      (
        id: 'shortest',
        title: 'En Kısa',
        res: results[1],
        fuel: calcFuel(results[1]),
        color: 0xFF7C3AED,
        casing: 0xFF4C1D95,
      ),
      (
        id: 'eco',
        title: 'Ekonomik',
        res: results[2],
        fuel: calcFuel(results[2]),
        color: 0xFF16A34A,
        casing: 0xFF14532D,
      ),
    ];

    final durs = rawList.map((e) => math.max(e.res.totalDurationMin, 0.5)).toList();
    final dists = rawList.map((e) => math.max(e.res.totalDistanceKm, 0.2)).toList();
    final fuels = rawList.map((e) => math.max(e.fuel, 0.05)).toList();

    final maxDurDiff =
        durs.reduce(math.max) - durs.reduce(math.min);
    final maxDistDiff =
        dists.reduce(math.max) - dists.reduce(math.min);
    final allConverged = maxDurDiff < 0.15 && maxDistDiff < 0.08;

    // Cok kriterli TOPSIS karar matrisi (3 maliyet kriteri: Sure, Mesafe, Yakit)
    final wSum = durationWeight + distanceWeight + trafficAvoidWeight;
    final wT = wSum > 0 ? durationWeight / wSum : 0.45;
    final wD = wSum > 0 ? distanceWeight / wSum : 0.30;
    final wF = wSum > 0 ? trafficAvoidWeight / wSum : 0.25;

    double normDenom(List<double> vals) {
      final sq = vals.fold<double>(0.0, (a, v) => a + v * v);
      return sq > 1e-9 ? math.sqrt(sq) : 1.0;
    }

    final dNorm = normDenom(durs);
    final mNorm = normDenom(dists);
    final fNorm = normDenom(fuels);

    final weighted = List.generate(rawList.length, (i) {
      return [
        (durs[i] / dNorm) * wT,
        (dists[i] / mNorm) * wD,
        (fuels[i] / fNorm) * wF,
      ];
    });

    final idealBest = List<double>.generate(
      3,
      (c) => weighted.map((row) => row[c]).reduce(math.min),
    );
    final idealWorst = List<double>.generate(
      3,
      (c) => weighted.map((row) => row[c]).reduce(math.max),
    );

    final rawCloseness = List<double>.generate(rawList.length, (i) {
      var dBestSq = 0.0;
      var dWorstSq = 0.0;
      for (var c = 0; c < 3; c++) {
        dBestSq += math.pow(weighted[i][c] - idealBest[c], 2).toDouble();
        dWorstSq += math.pow(weighted[i][c] - idealWorst[c], 2).toDouble();
      }
      final sPlus = math.sqrt(dBestSq);
      final sMinus = math.sqrt(dWorstSq);
      if (sPlus + sMinus < 1e-9) return 1.0;
      return sMinus / (sPlus + sMinus);
    });

    var bestIdx = 0;
    if (allConverged) {
      // Tum kriterlerde tek bir baskin rota ciktiysa aktif agirliga en uygun olani sec
      if (wD > wT && wD >= wF) {
        bestIdx = 1;
      } else if (wF > wT && wF > wD) {
        bestIdx = 2;
      } else {
        bestIdx = 0;
      }
    } else {
      for (var i = 1; i < rawCloseness.length; i++) {
        if (rawCloseness[i] > rawCloseness[bestIdx] + 1e-6) {
          bestIdx = i;
        }
      }
    }

    final minDur = durs.reduce(math.min);
    final minDist = dists.reduce(math.min);
    final minFuel = fuels.reduce(math.min);

    final built = <RouteCandidateModel>[];
    for (var i = 0; i < rawList.length; i++) {
      final item = rawList[i];
      final isRec = i == bestIdx;
      final score = allConverged
          ? (isRec ? 95 : 94)
          : (72 + (rawCloseness[i] * 25)).round().clamp(68, 98);

      final sameAsFastest = i > 0 &&
          (item.res.totalDistanceKm - rawList[0].res.totalDistanceKm).abs() <
              0.08 &&
          item.res.orderedStopIds.join(',') ==
              rawList[0].res.orderedStopIds.join(',');

      final String reason;
      if (allConverged) {
        reason =
            'Hesaplamalarda süre, mesafe ve yakıt için aynı baskın güzergah optimum çıktı';
      } else if (isRec) {
        reason =
            'Çok kriterli KDS ağırlıklarında en yüksek uygunluk puanı (%$score)';
      } else if (item.id == 'shortest' && (dists[i] - minDist).abs() < 0.05) {
        reason = 'Toplam yol uzunluğu en düşük alternatif';
      } else if (item.id == 'eco' && (fuels[i] - minFuel).abs() < 0.03) {
        reason = 'Dur-kalk yakıt tüketimi en düşük alternatif';
      } else if (item.id == 'fastest' && (durs[i] - minDur).abs() < 0.1) {
        reason = 'Varış süresi en hızlı alternatif';
      } else {
        reason = 'Alternatif KDS güzergah seçeneği';
      }

      built.add(
        RouteCandidateModel(
          id: item.id,
          title: item.title,
          routeResult: item.res,
          estimatedFuelLiters: item.fuel,
          estimatedFuelCostTl: _round1(item.fuel * dieselTlPerLiter),
          kdsScore: score,
          isRecommended: isRec,
          colorValue: item.color,
          casingColorValue: item.casing,
          decisionReason: reason,
          sharesSameCorridor: allConverged || sameAsFastest,
        ),
      );
    }

    return built;
  }

  /// Google Routes API (TRAFFIC_AWARE) uzerinden canli trafik suresi ve gecikmesini ceker.
  /// Anahtar yoksa veya servis etkin degilse saat dilimi + aktif engel bazli canli tahmin uretir.
  Future<({
    double liveDurationMin,
    double staticDurationMin,
    double trafficDelayMin,
    String source,
  })> fetchLiveTrafficStats({
    required GeoPointModel origin,
    required List<StudentModel> orderedStops,
    required GeoPointModel destination,
    required double baselineDurationMin,
    List<BlockedPointModel> blockedPoints = const [],
  }) async {
    try {
      final apiKey = await NativeMapsConfig.getGoogleMapsKey();
      if (apiKey != null && apiKey.isNotEmpty) {
        final intermediates = orderedStops.take(20).map((s) {
          return {
            'location': {
              'latLng': {'latitude': s.lat, 'longitude': s.lng},
            },
          };
        }).toList();

        final res = await _client
            .post(
              Uri.parse(
                'https://routes.googleapis.com/directions/v2:computeRoutes',
              ),
              headers: {
                'Content-Type': 'application/json',
                'X-Goog-Api-Key': apiKey,
                'X-Goog-FieldMask':
                    'routes.duration,routes.staticDuration,routes.distanceMeters',
              },
              body: jsonEncode({
                'origin': {
                  'location': {
                    'latLng': {'latitude': origin.lat, 'longitude': origin.lng},
                  },
                },
                'destination': {
                  'location': {
                    'latLng': {
                      'latitude': destination.lat,
                      'longitude': destination.lng,
                    },
                  },
                },
                if (intermediates.isNotEmpty) 'intermediates': intermediates,
                'travelMode': 'DRIVE',
                'routingPreference': 'TRAFFIC_AWARE',
              }),
            )
            .timeout(const Duration(seconds: 4));

        if (res.statusCode == 200) {
          final body = jsonDecode(res.body) as Map<String, dynamic>;
          final routes = body['routes'] as List<dynamic>?;
          if (routes != null && routes.isNotEmpty) {
            final r0 = routes.first as Map<String, dynamic>;
            final durStr = (r0['duration'] as String? ?? '0s').replaceAll('s', '');
            final staticStr =
                (r0['staticDuration'] as String? ?? durStr).replaceAll('s', '');
            final liveSec = double.tryParse(durStr) ?? 0.0;
            final staticSec = double.tryParse(staticStr) ?? liveSec;
            if (liveSec > 0) {
              final dwellMin = orderedStops.length * _boardingDwellMin;
              final liveMin = _round1(liveSec / 60.0 + dwellMin);
              final staticMin = _round1(staticSec / 60.0 + dwellMin);
              final delayMin =
                  _round1(math.max(0.0, (liveSec - staticSec) / 60.0));
              return (
                liveDurationMin: liveMin,
                staticDurationMin: staticMin,
                trafficDelayMin: delayMin,
                source: 'google_traffic',
              );
            }
          }
        }
      }
    } catch (_) {}

    // Yedek canli trafik katsayisi (zirve saatler + aktif yogun trafik bildirimleri)
    final now = DateTime.now();
    final hour = now.hour + now.minute / 60.0;
    final isMorningPeak = hour >= 7.2 && hour <= 9.0;
    final isEveningPeak = hour >= 16.0 && hour <= 18.8;
    final timeFactor = isMorningPeak ? 0.16 : (isEveningPeak ? 0.14 : 0.05);
    final obstacleDelay = blockedPoints
        .fold<double>(0.0, (acc, b) => acc + (b.isHeavyTraffic ? 2.6 : 1.4));
    final delay = _round1(baselineDurationMin * timeFactor + obstacleDelay);
    return (
      liveDurationMin: _round1(baselineDurationMin + delay),
      staticDurationMin: _round1(baselineDurationMin),
      trafficDelayMin: delay,
      source: 'traffic_estimate',
    );
  }

  Future<WhatIfResponse> runWhatIfScenario({
    required GeoPointModel busLocation,
    required SchoolModel school,
    required List<StudentModel> allStudents,
    required List<int> attendingStudentIds,
    required double durationWeight,
    required double distanceWeight,
    required double occupancyWeight,
    required bool mainRoadBlocked,
    String optimizationGoal = 'custom',
    String roadCondition = 'normal',
    BlockedPointModel? blockedPointOverride,
    OptimizeRouteResult? currentBaselineRoute,
  }) async {
    final weightTotal = durationWeight + distanceWeight + occupancyWeight;
    final normOccupancy =
        weightTotal > 0 ? occupancyWeight / weightTotal : 0.33;
    final normDuration = weightTotal > 0 ? durationWeight / weightTotal : 0.34;
    final normDistance = weightTotal > 0 ? distanceWeight / weightTotal : 0.33;

    final effectiveCondition = mainRoadBlocked
        ? 'road_closed'
        : (roadCondition == 'normal' ? 'normal' : roadCondition);

    final blockedPoints = effectiveCondition == 'road_closed'
        ? [
            blockedPointOverride ??
                const BlockedPointModel(
                  lat: 37.0680,
                  lng: 37.3520,
                  reason: 'Ana cadde kapalı',
                ),
          ]
        : (effectiveCondition == 'heavy_traffic'
            ? [
                const BlockedPointModel(
                  lat: 37.0715,
                  lng: 37.3510,
                  reason: 'Yoğun sabah trafiği',
                  type: 'heavy_traffic',
                ),
              ]
            : const <BlockedPointModel>[]);

    final attendingSet = attendingStudentIds.toSet();
    final activeStudents =
        allStudents.where((s) => attendingSet.contains(s.id)).toList();

    // Mevcut temel rota metrikleri
    double baseDist;
    double baseDur;
    if (currentBaselineRoute != null &&
        currentBaselineRoute.totalDistanceKm > 0) {
      baseDist = currentBaselineRoute.totalDistanceKm;
      baseDur = currentBaselineRoute.totalDurationMin;
    } else {
      final baseOrdered = await _orderOptimalWithOsrmMatrix(
        busLocation,
        activeStudents,
        school: school,
        optimizationGoal: 'time',
      );
      baseDist = _round1(
        math.max(_estimateRouteDistanceKm(busLocation, baseOrdered, school), 4.0),
      );
      baseDur =
          _round1((baseDist / 29.0) * 60.0 + activeStudents.length * 0.7);
    }
    final baseCongestionFuel = math.max(0.0, baseDur - (baseDist / 34.0) * 60.0) * 0.022;
    final baseFuel = _round2(baseDist * _fuelLitersPerKm + baseCongestionFuel);

    // Secilen optimizasyon hedefi (Mesafe / Yakit / Sure / Ozel) ile gercek durak siralamasi
    final scenOrdered = await _orderOptimalWithOsrmMatrix(
      busLocation,
      activeStudents,
      school: school,
      blockedPoints: blockedPoints,
      optimizationGoal: optimizationGoal,
      durationWeight: normDuration,
      distanceWeight: normDistance,
      trafficAvoidWeight: normOccupancy,
    );

    final scenWaypoints = _buildWaypointsWithDetours(
      busLocation: busLocation,
      orderedStudents: scenOrdered,
      school: school,
      blockedPoints: blockedPoints,
    );
    final osrmScen = useLiveBackend ? await _fetchOsrmRoute(scenWaypoints) : null;

    double scenDist;
    double scenDur;
    if (osrmScen != null && osrmScen.distanceKm > 0) {
      scenDist = _round1(osrmScen.distanceKm);
      // Mevcut rota backend uzerinden durak beklemesiz surus suresi donduyse ayni olcekte kiyasla
      final baseLikelyIncludesDwell =
          baseDur > ((baseDist / 34.0) * 60.0 + activeStudents.length * 0.45);
      final dwell =
          baseLikelyIncludesDwell ? activeStudents.length * _boardingDwellMin : 0.0;
      final condDelay = effectiveCondition == 'heavy_traffic'
          ? (4.2 * (1.0 - normOccupancy * 0.45))
          : (effectiveCondition == 'road_closed' ? 1.8 : 0.0);
      scenDur = _round1(osrmScen.durationMin + dwell + condDelay);
    } else {
      final rawEstDist =
          _estimateRouteDistanceKm(busLocation, scenOrdered, school);
      final blockExtraKm = effectiveCondition == 'road_closed'
          ? 1.55
          : (effectiveCondition == 'heavy_traffic' ? 0.45 : 0.0);
      final blockExtraMin = effectiveCondition == 'road_closed'
          ? 3.6
          : (effectiveCondition == 'heavy_traffic' ? 4.4 : 0.0);

      double goalDistMult = 1.0;
      double goalDurMult = 1.0;
      if (optimizationGoal == 'distance') {
        goalDistMult = 0.92;
        goalDurMult = 1.04;
      } else if (optimizationGoal == 'fuel') {
        goalDistMult = 0.94;
        goalDurMult = 0.99;
      } else if (optimizationGoal == 'time') {
        goalDistMult = 1.03;
        goalDurMult = 0.91;
      } else {
        goalDistMult =
            1.0 + (normDuration - normDistance) * 0.12 + normOccupancy * 0.05;
        goalDurMult =
            1.0 - (normDuration * 0.14) + (normDistance * 0.06) + normOccupancy * 0.04;
      }

      final anchorDist = currentBaselineRoute != null ? baseDist : rawEstDist;
      scenDist = _round1(math.max(anchorDist * goalDistMult + blockExtraKm, 3.0));
      scenDur = _round1(math.max(baseDur * goalDurMult + blockExtraMin, 5.0));
    }

    // Yakit hesabi: km bazli tuketim + dur-kalk trafik tuketimi
    final fuelEfficiencyBonus = optimizationGoal == 'fuel' ? 0.93 : 1.0;
    final scenCongestionFuel =
        math.max(0.0, scenDur - (scenDist / 34.0) * 60.0) * 0.022;
    final scenFuel = _round2(
      (scenDist * _fuelLitersPerKm + scenCongestionFuel) * fuelEfficiencyBonus,
    );

    final distDiff = _round1(scenDist - baseDist);
    final durDiff = _round1(scenDur - baseDur);
    final fuelDiff = _round2(scenFuel - baseFuel);

    final String recommendation;
    if (optimizationGoal == 'distance') {
      recommendation =
          'En kısa mesafe hedefiyle duraklar yeniden sıralandı '
          '(${scenDist.toStringAsFixed(1)} km, fark ${distDiff >= 0 ? "+" : ""}${distDiff.toStringAsFixed(1)} km).';
    } else if (optimizationGoal == 'fuel') {
      recommendation =
          'Yakıt tasarrufu hedefiyle dur-kalk trafiği azaltılmış ekonomik sıra seçildi '
          '(${scenFuel.toStringAsFixed(2)} L, fark ${fuelDiff >= 0 ? "+" : ""}${fuelDiff.toStringAsFixed(2)} L).';
    } else if (optimizationGoal == 'time') {
      recommendation =
          'Canlı trafik ve cadde hızlarına göre en hızlı varış sırası hesaplandı '
          '(${scenDur.toStringAsFixed(1)} dk, fark ${durDiff >= 0 ? "+" : ""}${durDiff.toStringAsFixed(1)} dk).';
    } else if (effectiveCondition == 'road_closed') {
      recommendation =
          'Kapalı cadde etrafından en düşük gecikmeli alternatif sokak rotası oluşturuldu '
          '(${durDiff >= 0 ? "+" : ""}${durDiff.toStringAsFixed(1)} dk).';
    } else {
      recommendation =
          'Seçilen ağırlıklara göre optimum güzergah hesaplandı '
          '(${scenDist.toStringAsFixed(1)} km • ${scenDur.toStringAsFixed(1)} dk • ${scenFuel.toStringAsFixed(2)} L).';
    }

    return WhatIfResponse(
      baseline: ScenarioMetrics(
        distanceKm: baseDist,
        durationMin: baseDur,
        estimatedFuelLiters: baseFuel,
      ),
      scenario: ScenarioMetrics(
        distanceKm: scenDist,
        durationMin: scenDur,
        estimatedFuelLiters: scenFuel,
      ),
      delta: ScenarioDelta(
        distanceDiffKm: distDiff,
        durationDiffMin: durDiff,
        fuelDiffLiters: fuelDiff,
      ),
      recommendation: recommendation,
    );
  }

  Future<NotificationItemModel?> postNotification({
    required String target,
    required String category,
    required String message,
    int? studentId,
    int serviceId = 1,
  }) async {
    if (!useLiveBackend) return null;
    const apiAllowedCategories = {
      'acil_durum',
      'rota_degisimi',
      'durak_atlama',
      'sefer_bildirimi',
    };
    final apiCategory =
        apiAllowedCategories.contains(category) ? category : 'rota_degisimi';
    try {
      final res = await _client
          .post(
            Uri.parse('$baseUrl/api/notifications'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'target': target,
              'category': apiCategory,
              'message': message,
              'student_id': studentId,
              'service_id': serviceId,
            }),
          )
          .timeout(_timeout);
      if (res.statusCode == 200) {
        final parsed = NotificationItemModel.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>,
        );
        return NotificationItemModel(
          id: parsed.id,
          timestamp: parsed.timestamp,
          target: parsed.target,
          category: category,
          message: parsed.message,
        );
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  /// Backend'deki TOPSIS algoritmasının (kds_engine.py) Dart karşılığı.
  List<HospitalRankingItem> computeLocalTopsis({
    required GeoPointModel busLocation,
    required List<HospitalModel> hospitals,
    required EmergencyType emergencyType,
    required EmergencyWeights weights,
  }) {
    if (hospitals.isEmpty) return const [];

    final routeData = hospitals.map((h) {
      final airKm = _haversineKm(busLocation.lat, busLocation.lng, h.lat, h.lng);
      final roadKm = _round1(math.max(airKm * 1.28, 0.9));
      final etaMin = _round1(math.max((roadKm / 30.0) * 60.0 + 1.2, 2.5));
      final caseMatch = _caseMatchScore(h, emergencyType);
      return (
        hospital: h,
        distanceKm: roadKm,
        etaMin: etaMin,
        caseMatch: caseMatch,
      );
    }).toList();

    final n = routeData.length;
    final matrix = List.generate(n, (i) {
      final row = routeData[i];
      return <double>[
        row.etaMin,
        math.max(row.hospital.occupancyPercent, 1.0),
        row.hospital.pediatricErScore,
        row.caseMatch,
      ];
    });

    final norms = List<double>.filled(4, 0.0);
    for (var j = 0; j < 4; j++) {
      var sumSq = 0.0;
      for (var i = 0; i < n; i++) {
        sumSq += matrix[i][j] * matrix[i][j];
      }
      norms[j] = sumSq > 0 ? math.sqrt(sumSq) : 1.0;
    }

    final rawW = [
      weights.duration,
      weights.occupancy,
      weights.pediatricEr,
      weights.caseMatch,
    ];
    final wSum = rawW.fold<double>(0.0, (a, b) => a + b);
    final w = wSum > 0
        ? rawW.map((v) => v / wSum).toList()
        : [0.40, 0.25, 0.20, 0.15];

    final weighted = List.generate(
      n,
      (i) => List.generate(4, (j) => (matrix[i][j] / norms[j]) * w[j]),
    );

    const isBenefit = [false, false, true, true];
    final idealBest = List<double>.generate(4, (j) {
      var best = weighted[0][j];
      for (var i = 1; i < n; i++) {
        best = isBenefit[j]
            ? math.max(best, weighted[i][j])
            : math.min(best, weighted[i][j]);
      }
      return best;
    });
    final idealWorst = List<double>.generate(4, (j) {
      var worst = weighted[0][j];
      for (var i = 1; i < n; i++) {
        worst = isBenefit[j]
            ? math.min(worst, weighted[i][j])
            : math.max(worst, weighted[i][j]);
      }
      return worst;
    });

    final scores = List<double>.generate(n, (i) {
      var dBestSq = 0.0;
      var dWorstSq = 0.0;
      for (var j = 0; j < 4; j++) {
        dBestSq += math.pow(weighted[i][j] - idealBest[j], 2).toDouble();
        dWorstSq += math.pow(weighted[i][j] - idealWorst[j], 2).toDouble();
      }
      final dBest = math.sqrt(dBestSq);
      final dWorst = math.sqrt(dWorstSq);
      final denom = dBest + dWorst;
      return denom == 0 ? 0.5 : dWorst / denom;
    });

    final minEta =
        routeData.map((r) => r.etaMin).reduce((a, b) => math.min(a, b));
    final indices = List<int>.generate(n, (i) => i)
      ..sort((a, b) => scores[b].compareTo(scores[a]));

    return List.generate(indices.length, (rankPos) {
      final idx = indices[rankPos];
      final item = routeData[idx];
      final score = (scores[idx] * 1000).round() / 1000.0;
      final midLat = (busLocation.lat + item.hospital.lat) / 2.0;
      final midLng = (busLocation.lng + item.hospital.lng) / 2.0;

      return HospitalRankingItem(
        hospitalId: item.hospital.id,
        name: item.hospital.name,
        topsisScore: score,
        distanceKm: item.distanceKm,
        etaMin: item.etaMin,
        occupancyPercent: item.hospital.occupancyPercent,
        pediatricErScore: item.hospital.pediatricErScore,
        reason: _buildReasonText(
          itemEta: item.etaMin,
          minEta: minEta,
          occupancy: item.hospital.occupancyPercent,
          pediatricEr: item.hospital.pediatricErScore,
          isTop: rankPos == 0,
        ),
        polyline: [
          [busLocation.lat, busLocation.lng],
          [midLat, midLng],
          [item.hospital.lat, item.hospital.lng],
        ],
      );
    });
  }

  double _caseMatchScore(HospitalModel h, EmergencyType type) {
    switch (type) {
      case EmergencyType.bayilma:
        return (h.pediatricErScore + h.allergyScore) / 2.0;
      case EmergencyType.travma:
        return h.traumaScore;
      case EmergencyType.alerji:
        return h.allergyScore;
      case EmergencyType.yuksekAtes:
        return h.feverScore;
    }
  }

  String _buildReasonText({
    required double itemEta,
    required double minEta,
    required double occupancy,
    required double pediatricEr,
    required bool isTop,
  }) {
    if (isTop) {
      if (itemEta <= minEta + 1.5 && occupancy <= 55) {
        return 'Varış süresi kısa ve acil yoğunluğu düşük olduğu için birinci sırada önerildi.';
      }
      if (itemEta > minEta + 1.5) {
        final diff = _round1(itemEta - minEta);
        return 'En yakın hastaneden $diff dakika daha uzak ancak yoğunluğu daha düşük ve çocuk acil puanı yüksek.';
      }
      return 'Varış süresi, çocuk acil uygunluğu ve yoğunluk dengesi en yüksek seçenek.';
    }
    if (occupancy >= 75) {
      return 'Acil servis yoğunluğu yüksek (%${occupancy.toInt()}) olduğu için alternatif sırada tutuldu.';
    }
    if (pediatricEr >= 9) {
      return 'Çocuk acil donanımı güçlü ancak toplam varış süresi ve yoğunluk puanı geride kaldı.';
    }
    return 'Alternatif hastane olarak değerlendirildi.';
  }

  /// Engelli veya yoğun yol segmentlerinin etrafından dolaşan alternatif
  /// güzergah ara noktaları üretir (eski kesikli gri rota ile görsel ayrım için).
  List<List<double>> applyObstacleDetours(
    List<List<double>> basePolyline,
    List<BlockedPointModel> blockedPoints,
  ) {
    if (basePolyline.length < 2 || blockedPoints.isEmpty) {
      return basePolyline;
    }

    final result = <List<double>>[basePolyline.first];
    var detourInserted = false;

    for (var i = 0; i < basePolyline.length - 1; i++) {
      final p1 = basePolyline[i];
      final p2 = basePolyline[i + 1];
      final midLat = (p1[0] + p2[0]) / 2.0;
      final midLng = (p1[1] + p2[1]) / 2.0;

      BlockedPointModel? nearby;
      var bestDist = double.infinity;
      for (final blk in blockedPoints) {
        final d = _haversineKm(midLat, midLng, blk.lat, blk.lng);
        if (d < 1.15 && d < bestDist) {
          bestDist = d;
          nearby = blk;
        }
      }

      if (nearby != null) {
        final dLat = p2[0] - p1[0];
        final dLng = p2[1] - p1[1];
        final len = math.sqrt(dLat * dLat + dLng * dLng);
        // Segment yönüne dik yan yol sapması (~450-650m)
        final perpLat = len > 1e-6 ? -dLng / len : 1.0;
        final perpLng = len > 1e-6 ? dLat / len : 0.0;

        // Engelin aksi yönüne sap
        final toBlkLat = nearby.lat - midLat;
        final toBlkLng = nearby.lng - midLng;
        final dot = toBlkLat * perpLat + toBlkLng * perpLng;
        final sign = dot >= 0 ? -1.0 : 1.0;
        final offset = nearby.isHeavyTraffic ? 0.0042 : 0.0062;

        result.add([
          midLat + sign * perpLat * offset,
          midLng + sign * perpLng * offset,
        ]);
        detourInserted = true;
      }

      result.add(p2);
    }

    // Engel uzak bir noktaya konulduysa en yakın segmente küçük bir alternatif yay ekle
    if (!detourInserted && basePolyline.length >= 3) {
      final blk = blockedPoints.last;
      var closestSeg = 0;
      var closestDist = double.infinity;
      for (var i = 0; i < basePolyline.length - 1; i++) {
        final midLat = (basePolyline[i][0] + basePolyline[i + 1][0]) / 2.0;
        final midLng = (basePolyline[i][1] + basePolyline[i + 1][1]) / 2.0;
        final d = _haversineKm(midLat, midLng, blk.lat, blk.lng);
        if (d < closestDist) {
          closestDist = d;
          closestSeg = i;
        }
      }
      final p1 = basePolyline[closestSeg];
      final p2 = basePolyline[closestSeg + 1];
      final midLat = (p1[0] + p2[0]) / 2.0;
      final midLng = (p1[1] + p2[1]) / 2.0;
      final dLat = p2[0] - p1[0];
      final dLng = p2[1] - p1[1];
      final len = math.sqrt(dLat * dLat + dLng * dLng);
      final perpLat = len > 1e-6 ? -dLng / len : 1.0;
      final perpLng = len > 1e-6 ? dLat / len : 0.0;
      final toBlkLat = blk.lat - midLat;
      final toBlkLng = blk.lng - midLng;
      final sign = (toBlkLat * perpLat + toBlkLng * perpLng) >= 0 ? -1.0 : 1.0;
      result.insert(closestSeg + 1, [
        midLat + sign * perpLat * 0.0052,
        midLng + sign * perpLng * 0.0052,
      ]);
    }

    return result;
  }

  /// Senaryo (Ne Olurdu) önizlemesi için gerçek sokaklardan geçen alternatif rota üretir.
  Future<List<List<double>>> fetchScenarioAlternativePolyline({
    required GeoPointModel busLocation,
    required SchoolModel school,
    required List<StudentModel> orderedStudents,
    required bool mainRoadBlocked,
    required List<List<double>> fallbackBaselinePolyline,
  }) async {
    final scenarioBlocks = mainRoadBlocked
        ? const [
            BlockedPointModel(
              lat: 37.0680,
              lng: 37.3520,
              reason: 'Ana cadde kapalı',
            ),
          ]
        : const [
            BlockedPointModel(
              lat: 37.0715,
              lng: 37.3510,
              reason: 'Yoğun sabah trafiği',
              type: 'heavy_traffic',
            ),
          ];

    final waypoints = _buildWaypointsWithDetours(
      busLocation: busLocation,
      orderedStudents: orderedStudents,
      school: school,
      blockedPoints: scenarioBlocks,
    );
    final osrm = await _fetchOsrmRoute(waypoints);
    if (osrm != null && osrm.polyline.length >= 2) {
      return osrm.polyline;
    }

    return buildScenarioAlternativePolyline(
      baselinePolyline: fallbackBaselinePolyline,
      mainRoadBlocked: mainRoadBlocked,
    );
  }

  /// Uygulama ici adim adim sokak donus yonergelerini (Turn-by-Turn) OSRM steps=true uzerinden ceker.
  Future<List<NavigationStepModel>> fetchInAppNavigationSteps({
    required GeoPointModel origin,
    required List<GeoPointModel> destinations,
    String targetLabel = 'Hedef',
  }) async {
    if (destinations.isEmpty) return const [];
    final allPts = <GeoPointModel>[origin, ...destinations.take(8)];
    final coordStr = allPts
        .map((p) => '${p.lng.toStringAsFixed(6)},${p.lat.toStringAsFixed(6)}')
        .join(';');

    if (useLiveBackend) {
      try {
        final uri = Uri.parse(
          '$_osrmBaseUrl/$coordStr?overview=false&steps=true',
        );
        final res = await _client.get(uri).timeout(const Duration(seconds: 4));
        if (res.statusCode == 200) {
          final payload = jsonDecode(res.body) as Map<String, dynamic>;
          final routes = payload['routes'] as List<dynamic>?;
          if (payload['code'] == 'Ok' && routes != null && routes.isNotEmpty) {
            final route0 = routes.first as Map<String, dynamic>;
            final legs = route0['legs'] as List<dynamic>? ?? const [];
            final parsedSteps = <NavigationStepModel>[];

            for (final rawLeg in legs) {
              final steps =
                  (rawLeg as Map<String, dynamic>)['steps'] as List<dynamic>? ??
                      const [];
              for (final rawStep in steps) {
                final stepMap = rawStep as Map<String, dynamic>;
                final dist = (stepMap['distance'] as num?)?.toDouble() ?? 0.0;
                final rawName = (stepMap['name'] as String? ?? '').trim();
                final maneuver =
                    stepMap['maneuver'] as Map<String, dynamic>? ?? const {};
                final mType = (maneuver['type'] as String? ?? 'continue').trim();
                final modifier =
                    (maneuver['modifier'] as String? ?? 'straight').trim();
                final loc = maneuver['location'] as List<dynamic>?;
                if (loc == null || loc.length < 2) continue;
                if (dist < 12 && mType != 'arrive') continue;

                final mapped = _translateOsrmManeuver(
                  mType: mType,
                  modifier: modifier,
                  streetName: rawName,
                  fallbackTarget: targetLabel,
                );
                parsedSteps.add(
                  NavigationStepModel(
                    instruction: mapped.instruction,
                    streetName: mapped.street,
                    maneuverKey: mapped.key,
                    distanceMeters: dist,
                    lat: (loc[1] as num).toDouble(),
                    lng: (loc[0] as num).toDouble(),
                  ),
                );
              }
            }
            if (parsedSteps.isNotEmpty) return parsedSteps;
          }
        }
      } catch (_) {}
    }

    // Yedek cevrimdisi adim uretici
    final dest = destinations.first;
    final meters = _haversineKm(origin.lat, origin.lng, dest.lat, dest.lng) * 1250;
    return [
      NavigationStepModel(
        instruction: '$targetLabel yönünde ilerleyin',
        streetName: targetLabel,
        maneuverKey: 'straight',
        distanceMeters: math.max(50, meters),
        lat: dest.lat,
        lng: dest.lng,
      ),
      NavigationStepModel(
        instruction: '$targetLabel noktasına varış',
        streetName: targetLabel,
        maneuverKey: 'arrive',
        distanceMeters: 0,
        lat: dest.lat,
        lng: dest.lng,
      ),
    ];
  }

  ({String instruction, String street, String key}) _translateOsrmManeuver({
    required String mType,
    required String modifier,
    required String streetName,
    required String fallbackTarget,
  }) {
    final street = streetName.isNotEmpty ? streetName : fallbackTarget;
    if (mType == 'arrive') {
      return (
        instruction: '$fallbackTarget noktasına varış',
        street: street,
        key: 'arrive',
      );
    }
    if (mType == 'roundabout' || mType == 'rotary') {
      return (
        instruction: 'Kavşaktan $street yönüne çıkın',
        street: street,
        key: 'roundabout',
      );
    }
    switch (modifier) {
      case 'left':
        return (
          instruction: '$street yönüne sola dönün',
          street: street,
          key: 'left',
        );
      case 'slight left':
        return (
          instruction: 'Hafif sola yönelin • $street',
          street: street,
          key: 'slight_left',
        );
      case 'sharp left':
        return (
          instruction: 'Keskin sola dönün • $street',
          street: street,
          key: 'sharp_left',
        );
      case 'right':
        return (
          instruction: '$street yönüne sağa dönün',
          street: street,
          key: 'right',
        );
      case 'slight right':
        return (
          instruction: 'Hafif sağa yönelin • $street',
          street: street,
          key: 'slight_right',
        );
      case 'sharp right':
        return (
          instruction: 'Keskin sağa dönün • $street',
          street: street,
          key: 'sharp_right',
        );
      case 'uturn':
        return (
          instruction: 'U dönüşü yapın • $street',
          street: street,
          key: 'uturn',
        );
      default:
        return (
          instruction: '$street boyunca düz ilerleyin',
          street: street,
          key: 'straight',
        );
    }
  }

  /// OSRM yol ağından gerçek sokak/cadde geometrisi ve varsa gerçek alternatif
  /// koridorları (alternatives=true) yapay sapma üretmeden çeker.
  Future<List<_OsrmRouteData>> _fetchOsrmRouteAlternatives(
    List<_RouteWaypoint> waypoints,
  ) async {
    if (waypoints.length < 2) return const [];
    final coordStr = waypoints
        .map((w) => '${w.lng.toStringAsFixed(6)},${w.lat.toStringAsFixed(6)}')
        .join(';');
    final uri = Uri.parse(
      '$_osrmBaseUrl/$coordStr?overview=full&geometries=geojson&alternatives=true&steps=false',
    );
    try {
      final res = await _client.get(uri).timeout(_timeout);
      if (res.statusCode != 200) return const [];
      final payload = jsonDecode(res.body) as Map<String, dynamic>;
      if (payload['code'] != 'Ok') return const [];
      final routes = payload['routes'] as List<dynamic>?;
      if (routes == null || routes.isEmpty) return const [];

      final parsed = <_OsrmRouteData>[];
      for (final rawRoute in routes) {
        final route = rawRoute as Map<String, dynamic>;
        final distanceKm = ((route['distance'] as num).toDouble()) / 1000.0;
        final durationMin = ((route['duration'] as num).toDouble()) / 60.0;
        final geometry = route['geometry'] as Map<String, dynamic>;
        final rawCoords = geometry['coordinates'] as List<dynamic>;

        final polyline = rawCoords
            .map(
              (pt) => <double>[
                ((pt as List<dynamic>)[1] as num).toDouble(),
                (pt[0] as num).toDouble(),
              ],
            )
            .toList();

        final legs = (route['legs'] as List<dynamic>? ?? const []);
        final legDistancesKm = legs
            .map(
              (l) =>
                  (((l as Map<String, dynamic>)['distance'] as num).toDouble()) /
                  1000.0,
            )
            .toList();
        final legDurationsMin = legs
            .map(
              (l) =>
                  (((l as Map<String, dynamic>)['duration'] as num).toDouble()) /
                  60.0,
            )
            .toList();

        parsed.add(
          _OsrmRouteData(
            distanceKm: distanceKm,
            durationMin: durationMin,
            polyline: polyline,
            legDistancesKm: legDistancesKm,
            legDurationsMin: legDurationsMin,
          ),
        );
      }
      return parsed;
    } catch (_) {
      return const [];
    }
  }

  _OsrmRouteData? _selectOsrmAlternativeForGoal(
    List<_OsrmRouteData> alternatives,
    String optimizationGoal,
  ) {
    if (alternatives.isEmpty) return null;
    if (alternatives.length == 1) return alternatives.first;

    final sorted = List<_OsrmRouteData>.from(alternatives);
    if (optimizationGoal == 'distance') {
      sorted.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
      return sorted.first;
    }
    if (optimizationGoal == 'fuel') {
      double fuelOf(_OsrmRouteData r) {
        final freeMin = (r.distanceKm / 36.0) * 60.0;
        final cong = math.max(0.0, r.durationMin - freeMin);
        return r.distanceKm * _fuelLitersPerKm + cong * 0.032;
      }

      sorted.sort((a, b) => fuelOf(a).compareTo(fuelOf(b)));
      return sorted.first;
    }
    sorted.sort((a, b) => a.durationMin.compareTo(b.durationMin));
    return sorted.first;
  }

  Future<_OsrmRouteData?> _fetchOsrmRoute(
    List<_RouteWaypoint> waypoints,
  ) async {
    final list = await _fetchOsrmRouteAlternatives(waypoints);
    return list.isEmpty ? null : list.first;
  }

  /// Durak listesini ve varsa engel sapma ara noktalarını OSRM için sıraya dizer.
  List<_RouteWaypoint> _buildWaypointsWithDetours({
    required GeoPointModel busLocation,
    required List<StudentModel> orderedStudents,
    required SchoolModel school,
    required List<BlockedPointModel> blockedPoints,
  }) {
    final base = <_RouteWaypoint>[
      _RouteWaypoint(lat: busLocation.lat, lng: busLocation.lng),
      ...orderedStudents
          .map((s) => _RouteWaypoint(lat: s.lat, lng: s.lng, studentId: s.id)),
      _RouteWaypoint(lat: school.lat, lng: school.lng),
    ];

    if (blockedPoints.isEmpty || base.length < 2) return base;

    final result = <_RouteWaypoint>[base.first];
    var detourInserted = false;

    for (var i = 0; i < base.length - 1; i++) {
      final p1 = base[i];
      final p2 = base[i + 1];
      final midLat = (p1.lat + p2.lat) / 2.0;
      final midLng = (p1.lng + p2.lng) / 2.0;

      BlockedPointModel? nearby;
      var bestDist = double.infinity;
      for (final blk in blockedPoints) {
        final d = _haversineKm(midLat, midLng, blk.lat, blk.lng);
        if (d < 1.15 && d < bestDist) {
          bestDist = d;
          nearby = blk;
        }
      }

      if (nearby != null) {
        final dLat = p2.lat - p1.lat;
        final dLng = p2.lng - p1.lng;
        final len = math.sqrt(dLat * dLat + dLng * dLng);
        final perpLat = len > 1e-6 ? -dLng / len : 1.0;
        final perpLng = len > 1e-6 ? dLat / len : 0.0;
        final toBlkLat = nearby.lat - midLat;
        final toBlkLng = nearby.lng - midLng;
        final sign = (toBlkLat * perpLat + toBlkLng * perpLng) >= 0 ? -1.0 : 1.0;
        final offset = nearby.isHeavyTraffic ? 0.0045 : 0.0065;

        result.add(
          _RouteWaypoint(
            lat: midLat + sign * perpLat * offset,
            lng: midLng + sign * perpLng * offset,
          ),
        );
        detourInserted = true;
      }

      result.add(p2);
    }

    if (!detourInserted && base.length >= 3) {
      final blk = blockedPoints.last;
      var closestSeg = 0;
      var closestDist = double.infinity;
      for (var i = 0; i < base.length - 1; i++) {
        final midLat = (base[i].lat + base[i + 1].lat) / 2.0;
        final midLng = (base[i].lng + base[i + 1].lng) / 2.0;
        final d = _haversineKm(midLat, midLng, blk.lat, blk.lng);
        if (d < closestDist) {
          closestDist = d;
          closestSeg = i;
        }
      }
      final p1 = base[closestSeg];
      final p2 = base[closestSeg + 1];
      final midLat = (p1.lat + p2.lat) / 2.0;
      final midLng = (p1.lng + p2.lng) / 2.0;
      final dLat = p2.lat - p1.lat;
      final dLng = p2.lng - p1.lng;
      final len = math.sqrt(dLat * dLat + dLng * dLng);
      final perpLat = len > 1e-6 ? -dLng / len : 1.0;
      final perpLng = len > 1e-6 ? dLat / len : 0.0;
      final sign =
          ((blk.lat - midLat) * perpLat + (blk.lng - midLng) * perpLng) >= 0
              ? -1.0
              : 1.0;
      result.insert(
        closestSeg + 1,
        _RouteWaypoint(
          lat: midLat + sign * perpLat * 0.0055,
          lng: midLng + sign * perpLng * 0.0055,
        ),
      );
    }

    return result;
  }

  /// Senaryo (Ne Olurdu) önizlemesi için haritada kıyaslanacak alternatif rota.
  List<List<double>> buildScenarioAlternativePolyline({
    required List<List<double>> baselinePolyline,
    required bool mainRoadBlocked,
  }) {
    if (baselinePolyline.length < 2) return baselinePolyline;
    if (mainRoadBlocked) {
      return applyObstacleDetours(
        baselinePolyline,
        const [
          BlockedPointModel(
            lat: 37.0680,
            lng: 37.3520,
            reason: 'Ana cadde kapalı',
          ),
        ],
      );
    }
    // Yoğun sabah trafiğinde kuzey çevre koridoruna hafif kaydırma
    return List<List<double>>.generate(baselinePolyline.length, (i) {
      if (i == 0 || i == baselinePolyline.length - 1) {
        return baselinePolyline[i];
      }
      final factor = math.sin((i / (baselinePolyline.length - 1)) * math.pi);
      return [
        baselinePolyline[i][0] + 0.0045 * factor,
        baselinePolyline[i][1] + 0.0018 * factor,
      ];
    });
  }

  Future<({List<List<double>> durations, List<List<double>> distances})?>
      _fetchOsrmMatrices(List<GeoPointModel> points) async {
    if (points.length < 2) return null;
    final coordStr = points
        .map((p) => '${p.lng.toStringAsFixed(5)},${p.lat.toStringAsFixed(5)}')
        .join(';');
    final cachedDur = _matrixCache[coordStr];
    final cachedDist = _distanceMatrixCache[coordStr];
    if (cachedDur != null && cachedDist != null) {
      return (durations: cachedDur, distances: cachedDist);
    }

    try {
      final uri = Uri.parse(
        '$_osrmTableUrl/$coordStr?annotations=duration,distance',
      );
      final res = await _client.get(uri).timeout(_timeout);
      if (res.statusCode != 200) return null;
      final payload = jsonDecode(res.body) as Map<String, dynamic>;
      if (payload['code'] != 'Ok') return null;
      final rawDur = payload['durations'] as List<dynamic>?;
      final rawDist = payload['distances'] as List<dynamic>?;
      if (rawDur == null || rawDur.length != points.length) return null;

      final durMatrix = <List<double>>[];
      final distMatrix = <List<double>>[];
      for (var i = 0; i < rawDur.length; i++) {
        final dRow = rawDur[i] as List<dynamic>;
        final mRow = (rawDist != null && i < rawDist.length)
            ? rawDist[i] as List<dynamic>
            : null;
        final parsedDur = <double>[];
        final parsedDist = <double>[];
        for (var j = 0; j < dRow.length; j++) {
          final fallbackKm = _haversineKm(
                points[i].lat,
                points[i].lng,
                points[j].lat,
                points[j].lng,
              ) *
              1.28;
          final vDur = dRow[j];
          final vDist = (mRow != null && j < mRow.length) ? mRow[j] : null;
          parsedDur.add(
            vDur == null
                ? (fallbackKm / 30.0) * 60.0
                : (vDur as num).toDouble() / 60.0,
          );
          parsedDist.add(
            vDist == null
                ? fallbackKm
                : (vDist as num).toDouble() / 1000.0,
          );
        }
        durMatrix.add(parsedDur);
        distMatrix.add(parsedDist);
      }
      if (_matrixCache.length > 48) {
        _matrixCache.clear();
        _distanceMatrixCache.clear();
      }
      _matrixCache[coordStr] = durMatrix;
      _distanceMatrixCache[coordStr] = distMatrix;
      return (durations: durMatrix, distances: distMatrix);
    } catch (_) {
      return null;
    }
  }

  Future<List<StudentModel>> _orderOptimalWithOsrmMatrix(
    GeoPointModel start,
    List<StudentModel> students, {
    required SchoolModel school,
    List<BlockedPointModel> blockedPoints = const [],
    String optimizationGoal = 'time',
    double durationWeight = 0.45,
    double distanceWeight = 0.30,
    double trafficAvoidWeight = 0.25,
  }) async {
    if (students.length <= 1) return List<StudentModel>.from(students);
    final points = <GeoPointModel>[
      start,
      ...students.map((s) => GeoPointModel(lat: s.lat, lng: s.lng)),
      GeoPointModel(lat: school.lat, lng: school.lng),
    ];

    final matrices = useLiveBackend ? await _fetchOsrmMatrices(points) : null;
    if (matrices == null) {
      return _orderNearestNeighbor(
        start,
        students,
        school: school,
        blockedPoints: blockedPoints,
      );
    }

    final size = points.length;
    final durM = matrices.durations;
    final distM = matrices.distances;

    double wDur;
    double wDist;
    double wFuel;
    double wTraffic;

    switch (optimizationGoal) {
      case 'distance':
        wDur = 0.08;
        wDist = 0.92;
        wFuel = 0.0;
        wTraffic = 0.20;
      case 'fuel':
        wDur = 0.15;
        wDist = 0.35;
        wFuel = 0.50;
        wTraffic = 0.45;
      case 'custom':
        final sum = durationWeight + distanceWeight + trafficAvoidWeight;
        wDur = sum > 0 ? durationWeight / sum : 0.40;
        wDist = sum > 0 ? distanceWeight / sum : 0.35;
        wFuel = wDist * 0.35;
        wTraffic = sum > 0 ? trafficAvoidWeight / sum : 0.25;
      case 'time':
      default:
        wDur = 0.85;
        wDist = 0.15;
        wFuel = 0.0;
        wTraffic = 0.40;
    }

    final cost = List<List<double>>.generate(
      size,
      (i) => List<double>.filled(size, 0.0),
    );

    for (var i = 0; i < size; i++) {
      for (var j = 0; j < size; j++) {
        if (i == j) continue;
        final tMin = durM[i][j];
        final dKm = distM[i][j];
        // Dur-kalk gecikmesi bazli yakit maliyeti (dakika esdegeri olceginde)
        final freeFlowMin = (dKm / 36.0) * 60.0;
        final congestionMin = math.max(0.0, tMin - freeFlowMin);
        final fuelEquivalent = (dKm * _fuelLitersPerKm + congestionMin * 0.032) * 14.0;
        final distEquivalent = dKm * 2.0; // ~30 km/s ortalama hizda dakika olcegi

        var segCost =
            wDur * tMin + wDist * distEquivalent + wFuel * fuelEquivalent;

        if (blockedPoints.isNotEmpty) {
          final midLat = (points[i].lat + points[j].lat) / 2.0;
          final midLng = (points[i].lng + points[j].lng) / 2.0;
          for (final blk in blockedPoints) {
            if (_haversineKm(midLat, midLng, blk.lat, blk.lng) < 0.55) {
              segCost += blk.isHeavyTraffic ? (3.2 * (0.6 + wTraffic)) : 7.5;
            }
          }
        }
        cost[i][j] = segCost;
      }
    }

    final orderIdx = _solveOpenTspMatrix(students.length, cost);
    return [for (final idx in orderIdx) students[idx]];
  }

  List<int> _solveOpenTspMatrix(int nStudents, List<List<double>> costMatrix) {
    if (nStudents == 0) return const [];
    if (nStudents == 1) return const [0];
    final schoolNode = nStudents + 1;

    double pathCost(List<int> seq) {
      var total = costMatrix[0][seq.first + 1];
      for (var k = 0; k < seq.length - 1; k++) {
        total += costMatrix[seq[k] + 1][seq[k + 1] + 1];
      }
      total += costMatrix[seq.last + 1][schoolNode];
      return total;
    }

    List<int> greedyFrom(int? firstIdx) {
      final rem = List<int>.generate(nStudents, (i) => i);
      final seq = <int>[];
      var curNode = 0;
      if (firstIdx != null && rem.contains(firstIdx)) {
        seq.add(firstIdx);
        rem.remove(firstIdx);
        curNode = firstIdx + 1;
      }
      while (rem.isNotEmpty) {
        rem.sort(
          (a, b) => costMatrix[curNode][a + 1]
              .compareTo(costMatrix[curNode][b + 1]),
        );
        final nxt = rem.removeAt(0);
        seq.add(nxt);
        curNode = nxt + 1;
      }
      return seq;
    }

    final starts = List<int>.generate(nStudents, (i) => i)
      ..sort((a, b) => costMatrix[0][a + 1].compareTo(costMatrix[0][b + 1]));
    var bestOrder = greedyFrom(null);
    var bestCost = pathCost(bestOrder);
    for (final s in starts.take(math.min(4, nStudents))) {
      final cand = greedyFrom(s);
      final c = pathCost(cand);
      if (c < bestCost) {
        bestOrder = cand;
        bestCost = c;
      }
    }

    var improved = true;
    var passes = 0;
    while (improved && passes < 20) {
      improved = false;
      passes++;

      // 2-Opt
      for (var i = 0; i < nStudents - 1; i++) {
        for (var j = i + 1; j < nStudents; j++) {
          final cand = <int>[
            ...bestOrder.sublist(0, i),
            ...bestOrder.sublist(i, j + 1).reversed,
            ...bestOrder.sublist(j + 1),
          ];
          final c = pathCost(cand);
          if (c + 1e-6 < bestCost) {
            bestOrder = cand;
            bestCost = c;
            improved = true;
          }
        }
      }

      // Asimetrik Or-Opt (1 ve 2 duraklik blok tasima)
      for (final chainLen in const [1, 2]) {
        if (nStudents <= chainLen) continue;
        var i = 0;
        while (i <= nStudents - chainLen) {
          final chain = bestOrder.sublist(i, i + chainLen);
          final rest = <int>[
            ...bestOrder.sublist(0, i),
            ...bestOrder.sublist(i + chainLen),
          ];
          var moved = false;
          for (var pos = 0; pos <= rest.length; pos++) {
            if (pos == i) continue;
            final cand = <int>[
              ...rest.sublist(0, pos),
              ...chain,
              ...rest.sublist(pos),
            ];
            final c = pathCost(cand);
            if (c + 1e-6 < bestCost) {
              bestOrder = cand;
              bestCost = c;
              improved = true;
              moved = true;
              break;
            }
          }
          if (!moved) i++;
        }
      }
    }

    return bestOrder;
  }

  List<StudentModel> _orderNearestNeighbor(
    GeoPointModel start,
    List<StudentModel> students, {
    SchoolModel? school,
    List<BlockedPointModel> blockedPoints = const [],
  }) {
    if (students.length <= 1) return List<StudentModel>.from(students);

    double segmentCost(double lat1, double lng1, double lat2, double lng2) {
      final base = _haversineKm(lat1, lng1, lat2, lng2);
      if (blockedPoints.isEmpty) return base;
      final midLat = (lat1 + lat2) / 2.0;
      final midLng = (lng1 + lng2) / 2.0;
      var penalty = 0.0;
      for (final blk in blockedPoints) {
        if (_haversineKm(midLat, midLng, blk.lat, blk.lng) < 0.65) {
          penalty += blk.isHeavyTraffic ? 1.4 : 2.5;
        }
      }
      return base + penalty;
    }

    final remaining = List<StudentModel>.from(students);
    var ordered = <StudentModel>[];
    var curLat = start.lat;
    var curLng = start.lng;

    while (remaining.isNotEmpty) {
      remaining.sort(
        (a, b) => segmentCost(curLat, curLng, a.lat, a.lng)
            .compareTo(segmentCost(curLat, curLng, b.lat, b.lng)),
      );
      final next = remaining.removeAt(0);
      ordered.add(next);
      curLat = next.lat;
      curLng = next.lng;
    }

    // 2-opt yerel iyileştirme: okul hedefini de dikkate alarak en kısa sırayı bul
    double totalCost(List<StudentModel> seq) {
      var cost = segmentCost(start.lat, start.lng, seq.first.lat, seq.first.lng);
      for (var i = 0; i < seq.length - 1; i++) {
        cost += segmentCost(
          seq[i].lat,
          seq[i].lng,
          seq[i + 1].lat,
          seq[i + 1].lng,
        );
      }
      if (school != null) {
        cost += segmentCost(seq.last.lat, seq.last.lng, school.lat, school.lng);
      }
      return cost;
    }

    var improved = true;
    while (improved) {
      improved = false;
      var bestCost = totalCost(ordered);
      for (var i = 0; i < ordered.length - 1; i++) {
        for (var j = i + 1; j < ordered.length; j++) {
          final candidate = <StudentModel>[
            ...ordered.sublist(0, i),
            ...ordered.sublist(i, j + 1).reversed,
            ...ordered.sublist(j + 1),
          ];
          final candCost = totalCost(candidate);
          if (candCost + 1e-6 < bestCost) {
            ordered = candidate;
            bestCost = candCost;
            improved = true;
          }
        }
      }
    }

    return ordered;
  }

  double _estimateRouteDistanceKm(
    GeoPointModel start,
    List<StudentModel> ordered,
    SchoolModel school,
  ) {
    var total = 0.0;
    var curLat = start.lat;
    var curLng = start.lng;
    for (final st in ordered) {
      total += _haversineKm(curLat, curLng, st.lat, st.lng) * 1.25;
      curLat = st.lat;
      curLng = st.lng;
    }
    total += _haversineKm(curLat, curLng, school.lat, school.lng) * 1.25;
    return total;
  }

  double _haversineKm(double lat1, double lng1, double lat2, double lng2) {
    const earthRadiusKm = 6371.0;
    final dLat = _degToRad(lat2 - lat1);
    final dLng = _degToRad(lng2 - lng1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat1)) *
            math.cos(_degToRad(lat2)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  double _degToRad(double deg) => deg * (math.pi / 180.0);
  double _round1(double v) => (v * 10).round() / 10.0;
  double _round2(double v) => (v * 100).round() / 100.0;

  List<NotificationItemModel> _defaultSeedNotifications() {
    return const [
      NotificationItemModel(
        id: 1,
        timestamp: '07:30',
        target: 'okul_yonetimi',
        category: 'rota_degisimi',
        message:
            'Sabah servisi başlangıç rotası Gaziantep Anadolu Lisesi için 12 öğrenciyle oluşturuldu.',
      ),
      NotificationItemModel(
        id: 2,
        timestamp: '07:34',
        target: 'veli',
        category: 'rota_degisimi',
        message:
            'Servis aracı İbrahimli 1. Bölge başlangıç noktasından hareket etti.',
      ),
    ];
  }
}

class _RouteWaypoint {
  const _RouteWaypoint({
    required this.lat,
    required this.lng,
    this.studentId,
  });

  final double lat;
  final double lng;
  final int? studentId;
}

class _OsrmRouteData {
  const _OsrmRouteData({
    required this.distanceKm,
    required this.durationMin,
    required this.polyline,
    required this.legDistancesKm,
    required this.legDurationsMin,
  });

  final double distanceKm;
  final double durationMin;
  final List<List<double>> polyline;
  final List<double> legDistancesKm;
  final List<double> legDurationsMin;
}
