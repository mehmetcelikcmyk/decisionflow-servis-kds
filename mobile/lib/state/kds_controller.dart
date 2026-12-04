import 'package:flutter/foundation.dart';

import '../models/kds_models.dart';
import '../services/kds_api_service.dart';

/// DecisionFlow mobil uygulamasının ortak durum yöneticisi.
///
/// Şerife'nin geliştirdiği Harita ekranı (Tab 0) ile Elif'in geliştirdiği
/// Yoklama, Acil Durum, Ne Olurdu ve Bildirim ekranları arasındaki veri akışını
/// (durak atlama, acil hastane rotası tetikleme, bildirim kayıtları) tek
/// merkezden yönetir.
class KdsController extends ChangeNotifier {
  KdsController({KdsApiService? apiService})
      : _api = apiService ?? KdsApiService();

  final KdsApiService _api;

  bool isLoading = true;
  bool isUpdatingRoute = false;
  bool isCalculatingEmergency = false;
  bool isRunningWhatIf = false;
  String? errorMessage;

  int currentTabIndex = 0;

  // Veri kaynağı durumu (Örnek JSON vs Canlı FastAPI)
  bool get useLiveBackend => _api.useLiveBackend;
  String get backendUrl => _api.baseUrl;
  bool isConnectedToBackend = false;

  // Temel varlıklar
  SchoolModel school = const SchoolModel(
    name: 'Gaziantep Anadolu Lisesi',
    address: 'Şehitkamil Merkez, Gaziantep',
    lat: 37.0662,
    lng: 37.3833,
  );
  GeoPointModel busLocation =
      const GeoPointModel(lat: 37.0812, lng: 37.3185);
  List<StudentModel> students = const [];
  List<HospitalModel> hospitals = const [];

  // Rota ve Yoklama
  OptimizeRouteResult? activeRoute;
  bool hasPendingAttendanceChanges = false;
  String attendanceSearchQuery = '';

  // Acil Durum ve TOPSIS
  EmergencyType? selectedEmergencyType;
  EmergencyHospitalResponse? emergencyResponse;
  HospitalRankingItem? activeEmergencyHospital;

  // Ne Olurdu (What-If) Analizi
  double weightDuration = 0.45;
  double weightDistance = 0.30;
  double weightOccupancy = 0.25;
  bool whatIfMainRoadBlocked = true;
  WhatIfResponse? whatIfResponse;
  List<HospitalRankingItem> whatIfTopsisPreview = const [];

  // Bildirim Geçmişi
  List<NotificationItemModel> notifications = const [];
  String notificationFilter = 'tumu'; // 'tumu', 'acil_durum', 'durak_atlama', 'rota_degisimi'
  int _localNotificationId = 100;

  int get attendingCount => students.where((s) => s.attending).length;
  int get absentCount => students.where((s) => !s.attending).length;
  bool get isEmergencyModeActive => activeEmergencyHospital != null;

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

  Future<void> initialize() async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();

    try {
      final bundle = await _api.loadInitialData();
      school = bundle.school;
      busLocation = bundle.busLocation;
      students = bundle.students;
      hospitals = bundle.hospitals;
      activeRoute = bundle.initialRoute;
      whatIfResponse = bundle.initialWhatIf;
      notifications = List<NotificationItemModel>.from(bundle.notifications);
      isConnectedToBackend = bundle.fromBackend;
      _refreshWhatIfTopsisPreview();
    } catch (e) {
      errorMessage = 'Veriler yüklenirken sorun oluştu: $e';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  void setTabIndex(int index) {
    if (index == currentTabIndex) return;
    currentTabIndex = index;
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

  Future<void> toggleStudentAttendance(int studentId, bool attending) async {
    final idx = students.indexWhere((s) => s.id == studentId);
    if (idx == -1) return;

    final targetStudent = students[idx];
    final updatedList = List<StudentModel>.from(students);
    updatedList[idx] = targetStudent.copyWith(attending: attending);
    students = updatedList;
    hasPendingAttendanceChanges = true;
    notifyListeners();

    await _api.updateStudentAttendance(studentId, attending);

    final statusMsg = attending
        ? '${targetStudent.name} (${targetStudent.stopName}) tekrar servis listesine eklendi.'
        : '${targetStudent.name} (${targetStudent.stopName}) bugün gelmeyecek olarak işaretlendi.';

    await _recordNotification(
      target: 'okul_yonetimi',
      category: 'durak_atlama',
      message: statusMsg,
    );
  }

  Future<OptimizeRouteResult?> applyAttendanceAndOptimizeRoute() async {
    final attendingIds =
        students.where((s) => s.attending).map((s) => s.id).toList();
    if (attendingIds.isEmpty) {
      errorMessage = 'Rota hesaplamak için en az bir öğrenci seçili olmalıdır.';
      notifyListeners();
      return null;
    }

    isUpdatingRoute = true;
    errorMessage = null;
    notifyListeners();

    try {
      final result = await _api.optimizeRoute(
        busLocation: busLocation,
        school: school,
        allStudents: students,
        attendingStudentIds: attendingIds,
      );
      activeRoute = result;
      hasPendingAttendanceChanges = false;

      if (result.skippedStudentIds.isNotEmpty) {
        await _recordNotification(
          target: 'hepsi',
          category: 'durak_atlama',
          message:
              'Rota güncellendi: ${result.skippedStudentIds.length} durak atlandı, '
              '${result.savedDurationMin.toStringAsFixed(1)} dk ve '
              '${result.savedFuelLiters.toStringAsFixed(2)} L yakıt tasarrufu sağlandı.',
        );
      } else {
        await _recordNotification(
          target: 'okul_yonetimi',
          category: 'rota_degisimi',
          message:
              'Tüm ${attendingIds.length} öğrenci için sabah rotası yenilendi '
              '(${result.totalDistanceKm.toStringAsFixed(1)} km, '
              '${result.totalDurationMin.toStringAsFixed(1)} dk).',
        );
      }

      // Ne olurdu kıyaslamasını da güncel öğrenci listesiyle yenile
      await runWhatIfAnalysis();
      return result;
    } finally {
      isUpdatingRoute = false;
      notifyListeners();
    }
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

  /// Hastane seçilince harita sekmesine acil rota çizdirme tetikleyicisi.
  Future<void> startEmergencyNavigation(HospitalRankingItem hospital) async {
    activeEmergencyHospital = hospital;
    final caseName = selectedEmergencyType?.title ?? 'Acil Vaka';

    await _recordNotification(
      target: 'hepsi',
      category: 'acil_durum',
      message:
          'ACİL DURUM ($caseName): Servis ${hospital.name} yönüne çevrildi. '
          'Tahmini varış ${hospital.etaMin.toStringAsFixed(1)} dk, '
          'TOPSIS skoru ${hospital.topsisScore.toStringAsFixed(3)}.',
    );

    // Harita sekmesine geç (Şerife'nin harita ekranı bu state'i okuyup kırmızı acil rota çizer)
    currentTabIndex = 0;
    notifyListeners();
  }

  Future<void> clearEmergencyMode() async {
    if (activeEmergencyHospital == null) return;
    final prevName = activeEmergencyHospital!.name;
    activeEmergencyHospital = null;

    await _recordNotification(
      target: 'okul_yonetimi',
      category: 'rota_degisimi',
      message:
          '$prevName acil yönlendirmesi sonlandırıldı, normal öğrenci toplama rotasına dönüldü.',
    );
    notifyListeners();
  }

  void updateWhatIfParameters({
    double? duration,
    double? distance,
    double? occupancy,
    bool? mainRoadBlocked,
  }) {
    if (duration != null) weightDuration = duration;
    if (distance != null) weightDistance = distance;
    if (occupancy != null) weightOccupancy = occupancy;
    if (mainRoadBlocked != null) whatIfMainRoadBlocked = mainRoadBlocked;
    _refreshWhatIfTopsisPreview();
    notifyListeners();
  }

  Future<void> runWhatIfAnalysis() async {
    final attendingIds =
        students.where((s) => s.attending).map((s) => s.id).toList();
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
      );
      _refreshWhatIfTopsisPreview();
    } finally {
      isRunningWhatIf = false;
      notifyListeners();
    }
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

  Future<void> _recordNotification({
    required String target,
    required String category,
    required String message,
  }) async {
    final remote = await _api.postNotification(
      target: target,
      category: category,
      message: message,
    );
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');

    final item = remote ??
        NotificationItemModel(
          id: ++_localNotificationId,
          timestamp: '$hh:$mm',
          target: target,
          category: category,
          message: message,
        );

    notifications = [item, ...notifications];
    notifyListeners();
  }
}
