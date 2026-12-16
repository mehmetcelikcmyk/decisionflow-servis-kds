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

/// Uygulama içi adım adım sürüş navigasyonu manevra modeli.
class NavigationStepModel {
  const NavigationStepModel({
    required this.instruction,
    required this.streetName,
    required this.maneuverKey,
    required this.distanceMeters,
    required this.lat,
    required this.lng,
  });

  final String instruction;
  final String streetName;
  final String maneuverKey;
  final double distanceMeters;
  final double lat;
  final double lng;

  IconData get icon {
    switch (maneuverKey) {
      case 'left':
        return Icons.turn_left_rounded;
      case 'slight_left':
        return Icons.turn_slight_left_rounded;
      case 'sharp_left':
        return Icons.turn_sharp_left_rounded;
      case 'right':
        return Icons.turn_right_rounded;
      case 'slight_right':
        return Icons.turn_slight_right_rounded;
      case 'sharp_right':
        return Icons.turn_sharp_right_rounded;
      case 'uturn':
        return Icons.u_turn_left_rounded;
      case 'roundabout':
        return Icons.roundabout_right_rounded;
      case 'arrive':
        return Icons.flag_rounded;
      case 'straight':
      default:
        return Icons.straight_rounded;
    }
  }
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

  Map<String, dynamic> toJson() => {
        'name': name,
        'address': address,
        'lat': lat,
        'lng': lng,
      };
}

/// Gaziantep içi OpenStreetMap doğrulamalı gerçek okul hedefleri.
const List<SchoolModel> gaziantepRealSchools = [
  SchoolModel(
    name: 'Gaziantep Anadolu Lisesi',
    address: 'Güvenevler Mah., Hoca Ahmet Yesevi Cad., Şehitkamil, Gaziantep',
    lat: 37.088579,
    lng: 37.347790,
  ),
  SchoolModel(
    name: 'Gaziantep TOBB Fen Lisesi',
    address: 'İbn-i Sina Mah., Özdemir Cad., Şahinbey, Gaziantep',
    lat: 37.018265,
    lng: 37.388748,
  ),
  SchoolModel(
    name: 'GİBTÜ — İslam Bilim ve Teknoloji Üni.',
    address: 'Beştepe Mah., 192090 Nolu Cad., Şahinbey, Gaziantep',
    lat: 36.978439,
    lng: 37.300538,
  ),
  SchoolModel(
    name: 'Abdülkadir Konukoğlu Fen Lisesi',
    address: 'Gazikent Mah., 02005 Nolu Sk., Şehitkamil, Gaziantep',
    lat: 37.090579,
    lng: 37.426529,
  ),
  SchoolModel(
    name: 'Vehbi Dinçerler Fen Lisesi',
    address: 'Osmangazi Mah., Batal Höyük Cad., Şehitkamil, Gaziantep',
    lat: 37.058616,
    lng: 37.311155,
  ),
];

/// Yeni öğrenci eklerken gerçek Gaziantep mahalle/durak konumları.
class StopPresetModel {
  const StopPresetModel({
    required this.label,
    required this.lat,
    required this.lng,
  });

  final String label;
  final double lat;
  final double lng;
}

const List<StopPresetModel> gaziantepStopPresets = [
  StopPresetModel(label: 'İbrahimli 2. Bölge', lat: 37.0792, lng: 37.3298),
  StopPresetModel(label: 'Batıkent Kavşağı', lat: 37.0760, lng: 37.3365),
  StopPresetModel(label: 'Emek Mahallesi', lat: 37.0724, lng: 37.3452),
  StopPresetModel(label: 'Güvenevler Bulvarı', lat: 37.0750, lng: 37.3540),
  StopPresetModel(label: 'Binevler Meydanı', lat: 37.0472, lng: 37.3395),
  StopPresetModel(label: 'Karataş 1. Bölge', lat: 37.0245, lng: 37.3418),
  StopPresetModel(label: 'Akkent Parkı', lat: 37.0190, lng: 37.3585),
  StopPresetModel(label: 'Yeditepe Kavşağı', lat: 37.0398, lng: 37.3310),
  StopPresetModel(label: 'Gazikent Merkez', lat: 37.0910, lng: 37.3860),
  StopPresetModel(label: 'Üniversite Bulvarı', lat: 37.0415, lng: 37.3215),
  StopPresetModel(label: 'Sanko Park Çevresi', lat: 37.0688, lng: 37.3595),
  StopPresetModel(label: 'İncilipınar Merkez', lat: 37.0675, lng: 37.3738),
];

enum UserRole { driver, parent }

/// Bir öğrencinin belirli bir tarihteki yoklama ve biniş kaydı.
class StudentDayStatus {
  const StudentDayStatus({
    this.attending = true,
    this.absenceScope = 'Tüm Gün',
    this.boarded = false,
    this.boardedTime,
  });

  final bool attending;
  final String absenceScope; // 'Sadece Sabah' veya 'Tüm Gün'
  final bool boarded;
  final String? boardedTime;

  StudentDayStatus copyWith({
    bool? attending,
    String? absenceScope,
    bool? boarded,
    String? boardedTime,
    bool clearBoardedTime = false,
  }) {
    return StudentDayStatus(
      attending: attending ?? this.attending,
      absenceScope: absenceScope ?? this.absenceScope,
      boarded: boarded ?? this.boarded,
      boardedTime:
          clearBoardedTime ? null : (boardedTime ?? this.boardedTime),
    );
  }
}

class DriverProfileModel {
  const DriverProfileModel({
    required this.name,
    required this.plate,
    required this.phone,
    required this.schoolPhone,
    this.serviceId = 1,
    this.inviteCode = 'GS-2742',
  });

  final String name;
  final String plate;
  final String phone;
  final String schoolPhone;
  final int serviceId;
  final String inviteCode;

  DriverProfileModel copyWith({
    String? name,
    String? plate,
    String? phone,
    String? schoolPhone,
    int? serviceId,
    String? inviteCode,
  }) {
    return DriverProfileModel(
      name: name ?? this.name,
      plate: plate ?? this.plate,
      phone: phone ?? this.phone,
      schoolPhone: schoolPhone ?? this.schoolPhone,
      serviceId: serviceId ?? this.serviceId,
      inviteCode: inviteCode ?? this.inviteCode,
    );
  }
}

class LiveServiceSnapshot {
  const LiveServiceSnapshot({
    required this.serviceId,
    required this.inviteCode,
    required this.driverName,
    required this.plate,
    required this.driverPhone,
    required this.schoolPhone,
    required this.capacity,
    required this.school,
    required this.busLocation,
    this.gpsAccuracy,
    this.gpsSpeedKmh,
    this.gpsUpdatedAt,
    this.isTripActive = false,
    this.students = const [],
    this.notifications = const [],
  });

  final int serviceId;
  final String inviteCode;
  final String driverName;
  final String plate;
  final String driverPhone;
  final String schoolPhone;
  final int capacity;
  final SchoolModel school;
  final GeoPointModel busLocation;
  final double? gpsAccuracy;
  final double? gpsSpeedKmh;
  final String? gpsUpdatedAt;
  final bool isTripActive;
  final List<StudentModel> students;
  final List<NotificationItemModel> notifications;

  factory LiveServiceSnapshot.fromServiceJson(
    Map<String, dynamic> svc, {
    List<StudentModel> students = const [],
    List<NotificationItemModel> notifications = const [],
  }) {
    return LiveServiceSnapshot(
      serviceId: (svc['id'] as num?)?.toInt() ?? 1,
      inviteCode: (svc['invite_code'] as String?) ?? 'GS-2742',
      driverName: (svc['driver_name'] as String?) ?? 'Mehmet Kaya',
      plate: (svc['plate'] as String?) ?? '27 S 1042',
      driverPhone: (svc['driver_phone'] as String?) ?? '0532 410 27 00',
      schoolPhone: (svc['school_phone'] as String?) ?? '0342 321 45 00',
      capacity: (svc['capacity'] as num?)?.toInt() ?? 16,
      school: SchoolModel.fromJson(svc['school'] as Map<String, dynamic>),
      busLocation:
          GeoPointModel.fromJson(svc['bus_location'] as Map<String, dynamic>),
      gpsAccuracy: (svc['gps_accuracy'] as num?)?.toDouble(),
      gpsSpeedKmh: (svc['gps_speed_kmh'] as num?)?.toDouble(),
      gpsUpdatedAt: svc['gps_updated_at'] as String?,
      isTripActive: (svc['is_trip_active'] as bool?) ?? false,
      students: students,
      notifications: notifications,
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
    this.customStudentCode,
    this.parentName,
    this.customParentPhone,
    this.returnNote,
    this.absenceScope = 'Tüm Gün',
    this.boarded = false,
    this.boardedTime,
    this.bloodType = 'Bilinmiyor',
    this.healthTags = const [],
    this.healthNote = '',
    this.emergencyContactPhone = '',
  });

  final int id;
  final String name;
  final String stopName;
  final double lat;
  final double lng;
  final bool attending;
  final String? customStudentCode;
  final String? parentName;
  final String? customParentPhone;
  final String? returnNote;
  final String absenceScope; // 'Sadece Sabah' veya 'Tüm Gün'
  final bool boarded;
  final String? boardedTime;
  final String bloodType;
  final List<String> healthTags;
  final String healthNote;
  final String emergencyContactPhone;

  /// Servis sistemindeki kayıtlı öğrenci numarası (girilmediyse otomatik 1001..).
  String get studentCode =>
      (customStudentCode != null && customStudentCode!.trim().isNotEmpty)
          ? customStudentCode!.trim()
          : '${1000 + id}';

  /// Servis sisteminde kayıtlı veli telefon numarası.
  String get parentPhone =>
      (customParentPhone != null && customParentPhone!.trim().isNotEmpty)
          ? customParentPhone!.trim()
          : '0532 100 10 ${id.toString().padLeft(2, '0')}';

  bool get hasHealthAlert =>
      healthTags.isNotEmpty || healthNote.trim().isNotEmpty;

  StudentModel copyWith({
    String? name,
    String? stopName,
    double? lat,
    double? lng,
    bool? attending,
    String? customStudentCode,
    String? parentName,
    String? customParentPhone,
    String? returnNote,
    bool clearReturnNote = false,
    String? absenceScope,
    bool? boarded,
    String? boardedTime,
    bool clearBoardedTime = false,
    String? bloodType,
    List<String>? healthTags,
    String? healthNote,
    String? emergencyContactPhone,
  }) {
    return StudentModel(
      id: id,
      name: name ?? this.name,
      stopName: stopName ?? this.stopName,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      attending: attending ?? this.attending,
      customStudentCode: customStudentCode ?? this.customStudentCode,
      parentName: parentName ?? this.parentName,
      customParentPhone: customParentPhone ?? this.customParentPhone,
      returnNote: clearReturnNote ? null : (returnNote ?? this.returnNote),
      absenceScope: absenceScope ?? this.absenceScope,
      boarded: boarded ?? this.boarded,
      boardedTime:
          clearBoardedTime ? null : (boardedTime ?? this.boardedTime),
      bloodType: bloodType ?? this.bloodType,
      healthTags: healthTags ?? this.healthTags,
      healthNote: healthNote ?? this.healthNote,
      emergencyContactPhone:
          emergencyContactPhone ?? this.emergencyContactPhone,
    );
  }

  factory StudentModel.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] as num).toInt();
    final defaultBlood = id == 1
        ? 'A Rh+'
        : (id == 2 ? '0 Rh+' : 'B Rh+');
    final defaultTags = id == 1
        ? const ['Alerji']
        : (id == 2 ? const ['Astım'] : const <String>[]);
    final defaultNote = id == 1
        ? 'Fıstık alerjisi, çantasında EpiPen bulunuyor'
        : (id == 2 ? 'Hafif astım, inhaler sprey yanında' : '');
    final defaultEmergencyPhone =
        '0533 210 10 ${id.toString().padLeft(2, '0')}';

    return StudentModel(
      id: id,
      name: json['name'] as String,
      stopName: (json['stop_name'] ?? json['stop'] ?? '') as String,
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      attending: (json['attending'] as bool?) ?? true,
      customStudentCode: json['student_code'] as String?,
      parentName: json['parent_name'] as String?,
      customParentPhone: json['parent_phone'] as String?,
      boarded: (json['boarded'] as bool?) ?? false,
      boardedTime: json['boarded_time'] as String?,
      bloodType: (json['blood_type'] as String?) ?? defaultBlood,
      healthTags: (json['health_tags'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          defaultTags,
      healthNote: (json['health_note'] as String?) ?? defaultNote,
      emergencyContactPhone:
          (json['emergency_contact_phone'] as String?) ?? defaultEmergencyPhone,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'stop_name': stopName,
        'lat': lat,
        'lng': lng,
        'attending': attending,
        'student_code': studentCode,
        'parent_name': parentName,
        'parent_phone': parentPhone,
        'boarded': boarded,
        'boarded_time': boardedTime,
        'blood_type': bloodType,
        'health_tags': healthTags,
        'health_note': healthNote,
        'emergency_contact_phone': emergencyContactPhone,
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
    this.type = 'road_closed',
  });

  final double lat;
  final double lng;
  final String reason;
  final String type; // 'road_closed' veya 'heavy_traffic'

  bool get isHeavyTraffic =>
      type == 'heavy_traffic' ||
      reason.toLowerCase().contains('trafik') ||
      reason.toLowerCase().contains('yoğun');

  Map<String, dynamic> toJson() => {
        'lat': lat,
        'lng': lng,
        'reason': reason,
        'type': type,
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
    this.stopEtaMinutes = const {},
    this.stopDistanceKm = const {},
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

  /// Her öğrenci durağı için gerçek yol bazlı tahmini geliş süresi (dk).
  final Map<int, double> stopEtaMinutes;

  /// Her öğrenci durağı için servisten o durağa gerçek yol mesafesi (km).
  final Map<int, double> stopDistanceKm;

  factory OptimizeRouteResult.fromJson(Map<String, dynamic> json) {
    final rawEtas = json['stop_eta_minutes'] as Map<String, dynamic>?;
    final rawDists = json['stop_distance_km'] as Map<String, dynamic>?;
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
      stopEtaMinutes: rawEtas == null
          ? const {}
          : {
              for (final e in rawEtas.entries)
                int.parse(e.key): (e.value as num).toDouble(),
            },
      stopDistanceKm: rawDists == null
          ? const {}
          : {
              for (final e in rawDists.entries)
                int.parse(e.key): (e.value as num).toDouble(),
            },
    );
  }
}

/// Sefer öncesi ve yeniden rotalama anında haritada katmanlı sunulan KDS aday rotası.
class RouteCandidateModel {
  const RouteCandidateModel({
    required this.id,
    required this.title,
    required this.routeResult,
    required this.estimatedFuelLiters,
    required this.estimatedFuelCostTl,
    required this.kdsScore,
    required this.isRecommended,
    required this.colorValue,
    required this.casingColorValue,
    required this.decisionReason,
    this.sharesSameCorridor = false,
  });

  final String id; // 'fastest', 'shortest', 'eco'
  final String title;
  final OptimizeRouteResult routeResult;
  final double estimatedFuelLiters;
  final double estimatedFuelCostTl;
  final int kdsScore;
  final bool isRecommended;
  final int colorValue;
  final int casingColorValue;
  final String decisionReason;
  final bool sharesSameCorridor;

  Color get color => Color(colorValue);
  Color get casingColor => Color(casingColorValue);
  double get durationMin => routeResult.totalDurationMin;
  double get distanceKm => routeResult.totalDistanceKm;
  List<List<double>> get polyline => routeResult.polyline;

  RouteCandidateModel copyWith({
    int? kdsScore,
    bool? isRecommended,
    String? decisionReason,
    bool? sharesSameCorridor,
  }) {
    return RouteCandidateModel(
      id: id,
      title: title,
      routeResult: routeResult,
      estimatedFuelLiters: estimatedFuelLiters,
      estimatedFuelCostTl: estimatedFuelCostTl,
      kdsScore: kdsScore ?? this.kdsScore,
      isRecommended: isRecommended ?? this.isRecommended,
      colorValue: colorValue,
      casingColorValue: casingColorValue,
      decisionReason: decisionReason ?? this.decisionReason,
      sharesSameCorridor: sharesSameCorridor ?? this.sharesSameCorridor,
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
    this.studentId,
  });

  final int id;
  final String timestamp;
  final String target; // 'veli', 'okul_yonetimi', 'hepsi'
  final String category; // 'acil_durum', 'rota_degisimi', 'durak_atlama', 'sefer_bildirimi'
  final String message;

  /// Belirli bir öğrenciye özel gönderilen bildirimlerde öğrenci kimliği.
  final int? studentId;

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
      case 'sefer_bildirimi':
        return 'Sefer Bildirimi';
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
      studentId: (json['student_id'] as num?)?.toInt(),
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
