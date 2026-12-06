import 'package:flutter/foundation.dart';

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

  final DriverProfileModel driverProfile = const DriverProfileModel(
    name: 'Mehmet Kaya',
    plate: '27 S 1042',
    phone: '0532 410 27 00',
    schoolPhone: '0342 321 45 00',
  );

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

  // Senaryo (Ne Olurdu) Analizi & Haritada Önizleme
  double weightDuration = 0.45;
  double weightDistance = 0.30;
  double weightOccupancy = 0.25;
  bool whatIfMainRoadBlocked = true;
  String activeScenarioTitle = 'Ana Cadde Kapalı';
  WhatIfResponse? whatIfResponse;
  WhatIfResponse? mapScenarioOverlay;
  String? mapScenarioTitle;
  bool mapScenarioRoadBlocked = false;
  List<HospitalRankingItem> whatIfTopsisPreview = const [];

  // Bildirim Geçmişi
  List<NotificationItemModel> notifications = const [];
  String notificationFilter = 'tumu';
  int _localNotificationId = 100;

  bool get isLoggedIn => currentRole != null;
  bool get isEmergencyModeActive => activeEmergencyHospital != null;
  bool get isSelectedDateToday => isSameDay(selectedDate, DateTime.now());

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

  double get estimatedPickupMinutesForLoggedInStudent {
    final student = loggedInStudent;
    final route = activeRoute;
    if (student == null || route == null) return 0;
    if (!getStudentDayStatus(student.id, selectedDate).attending) return 0;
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

  /// Veli/Öğrenci girişi — yalnızca okul yönetiminin kaydettiği öğrenciler girebilir.
  String? loginAsParent({
    required String studentCodeOrPhone,
    required String pin,
  }) {
    final student = _findRegisteredStudent(studentCodeOrPhone);
    if (student == null) {
      return 'Bu öğrenci numarası veya telefon servis sisteminde kayıtlı değil. '
          'Sadece okul yönetiminin kaydettiği öğrenciler giriş yapabilir.';
    }
    final expectedPin =
        _activatedParentPasswords[student.studentCode] ?? '1234';
    if (pin.trim() != expectedPin) {
      return 'Şifre hatalı. İlk kez giriyorsanız "İlk Giriş Doğrula" sekmesinden şifre belirleyebilirsiniz.';
    }
    currentRole = UserRole.parent;
    loggedInStudentId = student.id;
    parentTabIndex = 0;
    notifyListeners();
    return null;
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
    notifyListeners();

    if (nextBoarded) {
      final st = students[idx];
      await _recordNotification(
        target: 'veli',
        category: 'rota_degisimi',
        message:
            '${st.name} saat $timeStr itibarıyla servise bindi (${st.stopName}).',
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
        final dayTag = formatShortTurkishDate(selectedDate);
        if (result.skippedStudentIds.isNotEmpty) {
          await _recordNotification(
            target: 'hepsi',
            category: 'durak_atlama',
            message:
                '$dayTag rotası güncellendi: ${result.skippedStudentIds.length} durak atlandı, '
                '${result.savedDurationMin.toStringAsFixed(1)} dk ve '
                '${result.savedFuelLiters.toStringAsFixed(2)} L yakıt tasarrufu sağlandı.',
          );
        } else {
          await _recordNotification(
            target: 'okul_yonetimi',
            category: 'rota_degisimi',
            message:
                '$dayTag için tüm ${attendingIds.length} öğrenciyle rota oluşturuldu '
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

  Future<void> startEmergencyNavigation(HospitalRankingItem hospital) async {
    activeEmergencyHospital = hospital;
    mapScenarioOverlay = null;
    mapScenarioTitle = null;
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
    String? scenarioTitle,
  }) {
    if (duration != null) weightDuration = duration;
    if (distance != null) weightDistance = distance;
    if (occupancy != null) weightOccupancy = occupancy;
    if (mainRoadBlocked != null) whatIfMainRoadBlocked = mainRoadBlocked;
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
      );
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
    currentTabIndex = 0;
    notifyListeners();
  }

  void clearMapScenarioOverlay() {
    mapScenarioOverlay = null;
    mapScenarioTitle = null;
    mapScenarioRoadBlocked = false;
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
