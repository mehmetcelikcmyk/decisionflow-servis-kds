import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

import '../models/kds_models.dart';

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
      defaultValue:
          'https://mill-establishing-playing-compatibility.trycloudflare.com',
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
  }) async {
    if (useLiveBackend) {
      try {
        final res = await _client
            .post(
              Uri.parse('$baseUrl/api/route/optimize'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'bus_location': busLocation.toJson(),
                'attending_student_ids': attendingStudentIds,
                'blocked_points': blockedPoints.map((b) => b.toJson()).toList(),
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
    );

    // Gerçek yol/sokak güzergahı için durak + engel sapma ara noktalarını kur
    final waypoints = _buildWaypointsWithDetours(
      busLocation: busLocation,
      orderedStudents: orderedActive,
      school: school,
      blockedPoints: blockedPoints,
    );

    // Önce gerçek OpenStreetMap / OSRM yol ağından sokak bazlı rota ve adım sürelerini çek
    final osrm = await _fetchOsrmRoute(waypoints);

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

  Future<WhatIfResponse> runWhatIfScenario({
    required GeoPointModel busLocation,
    required SchoolModel school,
    required List<StudentModel> allStudents,
    required List<int> attendingStudentIds,
    required double durationWeight,
    required double distanceWeight,
    required double occupancyWeight,
    required bool mainRoadBlocked,
    BlockedPointModel? blockedPointOverride,
  }) async {
    // Ağırlık ve engel durumundan trafik çarpanı türet
    final weightTotal = durationWeight + distanceWeight + occupancyWeight;
    final normOccupancy =
        weightTotal > 0 ? occupancyWeight / weightTotal : 0.33;
    final normDuration = weightTotal > 0 ? durationWeight / weightTotal : 0.34;
    final normDistance = weightTotal > 0 ? distanceWeight / weightTotal : 0.33;

    final trafficMultiplier = _round2(
      1.0 + normOccupancy * 0.65 + (mainRoadBlocked ? 0.20 : 0.0),
    );
    final blockedPoints = mainRoadBlocked
        ? [
            blockedPointOverride ??
                const BlockedPointModel(
                  lat: 37.0680,
                  lng: 37.3520,
                  reason: 'Ana cadde kapalı',
                ),
          ]
        : const <BlockedPointModel>[];

    if (useLiveBackend) {
      try {
        final res = await _client
            .post(
              Uri.parse('$baseUrl/api/route/what-if'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'bus_location': busLocation.toJson(),
                'attending_student_ids': attendingStudentIds,
                'traffic_multiplier': trafficMultiplier,
                'blocked_points': blockedPoints.map((b) => b.toJson()).toList(),
                'school': school.toJson(),
                'students': allStudents.map((s) => s.toJson()).toList(),
              }),
            )
            .timeout(_timeout);
        if (res.statusCode == 200) {
          return WhatIfResponse.fromJson(
            jsonDecode(res.body) as Map<String, dynamic>,
          );
        }
      } catch (_) {
        // Yerel senaryo hesaplamasına düş
      }
    }

    final attendingSet = attendingStudentIds.toSet();
    final activeStudents =
        allStudents.where((s) => attendingSet.contains(s.id)).toList();
    final ordered = _orderNearestNeighbor(busLocation, activeStudents);
    final baseDist =
        _round1(math.max(_estimateRouteDistanceKm(busLocation, ordered, school), 11.2));
    final baseDur = _round1((baseDist / 29.0) * 60.0 + activeStudents.length * 0.9);
    final baseFuel = _round2(baseDist * _fuelLitersPerKm);

    // Kriter ağırlıklarına göre alternatif rota profili:
    // Süre ağırlığı arttıkça çevre yolundan daha hızlı ama biraz daha uzun rota seçilir;
    // Mesafe ağırlığı arttıkça yakıt/mesafe düşer;
    // Yoğunluk ağırlığı arttıkça ana arter yoğunluğundan kaçınan alternatif rota hesaplanır.
    final blockExtraKm = mainRoadBlocked ? 1.85 : 0.0;
    final blockExtraMin = mainRoadBlocked ? 4.2 : 0.0;
    final distFactor = 1.0 + (normDuration - normDistance) * 0.14 + normOccupancy * 0.08;
    final durFactor =
        trafficMultiplier - (normDuration * 0.18) + (normDistance * 0.08);

    final scenDist = _round1(math.max(baseDist * distFactor + blockExtraKm, 4.0));
    final scenDur = _round1(math.max(baseDur * durFactor + blockExtraMin, 8.0));
    final scenFuel = _round2(scenDist * _fuelLitersPerKm);

    final distDiff = _round1(scenDist - baseDist);
    final durDiff = _round1(scenDur - baseDur);
    final fuelDiff = _round2(scenFuel - baseFuel);

    final String recommendation;
    if (mainRoadBlocked && durDiff > 4.0) {
      recommendation =
          'Ana cadde engeli ve yoğunluk katsayısı nedeniyle gecikme '
          '+${durDiff.toStringAsFixed(1)} dk artıyor. Alternatif çevre yolu '
          'rotasına geçilmesi ve velilere otomatik bilgilendirme gönderilmesi önerilir.';
    } else if (normDistance >= 0.45 && distDiff <= 0.3) {
      recommendation =
          'Mesafe önceliği yüksek tutulduğu için yakıt tüketimi optimum seviyede '
          'korunuyor. Kısa şehir içi koridor tercih edilmeli.';
    } else if (normDuration >= 0.45 && durDiff <= 1.5) {
      recommendation =
          'Süre öncelikli ağırlık profili en hızlı varışı hedefliyor. '
          'Hafif mesafe artışına rağmen okula zamanında varış güvence altına alınıyor.';
    } else if (durDiff > 3.5) {
      recommendation =
          'Yoğunluk etkisiyle tahmini süre ${durDiff.toStringAsFixed(1)} dakika '
          'yükseliyor. Trafikten kaçınan yan yol güzergahı önerilir.';
    } else {
      recommendation =
          'Gecikme kritik eşik altında (${durDiff >= 0 ? '+' : ''}${durDiff.toStringAsFixed(1)} dk). '
          'Mevcut optimize rota korunabilir.';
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

  /// OSRM yol ağından gerçek sokak/cadde geometrisi ve bacak sürelerini çeker.
  Future<_OsrmRouteData?> _fetchOsrmRoute(
    List<_RouteWaypoint> waypoints,
  ) async {
    if (waypoints.length < 2) return null;
    final coordStr = waypoints
        .map((w) => '${w.lng.toStringAsFixed(6)},${w.lat.toStringAsFixed(6)}')
        .join(';');
    final uri = Uri.parse(
      '$_osrmBaseUrl/$coordStr?overview=full&geometries=geojson&steps=false',
    );
    try {
      final res = await _client.get(uri).timeout(_timeout);
      if (res.statusCode != 200) return null;
      final payload = jsonDecode(res.body) as Map<String, dynamic>;
      if (payload['code'] != 'Ok') return null;
      final routes = payload['routes'] as List<dynamic>?;
      if (routes == null || routes.isEmpty) return null;

      final route = routes.first as Map<String, dynamic>;
      final distanceKm = ((route['distance'] as num).toDouble()) / 1000.0;
      final durationMin = ((route['duration'] as num).toDouble()) / 60.0;
      final geometry = route['geometry'] as Map<String, dynamic>;
      final rawCoords = geometry['coordinates'] as List<dynamic>;

      // GeoJSON [lng, lat] -> FlutterMap [lat, lng]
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
          .map((l) => (((l as Map<String, dynamic>)['distance'] as num).toDouble()) / 1000.0)
          .toList();
      final legDurationsMin = legs
          .map((l) => (((l as Map<String, dynamic>)['duration'] as num).toDouble()) / 60.0)
          .toList();

      return _OsrmRouteData(
        distanceKm: distanceKm,
        durationMin: durationMin,
        polyline: polyline,
        legDistancesKm: legDistancesKm,
        legDurationsMin: legDurationsMin,
      );
    } catch (_) {
      return null;
    }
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

  Future<List<List<double>>?> _fetchOsrmDurationMatrix(
    List<GeoPointModel> points,
  ) async {
    if (points.length < 2) return null;
    final coordStr = points
        .map((p) => '${p.lng.toStringAsFixed(5)},${p.lat.toStringAsFixed(5)}')
        .join(';');
    final cached = _matrixCache[coordStr];
    if (cached != null) return cached;

    try {
      final uri = Uri.parse('$_osrmTableUrl/$coordStr?annotations=duration');
      final res = await _client.get(uri).timeout(_timeout);
      if (res.statusCode != 200) return null;
      final payload = jsonDecode(res.body) as Map<String, dynamic>;
      if (payload['code'] != 'Ok') return null;
      final raw = payload['durations'] as List<dynamic>?;
      if (raw == null || raw.length != points.length) return null;

      final matrix = <List<double>>[];
      for (var i = 0; i < raw.length; i++) {
        final row = raw[i] as List<dynamic>;
        final parsed = <double>[];
        for (var j = 0; j < row.length; j++) {
          final v = row[j];
          if (v == null) {
            final km = _haversineKm(
                  points[i].lat,
                  points[i].lng,
                  points[j].lat,
                  points[j].lng,
                ) *
                1.28;
            parsed.add((km / 30.0) * 60.0);
          } else {
            parsed.add((v as num).toDouble() / 60.0);
          }
        }
        matrix.add(parsed);
      }
      if (_matrixCache.length > 48) _matrixCache.clear();
      _matrixCache[coordStr] = matrix;
      return matrix;
    } catch (_) {
      return null;
    }
  }

  Future<List<StudentModel>> _orderOptimalWithOsrmMatrix(
    GeoPointModel start,
    List<StudentModel> students, {
    required SchoolModel school,
    List<BlockedPointModel> blockedPoints = const [],
  }) async {
    if (students.length <= 1) return List<StudentModel>.from(students);
    final points = <GeoPointModel>[
      start,
      ...students.map((s) => GeoPointModel(lat: s.lat, lng: s.lng)),
      GeoPointModel(lat: school.lat, lng: school.lng),
    ];

    final osrmMatrix = await _fetchOsrmDurationMatrix(points);
    if (osrmMatrix == null) {
      return _orderNearestNeighbor(
        start,
        students,
        school: school,
        blockedPoints: blockedPoints,
      );
    }

    final size = points.length;
    final cost = List<List<double>>.generate(
      size,
      (i) => List<double>.from(osrmMatrix[i]),
    );
    if (blockedPoints.isNotEmpty) {
      for (var i = 0; i < size; i++) {
        for (var j = 0; j < size; j++) {
          if (i == j) continue;
          final midLat = (points[i].lat + points[j].lat) / 2.0;
          final midLng = (points[i].lng + points[j].lng) / 2.0;
          for (final blk in blockedPoints) {
            if (_haversineKm(midLat, midLng, blk.lat, blk.lng) < 0.55) {
              cost[i][j] += blk.isHeavyTraffic ? 2.5 : 6.0;
            }
          }
        }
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
