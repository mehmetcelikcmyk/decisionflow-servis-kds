import 'package:flutter/foundation.dart';

import '../models/kds_models.dart';
import '../services/kds_api_service.dart';

/// DecisionFlow mobil uygulamasının ortak durum yöneticisi.
///
/// Hem Şoför arayüzünü hem de Veli/Öğrenci arayüzünü aynı veri kaynağı
/// üzerinden senkronize eder. Veli öğrencisinin "bugün gelmeyecek" bilgisini
/// girdiğinde şoförün yoklama listesi ve rota tasarrufu anında güncellenir.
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

  final DriverProfileModel driverProfile = const DriverProfileModel(
    name: 'Mehmet Kaya',
    plate: '27 S 1042',
    phone: '0532 410 27 00',
    schoolPhone: '0342 321 45 00',
  );

  int currentTabIndex = 0;
  int parentTabIndex = 0;

  // Veri kaynağı durumu (Ayarlar içinden yönetilir)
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
  int? selectedEmergencyStudentId;
  EmergencyHospitalResponse? emergencyResponse;
  HospitalRankingItem? activeEmergencyHospital;

  StudentModel? get selectedEmergencyStudent {
    if (selectedEmergencyStudentId == null) return null;
    final idx = students.indexWhere((s) => s.id == selectedEmergencyStudentId);
    return idx == -1 ? null : students[idx];
  }

  // Ne Olurdu (What-If) Analizi
  double weightDuration = 0.45;
  double weightDistance = 0.30;
  double weightOccupancy = 0.25;
  bool whatIfMainRoadBlocked = true;
  WhatIfResponse? whatIfResponse;
  List<HospitalRankingItem> whatIfTopsisPreview = const [];

  // Bildirim Geçmişi
  List<NotificationItemModel> notifications = const [];
  String notificationFilter = 'tumu';
  int _localNotificationId = 100;

  bool get isLoggedIn => currentRole != null;
  int get attendingCount => students.where((s) => s.attending).length;
  int get absentCount => students.where((s) => !s.attending).length;
  bool get isEmergencyModeActive => activeEmergencyHospital != null;

  StudentModel? get loggedInStudent {
    if (loggedInStudentId == null) return null;
    final idx = students.indexWhere((s) => s.id == loggedInStudentId);
    return idx == -1 ? null : students[idx];
  }

  /// Veli/Öğrenci panelinde gösterilecek tahmini durağa varış süresi (dk).
  double get estimatedPickupMinutesForLoggedInStudent {
    final student = loggedInStudent;
    final route = activeRoute;
    if (student == null || route == null || !student.attending) return 0;
    final orderIndex = route.orderedStopIds.indexOf(student.id);
    if (orderIndex == -1) return 6.0;
    return 3.0 + (orderIndex * 2.2);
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

  /// Yalnızca veliye görünmesi gereken bildirimler.
  List<NotificationItemModel> get parentNotifications {
    return notifications
        .where((n) => n.target == 'veli' || n.target == 'hepsi')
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

  /// Şoför girişi (kayıtlı servis plakası veya şoför kodu ile).
  String? loginAsDriver({required String plateOrCode, required String pin}) {
    final normalized = plateOrCode.replaceAll(' ', '').toUpperCase();
    final validCodes = {'27S1042', 'SOFOR1', 'SOFOR'};
    if (!validCodes.contains(normalized)) {
      return 'Bu plaka veya şoför kodu sistemde kayıtlı değil. (Demo: 27 S 1042)';
    }
    if (pin.trim() != '1234') {
      return 'Şifre hatalı. Lütfen tekrar deneyin. (Demo şifre: 1234)';
    }
    currentRole = UserRole.driver;
    loggedInStudentId = null;
    currentTabIndex = 0;
    notifyListeners();
    return null;
  }

  /// Veli/Öğrenci girişi — yalnızca servis listesinde kayıtlı öğrenciler girebilir.
  String? loginAsParent({
    required String studentCodeOrPhone,
    required String pin,
  }) {
    final student = _findRegisteredStudent(studentCodeOrPhone);
    if (student == null) {
      return 'Bu öğrenci numarası veya telefon servis sisteminde kayıtlı değil. '
          'Sadece okula kayıtlı servis öğrencileri giriş yapabilir.';
    }
    final expectedPin =
        _activatedParentPasswords[student.studentCode] ?? '1234';
    if (pin.trim() != expectedPin) {
      return 'Şifre hatalı. İlk kez giriyorsanız "Hesap Doğrula" sekmesinden şifre belirleyebilirsiniz.';
    }
    currentRole = UserRole.parent;
    loggedInStudentId = student.id;
    parentTabIndex = 0;
    notifyListeners();
    return null;
  }

  /// Kapalı sistem hesap doğrulama (serbest kayıt yerine kayıtlı öğrenci doğrulaması).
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

  void logout() {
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

  Future<void> toggleStudentAttendance(
    int studentId,
    bool attending, {
    String? returnNote,
    String? absenceScope,
    bool initiatedByParent = false,
  }) async {
    final idx = students.indexWhere((s) => s.id == studentId);
    if (idx == -1) return;

    final targetStudent = students[idx];
    final updatedList = List<StudentModel>.from(students);
    updatedList[idx] = targetStudent.copyWith(
      attending: attending,
      returnNote: attending ? null : (returnNote ?? targetStudent.returnNote),
      clearReturnNote: attending,
      absenceScope: absenceScope ?? targetStudent.absenceScope,
      boarded: attending ? targetStudent.boarded : false,
      clearBoardedTime: !attending,
    );
    students = updatedList;
    hasPendingAttendanceChanges = !initiatedByParent;
    notifyListeners();

    await _api.updateStudentAttendance(studentId, attending);

    final scopeText = absenceScope ?? targetStudent.absenceScope;
    final returnSuffix = (!attending && returnNote != null && returnNote.isNotEmpty)
        ? ' ($scopeText • Dönüş: $returnNote).'
        : '';
    final statusMsg = attending
        ? '${targetStudent.name} (${targetStudent.stopName}) servisi kullanacak olarak güncellendi.'
        : '${targetStudent.name} (${targetStudent.stopName}) bugün gelmeyecek olarak bildirildi.$returnSuffix';

    await _recordNotification(
      target: initiatedByParent ? 'hepsi' : 'okul_yonetimi',
      category: 'durak_atlama',
      message: statusMsg,
    );

    if (initiatedByParent) {
      await applyAttendanceAndOptimizeRoute(recordSummaryNotification: false);
    }
  }

  Future<void> updateParentReturnNote(
    int studentId, {
    String? returnNote,
    String? absenceScope,
  }) async {
    final idx = students.indexWhere((s) => s.id == studentId);
    if (idx == -1) return;

    final targetStudent = students[idx];
    final nextReturn = returnNote ?? targetStudent.returnNote ?? 'Yarın Sabah';
    final nextScope = absenceScope ?? targetStudent.absenceScope;

    final updatedList = List<StudentModel>.from(students);
    updatedList[idx] = targetStudent.copyWith(
      attending: false,
      returnNote: nextReturn,
      absenceScope: nextScope,
      boarded: false,
      clearBoardedTime: true,
    );
    students = updatedList;
    notifyListeners();

    await _recordNotification(
      target: 'hepsi',
      category: 'durak_atlama',
      message:
          'Veli bildirimi: ${targetStudent.name} ($nextScope yok • Dönüş: $nextReturn).',
    );
  }

  /// Şoför yoklamada öğrenciyi "Bindi ✓" olarak işaretler -> veliye anlık bildirim gider.
  Future<void> toggleStudentBoarded(int studentId) async {
    final idx = students.indexWhere((s) => s.id == studentId);
    if (idx == -1) return;

    final targetStudent = students[idx];
    if (!targetStudent.attending) return;

    final now = DateTime.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final nextBoarded = !targetStudent.boarded;

    final updatedList = List<StudentModel>.from(students);
    updatedList[idx] = targetStudent.copyWith(
      boarded: nextBoarded,
      boardedTime: nextBoarded ? timeStr : null,
      clearBoardedTime: !nextBoarded,
    );
    students = updatedList;
    notifyListeners();

    if (nextBoarded) {
      await _recordNotification(
        target: 'veli',
        category: 'rota_degisimi',
        message:
            '${targetStudent.name} saat $timeStr itibarıyla servise bindi (${targetStudent.stopName}).',
      );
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

    await _recordNotification(
      target: 'okul_yonetimi',
      category: 'rota_degisimi',
      message:
          '${targetStudent.name} için sağlık/alerji kartı güncellendi (Kan grubu: $bloodType).',
    );
  }

  /// Acil durum ekranında öğrenci seçildiğinde alerjisi varsa otomatik vaka önerir.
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

      if (recordSummaryNotification) {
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
      }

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

    currentTabIndex = 0;
    notifyListeners();
  }

  Future<void> clearEmergencyMode() async {
    if (activeEmergencyHospital == null) return;
    final prevName = activeEmergencyHospital!.name;
    activeEmergencyHospital = null;

    await _recordNotification(
      target: 'hepsi',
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
