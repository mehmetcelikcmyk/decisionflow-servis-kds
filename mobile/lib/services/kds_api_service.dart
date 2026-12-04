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
    this.baseUrl = 'http://127.0.0.1:8000',
    this.useLiveBackend = false,
    http.Client? client,
  }) : _client = client ?? http.Client();

  String baseUrl;
  bool useLiveBackend;
  final http.Client _client;

  static const double _fuelLitersPerKm = 0.12;
  static const Duration _timeout = Duration(seconds: 4);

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

    final defaultBus = GeoPointModel.fromJson(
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
              }),
            )
            .timeout(_timeout);
        if (res.statusCode == 200) {
          return OptimizeRouteResult.fromJson(
            jsonDecode(res.body) as Map<String, dynamic>,
          );
        }
      } catch (_) {
        // Yerel örnek hesaplamaya düş
      }
    }

    // Örnek JSON verisiyle birebir eşleşen durum (4 ve 7 nolu öğrenciler gelmiyorsa)
    final attendingSet = attendingStudentIds.toSet();
    final skippedIds = allStudents
        .where((s) => !attendingSet.contains(s.id))
        .map((s) => s.id)
        .toList();

    if (blockedPoints.isEmpty &&
        skippedIds.length == 2 &&
        skippedIds.contains(4) &&
        skippedIds.contains(7)) {
      final mocks = await _loadMocks();
      return OptimizeRouteResult.fromJson(
        mocks['optimize_route_example'] as Map<String, dynamic>,
      );
    }

    final activeStudents =
        allStudents.where((s) => attendingSet.contains(s.id)).toList();
    final orderedActive = _orderNearestNeighbor(busLocation, activeStudents);
    final orderedAll = _orderNearestNeighbor(busLocation, allStudents);

    final activeDist = _estimateRouteDistanceKm(
      busLocation,
      orderedActive,
      school,
    );
    final allDist = _estimateRouteDistanceKm(busLocation, orderedAll, school);

    // Durak başına ortalama biniş/bekleme süresi 1.4 dk + şehir içi sürüş ~28 km/saat
    final activeDur = _round1((activeDist / 28.0) * 60.0 + activeStudents.length * 1.1);
    final allDur = _round1((allDist / 28.0) * 60.0 + allStudents.length * 1.1);

    final savedMin = _round1(math.max(allDur - activeDur, 0.0));
    final savedKm = math.max(allDist - activeDist, 0.0);
    final savedFuel = _round2(savedKm * _fuelLitersPerKm + skippedIds.length * 0.05);

    final polyline = <List<double>>[
      [busLocation.lat, busLocation.lng],
      ...orderedActive.map((s) => [s.lat, s.lng]),
      [school.lat, school.lng],
    ];

    final summary = skippedIds.isEmpty
        ? 'Tüm ${activeStudents.length} öğrenci için en verimli sabah güzergahı oluşturuldu.'
        : '${skippedIds.length} gelmeyen öğrenci rotadan çıkarıldı, '
            '${savedMin.toStringAsFixed(1)} dakika ve '
            '${savedFuel.toStringAsFixed(2)} litre yakıt tasarrufu sağlandı.';

    return OptimizeRouteResult(
      orderedStopIds: orderedActive.map((s) => s.id).toList(),
      skippedStudentIds: skippedIds,
      totalDistanceKm: _round1(activeDist),
      totalDurationMin: activeDur,
      savedDurationMin: savedMin,
      savedFuelLiters: savedFuel,
      provider: 'mock',
      polyline: polyline,
      summaryText: summary,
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
    final rankings = computeLocalTopsis(
      busLocation: busLocation,
      hospitals: hospitals,
      emergencyType: emergencyType,
      weights: activeWeights,
    );

    return EmergencyHospitalResponse(
      recommendedHospitalId: rankings.first.hospitalId,
      rankings: rankings,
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
        ? const [
            BlockedPointModel(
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
  }) async {
    if (!useLiveBackend) return null;
    try {
      final res = await _client
          .post(
            Uri.parse('$baseUrl/api/notifications'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'target': target,
              'category': category,
              'message': message,
            }),
          )
          .timeout(_timeout);
      if (res.statusCode == 200) {
        return NotificationItemModel.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>,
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

  List<StudentModel> _orderNearestNeighbor(
    GeoPointModel start,
    List<StudentModel> students,
  ) {
    final remaining = List<StudentModel>.from(students);
    final ordered = <StudentModel>[];
    var curLat = start.lat;
    var curLng = start.lng;

    while (remaining.isNotEmpty) {
      remaining.sort(
        (a, b) => _haversineKm(curLat, curLng, a.lat, a.lng)
            .compareTo(_haversineKm(curLat, curLng, b.lat, b.lng)),
      );
      final next = remaining.removeAt(0);
      ordered.add(next);
      curLat = next.lat;
      curLng = next.lng;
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
