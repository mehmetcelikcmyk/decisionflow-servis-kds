import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/kds_models.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/driver_bottom_summary_card.dart';
import '../widgets/map_info_bubble.dart';
import '../widgets/service_map_view.dart';

/// 1. Sekme: Şoför Ana Harita Ekranı (Şerife Yasin).
///
/// Özellikler:
/// - Gaziantep merkezli OpenStreetMap harita ekranı (kaydırma & yakınlaştırma)
/// - Servis, alınacak/bindi/atlanan öğrenci durakları, okul, hastane ve engel pinleri
/// - Pine dokununca açılan yüksek kontrastlı bilgi balonu
/// - Normal (mavi), alternatif/engel sonrası (eski kesikli gri + yeni mavi/turuncu)
///   ve acil hastane (eski kesikli gri + yeni kırmızı) rota katmanları
/// - Harita üzerinden yol kapalı veya yoğun trafik engeli ekleyip rota yeniden hesaplatma
/// - Alt sabit şoför özet kartı ve tek tuşla acil durum geçişi
class DriverMapScreen extends StatefulWidget {
  const DriverMapScreen({
    super.key,
    required this.controller,
    required this.onOpenEmergency,
    this.tileProvider,
  });

  final KdsController controller;
  final VoidCallback onOpenEmergency;

  /// Test veya çevrimdışı özel harita katmanı enjeksiyonu için opsiyonel sağlayıcı.
  final TileProvider? tileProvider;

  @override
  State<DriverMapScreen> createState() => _DriverMapScreenState();
}

class _DriverMapScreenState extends State<DriverMapScreen> {
  final MapController _mapController = MapController();

  bool _isObstacleMode = false;
  String? _selectedMarkerId;
  String? _selectedMarkerType; // 'bus' | 'school' | 'student' | 'hospital' | 'obstacle'
  int? _selectedEntityId;

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  void _clearSelection() {
    if (_selectedMarkerId == null) return;
    setState(() {
      _selectedMarkerId = null;
      _selectedMarkerType = null;
      _selectedEntityId = null;
    });
  }

  void _selectMarker(String markerId, String type, [int? entityId]) {
    setState(() {
      _selectedMarkerId = markerId;
      _selectedMarkerType = type;
      _selectedEntityId = entityId;
    });
  }

  void _moveCamera(LatLng target, double zoom) {
    try {
      _mapController.move(target, zoom);
    } catch (_) {
      // Harita henüz ilk layout'unu tamamlamadıysa güvenle yoksay.
    }
  }

  void _zoomBy(double delta) {
    try {
      final cam = _mapController.camera;
      final nextZoom = (cam.zoom + delta).clamp(10.5, 18.5);
      _mapController.move(cam.center, nextZoom);
    } catch (_) {
      // Kamera hazır değilse yoksay.
    }
  }

  void _recenterMap() {
    final ctrl = widget.controller;
    final emergency = ctrl.activeEmergencyHospital;
    if (emergency != null) {
      final targetIdx =
          ctrl.hospitals.indexWhere((h) => h.id == emergency.hospitalId);
      if (targetIdx != -1) {
        final h = ctrl.hospitals[targetIdx];
        _moveCamera(
          LatLng(
            (ctrl.busLocation.lat + h.lat) / 2.0,
            (ctrl.busLocation.lng + h.lng) / 2.0,
          ),
          12.8,
        );
        return;
      }
    }
    _moveCamera(ServiceMapView.defaultGaziantepCenter, 13.0);
  }

  Future<void> _useDeviceGpsLocation() async {
    final err = await widget.controller.updateBusLocationFromGps();
    if (!mounted) return;
    if (err == null) {
      final bus = widget.controller.busLocation;
      _moveCamera(LatLng(bus.lat, bus.lng), 14.5);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Mevcut GPS konumu alındı, rota güncellendi.'),
        ),
      );
    } else {
      _recenterMap();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(err),
        ),
      );
    }
  }

  void _focusNextStop() {
    final ctrl = widget.controller;
    final emergency = ctrl.activeEmergencyHospital;
    if (emergency != null) {
      final idx =
          ctrl.hospitals.indexWhere((h) => h.id == emergency.hospitalId);
      if (idx != -1) {
        final h = ctrl.hospitals[idx];
        _moveCamera(LatLng(h.lat, h.lng), 14.8);
        _selectMarker('hospital_${h.id}', 'hospital', h.id);
        return;
      }
    }
    final nextStudent = ctrl.nextPendingStudent;
    if (nextStudent != null) {
      _moveCamera(LatLng(nextStudent.lat, nextStudent.lng), 15.0);
      _selectMarker('student_${nextStudent.id}', 'student', nextStudent.id);
    } else {
      _moveCamera(LatLng(ctrl.school.lat, ctrl.school.lng), 15.0);
      _selectMarker('school', 'school');
    }
  }

  void _handleMapTap(LatLng point) {
    if (_isObstacleMode) {
      _showAddObstacleSheet(point);
    } else {
      _clearSelection();
    }
  }

  void _handleMapLongPress(LatLng point) {
    _showAddObstacleSheet(point);
  }

  Future<void> _showAddObstacleSheet(LatLng point) async {
    var selectedType = 'road_closed';
    var selectedReason = 'Yol çalışması / kapalı yol';

    const closedReasons = [
      'Yol çalışması / kapalı yol',
      'Kaza nedeniyle kapalı şerit',
      'Ana cadde kapalı',
    ];
    const trafficReasons = [
      'Yoğun sabah trafiği',
      'Kavşak tıkanıklığı',
      'Okul bölgesi yavaş akış',
    ];

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final isTraffic = selectedType == 'heavy_traffic';
            final reasons = isTraffic ? trafficReasons : closedReasons;

            return Padding(
              padding: EdgeInsets.fromLTRB(
                18,
                16,
                18,
                MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppTheme.cardBorder,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Yol Engeli Ekle ve Rotayı Yenile',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Seçilen konum: ${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 2 Büyük Şoför Dostu Engel Türü Butonu
                  Row(
                    children: [
                      Expanded(
                        child: _ObstacleTypeCard(
                          cardKey: const Key('obstacle_type_road_closed'),
                          icon: Icons.do_not_disturb_on_rounded,
                          label: 'Yol Kapalı',
                          subtitle: 'Çalışma / Kaza',
                          color: AppTheme.emergencyRed,
                          selected: !isTraffic,
                          onTap: () => setModalState(() {
                            selectedType = 'road_closed';
                            selectedReason = closedReasons.first;
                          }),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ObstacleTypeCard(
                          cardKey: const Key('obstacle_type_heavy_traffic'),
                          icon: Icons.traffic_rounded,
                          label: 'Yoğun Trafik',
                          subtitle: 'Tıkanıklık',
                          color: AppTheme.warningAmber,
                          selected: isTraffic,
                          onTap: () => setModalState(() {
                            selectedType = 'heavy_traffic';
                            selectedReason = trafficReasons.first;
                          }),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: reasons.map((reason) {
                      final active = selectedReason == reason;
                      return ChoiceChip(
                        label: Text(reason),
                        selected: active,
                        selectedColor:
                            (isTraffic
                                    ? AppTheme.warningAmber
                                    : AppTheme.emergencyRed)
                                .withValues(alpha: 0.16),
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: active
                              ? (isTraffic
                                  ? AppTheme.warningAmber
                                  : AppTheme.emergencyRedDark)
                              : AppTheme.textPrimary,
                        ),
                        onSelected: (_) =>
                            setModalState(() => selectedReason = reason),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),

                  FilledButton.icon(
                    key: const Key('confirm_add_obstacle_button'),
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      setState(() => _isObstacleMode = false);
                      final res = await widget.controller.addBlockedPoint(
                        lat: point.latitude,
                        lng: point.longitude,
                        reason: selectedReason,
                        type: selectedType,
                      );
                      if (!mounted || res == null) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          behavior: SnackBarBehavior.floating,
                          backgroundColor: AppTheme.primaryBlue,
                          content: Text(
                            'Engel eklendi ($selectedReason). Yeni karar destek rotası çizildi (${res.totalDurationMin.toStringAsFixed(1)} dk).',
                          ),
                        ),
                      );
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: isTraffic
                          ? AppTheme.warningAmber
                          : AppTheme.emergencyRed,
                    ),
                    icon: const Icon(Icons.alt_route_rounded),
                    label: const Text('Engeli Ekle ve Yeni Rota Hesapla'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  MapInfoBubbleData? _buildSelectedBubbleData(
    KdsController ctrl,
    List<BlockedPointModel> visibleBlockedPoints,
  ) {
    if (_selectedMarkerType == null || _selectedMarkerId == null) return null;

    switch (_selectedMarkerType) {
      case 'bus':
        final providerLabel =
            (ctrl.activeRoute?.provider == 'osrm') ? 'Canlı OSRM' : 'Yerel KDS';
        return MapInfoBubbleData(
          markerId: 'bus',
          title: 'Servis Aracı • ${ctrl.driverProfile.plate}',
          subtitle: 'Şoför: ${ctrl.driverProfile.name}',
          badgeText: ctrl.isEmergencyModeActive ? 'ACİL MOD' : 'CANLI KONUM',
          accentColor: ctrl.isEmergencyModeActive
              ? AppTheme.emergencyRed
              : AppTheme.primaryBlue,
          icon: Icons.directions_bus_filled_rounded,
          details: [
            'Rota: $providerLabel',
            '${ctrl.attendingCount}/${ctrl.students.length} öğrenci',
            '${ctrl.busLocation.lat.toStringAsFixed(4)}, ${ctrl.busLocation.lng.toStringAsFixed(4)}',
          ],
        );

      case 'school':
        return MapInfoBubbleData(
          markerId: 'school',
          title: ctrl.school.name,
          subtitle: ctrl.school.address,
          badgeText: 'HEDEF OKUL',
          accentColor: const Color(0xFF312E81),
          icon: Icons.school_rounded,
          details: [
            'Tahmini varış: ${ctrl.estimatedSchoolArrivalMin.toStringAsFixed(1)} dk',
            'Kalan mesafe: ${ctrl.remainingDistanceKm.toStringAsFixed(1)} km',
          ],
        );

      case 'student':
        final idx = ctrl.students.indexWhere((s) => s.id == _selectedEntityId);
        if (idx == -1) return null;
        final st = ctrl.students[idx];
        final dayStatus = ctrl.getStudentDayStatus(st.id, ctrl.selectedDate);
        final stopIdx = ctrl.activeRoute?.orderedStopIds.indexOf(st.id) ?? -1;
        final isSkipped = !dayStatus.attending;
        final isBoarded = dayStatus.boarded && ctrl.isSelectedDateToday;

        final badge = isSkipped
            ? 'ATLANAN DURAK'
            : (isBoarded
                ? 'SERVİSE BİNDİ'
                : (stopIdx >= 0 ? 'DURAK #${stopIdx + 1}' : 'ÖĞRENCİ DURAĞI'));
        final accent = isSkipped
            ? AppTheme.textSecondary
            : (isBoarded ? AppTheme.savingsGreen : AppTheme.primaryBlue);

        final stopsAway = ctrl.getStopsAwayForStudent(st.id);
        final etaMin = ctrl.getEtaMinutesForStudent(st.id);
        final etaClock = ctrl.getArrivalClockForStudent(st.id);

        final details = <String>[
          'Öğrenci No: ${st.studentCode}',
          if (st.parentName != null && st.parentName!.isNotEmpty)
            'Veli: ${st.parentName} (${st.parentPhone})'
          else
            'Veli Tel: ${st.parentPhone}',
          if (!isSkipped && !isBoarded && stopsAway > 0)
            stopsAway == 1
                ? 'Sıradaki durak (1 durak sonra)'
                : '$stopsAway durak sonra',
          if (!isSkipped && !isBoarded && etaMin > 0)
            'Tahmini geliş: ~${etaMin.toStringAsFixed(0)} dk ($etaClock)',
          if (isSkipped) 'Durum: ${dayStatus.absenceScope} gelmeyecek',
          if (isBoarded && dayStatus.boardedTime != null)
            'Biniş: ${dayStatus.boardedTime}',
          if (st.hasHealthAlert)
            'Sağlık: ${st.healthTags.isNotEmpty ? st.healthTags.join(", ") : st.bloodType}',
        ];

        return MapInfoBubbleData(
          markerId: 'student_${st.id}',
          title: st.name,
          subtitle: st.stopName,
          badgeText: badge,
          accentColor: accent,
          icon: isSkipped
              ? Icons.person_off_rounded
              : (isBoarded
                  ? Icons.check_circle_rounded
                  : Icons.person_pin_circle_rounded),
          details: details,
          primaryActionLabel: (!isSkipped && ctrl.isSelectedDateToday)
              ? (isBoarded ? 'Binişi Geri Al' : 'Servise Bindi ✓')
              : (isSkipped ? 'Durağa Dahil Et' : null),
          primaryActionIcon: (!isSkipped && ctrl.isSelectedDateToday)
              ? (isBoarded ? Icons.undo_rounded : Icons.check_rounded)
              : Icons.add_location_alt_rounded,
          onPrimaryAction: (!isSkipped && ctrl.isSelectedDateToday)
              ? () => ctrl.toggleStudentBoarded(st.id)
              : (isSkipped
                  ? () async {
                      await ctrl.toggleStudentAttendance(st.id, true);
                      await ctrl.applyAttendanceAndOptimizeRoute();
                    }
                  : null),
          secondaryActionLabel: !isSkipped ? 'Atla' : null,
          onSecondaryAction: !isSkipped
              ? () async {
                  await ctrl.toggleStudentAttendance(st.id, false);
                  await ctrl.applyAttendanceAndOptimizeRoute();
                }
              : null,
        );

      case 'hospital':
        final idx = ctrl.hospitals.indexWhere((h) => h.id == _selectedEntityId);
        if (idx == -1) return null;
        final h = ctrl.hospitals[idx];
        final isActiveTarget = ctrl.activeEmergencyHospital?.hospitalId == h.id;
        return MapInfoBubbleData(
          markerId: 'hospital_${h.id}',
          title: h.name,
          subtitle: '${h.district}, Gaziantep',
          badgeText: isActiveTarget ? 'AKTİF ACİL HEDEF' : 'HASTANE',
          accentColor: AppTheme.emergencyRed,
          icon: Icons.local_hospital_rounded,
          details: [
            'Yoğunluk: %${h.occupancyPercent.toInt()}',
            'Çocuk Acil: ${h.pediatricErScore.toStringAsFixed(0)}/10',
            'Travma: ${h.traumaScore.toStringAsFixed(0)}/10',
          ],
          primaryActionLabel: isActiveTarget
              ? 'Acil Rotayı Bitir'
              : 'Bu Hastaneye Acil Rota Başlat',
          primaryActionIcon: isActiveTarget
              ? Icons.stop_circle_outlined
              : Icons.emergency_share_rounded,
          onPrimaryAction: () async {
            if (isActiveTarget) {
              await ctrl.clearEmergencyMode();
            } else {
              await ctrl.startDirectEmergencyToHospital(h);
            }
          },
        );

      case 'obstacle':
        final idx = _selectedEntityId ?? -1;
        if (idx < 0 || idx >= visibleBlockedPoints.length) return null;
        final blk = visibleBlockedPoints[idx];
        final isScenarioOnlyObstacle = idx >= ctrl.blockedPoints.length;

        return MapInfoBubbleData(
          markerId: 'obstacle_$idx',
          title: blk.isHeavyTraffic ? 'Yoğun Trafik Engeli' : 'Yol Kapalı Engeli',
          subtitle: blk.reason,
          badgeText: isScenarioOnlyObstacle ? 'SENARYO ENGELİ' : 'AKTİF ENGEL',
          accentColor:
              blk.isHeavyTraffic ? AppTheme.warningAmber : AppTheme.emergencyRed,
          icon: blk.isHeavyTraffic
              ? Icons.traffic_rounded
              : Icons.do_not_disturb_on_rounded,
          details: [
            '${blk.lat.toStringAsFixed(4)}, ${blk.lng.toStringAsFixed(4)}',
          ],
          primaryActionLabel:
              isScenarioOnlyObstacle ? 'Senaryoyu Kapat' : 'Engeli Kaldır',
          primaryActionIcon: Icons.delete_outline_rounded,
          onPrimaryAction: () async {
            _clearSelection();
            if (isScenarioOnlyObstacle) {
              ctrl.clearMapScenarioOverlay();
            } else {
              await ctrl.removeBlockedPoint(idx);
            }
          },
        );
    }

    return null;
  }

  Future<void> _handleStartTrip() async {
    final notifiedCount = await widget.controller.startTrip();
    if (!mounted) return;
    _focusNextStop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
        backgroundColor: AppTheme.savingsGreen,
        content: Text(
          'Sefer başlatıldı! $notifiedCount öğrenciye kaç durak sonra gelineceği ve tahmini geliş zamanı bildirildi.',
        ),
      ),
    );
  }

  Future<void> _handleStopTrip() async {
    await widget.controller.stopTrip();
    if (!mounted) return;
    _recenterMap();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('Sefer sonlandırıldı.'),
      ),
    );
  }

  Future<void> _handleBoardNextStudent() async {
    final next = widget.controller.nextPendingStudent;
    if (next == null) return;
    await widget.controller.toggleStudentBoarded(next.id);
    if (!mounted) return;
    final upcoming = widget.controller.nextPendingStudent;
    final msg = upcoming != null
        ? '${next.name} servise bindi. Sıradaki: ${upcoming.name} (~${widget.controller.getEtaMinutesForStudent(upcoming.id).toStringAsFixed(0)} dk).'
        : '${next.name} servise bindi. Tüm öğrenciler alındı, okula gidiliyor.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppTheme.savingsGreen,
        content: Text(msg),
      ),
    );
  }

  void _showStudentEtaSheet() {
    final ctrl = widget.controller;
    final orderedIds = ctrl.activeRoute?.orderedStopIds ??
        ctrl.students.map((s) => s.id).toList();
    final activeStudents = <StudentModel>[];
    for (final id in orderedIds) {
      final idx = ctrl.students.indexWhere((s) => s.id == id);
      if (idx != -1) activeStudents.add(ctrl.students[idx]);
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.62,
          minChildSize: 0.4,
          maxChildSize: 0.88,
          builder: (ctx, scrollController) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppTheme.cardBorder,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Öğrenci Durak Varışları (Canlı ETA)',
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      if (ctrl.isTripStarted)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color:
                                AppTheme.savingsGreen.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Text(
                            'Bildirildi ✓',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.savingsGreen,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Gerçek yol ağına göre her öğrenciye kaç durak sonra gelineceği ve tahmini varış saati:',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView.separated(
                      key: const Key('student_eta_sheet_list'),
                      controller: scrollController,
                      itemCount: activeStudents.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (ctx, i) {
                        final st = activeStudents[i];
                        final dayStatus =
                            ctrl.getStudentDayStatus(st.id, ctrl.selectedDate);
                        final isBoarded = dayStatus.boarded;
                        final stopsAway = ctrl.getStopsAwayForStudent(st.id);
                        final etaMin = ctrl.getEtaMinutesForStudent(st.id);
                        final clock = ctrl.getArrivalClockForStudent(st.id);

                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: isBoarded
                                ? AppTheme.savingsGreen.withValues(alpha: 0.08)
                                : (stopsAway == 1
                                    ? AppTheme.primaryBlue
                                        .withValues(alpha: 0.08)
                                    : AppTheme.scaffoldBg),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: stopsAway == 1
                                  ? AppTheme.primaryBlue.withValues(alpha: 0.45)
                                  : AppTheme.cardBorder,
                            ),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 16,
                                backgroundColor: isBoarded
                                    ? AppTheme.savingsGreen
                                    : (stopsAway == 1
                                        ? AppTheme.primaryBlue
                                        : AppTheme.primaryBlue
                                            .withValues(alpha: 0.14)),
                                child: isBoarded
                                    ? const Icon(
                                        Icons.check_rounded,
                                        color: Colors.white,
                                        size: 16,
                                      )
                                    : Text(
                                        '${i + 1}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: stopsAway == 1
                                              ? Colors.white
                                              : AppTheme.primaryBlue,
                                        ),
                                      ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      st.name,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      st.stopName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppTheme.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (isBoarded)
                                Text(
                                  'Bindi (${dayStatus.boardedTime ?? ''})',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.savingsGreen,
                                  ),
                                )
                              else
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      stopsAway == 1
                                          ? 'Sıradaki Durak'
                                          : '$stopsAway durak sonra',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: stopsAway == 1
                                            ? AppTheme.primaryBlue
                                            : AppTheme.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      '~${etaMin.toStringAsFixed(0)} dk • $clock',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.warningAmber,
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        );
                      },
                    ),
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
    final ctrl = widget.controller;
    final emergencyHospital = ctrl.activeEmergencyHospital;
    final isEmergency = emergencyHospital != null;
    final scenario = ctrl.mapScenarioOverlay;
    final isScenarioPreview = !isEmergency && scenario != null;

    // Haritada çizilecek eski (kesikli gri) ve aktif (canlı renkli) rotaları belirle
    final List<List<double>> activePolyline;
    final List<List<double>> previousPolyline;
    final MapRouteMode routeMode;

    if (isEmergency) {
      activePolyline = emergencyHospital.polyline;
      previousPolyline = ctrl.activeRoute?.polyline ?? const [];
      routeMode = MapRouteMode.emergency;
    } else if (isScenarioPreview) {
      activePolyline =
          ctrl.scenarioAlternativePolyline ?? ctrl.activeRoute?.polyline ?? const [];
      previousPolyline = ctrl.activeRoute?.polyline ?? const [];
      routeMode = MapRouteMode.alternative;
    } else if (ctrl.blockedPoints.isNotEmpty) {
      activePolyline = ctrl.activeRoute?.polyline ?? const [];
      previousPolyline = ctrl.previousRoute?.polyline ?? const [];
      routeMode = MapRouteMode.alternative;
    } else {
      activePolyline = ctrl.activeRoute?.polyline ?? const [];
      previousPolyline = ctrl.previousRoute?.polyline ?? const [];
      routeMode = MapRouteMode.normal;
    }

    // Senaryo önizlemesinde ana cadde kapalıysa haritada engel pinini de göster
    final visibleBlockedPoints = <BlockedPointModel>[
      ...ctrl.blockedPoints,
      if (isScenarioPreview && ctrl.mapScenarioRoadBlocked)
        const BlockedPointModel(
          lat: 37.0680,
          lng: 37.3520,
          reason: 'Ana cadde kapalı (Senaryo)',
        ),
    ];

    final selectedBubble = _buildSelectedBubbleData(ctrl, visibleBlockedPoints);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Üst durum şeritleri (Acil Durum / Senaryo Önizleme / Engel Ekleme Rehberi)
        if (isEmergency)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: _ActiveEmergencyStrip(controller: ctrl),
          )
        else if (isScenarioPreview)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: _ScenarioPreviewStrip(controller: ctrl),
          ),

        if (_isObstacleMode)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: _ObstacleModeBanner(
              onCancel: () => setState(() => _isObstacleMode = false),
            ),
          ),

        // Ana Harita Alanı
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: _isObstacleMode
                        ? AppTheme.warningAmber
                        : (isEmergency
                            ? AppTheme.emergencyRed
                            : AppTheme.cardBorder),
                    width: _isObstacleMode || isEmergency ? 2 : 1,
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Stack(
                  children: [
                    // 1. Temiz, dışarıdan veri alan OSM Harita Bileşeni
                    Positioned.fill(
                      child: ServiceMapView(
                        busLocation: ctrl.busLocation,
                        driverPlate: ctrl.driverProfile.plate,
                        school: ctrl.school,
                        students: ctrl.students,
                        orderedStopIds:
                            ctrl.activeRoute?.orderedStopIds ?? const [],
                        skippedStudentIds: ctrl.skippedStudentIdSet,
                        boardedStudentIds: ctrl.boardedStudentIdSet,
                        hospitals: ctrl.hospitals,
                        activePolyline: activePolyline,
                        previousPolyline: previousPolyline,
                        completedTrailPolyline: ctrl.completedTrailPolyline,
                        blockedPoints: visibleBlockedPoints,
                        routeMode: routeMode,
                        nextPendingStudentId: ctrl.nextPendingStudent?.id,
                        recommendedHospitalId: emergencyHospital?.hospitalId,
                        selectedMarkerId: _selectedMarkerId,
                        mapController: _mapController,
                        tileProvider: widget.tileProvider,
                        onMapTap: _handleMapTap,
                        onMapLongPress: _handleMapLongPress,
                        onBusTap: () => _selectMarker('bus', 'bus'),
                        onSchoolTap: () => _selectMarker('school', 'school'),
                        onStudentTap: (s) =>
                            _selectMarker('student_${s.id}', 'student', s.id),
                        onHospitalTap: (h) =>
                            _selectMarker('hospital_${h.id}', 'hospital', h.id),
                        onBlockedPointTap: (idx, _) =>
                            _selectMarker('obstacle_$idx', 'obstacle', idx),
                      ),
                    ),

                    // Sol üst: Rota durumu ve renk lejandı
                    Positioned(
                      top: 10,
                      left: 10,
                      child: _RouteLegendPill(
                        routeMode: routeMode,
                        hasPreviousRoute: previousPolyline.length >= 2,
                        hasPassedRoute:
                            !isEmergency && ctrl.hasPassedRoute,
                        hasObstacles: visibleBlockedPoints.isNotEmpty,
                        isScenario: isScenarioPreview,
                      ),
                    ),

                    // Sağ üst: Şoför dostu büyük dokunma hedefli harita kontrolleri
                    Positioned(
                      top: 10,
                      right: 10,
                      child: Column(
                        children: [
                          _MapActionButton(
                            buttonKey:
                                const Key('map_toggle_obstacle_mode_button'),
                            icon: _isObstacleMode
                                ? Icons.close_rounded
                                : Icons.add_road_rounded,
                            tooltip: _isObstacleMode
                                ? 'Engel Modunu Kapat'
                                : 'Yol Engeli Ekle',
                            backgroundColor: _isObstacleMode
                                ? AppTheme.warningAmber
                                : Colors.white,
                            foregroundColor: _isObstacleMode
                                ? Colors.white
                                : AppTheme.emergencyRed,
                            onPressed: () {
                              _clearSelection();
                              setState(
                                () => _isObstacleMode = !_isObstacleMode,
                              );
                            },
                          ),
                          if (ctrl.blockedPoints.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            _MapActionButton(
                              buttonKey: const Key('map_clear_obstacles_button'),
                              icon: Icons.layers_clear_rounded,
                              tooltip: 'Tüm Engelleri Temizle',
                              backgroundColor: const Color(0xFFFFF5F5),
                              foregroundColor: AppTheme.emergencyRed,
                              onPressed: () async {
                                _clearSelection();
                                await ctrl.clearBlockedPoints();
                              },
                            ),
                          ],
                          const SizedBox(height: 8),
                          _MapActionButton(
                            buttonKey: const Key('map_zoom_in_button'),
                            icon: Icons.add_rounded,
                            tooltip: 'Yakınlaştır',
                            onPressed: () => _zoomBy(1.0),
                          ),
                          const SizedBox(height: 6),
                          _MapActionButton(
                            buttonKey: const Key('map_zoom_out_button'),
                            icon: Icons.remove_rounded,
                            tooltip: 'Uzaklaştır',
                            onPressed: () => _zoomBy(-1.0),
                          ),
                          const SizedBox(height: 8),
                          _MapActionButton(
                            buttonKey: const Key('map_recenter_button'),
                            icon: Icons.my_location_rounded,
                            tooltip: 'Mevcut Konumumu Al',
                            foregroundColor: AppTheme.primaryBlue,
                            onPressed: _useDeviceGpsLocation,
                          ),
                        ],
                      ),
                    ),

                    // Harita içi bilgi balonu (herhangi bir pine dokunulunca açılır)
                    if (selectedBubble != null)
                      Positioned(
                        left: 10,
                        right: 10,
                        bottom: 10,
                        child: MapInfoBubble(
                          data: selectedBubble,
                          onClose: _clearSelection,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // Ekranın altında sabit Şoför Özet Kartı + Sefere Başla + Tek Tuş Acil Durum Geçişi
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: DriverBottomSummaryCard(
            nextStudent: ctrl.nextPendingStudent,
            nextStopOrder: ctrl.nextPendingStopOrder,
            nextStopEtaMin: ctrl.nextPendingStudent != null
                ? ctrl.getEtaMinutesForStudent(ctrl.nextPendingStudent!.id)
                : null,
            nextStopClock: ctrl.nextPendingStudent != null
                ? ctrl.getArrivalClockForStudent(ctrl.nextPendingStudent!.id)
                : null,
            schoolName: ctrl.school.name,
            remainingDistanceKm: ctrl.remainingDistanceKm,
            estimatedArrivalMin: ctrl.estimatedSchoolArrivalMin,
            attendingCount: ctrl.attendingCount,
            totalStudentCount: ctrl.students.length,
            remainingStopCount: ctrl.remainingStopCount,
            blockedCount: ctrl.blockedPoints.length,
            isUpdatingRoute: ctrl.isUpdatingRoute,
            isTripStarted: ctrl.isTripStarted,
            isTripCancelled: ctrl.isTripCancelled,
            busCapacity: ctrl.busCapacity,
            activeEmergencyHospital: emergencyHospital,
            scenarioOverlay: scenario,
            onOpenEmergency: widget.onOpenEmergency,
            onFocusNextStop: _focusNextStop,
            onStartTrip: _handleStartTrip,
            onStopTrip: _handleStopTrip,
            onBoardNextStudent: _handleBoardNextStudent,
            onShowStudentEtaList: _showStudentEtaSheet,
            onClearEmergency: isEmergency ? ctrl.clearEmergencyMode : null,
          ),
        ),
      ],
    );
  }
}

class _RouteLegendPill extends StatelessWidget {
  const _RouteLegendPill({
    required this.routeMode,
    required this.hasPreviousRoute,
    required this.hasPassedRoute,
    required this.hasObstacles,
    required this.isScenario,
  });

  final MapRouteMode routeMode;
  final bool hasPreviousRoute;
  final bool hasPassedRoute;
  final bool hasObstacles;
  final bool isScenario;

  @override
  Widget build(BuildContext context) {
    final Color activeColor;
    final String activeLabel;

    if (routeMode == MapRouteMode.emergency) {
      activeColor = AppTheme.emergencyRed;
      activeLabel = 'Acil Hastane Rotası';
    } else if (isScenario) {
      activeColor = AppTheme.warningAmber;
      activeLabel = 'Alternatif Rota';
    } else if (hasObstacles) {
      activeColor = AppTheme.primaryBlue;
      activeLabel = 'Yeni KDS Rotası';
    } else {
      activeColor = AppTheme.primaryBlue;
      activeLabel = 'Normal Rota';
    }

    return Container(
      key: const Key('map_route_legend'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.cardBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 14,
                height: 4,
                decoration: BoxDecoration(
                  color: activeColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                activeLabel,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: routeMode == MapRouteMode.emergency
                      ? AppTheme.emergencyRed
                      : AppTheme.textPrimary,
                ),
              ),
            ],
          ),
          if (hasPassedRoute) ...[
            const SizedBox(height: 3),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 14,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.passedRouteFaded.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  'Geçilen Yol',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ],
          if (hasPreviousRoute) ...[
            const SizedBox(height: 3),
            const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '- -',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.oldRouteGrey,
                    height: 1,
                  ),
                ),
                SizedBox(width: 6),
                Text(
                  'Eski Rota',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MapActionButton extends StatelessWidget {
  const _MapActionButton({
    required this.buttonKey,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.backgroundColor = Colors.white,
    this.foregroundColor = AppTheme.textPrimary,
  });

  final Key buttonKey;
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: backgroundColor,
        elevation: 3,
        shadowColor: Colors.black.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          key: buttonKey,
          onTap: onPressed,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: backgroundColor == Colors.white
                    ? AppTheme.cardBorder
                    : Colors.transparent,
              ),
            ),
            child: Icon(icon, color: foregroundColor, size: 21),
          ),
        ),
      ),
    );
  }
}

class _ObstacleModeBanner extends StatelessWidget {
  const _ObstacleModeBanner({required this.onCancel});

  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('obstacle_mode_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.warningAmber.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTheme.warningAmber.withValues(alpha: 0.55),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.touch_app_rounded,
            color: AppTheme.warningAmber,
            size: 20,
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Engel Modu: Haritada yol kapalı veya yoğun trafik noktasına dokunun.',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
          TextButton(
            onPressed: onCancel,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: const Text('Vazgeç'),
          ),
        ],
      ),
    );
  }
}

class _ObstacleTypeCard extends StatelessWidget {
  const _ObstacleTypeCard({
    required this.cardKey,
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Key cardKey;
  final IconData icon;
  final String label;
  final String subtitle;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? color.withValues(alpha: 0.12) : AppTheme.scaffoldBg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: cardKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? color : AppTheme.cardBorder,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, color: color, size: 26),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: selected ? color : AppTheme.textPrimary,
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActiveEmergencyStrip extends StatelessWidget {
  const _ActiveEmergencyStrip({required this.controller});

  final KdsController controller;

  @override
  Widget build(BuildContext context) {
    final hospital = controller.activeEmergencyHospital!;
    final caseTitle = controller.selectedEmergencyType?.title ?? 'Acil Vaka';

    return Container(
      key: const Key('map_active_emergency_strip'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF5F5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTheme.emergencyRed.withValues(alpha: 0.5),
          width: 1.4,
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.emergency_rounded,
            color: AppTheme.emergencyRed,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Acil Yönlendirme Aktif • $caseTitle',
                  style: const TextStyle(
                    color: AppTheme.emergencyRedDark,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
                Text(
                  '${hospital.name} (${hospital.etaMin.toStringAsFixed(1)} dk)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: controller.clearEmergencyMode,
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            child: const Text('Bitir'),
          ),
        ],
      ),
    );
  }
}

class _ScenarioPreviewStrip extends StatelessWidget {
  const _ScenarioPreviewStrip({required this.controller});

  final KdsController controller;

  @override
  Widget build(BuildContext context) {
    final sc = controller.mapScenarioOverlay!;
    return Container(
      key: const Key('map_scenario_overlay_strip'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.warningAmber.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTheme.warningAmber.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.alt_route_rounded,
            color: AppTheme.warningAmber,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Senaryo Önizleme: ${controller.mapScenarioTitle ?? ""}',
                  style: const TextStyle(
                    color: AppTheme.warningAmber,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
                Text(
                  'Süre ${sc.delta.durationDiffMin >= 0 ? '+' : ''}${sc.delta.durationDiffMin.toStringAsFixed(1)} dk • '
                  'Mesafe ${sc.delta.distanceDiffKm >= 0 ? '+' : ''}${sc.delta.distanceDiffKm.toStringAsFixed(1)} km',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: controller.clearMapScenarioOverlay,
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            child: const Text('Kapat'),
          ),
        ],
      ),
    );
  }
}
