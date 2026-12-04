import 'package:flutter/material.dart';

class GeoPointModel {
  const GeoPointModel({required this.lat, required this.lng});

  final double lat;
  final double lng;

  factory GeoPointModel.fromJson(Map<String, dynamic> json) {
    return GeoPointModel(
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {'lat': lat, 'lng': lng};
}

class SchoolModel {
  const SchoolModel({
    required this.name,
    required this.address,
    required this.lat,
    required this.lng,
  });

  final String name;
  final String address;
  final double lat;
  final double lng;

  factory SchoolModel.fromJson(Map<String, dynamic> json) {
    return SchoolModel(
      name: json['name'] as String,
      address: (json['address'] as String?) ?? 'Gaziantep',
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
    );
  }
}

class StudentModel {
  const StudentModel({
    required this.id,
    required this.name,
    required this.stopName,
    required this.lat,
    required this.lng,
    required this.attending,
  });

  final int id;
  final String name;
  final String stopName;
  final double lat;
  final double lng;
  final bool attending;

  StudentModel copyWith({bool? attending}) {
    return StudentModel(
      id: id,
      name: name,
      stopName: stopName,
      lat: lat,
      lng: lng,
      attending: attending ?? this.attending,
    );
  }

  factory StudentModel.fromJson(Map<String, dynamic> json) {
    return StudentModel(
      id: (json['id'] as num).toInt(),
      name: json['name'] as String,
      stopName: (json['stop_name'] ?? json['stop'] ?? '') as String,
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      attending: (json['attending'] as bool?) ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'stop_name': stopName,
        'lat': lat,
        'lng': lng,
        'attending': attending,
      };
}

class HospitalModel {
  const HospitalModel({
    required this.id,
    required this.name,
    required this.district,
    required this.lat,
    required this.lng,
    required this.pediatricErScore,
    required this.traumaScore,
    required this.allergyScore,
    required this.feverScore,
    required this.occupancyPercent,
  });

  final int id;
  final String name;
  final String district;
  final double lat;
  final double lng;
  final double pediatricErScore;
  final double traumaScore;
  final double allergyScore;
  final double feverScore;
  final double occupancyPercent;

  factory HospitalModel.fromJson(Map<String, dynamic> json) {
    return HospitalModel(
      id: (json['id'] as num).toInt(),
      name: json['name'] as String,
      district: (json['district'] as String?) ?? 'Gaziantep',
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      pediatricErScore: (json['pediatric_er_score'] as num).toDouble(),
      traumaScore: ((json['trauma_score'] ?? 8.0) as num).toDouble(),
      allergyScore: ((json['allergy_score'] ?? 8.0) as num).toDouble(),
      feverScore: ((json['fever_score'] ?? 8.0) as num).toDouble(),
      occupancyPercent: (json['occupancy_percent'] as num).toDouble(),
    );
  }
}

class BlockedPointModel {
  const BlockedPointModel({
    required this.lat,
    required this.lng,
    required this.reason,
  });

  final double lat;
  final double lng;
  final String reason;

  Map<String, dynamic> toJson() => {
        'lat': lat,
        'lng': lng,
        'reason': reason,
      };
}

class OptimizeRouteResult {
  const OptimizeRouteResult({
    required this.orderedStopIds,
    required this.skippedStudentIds,
    required this.totalDistanceKm,
    required this.totalDurationMin,
    required this.savedDurationMin,
    required this.savedFuelLiters,
    required this.provider,
    required this.polyline,
    required this.summaryText,
  });

  final List<int> orderedStopIds;
  final List<int> skippedStudentIds;
  final double totalDistanceKm;
  final double totalDurationMin;
  final double savedDurationMin;
  final double savedFuelLiters;
  final String provider;
  final List<List<double>> polyline;
  final String summaryText;

  factory OptimizeRouteResult.fromJson(Map<String, dynamic> json) {
    return OptimizeRouteResult(
      orderedStopIds: (json['ordered_stop_ids'] as List<dynamic>)
          .map((e) => (e as num).toInt())
          .toList(),
      skippedStudentIds: (json['skipped_student_ids'] as List<dynamic>)
          .map((e) => (e as num).toInt())
          .toList(),
      totalDistanceKm: (json['total_distance_km'] as num).toDouble(),
      totalDurationMin: (json['total_duration_min'] as num).toDouble(),
      savedDurationMin: (json['saved_duration_min'] as num).toDouble(),
      savedFuelLiters: (json['saved_fuel_liters'] as num).toDouble(),
      provider: (json['provider'] as String?) ?? 'mock',
      polyline: (json['polyline'] as List<dynamic>)
          .map(
            (pt) => (pt as List<dynamic>)
                .map((coord) => (coord as num).toDouble())
                .toList(),
          )
          .toList(),
      summaryText: (json['summary_text'] as String?) ?? '',
    );
  }
}

enum EmergencyType {
  bayilma(
    apiValue: 'bayilma',
    title: 'Bayılma',
    subtitle: 'Bilinç kaybı / senkop',
    icon: Icons.airline_seat_flat_rounded,
    accentColor: Color(0xFFD32F2F),
    defaultWeights: EmergencyWeights(
      duration: 0.40,
      occupancy: 0.25,
      pediatricEr: 0.20,
      caseMatch: 0.15,
    ),
  ),
  travma(
    apiValue: 'travma',
    title: 'Travma',
    subtitle: 'Düşme / çarpma / yaralanma',
    icon: Icons.personal_injury_rounded,
    accentColor: Color(0xFFB71C1C),
    defaultWeights: EmergencyWeights(
      duration: 0.35,
      occupancy: 0.15,
      pediatricEr: 0.20,
      caseMatch: 0.30,
    ),
  ),
  alerji(
    apiValue: 'alerji',
    title: 'Alerjik Reaksiyon',
    subtitle: 'Nefes darlığı / döküntü',
    icon: Icons.masks_rounded,
    accentColor: Color(0xFFE65100),
    defaultWeights: EmergencyWeights(
      duration: 0.45,
      occupancy: 0.20,
      pediatricEr: 0.20,
      caseMatch: 0.15,
    ),
  ),
  yuksekAtes(
    apiValue: 'yuksek_ates',
    title: 'Yüksek Ateş',
    subtitle: 'Ateş yükselmesi / nöbet riski',
    icon: Icons.thermostat_rounded,
    accentColor: Color(0xFFC62828),
    defaultWeights: EmergencyWeights(
      duration: 0.30,
      occupancy: 0.30,
      pediatricEr: 0.25,
      caseMatch: 0.15,
    ),
  );

  const EmergencyType({
    required this.apiValue,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.defaultWeights,
  });

  final String apiValue;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final EmergencyWeights defaultWeights;
}

class EmergencyWeights {
  const EmergencyWeights({
    required this.duration,
    required this.occupancy,
    required this.pediatricEr,
    required this.caseMatch,
  });

  final double duration;
  final double occupancy;
  final double pediatricEr;
  final double caseMatch;

  Map<String, dynamic> toJson() => {
        'duration': duration,
        'occupancy': occupancy,
        'pediatric_er': pediatricEr,
        'case_match': caseMatch,
      };
}

class HospitalRankingItem {
  const HospitalRankingItem({
    required this.hospitalId,
    required this.name,
    required this.topsisScore,
    required this.distanceKm,
    required this.etaMin,
    required this.occupancyPercent,
    required this.pediatricErScore,
    required this.reason,
    required this.polyline,
  });

  final int hospitalId;
  final String name;
  final double topsisScore;
  final double distanceKm;
  final double etaMin;
  final double occupancyPercent;
  final double pediatricErScore;
  final String reason;
  final List<List<double>> polyline;

  factory HospitalRankingItem.fromJson(Map<String, dynamic> json) {
    return HospitalRankingItem(
      hospitalId: (json['hospital_id'] as num).toInt(),
      name: json['name'] as String,
      topsisScore: (json['topsis_score'] as num).toDouble(),
      distanceKm: (json['distance_km'] as num).toDouble(),
      etaMin: (json['eta_min'] as num).toDouble(),
      occupancyPercent: (json['occupancy_percent'] as num).toDouble(),
      pediatricErScore: (json['pediatric_er_score'] as num).toDouble(),
      reason: (json['reason'] as String?) ?? '',
      polyline: (json['polyline'] as List<dynamic>? ?? const [])
          .map(
            (pt) => (pt as List<dynamic>)
                .map((coord) => (coord as num).toDouble())
                .toList(),
          )
          .toList(),
    );
  }
}

class EmergencyHospitalResponse {
  const EmergencyHospitalResponse({
    required this.recommendedHospitalId,
    required this.rankings,
  });

  final int recommendedHospitalId;
  final List<HospitalRankingItem> rankings;

  factory EmergencyHospitalResponse.fromJson(Map<String, dynamic> json) {
    return EmergencyHospitalResponse(
      recommendedHospitalId: (json['recommended_hospital_id'] as num).toInt(),
      rankings: (json['rankings'] as List<dynamic>)
          .map((e) => HospitalRankingItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class ScenarioMetrics {
  const ScenarioMetrics({
    required this.distanceKm,
    required this.durationMin,
    required this.estimatedFuelLiters,
  });

  final double distanceKm;
  final double durationMin;
  final double estimatedFuelLiters;

  double get estimatedCostTl => estimatedFuelLiters * 44.5;

  factory ScenarioMetrics.fromJson(Map<String, dynamic> json) {
    return ScenarioMetrics(
      distanceKm: (json['distance_km'] as num).toDouble(),
      durationMin: (json['duration_min'] as num).toDouble(),
      estimatedFuelLiters: (json['estimated_fuel_liters'] as num).toDouble(),
    );
  }
}

class ScenarioDelta {
  const ScenarioDelta({
    required this.distanceDiffKm,
    required this.durationDiffMin,
    required this.fuelDiffLiters,
  });

  final double distanceDiffKm;
  final double durationDiffMin;
  final double fuelDiffLiters;

  double get costDiffTl => fuelDiffLiters * 44.5;

  factory ScenarioDelta.fromJson(Map<String, dynamic> json) {
    return ScenarioDelta(
      distanceDiffKm: (json['distance_diff_km'] as num).toDouble(),
      durationDiffMin: (json['duration_diff_min'] as num).toDouble(),
      fuelDiffLiters: (json['fuel_diff_liters'] as num).toDouble(),
    );
  }
}

class WhatIfResponse {
  const WhatIfResponse({
    required this.baseline,
    required this.scenario,
    required this.delta,
    required this.recommendation,
  });

  final ScenarioMetrics baseline;
  final ScenarioMetrics scenario;
  final ScenarioDelta delta;
  final String recommendation;

  factory WhatIfResponse.fromJson(Map<String, dynamic> json) {
    return WhatIfResponse(
      baseline:
          ScenarioMetrics.fromJson(json['baseline'] as Map<String, dynamic>),
      scenario:
          ScenarioMetrics.fromJson(json['scenario'] as Map<String, dynamic>),
      delta: ScenarioDelta.fromJson(json['delta'] as Map<String, dynamic>),
      recommendation: (json['recommendation'] as String?) ?? '',
    );
  }
}

class NotificationItemModel {
  const NotificationItemModel({
    required this.id,
    required this.timestamp,
    required this.target,
    required this.category,
    required this.message,
  });

  final int id;
  final String timestamp;
  final String target; // 'veli', 'okul_yonetimi', 'hepsi'
  final String category; // 'acil_durum', 'rota_degisimi', 'durak_atlama'
  final String message;

  String get targetLabel {
    switch (target) {
      case 'veli':
        return 'Veli';
      case 'okul_yonetimi':
        return 'Okul Yönetimi';
      default:
        return 'Veli + Okul Yönetimi';
    }
  }

  String get categoryLabel {
    switch (category) {
      case 'acil_durum':
        return 'Acil Durum';
      case 'durak_atlama':
        return 'Durak Atlama';
      default:
        return 'Rota Değişimi';
    }
  }

  factory NotificationItemModel.fromJson(Map<String, dynamic> json) {
    return NotificationItemModel(
      id: (json['id'] as num).toInt(),
      timestamp: (json['timestamp'] as String?) ?? '--:--',
      target: (json['target'] as String?) ?? 'hepsi',
      category: (json['category'] as String?) ?? 'rota_degisimi',
      message: (json['message'] as String?) ?? '',
    );
  }
}

class InitialDataBundle {
  const InitialDataBundle({
    required this.school,
    required this.busLocation,
    required this.students,
    required this.hospitals,
    required this.initialRoute,
    required this.initialWhatIf,
    required this.notifications,
    required this.fromBackend,
  });

  final SchoolModel school;
  final GeoPointModel busLocation;
  final List<StudentModel> students;
  final List<HospitalModel> hospitals;
  final OptimizeRouteResult initialRoute;
  final WhatIfResponse initialWhatIf;
  final List<NotificationItemModel> notifications;
  final bool fromBackend;
}
