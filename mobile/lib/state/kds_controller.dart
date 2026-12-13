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
  bool whatIfMainRoadBlocked = true;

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

  /// Analiz edilen senaryoyu gerçek servis rotasına uygular ve haritayı açar.
  Future<void> applyWhatIfToRoute() async {
    final point = whatIfScenarioPoint;
    mapScenarioOverlay = null;
    mapScenarioTitle = null;
    scenarioAlternativePolyline = null;
    currentTabIndex = 0;
    notifyListeners();
    await addBlockedPoint(
      lat: point.lat,
      lng: point.lng,
      reason: point.reason,
      type: point.type,
    );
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

  /// Sıradaki alınacak (geliyor ve henüz binmemiş) öğrenci durağı.
  StudentModel? get nextPendingStudent {
    final pending = pendingStudentsInOrder;
    return pending.isEmpty ? null : pending.first;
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

  /// Şoför girişi (plaka, otobüs kapasitesi ve gerçek hedef okul seçimi ile).
  String? loginAsDriver({
    required String plateOrCode,
    required String pin,
    int? capacity,
    SchoolModel? targetSchool,
  }) {
    final normalized = plateOrCode.replaceAll(' ', '').toUpperCase();
    final validCodes = {'27S1042', 'SOFOR1', 'SOFOR'};
    if (!validCodes.contains(normalized)) {
      return 'Bu plaka veya şoför kodu sistemde kayıtlı değil. (Demo: 27 S 1042)';
    }
    if (pin.trim() != '1234') {
      return 'Şifre hatalı. Lütfen tekrar deneyin. (Demo şifre: 1234)';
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

    currentRole = UserRole.driver;
    loggedInStudentId = null;
    currentTabIndex = 0;
    notifyListeners();

    if (schoolChanged) {
      // Seçilen gerçek okul için sokak bazlı rotayı arka planda yenile
      applyAttendanceAndOptimizeRoute(recordSummaryNotification: false);
    }
    return null;
  }

  /// Otobüs kapasitesini günceller.
  void updateBusCapacity(int capacity) {
    final clamped = capacity.clamp(4, 55);
    if (clamped == busCapacity) return;
    busCapacity = clamped;
    notifyListeners();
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
    await applyAttendanceAndOptimizeRoute(recordSummaryNotification: false);
  }

  /// Servis listesine yeni öğrenci ekler ve gerçek yol rotasını günceller.
  /// Kapasite doluysa veya zorunlu alanlar boşsa hata mesajı döndürür.
  Future<String?> addStudent({
    required String name,
    required String stopName,
    required double lat,
    required double lng,
    String parentName = '',
    String parentPhone = '',
    String studentCode = '',
  }) async {
    final cleanName = name.trim();
    final cleanStop = stopName.trim();
    final cleanParentName = parentName.trim();
    final cleanParentPhone = parentPhone.trim();
    final cleanStudentCode = studentCode.trim();

    if (cleanName.isEmpty || cleanStop.isEmpty) {
      return 'Lütfen öğrenci adı ve durak adını girin.';
    }
    if (students.length >= busCapacity) {
      return 'Otobüs kapasitesi dolu ($busCapacity kişilik). '
          'Yeni öğrenci eklemek için kapasiteyi artırın veya mevcut bir öğrenciyi çıkarın.';
    }

    var nextId = 1;
    for (final s in students) {
      if (s.id >= nextId) nextId = s.id + 1;
    }

    final newStudent = StudentModel(
      id: nextId,
      name: cleanName,
      stopName: cleanStop,
      lat: lat,
      lng: lng,
      attending: true,
      customStudentCode: cleanStudentCode.isNotEmpty ? cleanStudentCode : null,
      parentName: cleanParentName.isNotEmpty ? cleanParentName : null,
      customParentPhone: cleanParentPhone.isNotEmpty ? cleanParentPhone : null,
      emergencyContactPhone: cleanParentPhone,
    );

    students = [...students, newStudent];
    final key = dateKey(selectedDate);
    final dayMap = _attendanceByDate.putIfAbsent(key, () => {});
    dayMap[nextId] = const StudentDayStatus(attending: true);
    isTripCancelled = false;
    notifyListeners();

    final parentInfo = cleanParentName.isNotEmpty || cleanParentPhone.isNotEmpty
        ? ' • Veli: ${cleanParentName.isNotEmpty ? cleanParentName : '-'} ${cleanParentPhone.isNotEmpty ? '($cleanParentPhone)' : ''}'
        : '';
    await _recordNotification(
      target: 'okul_yonetimi',
      category: 'rota_degisimi',
      message:
          '$cleanName ($cleanStop, No: ${newStudent.studentCode}$parentInfo) servis öğrenci listesine eklendi.',
    );

    await applyAttendanceAndOptimizeRoute(recordSummaryNotification: false);
    return null;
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

    await _recordNotification(
      target: 'okul_yonetimi',
      category: 'durak_atlama',
      message:
          '${removed.name} (${removed.stopName}) servis listesinden çıkarıldı.',
    );

    await applyAttendanceAndOptimizeRoute(recordSummaryNotification: false);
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

  /// Telefonun gercek GPS sensorunden konumu alir, servis aracini o noktaya
  /// tasir ve rotayi yeni baslangic noktasina gore gunceller.
  Future<String?> updateBusLocationFromGps() async {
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

      final pos = await Geolocator.getLastKnownPosition() ??
          await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
              timeLimit: Duration(seconds: 10),
            ),
          );

      busLocation = GeoPointModel(lat: pos.latitude, lng: pos.longitude);
      notifyListeners();
      await applyAttendanceAndOptimizeRoute(recordSummaryNotification: false);
      return null;
    } catch (_) {
      return 'Konum alınamadı. Mevcut servis konumu korunuyor.';
    }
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
    // Araç konumunu rota sırasındaki en son binen öğrencinin durağına taşı
    // Böylece geçilen yollar Google Maps gibi otomatik solar
    _syncBusLocationToBoardedProgress();
    notifyListeners();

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
    tripStartedAt = DateTime.now();
    notifyListeners();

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
    tripStartedAt = null;
    completedTrailPolyline = const [];
    busLocation = _initialBusLocation;
    notifyListeners();

    await _recordNotification(
      target: 'hepsi',
      category: 'sefer_bildirimi',
      message: 'Servis seferi tamamlandı (${driverProfile.plate}).',
    );
  }

  /// Servis aracının konumunu rota sırasındaki son binen öğrenciye göre günceller.
  void _syncBusLocationToBoardedProgress() {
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
    if (!isTripStarted) {
      // Sefer henüz başlamadıysa otobüs başlangıç noktasında sabit kalır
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
      );
      if (oldRoute != null) {
        previousRoute = oldRoute;
      }
      activeRoute = result;
      hasPendingAttendanceChanges = false;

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
      );
      activeRoute = result;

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
      );
      activeRoute = result;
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
        blockedPointOverride:
            whatIfMainRoadBlocked ? whatIfScenarioPoint : null,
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
