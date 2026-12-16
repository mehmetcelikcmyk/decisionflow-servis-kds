import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../models/kds_models.dart';
import '../services/kds_api_service.dart';

/// DecisionFlow / GüvenServis ortak durum yöneticisi.
///
/// - Tarihe dayalı yoklama (`_attendanceByDate`): Veli veya şoför herhangi bir
///   tarih için gelip gelmeme durumunu güncelleyebilir; iki panel anında senkronize olur.
/// - 2 adımlı Senaryo Analizi ve Haritada Senaryo Önizleme durumu.
/// - Kapalı sistem (okul yönetimi atamalı) Şoför & Veli oturum yönetimi.
class KdsController extends ChangeNotifier {
  KdsController({KdsApiService? apiService})
      : _api = apiService ?? KdsApiService();

  final KdsApiService _api;

  bool isLoading = true;
  bool isUpdatingRoute = false;
  bool isCalculatingEmergency = false;
  bool isRunningWhatIf = false;
  String? errorMessage;

  // Oturum ve Rol Durumu (Şoför / Veli)
  UserRole? currentRole;
  int? loggedInStudentId;
  final Map<String, String> _activatedParentPasswords = {};
  final Map<String, String> _registeredDriverPins = {
    '27S1042': '1234',
    'SOFOR1': '1234',
    'SOFOR': '1234',
  };

  DriverProfileModel driverProfile = const DriverProfileModel(
    name: 'Mehmet Kaya',
    plate: '27 S 1042',
    phone: '0532 410 27 00',
    schoolPhone: '0342 321 45 00',
    serviceId: 1,
    inviteCode: 'GS-2742',
  );

  // Canli Telefon GPS ve Veli Canli Takip Durumu
  static const double boardingProximityThresholdMeters = 220.0;
  StreamSubscription<Position>? _gpsSubscription;
  Timer? _parentLivePollTimer;
  bool isLiveGpsEnabled = false;
  GeoPointModel? deviceGpsLocation;
  double? deviceGpsAccuracyMeters;
  String? lastGpsUpdatedAt;
  GeoPointModel? _lastRoutedGpsPoint;

  // Canli Trafik ve Cok Kriterli Optimizasyon Hedefi ('time', 'distance', 'fuel', 'custom')
  String activeOptimizationGoal = 'time';
  String whatIfOptimizationGoal = 'distance';
  String whatIfRoadCondition = 'normal';
  double liveTrafficDelayMin = 0.0;
  String liveTrafficSource = 'traffic_estimate';

  // Sefer oncesi harita ustu 3 alternatifli KDS Rota Karar Destek katmani
  List<RouteCandidateModel> routeCandidates = const [];
  String selectedRouteCandidateId = 'fastest';
  bool _userManuallyPickedCandidate = false;

  RouteCandidateModel? get selectedRouteCandidate {
    if (routeCandidates.isEmpty) return null;
    final idx =
        routeCandidates.indexWhere((c) => c.id == selectedRouteCandidateId);
    return idx != -1 ? routeCandidates[idx] : routeCandidates.first;
  }

  RouteCandidateModel? get recommendedRouteCandidate {
    if (routeCandidates.isEmpty) return null;
    final idx = routeCandidates.indexWhere((c) => c.isRecommended);
    return idx != -1 ? routeCandidates[idx] : routeCandidates.first;
  }

  bool get shouldShowRouteCandidatesOnMap =>
      !isTripStarted &&
      !isTripCancelled &&
      activeEmergencyHospital == null &&
      mapScenarioOverlay == null &&
      routeCandidates.isNotEmpty;

  void selectRouteCandidate(String candidateId) {
    final idx = routeCandidates.indexWhere((c) => c.id == candidateId);
    if (idx == -1) return;
    final chosen = routeCandidates[idx];
    _userManuallyPickedCandidate = true;
    selectedRouteCandidateId = chosen.id;
    activeRoute = chosen.routeResult;
    activeOptimizationGoal = chosen.id == 'shortest'
        ? 'distance'
        : (chosen.id == 'eco' ? 'fuel' : 'time');
    notifyListeners();
  }

  // Uygulama ici 3B surus navigasyon durumu (dis uygulamaya cikmadan calisir)
  bool isInAppNavigationActive = false;
  bool is3dCockpitEnabled = true;
  double currentHeadingDegrees = 0.0;
  double currentSpeedKmh = 0.0;
  List<NavigationStepModel> navigationSteps = const [];

  String get activeOptimizationGoalLabel =>
      optimizationGoalLabel(activeOptimizationGoal);

  static String optimizationGoalLabel(String goal) {
    switch (goal) {
      case 'distance':
        return 'En Kısa Mesafe';
      case 'fuel':
        return 'Yakıt Tasarrufu';
      case 'custom':
        return 'Özel Ağırlık';
      case 'time':
      default:
        return 'En Hızlı Süre';
    }
  }

  String get liveTrafficBadgeText {
    if (liveTrafficDelayMin >= 1.5) {
      return 'Canlı Trafik +${liveTrafficDelayMin.toStringAsFixed(0)} dk';
    }
    return 'Trafik Akıcı';
  }

  String get serviceInviteCode => driverProfile.inviteCode;
  int get activeServiceId => driverProfile.serviceId;

  int currentTabIndex = 0;
  int parentTabIndex = 0;

  // Tarihe dayalı yoklama (YYYY-MM-DD -> {studentId: StudentDayStatus})
  DateTime selectedDate = _stripTime(DateTime.now());
  final Map<String, Map<int, StudentDayStatus>> _attendanceByDate = {};

  // Veri kaynağı durumu
  bool get useLiveBackend => _api.useLiveBackend;
  String get backendUrl => _api.baseUrl;
  bool isConnectedToBackend = false;

  // Temel varlıklar
  SchoolModel school = const SchoolModel(
    name: 'Gaziantep Anadolu Lisesi',
    address: 'Güvenevler Mah., Hoca Ahmet Yesevi Cad., Şehitkamil, Gaziantep',
    lat: 37.088579,
    lng: 37.347790,
  );
  GeoPointModel busLocation =
      const GeoPointModel(lat: 37.0812, lng: 37.3185);
  List<StudentModel> students = const [];
  List<HospitalModel> hospitals = const [];

  // Rota, Sefer Durumu, Kapasite, Engeller ve Yoklama
  int busCapacity = 16;
  OptimizeRouteResult? activeRoute;
  OptimizeRouteResult? previousRoute;
  List<List<double>> completedTrailPolyline = const [];
  List<BlockedPointModel> blockedPoints = const [];
  bool isTripStarted = false;
  bool isTripCancelled = false;
  DateTime? tripStartedAt;
  GeoPointModel _initialBusLocation =
      const GeoPointModel(lat: 37.0812, lng: 37.3185);
  bool hasPendingAttendanceChanges = false;
  String attendanceSearchQuery = '';

  // Acil Durum ve TOPSIS
  EmergencyType? selectedEmergencyType;
  int? selectedEmergencyStudentId;
  EmergencyHospitalResponse? emergencyResponse;
  HospitalRankingItem? activeEmergencyHospital;

  // Senaryo (Ne Olurdu) Analizi & Haritada Önizleme
  double weightDuration = 0.45;
  double weightDistance = 0.30;
  double weightOccupancy = 0.25;
  bool whatIfMainRoadBlocked = false;

  /// Senaryoda yolu kapatılacak durak. Boşsa ana cadde varsayılan noktası kullanılır.
  int? whatIfBlockedStopId;

  /// Senaryonun gerçek rotaya uygulanacak engel noktası.
  BlockedPointModel get whatIfScenarioPoint {
    if (!whatIfMainRoadBlocked) {
      return const BlockedPointModel(
        lat: 37.0715,
        lng: 37.3510,
        reason: 'Yoğun sabah trafiği',
        type: 'heavy_traffic',
      );
    }
    final idx = students.indexWhere((s) => s.id == whatIfBlockedStopId);
    if (idx != -1) {
      final s = students[idx];
      return BlockedPointModel(
        lat: s.lat,
        lng: s.lng,
        reason: '${s.stopName} yakınında yol kapalı',
      );
    }
    return const BlockedPointModel(
      lat: 37.0680,
      lng: 37.3520,
      reason: 'Ana cadde kapalı',
    );
  }

  void selectWhatIfBlockedStop(int? studentId) {
    whatIfBlockedStopId = studentId;
    notifyListeners();
  }

  /// Analiz edilen optimizasyon hedefini (Mesafe / Yakit / Sure / Ozel) ve varsa
  /// yol kosulunu gercek servis rotasina uygular, durak sirasini gunceller ve haritayi acar.
  Future<void> applyWhatIfToRoute() async {
    activeOptimizationGoal = whatIfOptimizationGoal;
    mapScenarioOverlay = null;
    mapScenarioTitle = null;
    scenarioAlternativePolyline = null;
    currentTabIndex = 0;
    notifyListeners();

    if (whatIfRoadCondition == 'road_closed' || whatIfMainRoadBlocked) {
      final point = whatIfScenarioPoint;
      await addBlockedPoint(
        lat: point.lat,
        lng: point.lng,
        reason: point.reason,
        type: 'road_closed',
      );
    } else if (whatIfRoadCondition == 'heavy_traffic') {
      const point = BlockedPointModel(
        lat: 37.0715,
        lng: 37.3510,
        reason: 'Yoğun sabah trafiği',
        type: 'heavy_traffic',
      );
      await addBlockedPoint(
        lat: point.lat,
        lng: point.lng,
        reason: point.reason,
        type: point.type,
      );
    } else {
      await applyAttendanceAndOptimizeRoute(recordSummaryNotification: false);
      await _recordNotification(
        target: 'okul_yonetimi',
        category: 'rota_degisimi',
        message:
            'Rota optimizasyon hedefi $activeOptimizationGoalLabel olarak uygulandı '
            '(${activeRoute?.totalDistanceKm.toStringAsFixed(1) ?? "0"} km • '
            '${activeRoute?.totalDurationMin.toStringAsFixed(1) ?? "0"} dk).',
      );
    }
  }
  String activeScenarioTitle = 'Ana Cadde Kapalı';
  WhatIfResponse? whatIfResponse;
  WhatIfResponse? mapScenarioOverlay;
  String? mapScenarioTitle;
  bool mapScenarioRoadBlocked = false;
  List<List<double>>? scenarioAlternativePolyline;
  List<HospitalRankingItem> whatIfTopsisPreview = const [];

  // Bildirim Geçmişi
  List<NotificationItemModel> notifications = const [];
  String notificationFilter = 'tumu';
  int _localNotificationId = 100;

  bool get isLoggedIn => currentRole != null;
  bool get isEmergencyModeActive => activeEmergencyHospital != null;
  bool get isSelectedDateToday => isSameDay(selectedDate, DateTime.now());
  bool get hasPassedRoute =>
      completedTrailPolyline.length >= 2 ||
      ((busLocation.lat - _initialBusLocation.lat).abs() > 1e-5 ||
          (busLocation.lng - _initialBusLocation.lng).abs() > 1e-5);

  static DateTime _stripTime(DateTime d) => DateTime(d.year, d.month, d.day);

  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static String dateKey(DateTime d) {
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '${d.year}-$m-$day';
  }

  /// Takvim şeridi için bugünden itibaren 5 gün (+ özel seçilen tarih).
  List<DateTime> get quickDates {
    final today = _stripTime(DateTime.now());
    final list = List<DateTime>.generate(
      5,
      (i) => today.add(Duration(days: i)),
    );
    if (!list.any((d) => isSameDay(d, selectedDate))) {
      list.add(selectedDate);
      list.sort();
    }
    return list;
  }

  static String formatShortTurkishDate(DateTime date) {
    const months = [
      'Oca',
      'Şub',
      'Mar',
      'Nis',
      'May',
      'Haz',
      'Tem',
      'Ağu',
      'Eyl',
      'Eki',
      'Kas',
      'Ara',
    ];
    return '${date.day} ${months[date.month - 1]}';
  }

  static String formatWeekdayLabel(DateTime date) {
    final today = _stripTime(DateTime.now());
    if (isSameDay(date, today)) return 'Bugün';
    if (isSameDay(date, today.add(const Duration(days: 1)))) return 'Yarın';
    const days = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
    return days[date.weekday - 1];
  }

  StudentDayStatus getStudentDayStatus(int studentId, [DateTime? date]) {
    final key = dateKey(date ?? selectedDate);
    final byStudent = _attendanceByDate[key];
    if (byStudent != null && byStudent.containsKey(studentId)) {
      return byStudent[studentId]!;
    }
    final idx = students.indexWhere((s) => s.id == studentId);
    if (idx != -1 && isSameDay(date ?? selectedDate, DateTime.now())) {
      final st = students[idx];
      return StudentDayStatus(
        attending: st.attending,
        absenceScope: st.absenceScope,
        boarded: st.boarded,
        boardedTime: st.boardedTime,
      );
    }
    return const StudentDayStatus();
  }

  int get attendingCount => students
      .where((s) => getStudentDayStatus(s.id, selectedDate).attending)
      .length;

  int get absentCount => students.length - attendingCount;

  Set<int> get skippedStudentIdSet => students
      .where((s) => !getStudentDayStatus(s.id, selectedDate).attending)
      .map((s) => s.id)
      .toSet();

  Set<int> get boardedStudentIdSet => students
      .where((s) => getStudentDayStatus(s.id, selectedDate).boarded)
      .map((s) => s.id)
      .toSet();

  /// Rota sırasına göre henüz alınmamış (bekleyen) aktif öğrenciler.
  List<StudentModel> get pendingStudentsInOrder {
    final orderedIds = activeRoute?.orderedStopIds ??
        students.map((s) => s.id).toList();
    final result = <StudentModel>[];
    for (final id in orderedIds) {
      final status = getStudentDayStatus(id, selectedDate);
      if (status.attending && !status.boarded) {
        final idx = students.indexWhere((s) => s.id == id);
        if (idx != -1) result.add(students[idx]);
      }
    }
    return result;
  }

  /// İki nokta arasındaki pusula yön açısını (0..360 derece) hesaplar.
  static double computeBearingDegrees(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    final phi1 = lat1 * (math.pi / 180.0);
    final phi2 = lat2 * (math.pi / 180.0);
    final dLambda = (lng2 - lng1) * (math.pi / 180.0);
    final y = math.sin(dLambda) * math.cos(phi2);
    final x = math.cos(phi1) * math.sin(phi2) -
        math.sin(phi1) * math.cos(phi2) * math.cos(dLambda);
    final brng = math.atan2(y, x) * (180.0 / math.pi);
    return (brng + 360.0) % 360.0;
  }

  /// Aktif rota çizgisi üzerinde servisin baktığı ileri yön açısını bulur.
  double computeForwardRouteBearing() {
    final poly = activeEmergencyHospital?.polyline ?? activeRoute?.polyline;
    if (poly == null || poly.length < 2) return currentHeadingDegrees;
    var bestIdx = 0;
    var bestDist = double.infinity;
    for (var i = 0; i < poly.length; i++) {
      final d = computeDistanceMeters(
        busLocation.lat,
        busLocation.lng,
        poly[i][0],
        poly[i][1],
      );
      if (d < bestDist) {
        bestDist = d;
        bestIdx = i;
      }
    }
    for (var j = bestIdx + 1; j < poly.length; j++) {
      final dAhead = computeDistanceMeters(
        busLocation.lat,
        busLocation.lng,
        poly[j][0],
        poly[j][1],
      );
      if (dAhead >= 25.0) {
        return computeBearingDegrees(
          busLocation.lat,
          busLocation.lng,
          poly[j][0],
          poly[j][1],
        );
      }
    }
    final last = poly.last;
    return computeBearingDegrees(
      busLocation.lat,
      busLocation.lng,
      last[0],
      last[1],
    );
  }

  /// Aracın önündeki sıradaki dönüş adımını bulur.
  NavigationStepModel? get currentNavigationStep {
    if (navigationSteps.isEmpty) return null;
    for (final step in navigationSteps) {
      final dist = computeDistanceMeters(
        busLocation.lat,
        busLocation.lng,
        step.lat,
        step.lng,
      );
      if (dist >= 18.0 || step.maneuverKey == 'arrive') {
        return step;
      }
    }
    return navigationSteps.last;
  }

  String get currentTurnDistanceLabel {
    final step = currentNavigationStep;
    if (step == null) return '';
    final d = computeDistanceMeters(
      busLocation.lat,
      busLocation.lng,
      step.lat,
      step.lng,
    );
    if (d < 1000) return '${(d / 10).round() * 10} m';
    return '${(d / 1000.0).toStringAsFixed(1)} km';
  }

  void toggle3dCockpitMode() {
    is3dCockpitEnabled = !is3dCockpitEnabled;
    if (is3dCockpitEnabled) {
      currentHeadingDegrees = computeForwardRouteBearing();
    }
    notifyListeners();
  }

  Future<void> refreshInAppNavigationSteps() async {
    final emergency = activeEmergencyHospital;
    if (emergency != null) {
      final idx = hospitals.indexWhere((h) => h.id == emergency.hospitalId);
      if (idx != -1) {
        final h = hospitals[idx];
        navigationSteps = await _api.fetchInAppNavigationSteps(
          origin: busLocation,
          destinations: [GeoPointModel(lat: h.lat, lng: h.lng)],
          targetLabel: h.name,
        );
        currentHeadingDegrees = computeForwardRouteBearing();
        notifyListeners();
        return;
      }
    }

    final targets = <GeoPointModel>[];
    String label = school.name;
    final next = nextPendingStudent;
    if (next != null) {
      targets.add(GeoPointModel(lat: next.lat, lng: next.lng));
      label = next.stopName;
      for (final st in pendingStudentsInOrder) {
        if (st.id != next.id && targets.length < 5) {
          targets.add(GeoPointModel(lat: st.lat, lng: st.lng));
        }
      }
    }
    targets.add(GeoPointModel(lat: school.lat, lng: school.lng));

    navigationSteps = await _api.fetchInAppNavigationSteps(
      origin: busLocation,
      destinations: targets,
      targetLabel: label,
    );
    currentHeadingDegrees = computeForwardRouteBearing();
    notifyListeners();
  }

  /// İki koordinat arasındaki gerçek kuş uçuşu mesafeyi metre cinsinden hesaplar.
  static double computeDistanceMeters(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const earthRadiusMeters = 6371000.0;
    final dLat = (lat2 - lat1) * (math.pi / 180.0);
    final dLng = (lng2 - lng1) * (math.pi / 180.0);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * (math.pi / 180.0)) *
            math.cos(lat2 * (math.pi / 180.0)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusMeters * c;
  }

  double? distanceMetersToStudent(int studentId) {
    final idx = students.indexWhere((s) => s.id == studentId);
    if (idx == -1) return null;
    final st = students[idx];
    return computeDistanceMeters(
      busLocation.lat,
      busLocation.lng,
      st.lat,
      st.lng,
    );
  }

  /// Yakınlık tabanlı sıra öne çekme eşiği (metre).
  /// Servis bir durağın 450 metre yakınına girdiğinde o öğrenci otomatik öne gelir;
  /// daha uzaktayken KDS rota sırasındaki ilk bekleyen durak hedef kalır.
  static const double dynamicStopFocusThresholdMeters = 450.0;

  /// Sıradaki alınacak öğrenci durağı.
  /// Canlı GPS aktifken servis herhangi bir bekleyen durağın 450 metre yakınına girdiğinde
  /// o öğrenciyi otomatik öne getirir; uzaktayken KDS rota sırasındaki ilk durağı korur.
  StudentModel? get nextPendingStudent {
    final pending = pendingStudentsInOrder;
    if (pending.isEmpty) return null;
    if (isLiveGpsEnabled && deviceGpsLocation != null) {
      var nearest = pending.first;
      var bestMeters = computeDistanceMeters(
        busLocation.lat,
        busLocation.lng,
        nearest.lat,
        nearest.lng,
      );
      for (var i = 1; i < pending.length; i++) {
        final cand = pending[i];
        final d = computeDistanceMeters(
          busLocation.lat,
          busLocation.lng,
          cand.lat,
          cand.lng,
        );
        if (d < bestMeters) {
          bestMeters = d;
          nearest = cand;
        }
      }
      if (bestMeters <= dynamicStopFocusThresholdMeters) {
        return nearest;
      }
    }
    return pending.first;
  }

  /// Sıradaki öğrenci durağına olan anlık gerçek mesafe (metre).
  double? get distanceToNextStudentMeters {
    final next = nextPendingStudent;
    if (next == null) return null;
    return computeDistanceMeters(
      busLocation.lat,
      busLocation.lng,
      next.lat,
      next.lng,
    );
  }

  /// Canlı GPS açıkken servis durağa 220 metre veya daha yakınsa tek tuş Alındı aktif olur.
  /// Simülasyon/test modunda (canlı GPS kapalıyken) doğrudan aktif kalır.
  bool get isBoardingUnlockedByProximity {
    if (!isLiveGpsEnabled || deviceGpsLocation == null) return true;
    final dist = distanceToNextStudentMeters;
    if (dist == null) return false;
    return dist <= boardingProximityThresholdMeters;
  }

  String? get nextStudentDistanceLabel {
    final dist = distanceToNextStudentMeters;
    if (dist == null) return null;
    if (dist < 1000) return '${dist.round()} m';
    return '${(dist / 1000.0).toStringAsFixed(1)} km';
  }

  /// Birim testlerinde canlı GPS yakınlık ve otomatik en yakın öğrenci seçimini doğrular.
  void simulateLiveGpsPositionForTest({
    required double lat,
    required double lng,
    double accuracy = 10.0,
  }) {
    final pt = GeoPointModel(lat: lat, lng: lng);
    isLiveGpsEnabled = true;
    deviceGpsLocation = pt;
    deviceGpsAccuracyMeters = accuracy;
    busLocation = pt;
    notifyListeners();
  }

  /// Sıradaki durağın rota üzerindeki 1 tabanlı sırası.
  int? get nextPendingStopOrder {
    final next = nextPendingStudent;
    final route = activeRoute;
    if (next == null || route == null) return null;
    final idx = route.orderedStopIds.indexOf(next.id);
    return idx >= 0 ? idx + 1 : null;
  }

  /// Henüz servise binmemiş aktif öğrenci durak sayısı.
  int get remainingStopCount => pendingStudentsInOrder.length;

  /// Belirli bir öğrenciye servisin kaç durak sonra geleceğini döndürür.
  /// (1 = sıradaki durak, 2 = 2 durak sonra, 0 = gelmeyecek veya bindi).
  int getStopsAwayForStudent(int studentId) {
    final status = getStudentDayStatus(studentId, selectedDate);
    if (!status.attending || status.boarded) return 0;
    final idx = pendingStudentsInOrder.indexWhere((s) => s.id == studentId);
    return idx >= 0 ? idx + 1 : 0;
  }

  /// Belirli bir öğrenci için gerçek yol/OSRM bacaklarına dayalı tahmini geliş süresi (dk).
  double getEtaMinutesForStudent(int studentId) {
    final route = activeRoute;
    if (route == null) return 0;
    final status = getStudentDayStatus(studentId, selectedDate);
    if (!status.attending || status.boarded) return 0;

    final stopsAway = getStopsAwayForStudent(studentId);
    if (stopsAway <= 0) return 0;

    final rawEta = route.stopEtaMinutes[studentId];
    if (rawEta != null) {
      // Önceki binen öğrencilerin geride bırakılan süresini düş
      var elapsedMin = 0.0;
      for (final id in route.orderedStopIds) {
        if (id == studentId) break;
        if (getStudentDayStatus(id, selectedDate).boarded) {
          final boardedEta = route.stopEtaMinutes[id];
          if (boardedEta != null && boardedEta > elapsedMin) {
            elapsedMin = boardedEta;
          }
        }
      }
      final remaining = rawEta - elapsedMin;
      return ((remaining.clamp(1.0, route.totalDurationMin)) * 10).round() /
          10.0;
    }

    // Yedek hesaplama (backend stop_eta_minutes dönmediyse)
    final totalPending = pendingStudentsInOrder.length;
    if (totalPending <= 0) return 0;
    final estimated = (estimatedSchoolArrivalMin * stopsAway) / (totalPending + 1);
    return ((estimated.clamp(1.0, route.totalDurationMin)) * 10).round() / 10.0;
  }

  /// Belirli bir öğrenci için tahmini varış saatini `SS:DD` formatında döndürür.
  String getArrivalClockForStudent(int studentId) {
    final eta = getEtaMinutesForStudent(studentId);
    final arrival = DateTime.now().add(Duration(seconds: (eta * 60).round()));
    final hh = arrival.hour.toString().padLeft(2, '0');
    final mm = arrival.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  /// Kalan tahmini mesafe (gerçek yol uzunluğuna göre, binen duraklar düşülür).
  double get remainingDistanceKm {
    final route = activeRoute;
    if (route == null) return 0;
    if (route.stopDistanceKm.isNotEmpty) {
      var coveredKm = 0.0;
      for (final id in route.orderedStopIds) {
        if (getStudentDayStatus(id, selectedDate).boarded) {
          final d = route.stopDistanceKm[id];
          if (d != null && d > coveredKm) coveredKm = d;
        }
      }
      final rem = (route.totalDistanceKm - coveredKm).clamp(0.4, route.totalDistanceKm);
      return (rem * 10).round() / 10.0;
    }
    final total = attendingCount;
    if (total <= 0) return route.totalDistanceKm;
    final ratio = (remainingStopCount + 1) / (total + 1);
    return ((route.totalDistanceKm * ratio) * 10).round() / 10.0;
  }

  /// Okula tahmini kalan varış süresi (gerçek yol süresine göre).
  double get estimatedSchoolArrivalMin {
    final route = activeRoute;
    if (route == null) return 0;
    if (route.stopEtaMinutes.isNotEmpty) {
      var elapsedMin = 0.0;
      for (final id in route.orderedStopIds) {
        if (getStudentDayStatus(id, selectedDate).boarded) {
          final e = route.stopEtaMinutes[id];
          if (e != null && e > elapsedMin) elapsedMin = e;
        }
      }
      final rem =
          (route.totalDurationMin - elapsedMin).clamp(1.0, route.totalDurationMin);
      return (rem * 10).round() / 10.0;
    }
    final total = attendingCount;
    if (total <= 0) return route.totalDurationMin;
    final ratio = (remainingStopCount + 1) / (total + 1);
    return ((route.totalDurationMin * ratio) * 10).round() / 10.0;
  }

  StudentModel? get selectedEmergencyStudent {
    if (selectedEmergencyStudentId == null) return null;
    final idx = students.indexWhere((s) => s.id == selectedEmergencyStudentId);
    return idx == -1 ? null : students[idx];
  }

  StudentModel? get loggedInStudent {
    if (loggedInStudentId == null) return null;
    final idx = students.indexWhere((s) => s.id == loggedInStudentId);
    return idx == -1 ? null : students[idx];
  }

  int get stopsAwayForLoggedInStudent {
    final student = loggedInStudent;
    if (student == null) return 0;
    return getStopsAwayForStudent(student.id);
  }

  double get estimatedPickupMinutesForLoggedInStudent {
    final student = loggedInStudent;
    if (student == null) return 0;
    return getEtaMinutesForStudent(student.id);
  }

  String get estimatedPickupClockForLoggedInStudent {
    final student = loggedInStudent;
    if (student == null) return '--:--';
    return getArrivalClockForStudent(student.id);
  }

  List<StudentModel> get filteredStudents {
    final q = attendanceSearchQuery.trim().toLowerCase();
    if (q.isEmpty) return students;
    return students
        .where(
          (s) =>
              s.name.toLowerCase().contains(q) ||
              s.stopName.toLowerCase().contains(q),
        )
        .toList();
  }

  List<NotificationItemModel> get filteredNotifications {
    if (notificationFilter == 'tumu') return notifications;
    return notifications
        .where((n) => n.category == notificationFilter)
        .toList();
  }

  List<NotificationItemModel> get parentNotifications {
    return notifications.where((n) {
      final isParentTarget = n.target == 'veli' || n.target == 'hepsi';
      if (!isParentTarget) return false;
      if (n.studentId == null) return true;
      return n.studentId == loggedInStudentId;
    }).toList();
  }

  Future<void> initialize() async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();

    try {
      final bundle = await _api.loadInitialData();
      school = bundle.school;
      busLocation = bundle.busLocation;
      _initialBusLocation = bundle.busLocation;
      students = bundle.students;
      hospitals = bundle.hospitals;
      activeRoute = bundle.initialRoute;
      whatIfResponse = bundle.initialWhatIf;
      notifications = List<NotificationItemModel>.from(bundle.notifications);
      isConnectedToBackend = bundle.fromBackend;

      final todayKey = dateKey(selectedDate);
      _attendanceByDate[todayKey] = {
        for (final s in students)
          s.id: StudentDayStatus(
            attending: s.attending,
            absenceScope: s.absenceScope,
            boarded: s.boarded,
            boardedTime: s.boardedTime,
          ),
      };
      _refreshWhatIfTopsisPreview();
      await _refreshRouteCandidates(
        preserveCurrentActiveRoute: !useLiveBackend,
      );
    } catch (e) {
      errorMessage = 'Veriler yüklenirken sorun oluştu: $e';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Seçili yoklama tarihini değiştirir ve o güne göre rotayı yeniler.
  Future<void> selectDate(DateTime date) async {
    final clean = _stripTime(date);
    if (isSameDay(clean, selectedDate)) return;
    selectedDate = clean;
    _syncStudentsWithSelectedDate();
    notifyListeners();
    await applyAttendanceAndOptimizeRoute(recordSummaryNotification: false);
  }

  void _syncStudentsWithSelectedDate() {
    students = students.map((s) {
      final st = getStudentDayStatus(s.id, selectedDate);
      return s.copyWith(
        attending: st.attending,
        absenceScope: st.absenceScope,
        boarded: st.boarded,
        boardedTime: st.boardedTime,
        clearBoardedTime: !st.boarded,
      );
    }).toList();
  }

  @override
  void dispose() {
    _gpsSubscription?.cancel();
    _parentLivePollTimer?.cancel();
    super.dispose();
  }

  void _applyServiceSnapshot(
    LiveServiceSnapshot snap, {
    bool updateStudents = true,
  }) {
    driverProfile = driverProfile.copyWith(
      serviceId: snap.serviceId,
      inviteCode: snap.inviteCode,
      name: snap.driverName,
      plate: snap.plate,
      phone: snap.driverPhone,
      schoolPhone: snap.schoolPhone,
    );
    busCapacity = snap.capacity;
    school = snap.school;
    busLocation = snap.busLocation;
    if (snap.gpsAccuracy != null) {
      deviceGpsAccuracyMeters = snap.gpsAccuracy;
    }
    if (snap.gpsUpdatedAt != null) {
      lastGpsUpdatedAt = snap.gpsUpdatedAt;
    }
    isTripStarted = snap.isTripActive;
    if (updateStudents && snap.students.isNotEmpty) {
      students = snap.students;
      final todayKey = dateKey(selectedDate);
      _attendanceByDate[todayKey] = {
        for (final s in students)
          s.id: StudentDayStatus(
            attending: s.attending,
            absenceScope: s.absenceScope,
            boarded: s.boarded,
            boardedTime: s.boardedTime,
          ),
      };
    }
    if (snap.notifications.isNotEmpty) {
      notifications = snap.notifications;
    }
  }

  /// Şoför girişi (senkron yerel doğrulama + arka planda canlı sunucu eşitleme).
  String? loginAsDriver({
    required String plateOrCode,
    required String pin,
    int? capacity,
    SchoolModel? targetSchool,
  }) {
    final normalized = plateOrCode.replaceAll(' ', '').toUpperCase();
    final digits = _digitsOnly(plateOrCode);
    final driverPhoneDigits = _digitsOnly(driverProfile.phone);

    final matchedPin = _registeredDriverPins[normalized] ??
        (digits.isNotEmpty && digits == driverPhoneDigits
            ? (_registeredDriverPins[
                    driverProfile.plate.replaceAll(' ', '').toUpperCase()] ??
                '1234')
            : null);

    if (matchedPin == null) {
      return 'Bu plaka veya telefon sistemde kayıtlı değil.';
    }
    if (pin.trim() != matchedPin) {
      return 'Şifre hatalı.';
    }
    if (capacity != null && capacity >= 4 && capacity <= 55) {
      busCapacity = capacity;
    }
    final schoolChanged = targetSchool != null &&
        (targetSchool.name != school.name ||
            targetSchool.lat != school.lat ||
            targetSchool.lng != school.lng);
    if (schoolChanged) {
      school = targetSchool;
    }

    _stopParentLiveSync();
    currentRole = UserRole.driver;
    loggedInStudentId = null;
    currentTabIndex = 0;
    notifyListeners();

    if (schoolChanged) {
      applyAttendanceAndOptimizeRoute(recordSummaryNotification: false);
    }
    return null;
  }

  /// Canlı sunucu destekli şoför girişi.
  Future<String?> loginDriverAccount({
    required String plateOrPhone,
    required String pin,
  }) async {
    if (useLiveBackend && isConnectedToBackend) {
      final remote = await _api.loginDriverRemote(
        plateOrPhone: plateOrPhone,
        pin: pin,
      );
      if (remote != null) {
        _applyServiceSnapshot(remote);
        _registeredDriverPins[
                remote.plate.replaceAll(' ', '').toUpperCase()] =
            pin.trim();
        _stopParentLiveSync();
        currentRole = UserRole.driver;
        loggedInStudentId = null;
        currentTabIndex = 0;
        notifyListeners();
        await applyAttendanceAndOptimizeRoute(recordSummaryNotification: false);
        return null;
      }
    }
    return loginAsDriver(plateOrCode: plateOrPhone, pin: pin);
  }

  /// Yeni şoför ve servis hesabı oluşturur, davet kodu üretir ve oturum açar.
  Future<String?> registerDriverAccount({
    required String driverName,
    required String plate,
    required String driverPhone,
    required String pin,
    required int capacity,
    required SchoolModel targetSchool,
  }) async {
    final cleanName = driverName.trim();
    final cleanPlate = plate.trim().toUpperCase();
    final cleanPhone = driverPhone.trim();
    final cleanPin = pin.trim();
    if (cleanName.length < 2 || cleanPlate.length < 4 || cleanPhone.length < 7) {
      return 'Ad, plaka ve telefon alanlarını eksiksiz doldurun.';
    }
    if (cleanPin.length < 4) {
      return 'En az 4 haneli bir şifre belirleyin.';
    }

    final remote = await _api.registerDriverRemote(
      driverName: cleanName,
      plate: cleanPlate,
      driverPhone: cleanPhone,
      pin: cleanPin,
      capacity: capacity,
      school: targetSchool,
    );

    final normPlate = cleanPlate.replaceAll(' ', '');
    _registeredDriverPins[normPlate] = cleanPin;

    if (remote != null) {
      _applyServiceSnapshot(remote, updateStudents: true);
      if (remote.students.isEmpty) {
        students = const [];
        activeRoute = null;
      }
    } else {
      final codeNum = 1000 + (DateTime.now().millisecondsSinceEpoch % 9000);
      driverProfile = DriverProfileModel(
        name: cleanName,
        plate: cleanPlate,
        phone: cleanPhone,
        schoolPhone: driverProfile.schoolPhone,
        serviceId: driverProfile.serviceId + 1,
        inviteCode: 'GS-$codeNum',
      );
      busCapacity = capacity.clamp(4, 55);
      school = targetSchool;
    }

    _stopParentLiveSync();
    currentRole = UserRole.driver;
    loggedInStudentId = null;
    currentTabIndex = 0;
    notifyListeners();
    if (students.isNotEmpty) {
      await applyAttendanceAndOptimizeRoute(recordSummaryNotification: false);
    }
    return null;
  }

  /// Davet koduna ait servis ve okul bilgisini doğrular.
  Future<({String plate, String schoolName})?> lookupInviteCode(
    String code,
  ) async {
    final norm = code.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    if (norm.isEmpty) return null;
    final remote = await _api.lookupInviteCodeRemote(code);
    if (remote != null) {
      return (plate: remote.plate, schoolName: remote.school.name);
    }
    final localNorm =
        serviceInviteCode.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    if (norm == localNorm || norm == 'GS2742') {
      return (plate: driverProfile.plate, schoolName: school.name);
    }
    return null;
  }

  /// Veli servis davet kodu ve harita/GPS ev durağı ile kayıt olur, öğrenci otomatik servise atanır.
  Future<String?> registerParentWithInviteCode({
    required String inviteCode,
    required String studentName,
    required String parentName,
    required String parentPhone,
    required String pin,
    required String stopName,
    required double lat,
    required double lng,
    String bloodType = 'A Rh+',
    List<String> healthTags = const [],
    String healthNote = '',
  }) async {
    if (studentName.trim().length < 2 || stopName.trim().length < 2) {
      return 'Öğrenci adı ve ev durağı bilgisi zorunludur.';
    }
    if (_digitsOnly(parentPhone).length < 7) {
      return 'Geçerli bir cep telefonu numarası girin.';
    }
    if (pin.trim().length < 4) {
      return 'En az 4 haneli bir şifre belirleyin.';
    }

    final remote = await _api.registerParentRemote(
      inviteCode: inviteCode,
      studentName: studentName.trim(),
      parentName: parentName.trim(),
      parentPhone: parentPhone.trim(),
      pin: pin.trim(),
      stopName: stopName.trim(),
      lat: lat,
      lng: lng,
      bloodType: bloodType,
      healthTags: healthTags,
      healthNote: healthNote,
    );

    if (remote != null) {
      _applyServiceSnapshot(remote.service, updateStudents: false);
      final exists = students.any((s) => s.id == remote.student.id);
      students = exists
          ? students
              .map((s) => s.id == remote.student.id ? remote.student : s)
              .toList()
          : [...students, remote.student];
      _activatedParentPasswords[remote.student.studentCode] = pin.trim();
      currentRole = UserRole.parent;
      loggedInStudentId = remote.student.id;
      parentTabIndex = 0;
      notifyListeners();
      await applyAttendanceAndOptimizeRoute(recordSummaryNotification: false);
      _startParentLiveSync();
      return null;
    }

    // Yerel davet kodu dogrulamasi
    final matched = await lookupInviteCode(inviteCode);
    if (matched == null) {
      return 'Servis davet kodu geçersiz. Şoförünüzden güncel kodu alın.';
    }
    if (students.length >= busCapacity) {
      return 'Bu servisin koltuk kapasitesi dolu.';
    }

    final err = await addStudent(
      name: studentName.trim(),
      stopName: stopName.trim(),
      lat: lat,
      lng: lng,
      parentName: parentName.trim(),
      parentPhone: parentPhone.trim(),
      bloodType: bloodType,
      healthTags: healthTags,
      healthNote: healthNote,
      parentPin: pin.trim(),
    );
    if (err != null) return err;

    final created = students.last;
    _activatedParentPasswords[created.studentCode] = pin.trim();
    currentRole = UserRole.parent;
    loggedInStudentId = created.id;
    parentTabIndex = 0;
    notifyListeners();
    _startParentLiveSync();
    return null;
  }

  /// Şoför profil bilgilerini günceller.
  Future<void> updateDriverProfile({
    String? name,
    String? phone,
    String? schoolPhone,
  }) async {
    driverProfile = driverProfile.copyWith(
      name: name?.trim().isNotEmpty == true ? name!.trim() : null,
      phone: phone?.trim().isNotEmpty == true ? phone!.trim() : null,
      schoolPhone:
          schoolPhone?.trim().isNotEmpty == true ? schoolPhone!.trim() : null,
    );
    notifyListeners();
    await _api.updateServiceSettingsRemote(activeServiceId, {
      if (name != null) 'driver_name': driverProfile.name,
      if (phone != null) 'driver_phone': driverProfile.phone,
      if (schoolPhone != null) 'school_phone': driverProfile.schoolPhone,
    });
  }

  /// Otobüs kapasitesini günceller.
  void updateBusCapacity(int capacity) {
    final minCap = math.max(4, students.length);
    final clamped = capacity.clamp(minCap, 55);
    if (clamped == busCapacity) return;
    busCapacity = clamped;
    notifyListeners();
    _api.updateServiceSettingsRemote(activeServiceId, {'capacity': busCapacity});
  }

  /// Hedef okulu günceller ve yeni gerçek okul rotasını hesaplar.
  Future<void> selectTargetSchool(SchoolModel targetSchool) async {
    if (targetSchool.name == school.name &&
        targetSchool.lat == school.lat &&
        targetSchool.lng == school.lng) {
      return;
    }
    school = targetSchool;
    notifyListeners();
    await _api.updateServiceSettingsRemote(activeServiceId, {
      'school': targetSchool.toJson(),
    });
    await applyAttendanceAndOptimizeRoute(recordSummaryNotification: false);
  }

  /// Servis listesine yeni öğrenci ekler/atar ve gerçek yol rotasını günceller.
  Future<String?> addStudent({
    required String name,
    required String stopName,
    required double lat,
    required double lng,
    String parentName = '',
    String parentPhone = '',
    String studentCode = '',
    String bloodType = 'A Rh+',
    List<String> healthTags = const [],
    String healthNote = '',
    String parentPin = '1234',
  }) async {
    final cleanName = name.trim();
    final cleanStop = stopName.trim();
    final cleanParentName = parentName.trim();
    final cleanParentPhone = parentPhone.trim();
    final cleanStudentCode = studentCode.trim();

    if (cleanName.isEmpty || cleanStop.isEmpty) {
      return 'Öğrenci adı ve durak adını girin.';
    }
    if (students.length >= busCapacity) {
      return 'Otobüs kapasitesi dolu ($busCapacity kişilik).';
    }

    final remoteCreated = await _api.createStudentRemote(
      name: cleanName,
      stopName: cleanStop,
      lat: lat,
      lng: lng,
      parentName: cleanParentName,
      parentPhone: cleanParentPhone,
      studentCode: cleanStudentCode,
      parentPin: parentPin,
      serviceId: activeServiceId,
    );

    var nextId = 1;
    for (final s in students) {
      if (s.id >= nextId) nextId = s.id + 1;
    }

    final newStudent = remoteCreated ??
        StudentModel(
          id: nextId,
          name: cleanName,
          stopName: cleanStop,
          lat: lat,
          lng: lng,
          attending: true,
          customStudentCode:
              cleanStudentCode.isNotEmpty ? cleanStudentCode : null,
          parentName: cleanParentName.isNotEmpty ? cleanParentName : null,
          customParentPhone:
              cleanParentPhone.isNotEmpty ? cleanParentPhone : null,
          emergencyContactPhone: cleanParentPhone,
          bloodType: bloodType,
          healthTags: healthTags,
          healthNote: healthNote,
        );

    if (parentPin.trim().isNotEmpty) {
      _activatedParentPasswords[newStudent.studentCode] = parentPin.trim();
    }

    students = [...students, newStudent];
    final key = dateKey(selectedDate);
    final dayMap = _attendanceByDate.putIfAbsent(key, () => {});
    dayMap[newStudent.id] = const StudentDayStatus(attending: true);
    isTripCancelled = false;
    notifyListeners();

    await _recordNotification(
      target: 'okul_yonetimi',
      category: 'rota_degisimi',
      studentId: newStudent.id,
      message: '$cleanName, $cleanStop durağı ile servise atandı.',
    );

    await applyAttendanceAndOptimizeRoute(recordSummaryNotification: false);
    return null;
  }

  /// Öğrencinin ev durağı konumunu günceller ve rotayı yeniden optimize eder.
  Future<void> updateStudentStopLocation({
    required int studentId,
    required String stopName,
    required double lat,
    required double lng,
  }) async {
    final idx = students.indexWhere((s) => s.id == studentId);
    if (idx == -1) return;
    final cleanStop = stopName.trim().isEmpty
        ? students[idx].stopName
        : stopName.trim();
    final updated = List<StudentModel>.from(students);
    updated[idx] = updated[idx].copyWith(
      stopName: cleanStop,
      lat: lat,
      lng: lng,
    );
    students = updated;
    notifyListeners();

    await _api.updateStudentRemote(studentId, {
      'stop_name': cleanStop,
      'lat': lat,
      'lng': lng,
    });
    await _recordNotification(
      target: 'okul_yonetimi',
      category: 'rota_degisimi',
      studentId: studentId,
      message: '${updated[idx].name} ev durağı $cleanStop olarak güncellendi.',
    );
    await applyAttendanceAndOptimizeRoute(recordSummaryNotification: false);
  }

  /// Öğrenciyi servis listesinden tamamen çıkarır ve daha kısa güzergahı hesaplar.
  Future<void> removeStudent(int studentId) async {
    final idx = students.indexWhere((s) => s.id == studentId);
    if (idx == -1) return;

    final removed = students[idx];
    students = students.where((s) => s.id != studentId).toList();
    for (final dayMap in _attendanceByDate.values) {
      dayMap.remove(studentId);
    }
    _syncBusLocationToBoardedProgress();
    notifyListeners();
    await _api.deleteStudentRemote(studentId);

    await _recordNotification(
      target: 'okul_yonetimi',
      category: 'durak_atlama',
      message:
          '${removed.name} (${removed.stopName}) servis listesinden çıkarıldı.',
    );

    await applyAttendanceAndOptimizeRoute(recordSummaryNotification: false);
  }

  /// Veli/Öğrenci girişi.
  String? loginAsParent({
    required String studentCodeOrPhone,
    required String pin,
  }) {
    final student = _findRegisteredStudent(studentCodeOrPhone);
    if (student == null) {
      return 'Öğrenci numarası veya telefon kayıtlı değil.';
    }
    final expectedPin =
        _activatedParentPasswords[student.studentCode] ?? '1234';
    if (pin.trim() != expectedPin) {
      return 'Şifre hatalı.';
    }
    currentRole = UserRole.parent;
    loggedInStudentId = student.id;
    parentTabIndex = 0;
    notifyListeners();
    _startParentLiveSync();
    return null;
  }

  /// Canlı sunucu destekli veli girişi.
  Future<String?> loginParentAccount({
    required String phoneOrCode,
    required String pin,
  }) async {
    if (useLiveBackend && isConnectedToBackend) {
      final remote = await _api.loginParentRemote(
        phoneOrCode: phoneOrCode,
        pin: pin,
      );
      if (remote != null) {
        _applyServiceSnapshot(remote.service, updateStudents: false);
        final exists = students.any((s) => s.id == remote.student.id);
        if (!exists) {
          students = [...students, remote.student];
        }
        currentRole = UserRole.parent;
        loggedInStudentId = remote.student.id;
        parentTabIndex = 0;
        notifyListeners();
        _startParentLiveSync();
        return null;
      }
    }
    return loginAsParent(studentCodeOrPhone: phoneOrCode, pin: pin);
  }

  /// Kapalı sistem hesap doğrulama.
  String? activateRegisteredParent({
    required String studentCode,
    required String parentPhone,
    required String newPin,
  }) {
    final cleanCode = studentCode.trim();
    final cleanPhone = _digitsOnly(parentPhone);

    StudentModel? matched;
    for (final s in students) {
      if (s.studentCode == cleanCode &&
          _digitsOnly(s.parentPhone) == cleanPhone) {
        matched = s;
        break;
      }
    }

    if (matched == null) {
      return 'Öğrenci numarası ve veli telefonu servis kayıtlarıyla eşleşmedi. '
          'Servis listesinde olmayan kişiler kayıt olamaz; lütfen okul yönetimiyle iletişime geçin.';
    }
    if (newPin.trim().length < 4) {
      return 'Lütfen en az 4 karakterli bir şifre belirleyin.';
    }

    _activatedParentPasswords[matched.studentCode] = newPin.trim();
    currentRole = UserRole.parent;
    loggedInStudentId = matched.id;
    parentTabIndex = 0;
    notifyListeners();
    return null;
  }

  /// Telefonun gercek GPS sensorunden taze yuksek dogruluklu konum okur ve
  /// surekli canli GPS akisini baslatip sunucuya gonderir.
  Future<String?> updateBusLocationFromGps({bool startStream = true}) async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return 'Konum servisi kapalı. Telefon ayarlarından konumu açın.';
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return 'Konum izni verilmedi.';
      }

      // Bayat getLastKnownPosition yerine dogrudan taze yuksek dogruluklu GPS al!
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          timeLimit: Duration(seconds: 12),
        ),
      );

      await _handleFreshGpsPosition(pos, forceRouteRefresh: true);
      if (startStream) {
        startLiveGpsStream();
      }
      return null;
    } catch (_) {
      return 'GPS sinyali alınamadı. Açık alanda tekrar deneyin.';
    }
  }

  /// Herhangi bir form veya harita secici icin cihazin anlik taze GPS noktasini dondurur.
  Future<({GeoPointModel point, double accuracy})?> readSingleFreshGps() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return null;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return null;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      final pt = GeoPointModel(lat: pos.latitude, lng: pos.longitude);
      deviceGpsLocation = pt;
      deviceGpsAccuracyMeters = pos.accuracy;
      notifyListeners();
      return (point: pt, accuracy: pos.accuracy);
    } catch (_) {
      return null;
    }
  }

  void startLiveGpsStream() {
    if (_gpsSubscription != null) {
      isLiveGpsEnabled = true;
      notifyListeners();
      return;
    }
    isLiveGpsEnabled = true;
    notifyListeners();

    _gpsSubscription = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 6,
      ),
    ).listen(
      (pos) {
        _handleFreshGpsPosition(pos, forceRouteRefresh: false);
      },
      onError: (_) {
        stopLiveGpsStream();
      },
    );
  }

  void stopLiveGpsStream() {
    _gpsSubscription?.cancel();
    _gpsSubscription = null;
    isLiveGpsEnabled = false;
    notifyListeners();
  }

  /// Gaziantep disinda test yapilirken tek tusla pilot baslangic noktasina doner.
  Future<void> resetToPilotBusLocation() async {
    stopLiveGpsStream();
    deviceGpsLocation = null;
    busLocation = _initialBusLocation;
    notifyListeners();
    await _api.pushBusGpsLocation(
      serviceId: activeServiceId,
      lat: busLocation.lat,
      lng: busLocation.lng,
      isTripActive: isTripStarted,
    );
    await applyAttendanceAndOptimizeRoute(recordSummaryNotification: false);
  }

  Future<void> _handleFreshGpsPosition(
    Position pos, {
    required bool forceRouteRefresh,
  }) async {
    final point = GeoPointModel(lat: pos.latitude, lng: pos.longitude);
    deviceGpsLocation = point;
    deviceGpsAccuracyMeters = pos.accuracy;
    currentSpeedKmh = pos.speed > 0.4 ? pos.speed * 3.6 : 0.0;
    if (pos.speed > 1.2 && pos.heading >= 0 && pos.heading <= 360) {
      currentHeadingDegrees = pos.heading;
    } else {
      currentHeadingDegrees = computeForwardRouteBearing();
    }
    final now = DateTime.now();
    lastGpsUpdatedAt =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    busLocation = point;
    notifyListeners();

    final speedKmh = pos.speed > 0 ? pos.speed * 3.6 : null;
    await _api.pushBusGpsLocation(
      serviceId: activeServiceId,
      lat: point.lat,
      lng: point.lng,
      accuracy: pos.accuracy,
      speedKmh: speedKmh,
      isTripActive: isTripStarted,
    );

    final movedEnough = _lastRoutedGpsPoint == null ||
        Geolocator.distanceBetween(
              _lastRoutedGpsPoint!.lat,
              _lastRoutedGpsPoint!.lng,
              point.lat,
              point.lng,
            ) >=
            65.0;

    if (forceRouteRefresh || movedEnough) {
      _lastRoutedGpsPoint = point;
      await applyAttendanceAndOptimizeRoute(recordSummaryNotification: false);
    }
  }

  void _startParentLiveSync() {
    _parentLivePollTimer?.cancel();
    if (!useLiveBackend || !isConnectedToBackend) return;
    refreshLiveServiceForParent();
    _parentLivePollTimer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => refreshLiveServiceForParent(),
    );
  }

  void _stopParentLiveSync() {
    _parentLivePollTimer?.cancel();
    _parentLivePollTimer = null;
  }

  /// Veli ekranindayken sunucudan servisin gercek canli GPS konumunu ve durak durumunu ceker.
  Future<void> refreshLiveServiceForParent() async {
    final snap = await _api.fetchLiveServiceState(activeServiceId);
    if (snap == null) return;
    final prevLat = busLocation.lat;
    final prevLng = busLocation.lng;
    _applyServiceSnapshot(snap, updateStudents: true);
    notifyListeners();

    if ((prevLat - busLocation.lat).abs() > 0.0005 ||
        (prevLng - busLocation.lng).abs() > 0.0005 ||
        activeRoute == null) {
      final attendingIds = students
          .where((s) => getStudentDayStatus(s.id, selectedDate).attending)
          .map((s) => s.id)
          .toList();
      if (attendingIds.isNotEmpty) {
        activeRoute = await _api.optimizeRoute(
          busLocation: busLocation,
          school: school,
          allStudents: students,
          attendingStudentIds: attendingIds,
          blockedPoints: blockedPoints,
        );
        notifyListeners();
      }
    }
  }

  void logout() {
    stopLiveGpsStream();
    _stopParentLiveSync();
    currentRole = null;
    loggedInStudentId = null;
    currentTabIndex = 0;
    parentTabIndex = 0;
    notifyListeners();
  }

  StudentModel? _findRegisteredStudent(String query) {
    final clean = query.trim();
    final digits = _digitsOnly(clean);
    for (final s in students) {
      if (s.studentCode == clean ||
          (digits.isNotEmpty && _digitsOnly(s.parentPhone) == digits)) {
        return s;
      }
    }
    return null;
  }

  String _digitsOnly(String input) => input.replaceAll(RegExp(r'[^0-9]'), '');

  void setTabIndex(int index) {
    if (index == currentTabIndex) return;
    currentTabIndex = index;
    notifyListeners();
  }

  void setParentTabIndex(int index) {
    if (index == parentTabIndex) return;
    parentTabIndex = index;
    notifyListeners();
  }

  void setAttendanceSearch(String query) {
    attendanceSearchQuery = query;
    notifyListeners();
  }

  void setNotificationFilter(String filter) {
    notificationFilter = filter;
    notifyListeners();
  }

  Future<void> toggleBackendMode({
    required bool live,
    String? customUrl,
  }) async {
    _api.useLiveBackend = live;
    if (customUrl != null && customUrl.trim().isNotEmpty) {
      _api.baseUrl = customUrl.trim();
    }
    await initialize();
  }

  /// Seçili (veya belirtilen) tarih için öğrencinin yoklama durumunu günceller.
  Future<void> toggleStudentAttendance(
    int studentId,
    bool attending, {
    DateTime? date,
    String? absenceScope,
    bool initiatedByParent = false,
  }) async {
    final targetDate = _stripTime(date ?? selectedDate);
    final idx = students.indexWhere((s) => s.id == studentId);
    if (idx == -1) return;

    final targetStudent = students[idx];
    final key = dateKey(targetDate);
    final dayMap = _attendanceByDate.putIfAbsent(key, () => {});
    final prev = getStudentDayStatus(studentId, targetDate);

    final nextScope = absenceScope ?? prev.absenceScope;
    dayMap[studentId] = prev.copyWith(
      attending: attending,
      absenceScope: nextScope,
      boarded: attending ? prev.boarded : false,
      clearBoardedTime: !attending,
    );

    if (isSameDay(targetDate, selectedDate)) {
      _syncStudentsWithSelectedDate();
      _syncBusLocationToBoardedProgress();
      hasPendingAttendanceChanges = !initiatedByParent;
    }
    notifyListeners();

    if (isSameDay(targetDate, DateTime.now())) {
      await _api.updateStudentAttendance(studentId, attending);
    }

    final dateText =
        '${formatWeekdayLabel(targetDate)} (${formatShortTurkishDate(targetDate)})';
    final statusMsg = attending
        ? '${targetStudent.name} — $dateText tarihinde servisi kullanacak olarak güncellendi.'
        : '${targetStudent.name} — $dateText tarihinde gelmeyecek ($nextScope).';

    await _recordNotification(
      target: initiatedByParent ? 'hepsi' : 'okul_yonetimi',
      category: 'durak_atlama',
      message: statusMsg,
    );

    if (initiatedByParent && isSameDay(targetDate, selectedDate)) {
      await applyAttendanceAndOptimizeRoute(recordSummaryNotification: false);
    }
  }

  Future<void> updateAbsenceScopeForDate(
    int studentId,
    String absenceScope, {
    DateTime? date,
  }) async {
    final targetDate = _stripTime(date ?? selectedDate);
    final idx = students.indexWhere((s) => s.id == studentId);
    if (idx == -1) return;

    final targetStudent = students[idx];
    final key = dateKey(targetDate);
    final dayMap = _attendanceByDate.putIfAbsent(key, () => {});
    final prev = getStudentDayStatus(studentId, targetDate);

    dayMap[studentId] = prev.copyWith(
      attending: false,
      absenceScope: absenceScope,
      boarded: false,
      clearBoardedTime: true,
    );

    if (isSameDay(targetDate, selectedDate)) {
      _syncStudentsWithSelectedDate();
    }
    notifyListeners();

    final dateText = formatShortTurkishDate(targetDate);
    await _recordNotification(
      target: 'hepsi',
      category: 'durak_atlama',
      message:
          'Veli bildirimi: ${targetStudent.name} — $dateText için "$absenceScope" gelmeyecek.',
    );
  }

  /// Şoför seçili tarihte öğrenciyi "Bindi ✓" olarak işaretler.
  /// Sefer aktifse araç konumu durağa ilerler ve sıradaki öğrenciye güncel
  /// kaç durak kaldığı / tahmini geliş zamanı bildirimi gider.
  Future<void> toggleStudentBoarded(int studentId) async {
    final idx = students.indexWhere((s) => s.id == studentId);
    if (idx == -1) return;

    final prev = getStudentDayStatus(studentId, selectedDate);
    if (!prev.attending) return;

    final now = DateTime.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final nextBoarded = !prev.boarded;

    final key = dateKey(selectedDate);
    final dayMap = _attendanceByDate.putIfAbsent(key, () => {});
    dayMap[studentId] = prev.copyWith(
      boarded: nextBoarded,
      boardedTime: nextBoarded ? timeStr : null,
      clearBoardedTime: !nextBoarded,
    );

    _syncStudentsWithSelectedDate();

    final st = students[idx];
    _syncBusLocationToBoardedProgress();
    notifyListeners();

    await _api.updateStudentRemote(studentId, {
      'boarded': nextBoarded,
      'boarded_time': nextBoarded ? timeStr : null,
    });
    await _api.pushBusGpsLocation(
      serviceId: activeServiceId,
      lat: busLocation.lat,
      lng: busLocation.lng,
      accuracy: deviceGpsAccuracyMeters,
      isTripActive: isTripStarted,
    );

    if (nextBoarded) {
      await _recordNotification(
        target: 'veli',
        category: 'rota_degisimi',
        studentId: st.id,
        message:
            '${st.name} saat $timeStr itibarıyla servise bindi (${st.stopName}).',
      );

      // Sefer aktifse sıradaki bekleyen öğrenciye güncel durak & ETA bildirimi at
      if (isTripStarted) {
        final next = nextPendingStudent;
        if (next != null) {
          final eta = getEtaMinutesForStudent(next.id);
          final clock = getArrivalClockForStudent(next.id);
          await _recordNotification(
            target: 'veli',
            category: 'sefer_bildirimi',
            studentId: next.id,
            message:
                'Sıradaki durak sizin durağınız (${next.stopName})! '
                '${next.name} için 1 durak kaldı, tahmini geliş ~${eta.toStringAsFixed(0)} dk ($clock).',
          );
        }
      }
    }
  }

  /// Şoför "Sefere Başla" dediğinde gerçek yol rotasını doğrular ve tüm
  /// bekleyen öğrencilere kaç durak sonra gelineceğini + tahmini geliş zamanını bildirir.
  Future<int> startTrip() async {
    if (activeRoute == null) {
      await applyAttendanceAndOptimizeRoute(recordSummaryNotification: false);
    }

    isTripStarted = true;
    isInAppNavigationActive = true;
    tripStartedAt = DateTime.now();
    currentHeadingDegrees = computeForwardRouteBearing();
    notifyListeners();

    unawaited(refreshInAppNavigationSteps());

    // Gercek cihazda sefer basladiginda telefonun canli GPS takibini otomatik devreye al
    if (useLiveBackend && !isLiveGpsEnabled) {
      unawaited(updateBusLocationFromGps(startStream: true));
    }

    await _api.pushBusGpsLocation(
      serviceId: activeServiceId,
      lat: busLocation.lat,
      lng: busLocation.lng,
      accuracy: deviceGpsAccuracyMeters,
      isTripActive: true,
    );

    final pending = pendingStudentsInOrder;
    for (var i = 0; i < pending.length; i++) {
      final st = pending[i];
      final stopsAway = i + 1;
      final eta = getEtaMinutesForStudent(st.id);
      final clock = getArrivalClockForStudent(st.id);
      final stopText = stopsAway == 1
          ? 'Sıradaki durak (1 durak sonra)'
          : '$stopsAway durak sonra durağınızda';

      await _recordNotification(
        target: 'veli',
        category: 'sefer_bildirimi',
        studentId: st.id,
        message:
            'Sefer başladı! ${st.name} (${st.stopName}) — $stopText, '
            'tahmini geliş ~${eta.toStringAsFixed(0)} dk ($clock).',
      );
    }

    await _recordNotification(
      target: 'okul_yonetimi',
      category: 'sefer_bildirimi',
      message:
          'Sefer başlatıldı (${driverProfile.plate}). ${pending.length} öğrenciye '
          'kaç durak sonra gelineceği ve tahmini varış zamanı bildirildi '
          '(Okula tahmini varış: ${estimatedSchoolArrivalMin.toStringAsFixed(1)} dk).',
    );

    return pending.length;
  }

  /// Aktif seferi sonlandırır ve aracı başlangıç konumuna sıfırlar.
  Future<void> stopTrip() async {
    if (!isTripStarted) return;
    isTripStarted = false;
    isInAppNavigationActive = false;
    navigationSteps = const [];
    currentSpeedKmh = 0.0;
    tripStartedAt = null;
    completedTrailPolyline = const [];
    busLocation = _initialBusLocation;
    notifyListeners();
    await _api.pushBusGpsLocation(
      serviceId: activeServiceId,
      lat: busLocation.lat,
      lng: busLocation.lng,
      isTripActive: false,
    );

    await _recordNotification(
      target: 'hepsi',
      category: 'sefer_bildirimi',
      message: 'Servis seferi tamamlandı (${driverProfile.plate}).',
    );
  }

  /// Servis aracının konumunu rota sırasındaki son binen öğrenciye göre günceller.
  /// Canlı telefon GPS'i aktifken gerçek telefon konumunu ezmez.
  void _syncBusLocationToBoardedProgress() {
    if (isLiveGpsEnabled && deviceGpsLocation != null) {
      busLocation = deviceGpsLocation!;
      return;
    }
    final orderedIds = activeRoute?.orderedStopIds ??
        students.map((s) => s.id).toList();
    StudentModel? lastBoarded;
    for (final id in orderedIds) {
      if (getStudentDayStatus(id, selectedDate).boarded) {
        final idx = students.indexWhere((s) => s.id == id);
        if (idx != -1) lastBoarded = students[idx];
      }
    }
    if (lastBoarded != null) {
      busLocation = GeoPointModel(lat: lastBoarded.lat, lng: lastBoarded.lng);
    } else {
      busLocation = _initialBusLocation;
      completedTrailPolyline = const [];
    }
  }

  /// Aktif rotanın aracın bulunduğu noktaya kadar olan kısmını geçilen yol izine ekler.
  void _snapshotPassedTrailBeforeReroute() {
    final poly = activeRoute?.polyline;
    if (poly == null || poly.length < 2 || !hasPassedRoute) return;
    var bestIdx = 0;
    var bestDist = double.infinity;
    for (var i = 0; i < poly.length; i++) {
      final dLat = poly[i][0] - busLocation.lat;
      final dLng = poly[i][1] - busLocation.lng;
      final dSq = dLat * dLat + dLng * dLng;
      if (dSq < bestDist) {
        bestDist = dSq;
        bestIdx = i;
      }
    }
    if (bestIdx >= 1) {
      final passedPart = poly.sublist(0, bestIdx + 1);
      completedTrailPolyline = [
        ...completedTrailPolyline,
        ...passedPart,
      ];
    }
  }

  /// Veli öğrencisinin sağlık, alerji, kan grubu ve 2. acil telefon bilgilerini günceller.
  Future<void> updateStudentHealthInfo({
    required int studentId,
    required String bloodType,
    required List<String> healthTags,
    required String healthNote,
    required String emergencyContactPhone,
  }) async {
    final idx = students.indexWhere((s) => s.id == studentId);
    if (idx == -1) return;

    final targetStudent = students[idx];
    final updatedList = List<StudentModel>.from(students);
    updatedList[idx] = targetStudent.copyWith(
      bloodType: bloodType,
      healthTags: List<String>.from(healthTags),
      healthNote: healthNote.trim(),
      emergencyContactPhone: emergencyContactPhone.trim(),
    );
    students = updatedList;
    notifyListeners();

    await _api.updateStudentRemote(studentId, {
      'blood_type': bloodType,
      'health_tags': healthTags,
      'health_note': healthNote.trim(),
      'emergency_contact_phone': emergencyContactPhone.trim(),
    });

    await _recordNotification(
      target: 'okul_yonetimi',
      category: 'rota_degisimi',
      message:
          '${targetStudent.name} için sağlık/alerji kartı güncellendi (Kan grubu: $bloodType).',
    );
  }

  Future<void> selectEmergencyStudent(int? studentId) async {
    selectedEmergencyStudentId = studentId;
    notifyListeners();

    final st = selectedEmergencyStudent;
    if (st != null && st.healthTags.contains('Alerji')) {
      await selectEmergencyCase(EmergencyType.alerji);
    }
  }

  Future<OptimizeRouteResult?> applyAttendanceAndOptimizeRoute({
    bool recordSummaryNotification = true,
  }) async {
    final attendingIds = students
        .where((s) => getStudentDayStatus(s.id, selectedDate).attending)
        .map((s) => s.id)
        .toList();

    // Tüm öğrenciler gelmeyecekse (veya listede aktif öğrenci kalmadıysa) sefer iptali
    if (attendingIds.isEmpty) {
      isTripCancelled = true;
      isTripStarted = false;
      tripStartedAt = null;
      activeRoute = null;
      previousRoute = null;
      routeCandidates = const [];
      completedTrailPolyline = const [];
      busLocation = _initialBusLocation;
      hasPendingAttendanceChanges = false;
      errorMessage = null;
      notifyListeners();

      final dayTag = formatShortTurkishDate(selectedDate);
      await _recordNotification(
        target: 'hepsi',
        category: 'durak_atlama',
        message:
            'SEFER İPTAL EDİLDİ ($dayTag): Gelecek öğrenci olmadığı için servis seferi iptal edildi.',
      );
      return null;
    }

    isTripCancelled = false;
    if (!isTripStarted && !(isLiveGpsEnabled && deviceGpsLocation != null)) {
      // Sefer henüz başlamadıysa ve canlı GPS yoksa otobüs başlangıç noktasında sabit kalır
      busLocation = _initialBusLocation;
      completedTrailPolyline = const [];
    }
    isUpdatingRoute = true;
    errorMessage = null;
    notifyListeners();

    try {
      final oldRoute = activeRoute;
      final result = await _api.optimizeRoute(
        busLocation: busLocation,
        school: school,
        allStudents: students,
        attendingStudentIds: attendingIds,
        blockedPoints: blockedPoints,
        optimizationGoal: activeOptimizationGoal,
        durationWeight: weightDuration,
        distanceWeight: weightDistance,
        trafficAvoidWeight: weightOccupancy,
      );
      if (oldRoute != null) {
        previousRoute = oldRoute;
      }
      activeRoute = result;
      hasPendingAttendanceChanges = false;
      await _refreshRouteCandidates(
        preserveCurrentActiveRoute: _userManuallyPickedCandidate ||
            activeOptimizationGoal == 'custom',
      );
      unawaited(_refreshLiveTrafficStats());

      if (recordSummaryNotification) {
        final dayTag = formatShortTurkishDate(selectedDate);
        if (result.skippedStudentIds.isNotEmpty) {
          await _recordNotification(
            target: 'hepsi',
            category: 'durak_atlama',
            message:
                '$dayTag rotası güncellendi: ${result.skippedStudentIds.length} durak çıkarıldı, '
                '${attendingIds.length} öğrenci için en kısa rota hesaplandı '
                '(${result.totalDistanceKm.toStringAsFixed(1)} km, '
                '${result.totalDurationMin.toStringAsFixed(1)} dk).',
          );
        } else {
          await _recordNotification(
            target: 'okul_yonetimi',
            category: 'rota_degisimi',
            message:
                '$dayTag için tüm ${attendingIds.length} öğrenciyle ${school.name} rotası oluşturuldu '
                '(${result.totalDistanceKm.toStringAsFixed(1)} km, '
                '${result.totalDurationMin.toStringAsFixed(1)} dk).',
          );
        }
      }

      await runWhatIfAnalysis();
      return result;
    } finally {
      isUpdatingRoute = false;
      notifyListeners();
    }
  }

  /// Haritada bir yola veya durak yakınına dokunarak yol kapalı / yoğun trafik
  /// engeli ekler, eski rotayı kesikli gri olarak saklar ve yeni karar destek
  /// rotasını hesaplatır.
  Future<OptimizeRouteResult?> addBlockedPoint({
    required double lat,
    required double lng,
    required String reason,
    String type = 'road_closed',
  }) async {
    final attendingIds = students
        .where((s) => getStudentDayStatus(s.id, selectedDate).attending)
        .map((s) => s.id)
        .toList();
    if (attendingIds.isEmpty) return null;

    final nextBlocked = List<BlockedPointModel>.from(blockedPoints)
      ..add(
        BlockedPointModel(
          lat: lat,
          lng: lng,
          reason: reason,
          type: type,
        ),
      );

    isUpdatingRoute = true;
    errorMessage = null;
    notifyListeners();

    try {
      // İlk engel eklenirken eski temiz rotayı sakla ki kesikli gri ile kıyaslanabilsin
      if (blockedPoints.isEmpty && activeRoute != null) {
        previousRoute = activeRoute;
      } else if (activeRoute != null && previousRoute == null) {
        previousRoute = activeRoute;
      }
      _snapshotPassedTrailBeforeReroute();

      blockedPoints = nextBlocked;
      mapScenarioOverlay = null;
      mapScenarioTitle = null;
      scenarioAlternativePolyline = null;

      final result = await _api.optimizeRoute(
        busLocation: busLocation,
        school: school,
        allStudents: students,
        attendingStudentIds: attendingIds,
        blockedPoints: blockedPoints,
        optimizationGoal: activeOptimizationGoal,
        durationWeight: weightDuration,
        distanceWeight: weightDistance,
        trafficAvoidWeight: weightOccupancy,
      );
      activeRoute = result;
      await _refreshRouteCandidates(preserveCurrentActiveRoute: false);
      unawaited(_refreshLiveTrafficStats());

      final label = type == 'heavy_traffic' ? 'Yoğun trafik' : 'Yol kapalı';
      await _recordNotification(
        target: 'hepsi',
        category: 'rota_degisimi',
        message:
            '$label engeli eklendi ($reason). Gerçek yol ağı üzerinden yeni rota hesaplandı '
            '(${result.totalDistanceKm.toStringAsFixed(1)} km, '
            '${result.totalDurationMin.toStringAsFixed(1)} dk).',
      );

      // Sefer aktifse sıradaki öğrencilere güncellenen durak ve geliş zamanını bildir
      if (isTripStarted) {
        await _broadcastRouteEtaUpdate(
          reasonText: '$label nedeniyle güzergah güncellendi',
        );
      }
      return result;
    } finally {
      isUpdatingRoute = false;
      notifyListeners();
    }
  }

  /// Haritadaki tek bir engeli kaldırır ve rotayı yeniden hesaplar.
  Future<OptimizeRouteResult?> removeBlockedPoint(int index) async {
    if (index < 0 || index >= blockedPoints.length) return null;
    final removed = blockedPoints[index];
    final nextBlocked = List<BlockedPointModel>.from(blockedPoints)
      ..removeAt(index);

    final attendingIds = students
        .where((s) => getStudentDayStatus(s.id, selectedDate).attending)
        .map((s) => s.id)
        .toList();
    if (attendingIds.isEmpty) return null;

    isUpdatingRoute = true;
    notifyListeners();

    try {
      if (activeRoute != null) {
        previousRoute = activeRoute;
      }
      blockedPoints = nextBlocked;

      final result = await _api.optimizeRoute(
        busLocation: busLocation,
        school: school,
        allStudents: students,
        attendingStudentIds: attendingIds,
        blockedPoints: blockedPoints,
        optimizationGoal: activeOptimizationGoal,
        durationWeight: weightDuration,
        distanceWeight: weightDistance,
        trafficAvoidWeight: weightOccupancy,
      );
      activeRoute = result;
      await _refreshRouteCandidates(preserveCurrentActiveRoute: false);
      unawaited(_refreshLiveTrafficStats());
      if (blockedPoints.isEmpty) {
        previousRoute = null;
      }

      await _recordNotification(
        target: 'okul_yonetimi',
        category: 'rota_degisimi',
        message:
            'Engel kaldırıldı (${removed.reason}). Rota güncellendi '
            '(${result.totalDistanceKm.toStringAsFixed(1)} km, '
            '${result.totalDurationMin.toStringAsFixed(1)} dk).',
      );
      return result;
    } finally {
      isUpdatingRoute = false;
      notifyListeners();
    }
  }

  /// Haritadaki tüm yol engellerini temizler ve normal rotaya döner.
  Future<OptimizeRouteResult?> clearBlockedPoints() async {
    if (blockedPoints.isEmpty) return activeRoute;
    final attendingIds = students
        .where((s) => getStudentDayStatus(s.id, selectedDate).attending)
        .map((s) => s.id)
        .toList();
    if (attendingIds.isEmpty) return null;

    isUpdatingRoute = true;
    notifyListeners();

    try {
      blockedPoints = const [];
      previousRoute = null;
      final result = await _api.optimizeRoute(
        busLocation: busLocation,
        school: school,
        allStudents: students,
        attendingStudentIds: attendingIds,
        blockedPoints: const [],
      );
      activeRoute = result;

      await _recordNotification(
        target: 'okul_yonetimi',
        category: 'rota_degisimi',
        message:
            'Tüm yol engelleri temizlendi, normal güzergaha dönüldü '
            '(${result.totalDistanceKm.toStringAsFixed(1)} km, '
            '${result.totalDurationMin.toStringAsFixed(1)} dk).',
      );
      return result;
    } finally {
      isUpdatingRoute = false;
      notifyListeners();
    }
  }

  /// Haritadaki bir hastane pininden tek dokunuşla acil yönlendirme başlatır.
  Future<void> startDirectEmergencyToHospital(HospitalModel hospital) async {
    final caseType = selectedEmergencyType ?? EmergencyType.bayilma;
    selectedEmergencyType ??= caseType;
    final rankings = _api.computeLocalTopsis(
      busLocation: busLocation,
      hospitals: hospitals,
      emergencyType: caseType,
      weights: caseType.defaultWeights,
    );
    final matchIdx = rankings.indexWhere((r) => r.hospitalId == hospital.id);
    final baseSelected = matchIdx != -1
        ? rankings[matchIdx]
        : HospitalRankingItem(
            hospitalId: hospital.id,
            name: hospital.name,
            topsisScore: 0.80,
            distanceKm: 3.5,
            etaMin: 7.0,
            occupancyPercent: hospital.occupancyPercent,
            pediatricErScore: hospital.pediatricErScore,
            reason: 'Harita üzerinden şoför tarafından doğrudan seçildi.',
            polyline: [
              [busLocation.lat, busLocation.lng],
              [hospital.lat, hospital.lng],
            ],
          );
    final enriched = await _api.enrichHospitalRankingWithOsrm(
      busLocation: busLocation,
      hospital: hospital,
      ranking: baseSelected,
    );
    await startEmergencyNavigation(enriched);
  }

  Future<void> selectEmergencyCase(EmergencyType type) async {
    selectedEmergencyType = type;
    isCalculatingEmergency = true;
    notifyListeners();

    try {
      emergencyResponse = await _api.recommendEmergencyHospitals(
        busLocation: busLocation,
        hospitals: hospitals,
        emergencyType: type,
      );
    } finally {
      isCalculatingEmergency = false;
      notifyListeners();
    }
  }

  Future<void> startEmergencyNavigation(HospitalRankingItem hospital) async {
    activeEmergencyHospital = hospital;
    isInAppNavigationActive = true;
    mapScenarioOverlay = null;
    mapScenarioTitle = null;
    currentHeadingDegrees = computeForwardRouteBearing();
    unawaited(refreshInAppNavigationSteps());
    if (useLiveBackend && !isLiveGpsEnabled) {
      unawaited(updateBusLocationFromGps(startStream: true));
    }
    final caseName = selectedEmergencyType?.title ?? 'Acil Vaka';

    await _recordNotification(
      target: 'hepsi',
      category: 'acil_durum',
      message:
          'ACİL DURUM ($caseName): Servis ${hospital.name} yönüne çevrildi. '
          'Tahmini varış ${hospital.etaMin.toStringAsFixed(1)} dk, '
          'TOPSIS skoru ${hospital.topsisScore.toStringAsFixed(3)}.',
    );

    currentTabIndex = 0;
    notifyListeners();
  }

  Future<void> clearEmergencyMode() async {
    if (activeEmergencyHospital == null) return;
    final prevName = activeEmergencyHospital!.name;
    activeEmergencyHospital = null;
    if (!isTripStarted) {
      isInAppNavigationActive = false;
      navigationSteps = const [];
    } else {
      unawaited(refreshInAppNavigationSteps());
    }

    await _recordNotification(
      target: 'hepsi',
      category: 'rota_degisimi',
      message:
          '$prevName acil yönlendirmesi sonlandırıldı, normal öğrenci toplama rotasına dönüldü.',
    );
    notifyListeners();
  }

  Future<void> _refreshRouteCandidates({
    bool preserveCurrentActiveRoute = false,
  }) async {
    final attendingIds = students
        .where((s) => getStudentDayStatus(s.id, selectedDate).attending)
        .map((s) => s.id)
        .toList();
    if (attendingIds.isEmpty) {
      routeCandidates = const [];
      return;
    }
    final candidates = await _api.evaluateRouteCandidates(
      busLocation: busLocation,
      school: school,
      allStudents: students,
      attendingStudentIds: attendingIds,
      blockedPoints: blockedPoints,
      durationWeight: weightDuration,
      distanceWeight: weightDistance,
      trafficAvoidWeight: weightOccupancy,
    );
    if (candidates.isEmpty) return;
    routeCandidates = candidates;

    if (!preserveCurrentActiveRoute) {
      final rec = candidates.firstWhere(
        (c) => c.isRecommended,
        orElse: () => candidates.first,
      );
      selectedRouteCandidateId = rec.id;
      activeRoute = rec.routeResult;
    } else {
      final matchIdx =
          candidates.indexWhere((c) => c.id == selectedRouteCandidateId);
      if (matchIdx == -1) {
        final rec = candidates.firstWhere(
          (c) => c.isRecommended,
          orElse: () => candidates.first,
        );
        selectedRouteCandidateId = rec.id;
      }
    }
  }

  Future<void> _refreshLiveTrafficStats() async {
    final route = activeRoute;
    if (route == null || !useLiveBackend) return;
    final orderedStops = <StudentModel>[];
    for (final id in route.orderedStopIds) {
      if (getStudentDayStatus(id, selectedDate).boarded) continue;
      final idx = students.indexWhere((s) => s.id == id);
      if (idx != -1) orderedStops.add(students[idx]);
    }
    final stats = await _api.fetchLiveTrafficStats(
      origin: busLocation,
      orderedStops: orderedStops,
      destination: GeoPointModel(lat: school.lat, lng: school.lng),
      baselineDurationMin: route.totalDurationMin,
      blockedPoints: blockedPoints,
    );
    liveTrafficDelayMin = stats.trafficDelayMin;
    liveTrafficSource = stats.source;
    if (stats.source == 'google_traffic' && stats.liveDurationMin > 0) {
      activeRoute = OptimizeRouteResult(
        orderedStopIds: route.orderedStopIds,
        skippedStudentIds: route.skippedStudentIds,
        totalDistanceKm: route.totalDistanceKm,
        totalDurationMin: stats.liveDurationMin,
        savedDurationMin: route.savedDurationMin,
        savedFuelLiters: route.savedFuelLiters,
        provider: 'google_traffic',
        polyline: route.polyline,
        summaryText: route.summaryText,
        stopEtaMinutes: route.stopEtaMinutes,
        stopDistanceKm: route.stopDistanceKm,
      );
    }
    notifyListeners();
  }

  void updateWhatIfParameters({
    double? duration,
    double? distance,
    double? occupancy,
    bool? mainRoadBlocked,
    String? scenarioTitle,
    String? optimizationGoal,
    String? roadCondition,
  }) {
    if (duration != null) weightDuration = duration;
    if (distance != null) weightDistance = distance;
    if (occupancy != null) weightOccupancy = occupancy;
    if (optimizationGoal != null) whatIfOptimizationGoal = optimizationGoal;
    if (roadCondition != null) {
      whatIfRoadCondition = roadCondition;
      whatIfMainRoadBlocked = roadCondition == 'road_closed';
    } else if (mainRoadBlocked != null) {
      whatIfMainRoadBlocked = mainRoadBlocked;
      whatIfRoadCondition = mainRoadBlocked ? 'road_closed' : 'heavy_traffic';
    }
    if (scenarioTitle != null) activeScenarioTitle = scenarioTitle;
    _refreshWhatIfTopsisPreview();
    notifyListeners();
  }

  Future<void> runWhatIfAnalysis() async {
    final attendingIds = students
        .where((s) => getStudentDayStatus(s.id, selectedDate).attending)
        .map((s) => s.id)
        .toList();
    if (attendingIds.isEmpty) return;

    isRunningWhatIf = true;
    notifyListeners();

    try {
      whatIfResponse = await _api.runWhatIfScenario(
        busLocation: busLocation,
        school: school,
        allStudents: students,
        attendingStudentIds: attendingIds,
        durationWeight: weightDuration,
        distanceWeight: weightDistance,
        occupancyWeight: weightOccupancy,
        mainRoadBlocked: whatIfMainRoadBlocked,
        optimizationGoal: whatIfOptimizationGoal,
        roadCondition: whatIfRoadCondition,
        blockedPointOverride:
            whatIfMainRoadBlocked ? whatIfScenarioPoint : null,
        currentBaselineRoute: activeRoute,
      );
      final basePoly = activeRoute?.polyline ?? const <List<double>>[];
      if (whatIfRoadCondition == 'normal' && !whatIfMainRoadBlocked) {
        final attendingSet = attendingIds.toSet();
        final activeStudents =
            students.where((s) => attendingSet.contains(s.id)).toList();
        final candRoute = await _api.optimizeRoute(
          busLocation: busLocation,
          school: school,
          allStudents: activeStudents,
          attendingStudentIds: attendingIds,
          blockedPoints: blockedPoints,
          optimizationGoal: whatIfOptimizationGoal,
          durationWeight: weightDuration,
          distanceWeight: weightDistance,
          trafficAvoidWeight: weightOccupancy,
        );
        scenarioAlternativePolyline =
            candRoute.polyline.length >= 2 ? candRoute.polyline : basePoly;
      } else {
        scenarioAlternativePolyline = _api.applyObstacleDetours(
          basePoly,
          [whatIfScenarioPoint],
        );
      }
      _refreshWhatIfTopsisPreview();
    } finally {
      isRunningWhatIf = false;
      notifyListeners();
    }
  }

  /// Senaryo analiz sonucunu ana Harita sekmesinde görselleştirir.
  void showWhatIfOnMap() {
    if (whatIfResponse == null) return;
    mapScenarioOverlay = whatIfResponse;
    mapScenarioTitle = activeScenarioTitle;
    mapScenarioRoadBlocked = whatIfMainRoadBlocked;
    final basePoly = activeRoute?.polyline ?? const <List<double>>[];
    scenarioAlternativePolyline = _api.buildScenarioAlternativePolyline(
      baselinePolyline: basePoly,
      mainRoadBlocked: whatIfMainRoadBlocked,
    );
    currentTabIndex = 0;
    notifyListeners();

    // Gerçek sokaklar üzerinden alternatif senaryo çizgisini arka planda çek
    final orderedStudents = <StudentModel>[];
    for (final id in activeRoute?.orderedStopIds ?? const <int>[]) {
      final idx = students.indexWhere((s) => s.id == id);
      if (idx != -1) orderedStudents.add(students[idx]);
    }
    _api
        .fetchScenarioAlternativePolyline(
          busLocation: busLocation,
          school: school,
          orderedStudents: orderedStudents,
          mainRoadBlocked: whatIfMainRoadBlocked,
          fallbackBaselinePolyline: basePoly,
        )
        .then((realPoly) {
      if (mapScenarioOverlay != null && realPoly.length >= 2) {
        scenarioAlternativePolyline = realPoly;
        notifyListeners();
      }
    });
  }

  void clearMapScenarioOverlay() {
    mapScenarioOverlay = null;
    mapScenarioTitle = null;
    mapScenarioRoadBlocked = false;
    scenarioAlternativePolyline = null;
    notifyListeners();
  }

  void _refreshWhatIfTopsisPreview() {
    if (hospitals.isEmpty) return;
    final total = weightDuration + weightDistance + weightOccupancy;
    final dW = total > 0 ? (weightDuration / total) * 0.8 : 0.35;
    final oW = total > 0 ? (weightOccupancy / total) * 0.8 : 0.25;
    final distAsPedW = total > 0 ? (weightDistance / total) * 0.8 : 0.20;
    whatIfTopsisPreview = _api
        .computeLocalTopsis(
          busLocation: busLocation,
          hospitals: hospitals,
          emergencyType: selectedEmergencyType ?? EmergencyType.bayilma,
          weights: EmergencyWeights(
            duration: dW,
            occupancy: oW,
            pediatricEr: distAsPedW,
            caseMatch: 0.20,
          ),
        )
        .take(3)
        .toList();
  }

  Future<void> _broadcastRouteEtaUpdate({required String reasonText}) async {
    final pending = pendingStudentsInOrder;
    for (var i = 0; i < pending.length; i++) {
      final st = pending[i];
      final stopsAway = i + 1;
      final eta = getEtaMinutesForStudent(st.id);
      final clock = getArrivalClockForStudent(st.id);
      await _recordNotification(
        target: 'veli',
        category: 'sefer_bildirimi',
        studentId: st.id,
        message:
            '$reasonText. ${st.name} (${st.stopName}) için $stopsAway durak kaldı, '
            'yeni tahmini geliş ~${eta.toStringAsFixed(0)} dk ($clock).',
      );
    }
  }

  Future<void> _recordNotification({
    required String target,
    required String category,
    required String message,
    int? studentId,
  }) async {
    final remote = await _api.postNotification(
      target: target,
      category: category,
      message: message,
      studentId: studentId,
      serviceId: activeServiceId,
    );
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');

    final item = remote != null
        ? NotificationItemModel(
            id: remote.id,
            timestamp: remote.timestamp,
            target: remote.target,
            category: remote.category,
            message: remote.message,
            studentId: studentId,
          )
        : NotificationItemModel(
            id: ++_localNotificationId,
            timestamp: '$hh:$mm',
            target: target,
            category: category,
            message: message,
            studentId: studentId,
          );

    notifications = [item, ...notifications];
    notifyListeners();
  }
}
