import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/kds_models.dart';
import '../services/phone_dialer_service.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/date_strip.dart';
import '../widgets/google_maps_pin_factory.dart';
import '../widgets/map_stop_picker_sheet.dart';
import '../widgets/service_map_view.dart';

class ParentHomeShell extends StatelessWidget {
  const ParentHomeShell({
    super.key,
    required this.controller,
    this.tileProvider,
  });

  final KdsController controller;
  final TileProvider? tileProvider;

  static const _titles = [
    'Canlı Takip',
    'Bildirimler',
    'Profil ve Sağlık',
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final student = controller.loggedInStudent;
        if (student == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final isMapTab = controller.parentTabIndex == 0;
        final pages = [
          _ParentLiveMapTab(
            controller: controller,
            student: student,
            tileProvider: tileProvider,
          ),
          _ParentNotificationsTab(controller: controller),
          _ParentProfileTab(controller: controller, student: student),
        ];

        return Scaffold(
          appBar: isMapTab
              ? null
              : AppBar(
                  title: Text(_titles[controller.parentTabIndex]),
                  actions: [
                    IconButton(
                      tooltip: 'Çıkış Yap',
                      icon: const Icon(Icons.logout_rounded),
                      onPressed: controller.logout,
                    ),
                  ],
                ),
          body: IndexedStack(
            sizing: StackFit.expand,
            index: controller.parentTabIndex,
            children: pages,
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: controller.parentTabIndex,
            onDestinationSelected: controller.setParentTabIndex,
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.location_on_outlined),
                selectedIcon: Icon(Icons.location_on_rounded),
                label: 'Takip',
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: controller.parentNotifications.isNotEmpty,
                  label: Text('${controller.parentNotifications.length}'),
                  backgroundColor: controller.isEmergencyModeActive
                      ? AppTheme.emergencyRed
                      : AppTheme.primaryBlue,
                  child: const Icon(Icons.notifications_outlined),
                ),
                selectedIcon: const Icon(Icons.notifications_active_rounded),
                label: 'Bildirimler',
              ),
              const NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'Profil',
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ParentLiveMapTab extends StatefulWidget {
  const _ParentLiveMapTab({
    required this.controller,
    required this.student,
    this.tileProvider,
  });

  final KdsController controller;
  final StudentModel student;
  final TileProvider? tileProvider;

  @override
  State<_ParentLiveMapTab> createState() => _ParentLiveMapTabState();
}

class _ParentLiveMapTabState extends State<_ParentLiveMapTab> {
  final MapController _mapController = MapController();
  final ValueNotifier<MapCameraRequest?> _cameraRequest =
      ValueNotifier<MapCameraRequest?>(null);
  int _cameraSeq = 0;
  bool _satelliteEnabled = false;
  static const _scopeOptions = ['Sadece Sabah', 'Tüm Gün'];

  @override
  void dispose() {
    _cameraRequest.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _focusBusAndHome() {
    final bus = widget.controller.busLocation;
    final st = widget.student;
    final midLat = (bus.lat + st.lat) / 2.0;
    final midLng = (bus.lng + st.lng) / 2.0;
    _cameraSeq++;
    _cameraRequest.value = MapCameraRequest(
      lat: midLat,
      lng: midLng,
      zoom: 13.5,
      seq: _cameraSeq,
    );
    try {
      _mapController.move(LatLng(midLat, midLng), 13.5);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final student = widget.student;
    final eta = ctrl.estimatedPickupMinutesForLoggedInStudent;
    final stopsAway = ctrl.stopsAwayForLoggedInStudent;
    final etaClock = ctrl.estimatedPickupClockForLoggedInStudent;
    final emergencyHospital = ctrl.activeEmergencyHospital;
    final dayStatus = ctrl.getStudentDayStatus(student.id, ctrl.selectedDate);

    final isEmergency = emergencyHospital != null;
    final activePolyline = isEmergency
        ? emergencyHospital.polyline
        : (ctrl.activeRoute?.polyline ?? const <List<double>>[]);

    final String headline;
    final String subline;
    final Color accent;

    if (isEmergency) {
      headline = emergencyHospital.name;
      subline =
          'Acil yönlendirme • ${emergencyHospital.etaMin.toStringAsFixed(1)} dk';
      accent = AppTheme.emergencyRed;
    } else if (ctrl.isTripCancelled && ctrl.isSelectedDateToday) {
      headline = 'Sefer İptal Edildi';
      subline = 'Bugün aktif öğrenci bulunmuyor';
      accent = AppTheme.emergencyRed;
    } else if (!dayStatus.attending) {
      headline = 'Servis Kullanılmayacak';
      subline = '${dayStatus.absenceScope} izinli • Durak atlandı';
      accent = AppTheme.warningAmber;
    } else if (dayStatus.boarded && ctrl.isSelectedDateToday) {
      headline = 'Öğrenciniz Serviste';
      subline = '${student.stopName} • ${dayStatus.boardedTime ?? "Bindi"}';
      accent = AppTheme.savingsGreen;
    } else if (ctrl.isSelectedDateToday) {
      headline =
          '${eta.toStringAsFixed(0)} dakika • ${stopsAway <= 1 ? "Sıradaki durak" : "$stopsAway durak kaldı"}';
      subline = '${student.stopName} • Tahmini $etaClock';
      accent = ctrl.isTripStarted ? AppTheme.savingsGreen : AppTheme.primaryBlue;
    } else {
      headline = 'Servis Planlandı';
      subline =
          '${KdsController.formatWeekdayLabel(ctrl.selectedDate)} • ${student.stopName}';
      accent = AppTheme.primaryBlue;
    }

    final liveGpsBadge = ctrl.lastGpsUpdatedAt != null
        ? 'Canlı GPS ${ctrl.lastGpsUpdatedAt}'
        : (ctrl.isTripStarted ? 'Servis Yolda' : 'Hazır');

    return SizedBox.expand(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. TAM EKRAN GERCEK SERVIS HARITASI
          Positioned.fill(
          child: ServiceMapView(
            busLocation: ctrl.busLocation,
            driverPlate: ctrl.driverProfile.plate,
            school: ctrl.school,
            students: [student],
            orderedStopIds: dayStatus.attending ? [student.id] : const [],
            skippedStudentIds: dayStatus.attending ? const {} : {student.id},
            boardedStudentIds: dayStatus.boarded ? {student.id} : const {},
            hospitals: isEmergency ? ctrl.hospitals : const [],
            showHospitals: isEmergency,
            activePolyline: activePolyline,
            routeMode:
                isEmergency ? MapRouteMode.emergency : MapRouteMode.normal,
            nextPendingStudentId: student.id,
            recommendedHospitalId: emergencyHospital?.hospitalId,
            deviceGpsLocation: ctrl.deviceGpsLocation,
            deviceGpsAccuracyMeters: ctrl.deviceGpsAccuracyMeters,
            satelliteEnabled: _satelliteEnabled,
            cameraRequest: _cameraRequest,
            mapController: _mapController,
            tileProvider: widget.tileProvider,
            initialCenter: LatLng(
              (ctrl.busLocation.lat + student.lat) / 2.0,
              (ctrl.busLocation.lng + student.lng) / 2.0,
            ),
            initialZoom: 13.4,
          ),
        ),

        // 2. UST YUZEN VELI DURUM VE SOFOR ARAMA CUBUGU
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Material(
              color: Colors.white,
              elevation: 5,
              shadowColor: Colors.black.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${student.name} • ${ctrl.driverProfile.plate}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Icon(
                                Icons.circle,
                                size: 8,
                                color: isEmergency
                                    ? AppTheme.emergencyRed
                                    : AppTheme.savingsGreen,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  liveGpsBadge,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: isEmergency
                                        ? AppTheme.emergencyRed
                                        : AppTheme.savingsGreen,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Konumu Yenile',
                      onPressed: ctrl.refreshLiveServiceForParent,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(
                        Icons.refresh_rounded,
                        size: 20,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    FilledButton.tonalIcon(
                      key: const Key('parent_top_call_driver_button'),
                      onPressed: () => PhoneDialerService.openDialer(
                        context,
                        ctrl.driverProfile.phone,
                        label: ctrl.driverProfile.name,
                      ),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      icon: const Icon(Icons.phone_rounded, size: 17),
                      label: const Text('Şoför'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        ),

        // 3. SAG KENAR KATMAN VE ODAK TUSLARI
        Positioned(
          right: 12,
          bottom: 224,
          child: Column(
            children: [
              Material(
                color: _satelliteEnabled ? AppTheme.primaryBlue : Colors.white,
                elevation: 4,
                shape: const CircleBorder(),
                child: InkWell(
                  key: const Key('parent_map_toggle_layer_button'),
                  onTap: () =>
                      setState(() => _satelliteEnabled = !_satelliteEnabled),
                  customBorder: const CircleBorder(),
                  child: SizedBox(
                    width: 46,
                    height: 46,
                    child: Icon(
                      _satelliteEnabled
                          ? Icons.map_rounded
                          : Icons.layers_rounded,
                      color: _satelliteEnabled
                          ? Colors.white
                          : AppTheme.textPrimary,
                      size: 21,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Material(
                color: Colors.white,
                elevation: 4,
                shape: const CircleBorder(),
                child: InkWell(
                  onTap: _focusBusAndHome,
                  customBorder: const CircleBorder(),
                  child: const SizedBox(
                    width: 46,
                    height: 46,
                    child: Icon(
                      Icons.my_location_rounded,
                      color: AppTheme.primaryBlue,
                      size: 21,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // 4. ALT YUZEN VARIS VE TEK TUS KATILIM KARTI
        Positioned(
          left: 12,
          right: 12,
          bottom: 10,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: isEmergency
                    ? AppTheme.emergencyRed.withValues(alpha: 0.5)
                    : AppTheme.cardBorder,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.16),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AttendanceDateStrip(controller: ctrl),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            headline,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: accent,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subline,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        isEmergency
                            ? Icons.local_hospital_rounded
                            : Icons.directions_bus_filled_rounded,
                        color: accent,
                        size: 23,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Divider(height: 1, color: AppTheme.cardBorder),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Servisi Kullanacak',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ),
                    Switch(
                      key: const Key('parent_attendance_switch'),
                      value: dayStatus.attending,
                      activeThumbColor: AppTheme.savingsGreen,
                      onChanged: (val) => ctrl.toggleStudentAttendance(
                        student.id,
                        val,
                        date: ctrl.selectedDate,
                        initiatedByParent: true,
                      ),
                    ),
                  ],
                ),
                if (!dayStatus.attending)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      children: _scopeOptions.map((scope) {
                        final active = dayStatus.absenceScope == scope;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            key: Key('absence_scope_$scope'),
                            label: Text(scope),
                            selected: active,
                            onSelected: (_) => ctrl.updateAbsenceScopeForDate(
                              student.id,
                              scope,
                              date: ctrl.selectedDate,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
      ),
    );
  }
}

class _ParentNotificationsTab extends StatelessWidget {
  const _ParentNotificationsTab({required this.controller});

  final KdsController controller;

  @override
  Widget build(BuildContext context) {
    final items = controller.parentNotifications;
    if (items.isEmpty) {
      return const Center(
        child: Text(
          'Henüz bildirim bulunmuyor.',
          style: TextStyle(color: AppTheme.textSecondary),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final item = items[index];
        final isEmergency = item.category == 'acil_durum';
        final color = isEmergency
            ? AppTheme.emergencyRed
            : (item.category == 'durak_atlama'
                ? AppTheme.warningAmber
                : AppTheme.primaryBlue);

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    isEmergency
                        ? Icons.emergency_rounded
                        : Icons.notifications_active_rounded,
                    color: color,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            item.categoryLabel,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: color,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            item.timestamp,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.message,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppTheme.textPrimary,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ParentProfileTab extends StatelessWidget {
  const _ParentProfileTab({
    required this.controller,
    required this.student,
  });

  final KdsController controller;
  final StudentModel student;

  static const _bloodTypes = [
    'A Rh+',
    'A Rh-',
    'B Rh+',
    'B Rh-',
    'AB Rh+',
    'AB Rh-',
    '0 Rh+',
    '0 Rh-',
    'Bilinmiyor',
  ];

  static const _healthTagOptions = [
    'Alerji',
    'Astım',
    'Epilepsi',
    'Diyabet',
    'Kalp',
  ];

  Future<void> _updateHomeStop(BuildContext context) async {
    final picked = await showMapStopPickerSheet(
      context: context,
      controller: controller,
      initialStopName: student.stopName,
      initialLat: student.lat,
      initialLng: student.lng,
    );
    if (picked == null) return;
    await controller.updateStudentStopLocation(
      studentId: student.id,
      stopName: picked.stopName,
      lat: picked.lat,
      lng: picked.lng,
    );
  }

  void _showHealthEditSheet(BuildContext context) {
    var selectedBlood = _bloodTypes.contains(student.bloodType)
        ? student.bloodType
        : 'Bilinmiyor';
    final selectedTags = Set<String>.from(student.healthTags);
    final noteController = TextEditingController(text: student.healthNote);
    final phoneController =
        TextEditingController(text: student.emergencyContactPhone);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                20,
                18,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Acil Sağlık Bilgileri',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: selectedBlood,
                    decoration: InputDecoration(
                      labelText: 'Kan Grubu',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    items: _bloodTypes
                        .map(
                          (b) => DropdownMenuItem(value: b, child: Text(b)),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setModalState(() => selectedBlood = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: _healthTagOptions.map((tag) {
                      final active = selectedTags.contains(tag);
                      return FilterChip(
                        key: Key('health_tag_$tag'),
                        label: Text(tag),
                        selected: active,
                        onSelected: (v) {
                          setModalState(() {
                            if (v) {
                              selectedTags.add(tag);
                            } else {
                              selectedTags.remove(tag);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('health_note_field'),
                    controller: noteController,
                    decoration: InputDecoration(
                      labelText: 'Acil İlaç veya Not',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('health_emergency_phone_field'),
                    controller: phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: '2. Acil Telefon',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    key: const Key('save_health_info_button'),
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      await controller.updateStudentHealthInfo(
                        studentId: student.id,
                        bloodType: selectedBlood,
                        healthTags: selectedTags.toList(),
                        healthNote: noteController.text,
                        emergencyContactPhone: phoneController.text,
                      );
                    },
                    child: const Text('Kaydet'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final driver = controller.driverProfile;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Ogrenci Kimlik Karti
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8F0FE),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.school_rounded,
                      color: AppTheme.primaryBlue,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          student.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        Text(
                          'Öğrenci No ${student.studentCode} • ${student.parentPhone}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 2. Acil Saglik Karti
          Card(
            key: const Key('parent_health_card'),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.medical_information_outlined,
                        color: AppTheme.emergencyRed,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Acil Sağlık ve Alerji Kartı',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      TextButton(
                        key: const Key('edit_health_card_button'),
                        onPressed: () => _showHealthEditSheet(context),
                        child: const Text('Düzenle'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _BadgeChip(
                        label: 'Kan ${student.bloodType}',
                        bg: const Color(0xFFFEE2E2),
                        fg: const Color(0xFF991B1B),
                      ),
                      for (final tag in student.healthTags)
                        _BadgeChip(
                          label: tag,
                          bg: const Color(0xFFFEF3C7),
                          fg: const Color(0xFF92400E),
                        ),
                    ],
                  ),
                  if (student.healthNote.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: AppTheme.scaffoldBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        student.healthNote,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ),
                  ],
                  if (student.emergencyContactPhone.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      '2. Acil Tel • ${student.emergencyContactPhone}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 3. Ev Duragi Konumu Guncelleme
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const Icon(
                    Icons.home_work_outlined,
                    color: AppTheme.savingsGreen,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Ev Durağı Konumu',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        Text(
                          student.stopName,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const Key('parent_update_stop_button'),
                    onPressed: () => _updateHomeStop(context),
                    icon: const Icon(Icons.pin_drop_outlined, size: 17),
                    label: const Text('Güncelle'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 4. Atanan Servis & Okul Arama
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.directions_bus_filled_rounded,
                        color: AppTheme.primaryBlue,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${driver.plate} • ${driver.name}',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            Text(
                              driver.phone,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        key: const Key('parent_profile_call_driver_button'),
                        onPressed: () => PhoneDialerService.openDialer(
                          context,
                          driver.phone,
                          label: driver.name,
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.savingsGreen,
                          minimumSize: const Size(0, 38),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        icon: const Icon(Icons.phone_rounded, size: 16),
                        label: const Text('Ara'),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  Row(
                    children: [
                      const Icon(
                        Icons.school_outlined,
                        color: AppTheme.textSecondary,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              controller.school.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            Text(
                              driver.schoolPhone,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      OutlinedButton.icon(
                        key: const Key('parent_profile_call_school_button'),
                        onPressed: () => PhoneDialerService.openDialer(
                          context,
                          driver.schoolPhone,
                          label: controller.school.name,
                        ),
                        icon: const Icon(Icons.phone_outlined, size: 16),
                        label: const Text('Okul'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          OutlinedButton.icon(
            key: const Key('parent_logout_button'),
            onPressed: controller.logout,
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Çıkış Yap'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.emergencyRed,
              side: BorderSide(
                color: AppTheme.emergencyRed.withValues(alpha: 0.5),
              ),
              minimumSize: const Size.fromHeight(46),
            ),
          ),
        ],
      ),
    );
  }
}

class _BadgeChip extends StatelessWidget {
  const _BadgeChip({
    required this.label,
    required this.bg,
    required this.fg,
  });

  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: fg,
        ),
      ),
    );
  }
}
