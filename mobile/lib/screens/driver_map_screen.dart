import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/kds_models.dart';
import '../services/phone_dialer_service.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/driver_bottom_summary_card.dart';
import '../widgets/google_maps_pin_factory.dart';
import '../widgets/map_info_bubble.dart';
import '../widgets/service_map_view.dart';

class DriverMapScreen extends StatefulWidget {
  const DriverMapScreen({
    super.key,
    required this.controller,
    required this.onOpenEmergency,
    this.tileProvider,
  });

  final KdsController controller;
  final VoidCallback onOpenEmergency;
  final TileProvider? tileProvider;

  @override
  State<DriverMapScreen> createState() => _DriverMapScreenState();
}

class _DriverMapScreenState extends State<DriverMapScreen> {
  final MapController _mapController = MapController();
  final ValueNotifier<MapCameraRequest?> _cameraRequest =
      ValueNotifier<MapCameraRequest?>(null);
  int _cameraSeq = 0;

  bool _isObstacleMode = false;
  bool _satelliteEnabled = false;
  final bool _trafficEnabled = true;
  double? _lastFollowedLat;
  double? _lastFollowedLng;
  bool _wasNavActive = false;
  String? _selectedMarkerId;
  String? _selectedMarkerType;
  int? _selectedEntityId;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerUpdated);
  }

  @override
  void didUpdateWidget(covariant DriverMapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerUpdated);
      widget.controller.addListener(_onControllerUpdated);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerUpdated);
    _cameraRequest.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _onControllerUpdated() {
    if (!mounted) return;
    final ctrl = widget.controller;
    if (ctrl.isInAppNavigationActive) {
      final bus = ctrl.busLocation;
      final moved = _lastFollowedLat == null ||
          _lastFollowedLng == null ||
          (bus.lat - _lastFollowedLat!).abs() > 0.00012 ||
          (bus.lng - _lastFollowedLng!).abs() > 0.00012 ||
          !_wasNavActive;
      if (moved) {
        _wasNavActive = true;
        _lastFollowedLat = bus.lat;
        _lastFollowedLng = bus.lng;
        _focusInAppCockpit();
      }
    } else if (_wasNavActive) {
      _wasNavActive = false;
    }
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

  void _moveCamera(
    LatLng target,
    double zoom, {
    double tilt = 0.0,
    double bearing = 0.0,
  }) {
    _cameraSeq++;
    _cameraRequest.value = MapCameraRequest(
      lat: target.latitude,
      lng: target.longitude,
      zoom: zoom,
      seq: _cameraSeq,
      tilt: tilt,
      bearing: bearing,
    );
    try {
      _mapController.move(target, zoom);
    } catch (_) {}
  }

  void _focusInAppCockpit() {
    final ctrl = widget.controller;
    final bus = ctrl.busLocation;
    _moveCamera(
      LatLng(bus.lat, bus.lng),
      ctrl.is3dCockpitEnabled ? 17.2 : 15.6,
      tilt: ctrl.is3dCockpitEnabled ? 54.0 : 0.0,
      bearing: ctrl.is3dCockpitEnabled ? ctrl.currentHeadingDegrees : 0.0,
    );
  }

  void _handleToggle3dCockpit() {
    widget.controller.toggle3dCockpitMode();
    _focusInAppCockpit();
  }

  void _recenterOverview() {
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
          13.0,
        );
        return;
      }
    }
    _moveCamera(
      LatLng(
        (ctrl.busLocation.lat + ctrl.school.lat) / 2.0,
        (ctrl.busLocation.lng + ctrl.school.lng) / 2.0,
      ),
      13.1,
    );
  }

  Future<void> _useDeviceGpsLocation() async {
    final err = await widget.controller.updateBusLocationFromGps();
    if (!mounted) return;
    if (err == null) {
      final bus = widget.controller.busLocation;
      _moveCamera(LatLng(bus.lat, bus.lng), 15.2);
      final acc = widget.controller.deviceGpsAccuracyMeters;
      final accTxt = acc != null ? ' • ±${acc.toStringAsFixed(0)} m' : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Canlı GPS konumu aktif$accTxt'),
        ),
      );
    } else {
      _recenterOverview();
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
    var selectedReason = 'Kapalı Cadde';

    const closedReasons = [
      'Kapalı Cadde',
      'Yol Çalışması',
      'Kaza',
    ];
    const trafficReasons = [
      'Yoğun Trafik',
      'Kavşak Tıkanıklığı',
      'Okul Bölgesi Yoğunluğu',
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
                14,
                18,
                MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppTheme.cardBorder,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Yol Engeli Bildir',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _ObstacleTypeCard(
                          cardKey: const Key('obstacle_type_road_closed'),
                          icon: Icons.do_not_disturb_on_rounded,
                          label: 'Yol Kapalı',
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
                      await widget.controller.addBlockedPoint(
                        lat: point.latitude,
                        lng: point.longitude,
                        reason: selectedReason,
                        type: selectedType,
                      );
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: isTraffic
                          ? AppTheme.warningAmber
                          : AppTheme.emergencyRed,
                    ),
                    icon: const Icon(Icons.alt_route_rounded),
                    label: const Text('Yeni Rota Hesapla'),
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
        final accText = ctrl.deviceGpsAccuracyMeters != null
            ? '±${ctrl.deviceGpsAccuracyMeters!.toStringAsFixed(0)} m'
            : 'Hazır';
        return MapInfoBubbleData(
          markerId: 'bus',
          title: ctrl.driverProfile.plate,
          subtitle: ctrl.driverProfile.name,
          badgeText: ctrl.isLiveGpsEnabled ? 'CANLI GPS' : 'SERVİS KONUMU',
          accentColor: ctrl.isEmergencyModeActive
              ? AppTheme.emergencyRed
              : AppTheme.primaryBlue,
          icon: Icons.directions_bus_filled_rounded,
          details: [
            'GPS $accText',
            '${ctrl.attendingCount}/${ctrl.busCapacity} Koltuk',
            '${ctrl.busLocation.lat.toStringAsFixed(4)}, ${ctrl.busLocation.lng.toStringAsFixed(4)}',
          ],
        );

      case 'school':
        return MapInfoBubbleData(
          markerId: 'school',
          title: ctrl.school.name,
          subtitle: ctrl.school.address,
          badgeText: 'HEDEF OKUL',
          accentColor: const Color(0xFF1E8E3E),
          icon: Icons.school_rounded,
          details: [
            '${ctrl.estimatedSchoolArrivalMin.toStringAsFixed(0)} dk',
            '${ctrl.remainingDistanceKm.toStringAsFixed(1)} km',
          ],
          onCallTap: () => PhoneDialerService.openDialer(
            context,
            ctrl.driverProfile.schoolPhone,
            label: ctrl.school.name,
          ),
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
            ? 'İZİNLİ'
            : (isBoarded
                ? 'SERVİSTE'
                : (stopIdx >= 0 ? '${stopIdx + 1}. DURAK' : 'DURAK'));
        final accent = isSkipped
            ? AppTheme.textSecondary
            : (isBoarded ? AppTheme.savingsGreen : AppTheme.primaryBlue);

        final stopsAway = ctrl.getStopsAwayForStudent(st.id);
        final etaMin = ctrl.getEtaMinutesForStudent(st.id);

        final details = <String>[
          st.parentPhone,
          if (!isSkipped && !isBoarded && stopsAway > 0) '$stopsAway durak',
          if (!isSkipped && !isBoarded && etaMin > 0)
            '${etaMin.toStringAsFixed(0)} dk',
          if (st.hasHealthAlert)
            st.healthTags.isNotEmpty ? st.healthTags.join(', ') : st.bloodType,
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
          onCallTap: () => PhoneDialerService.openDialer(
            context,
            st.parentPhone,
            label: st.name,
          ),
          primaryActionLabel: (!isSkipped && ctrl.isSelectedDateToday)
              ? (isBoarded ? 'Geri Al' : 'Servise Bindi')
              : (isSkipped ? 'Rotaya Ekle' : null),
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
          subtitle: h.district,
          badgeText: isActiveTarget ? 'AKTİF HEDEF' : 'HASTANE',
          accentColor: AppTheme.emergencyRed,
          icon: Icons.local_hospital_rounded,
          details: [
            'Yoğunluk %${h.occupancyPercent.toInt()}',
            'Çocuk Acil ${h.pediatricErScore.toStringAsFixed(0)}/10',
          ],
          primaryActionLabel:
              isActiveTarget ? 'Acil Rotayı Bitir' : 'Acil Rota Başlat',
          primaryActionIcon: isActiveTarget
              ? Icons.stop_rounded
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
          title: blk.reason,
          subtitle: '${blk.lat.toStringAsFixed(4)}, ${blk.lng.toStringAsFixed(4)}',
          badgeText: blk.isHeavyTraffic ? 'YOĞUN TRAFİK' : 'YOL KAPALI',
          accentColor:
              blk.isHeavyTraffic ? AppTheme.warningAmber : AppTheme.emergencyRed,
          icon: blk.isHeavyTraffic
              ? Icons.traffic_rounded
              : Icons.do_not_disturb_on_rounded,
          primaryActionLabel:
              isScenarioOnlyObstacle ? 'Önizlemeyi Kapat' : 'Engeli Kaldır',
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
    _clearSelection();
    _focusInAppCockpit();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 156),
        duration: const Duration(seconds: 2),
        backgroundColor: AppTheme.savingsGreen,
        content: Text('$notifiedCount öğrenciye sefer bildirimi gönderildi.'),
      ),
    );
  }

  Future<void> _handleStopTrip() async {
    await widget.controller.stopTrip();
    if (!mounted) return;
    _recenterOverview();
  }

  Future<void> _handleBoardNextStudent() async {
    final next = widget.controller.nextPendingStudent;
    if (next == null) return;
    await widget.controller.toggleStudentBoarded(next.id);
    if (!mounted) return;
    await widget.controller.refreshInAppNavigationSteps();
    if (!mounted) return;
    _focusInAppCockpit();
  }

  void _handleBoardLockedTap() {
    final dist = widget.controller.nextStudentDistanceLabel ?? 'uzak mesafe';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 156),
          duration: const Duration(seconds: 2),
          content: Text(
            'Durağa henüz $dist var. Yaklaşınca aktif olur, manuel onay için basılı tutun.',
          ),
        ),
      );
  }

  Future<void> _handleSkipNextStudent() async {
    final next = widget.controller.nextPendingStudent;
    if (next == null) return;
    await widget.controller.toggleStudentAttendance(next.id, false);
    await widget.controller.applyAttendanceAndOptimizeRoute();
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
          initialChildSize: 0.60,
          minChildSize: 0.4,
          maxChildSize: 0.88,
          builder: (ctx, scrollController) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 38,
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
                          'Durak Sırası ve Varışlar',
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
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color:
                                AppTheme.savingsGreen.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Text(
                            'Bildirildi',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.savingsGreen,
                            ),
                          ),
                        ),
                    ],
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
                                : AppTheme.scaffoldBg,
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
                                radius: 15,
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
                              if (isBoarded)
                                Text(
                                  dayStatus.boardedTime ?? 'Serviste',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.savingsGreen,
                                  ),
                                )
                              else
                                Text(
                                  '${etaMin.toStringAsFixed(0)} dk • $clock',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.primaryBlue,
                                  ),
                                ),
                              const SizedBox(width: 6),
                              IconButton(
                                onPressed: () => PhoneDialerService.openDialer(
                                  context,
                                  st.parentPhone,
                                  label: st.name,
                                ),
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(
                                  Icons.phone_rounded,
                                  size: 18,
                                  color: AppTheme.savingsGreen,
                                ),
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

    final visibleBlockedPoints = <BlockedPointModel>[
      ...ctrl.blockedPoints,
      if (isScenarioPreview && ctrl.mapScenarioRoadBlocked)
        ctrl.whatIfScenarioPoint,
    ];

    final selectedBubble = _buildSelectedBubbleData(ctrl, visibleBlockedPoints);

    final gpsStatusLabel = ctrl.isLiveGpsEnabled
        ? (ctrl.deviceGpsAccuracyMeters != null
            ? '${ctrl.isInAppNavigationActive ? "GPS" : "Canlı GPS"} ±${ctrl.deviceGpsAccuracyMeters!.toStringAsFixed(0)} m • ${ctrl.liveTrafficBadgeText}'
            : 'Canlı GPS • ${ctrl.liveTrafficBadgeText}')
        : '${ctrl.estimatedSchoolArrivalMin.toStringAsFixed(0)} dk • ${ctrl.remainingDistanceKm.toStringAsFixed(1)} km • ${ctrl.liveTrafficBadgeText}';

    return SizedBox.expand(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. %100 TAM EKRAN GOOGLE HARITALAR KATMANI
          Positioned.fill(
          child: ServiceMapView(
            busLocation: ctrl.busLocation,
            driverPlate: ctrl.driverProfile.plate,
            school: ctrl.school,
            students: ctrl.students,
            orderedStopIds: ctrl.activeRoute?.orderedStopIds ?? const [],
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
            deviceGpsLocation: ctrl.deviceGpsLocation,
            deviceGpsAccuracyMeters: ctrl.deviceGpsAccuracyMeters,
            satelliteEnabled: _satelliteEnabled,
            trafficEnabled: _trafficEnabled,
            routeCandidates: ctrl.shouldShowRouteCandidatesOnMap
                ? ctrl.routeCandidates
                : const [],
            selectedRouteCandidateId: ctrl.selectedRouteCandidateId,
            onSelectRouteCandidate: ctrl.selectRouteCandidate,
            mapPadding: EdgeInsets.fromLTRB(
              0,
              84,
              0,
              ctrl.shouldShowRouteCandidatesOnMap ? 246 : 178,
            ),
            cameraRequest: _cameraRequest,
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

        // 2. ÜST YÜZEN GOOGLE MAPS HEDEF ÇUBUĞU + TEK KIRMIZI ACİL TUŞU
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Material(
                        color: ctrl.isInAppNavigationActive
                            ? (isEmergency
                                ? const Color(0xFFB91C1C)
                                : const Color(0xFF0F6B3E))
                            : Colors.white,
                        elevation: 6,
                        shadowColor: Colors.black.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          onTap: ctrl.isInAppNavigationActive
                              ? _focusInAppCockpit
                              : _focusNextStop,
                          borderRadius: BorderRadius.circular(16),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: ctrl.isInAppNavigationActive
                                        ? Colors.white.withValues(alpha: 0.18)
                                        : (isEmergency
                                            ? AppTheme.emergencyRed
                                                .withValues(alpha: 0.12)
                                            : const Color(0xFFE8F0FE)),
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  child: Icon(
                                    ctrl.isInAppNavigationActive
                                        ? (ctrl.currentNavigationStep?.icon ??
                                            Icons.navigation_rounded)
                                        : (isEmergency
                                            ? Icons.local_hospital_rounded
                                            : Icons.turn_right_rounded),
                                    color: ctrl.isInAppNavigationActive
                                        ? Colors.white
                                        : (isEmergency
                                            ? AppTheme.emergencyRed
                                            : AppTheme.primaryBlue),
                                    size: 23,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        ctrl.isInAppNavigationActive
                                            ? '${ctrl.currentTurnDistanceLabel.isNotEmpty ? "${ctrl.currentTurnDistanceLabel} • " : ""}'
                                                '${ctrl.currentNavigationStep?.instruction ?? (isEmergency ? emergencyHospital.name : (ctrl.nextPendingStudent?.stopName ?? ctrl.school.name))}'
                                            : (isEmergency
                                                ? emergencyHospital.name
                                                : ctrl.school.name),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w900,
                                          color: ctrl.isInAppNavigationActive
                                              ? Colors.white
                                              : AppTheme.textPrimary,
                                        ),
                                      ),
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.circle,
                                            size: 7,
                                            color: ctrl.isInAppNavigationActive
                                                ? const Color(0xFF86EFAC)
                                                : (ctrl.isLiveGpsEnabled
                                                    ? AppTheme.savingsGreen
                                                    : AppTheme.primaryBlue),
                                          ),
                                          const SizedBox(width: 5),
                                          Flexible(
                                            child: Text(
                                              ctrl.isInAppNavigationActive &&
                                                      ctrl.currentSpeedKmh >= 1
                                                  ? '${ctrl.currentSpeedKmh.round()} km/s • $gpsStatusLabel'
                                                  : gpsStatusLabel,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color:
                                                    ctrl.isInAppNavigationActive
                                                        ? Colors.white
                                                            .withValues(
                                                              alpha: 0.9,
                                                            )
                                                        : (ctrl.isLiveGpsEnabled
                                                            ? AppTheme
                                                                .savingsGreen
                                                            : AppTheme
                                                                .textSecondary),
                                              ),
                                            ),
                                          ),
                                          if (!isEmergency &&
                                              ctrl.hasPassedRoute) ...[
                                            const SizedBox(width: 5),
                                            Text(
                                              '• Geçilen Yol',
                                              maxLines: 1,
                                              softWrap: false,
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                                color:
                                                    ctrl.isInAppNavigationActive
                                                        ? Colors.white70
                                                        : AppTheme
                                                            .textSecondary,
                                              ),
                                            ),
                                            const SizedBox(width: 2),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Material(
                      color: AppTheme.emergencyRed,
                      elevation: 5,
                      shadowColor: AppTheme.emergencyRed.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        key: const Key('one_tap_emergency_button'),
                        onTap: widget.onOpenEmergency,
                        borderRadius: BorderRadius.circular(16),
                        child: const SizedBox(
                          width: 58,
                          height: 56,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.emergency_rounded,
                                color: Colors.white,
                                size: 21,
                              ),
                              SizedBox(height: 1),
                              Text(
                                'ACİL',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (isEmergency) ...[
                  const SizedBox(height: 8),
                  _ActiveEmergencyStrip(controller: ctrl),
                ] else if (isScenarioPreview) ...[
                  const SizedBox(height: 8),
                  _ScenarioPreviewStrip(controller: ctrl),
                ] else if (ctrl.shouldShowRouteCandidatesOnMap) ...[
                  const SizedBox(height: 7),
                  _KdsMapLayerLegendBar(
                    candidates: ctrl.routeCandidates,
                    selectedId: ctrl.selectedRouteCandidateId,
                    onSelect: ctrl.selectRouteCandidate,
                  ),
                ],
                if (_isObstacleMode) ...[
                  const SizedBox(height: 8),
                  _ObstacleModeBanner(
                    onCancel: () => setState(() => _isObstacleMode = false),
                  ),
                ],
              ],
            ),
          ),
        ),

        // 3. SAĞ KENAR YUVARLAK GOOGLE HARİTALAR TUŞLARI
        Positioned(
          right: 12,
          bottom: ctrl.shouldShowRouteCandidatesOnMap ? 252 : 186,
          child: Column(
            children: [
              _RoundMapFab(
                buttonKey: const Key('map_toggle_layer_button'),
                icon: _satelliteEnabled
                    ? Icons.map_rounded
                    : Icons.layers_rounded,
                backgroundColor:
                    _satelliteEnabled ? AppTheme.primaryBlue : Colors.white,
                foregroundColor:
                    _satelliteEnabled ? Colors.white : AppTheme.textPrimary,
                onPressed: () {
                  setState(() => _satelliteEnabled = !_satelliteEnabled);
                },
              ),
              const SizedBox(height: 10),
              _RoundMapFab(
                buttonKey: const Key('map_toggle_obstacle_mode_button'),
                icon: _isObstacleMode
                    ? Icons.close_rounded
                    : Icons.add_road_rounded,
                backgroundColor:
                    _isObstacleMode ? AppTheme.warningAmber : Colors.white,
                foregroundColor:
                    _isObstacleMode ? Colors.white : AppTheme.emergencyRed,
                onPressed: () {
                  _clearSelection();
                  setState(() => _isObstacleMode = !_isObstacleMode);
                },
              ),
              if (ctrl.blockedPoints.isNotEmpty) ...[
                const SizedBox(height: 10),
                _RoundMapFab(
                  buttonKey: const Key('map_clear_obstacles_button'),
                  icon: Icons.layers_clear_rounded,
                  backgroundColor: const Color(0xFFFFF5F5),
                  foregroundColor: AppTheme.emergencyRed,
                  onPressed: () async {
                    _clearSelection();
                    await ctrl.clearBlockedPoints();
                  },
                ),
              ],
              const SizedBox(height: 10),
              _RoundMapFab(
                buttonKey: const Key('map_fit_overview_button'),
                icon: Icons.fit_screen_rounded,
                onPressed: _recenterOverview,
              ),
              const SizedBox(height: 10),
              _RoundMapFab(
                buttonKey: const Key('map_recenter_button'),
                icon: Icons.my_location_rounded,
                backgroundColor:
                    ctrl.isLiveGpsEnabled ? AppTheme.primaryBlue : Colors.white,
                foregroundColor:
                    ctrl.isLiveGpsEnabled ? Colors.white : AppTheme.primaryBlue,
                onPressed: _useDeviceGpsLocation,
              ),
            ],
          ),
        ),

        // 4. ALT YÜZEN KART (PİN BİLGİ BALONU VEYA GOOGLE MAPS SÜRÜŞ KARTI)
        Positioned(
          left: 12,
          right: 12,
          bottom: 10,
          child: selectedBubble != null
              ? MapInfoBubble(
                  data: selectedBubble,
                  onClose: _clearSelection,
                )
              : DriverBottomSummaryCard(
                  nextStudent: ctrl.nextPendingStudent,
                  nextStopOrder: ctrl.nextPendingStopOrder,
                  nextStopEtaMin: ctrl.nextPendingStudent != null
                      ? ctrl.getEtaMinutesForStudent(
                          ctrl.nextPendingStudent!.id,
                        )
                      : null,
                  nextStopClock: ctrl.nextPendingStudent != null
                      ? ctrl.getArrivalClockForStudent(
                          ctrl.nextPendingStudent!.id,
                        )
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
                  isLiveGpsEnabled: ctrl.isLiveGpsEnabled,
                  isBoardingUnlocked: ctrl.isBoardingUnlockedByProximity,
                  is3dCockpitEnabled: ctrl.is3dCockpitEnabled,
                  routeCandidates: ctrl.shouldShowRouteCandidatesOnMap
                      ? ctrl.routeCandidates
                      : const [],
                  selectedRouteCandidateId: ctrl.selectedRouteCandidateId,
                  onSelectRouteCandidate: ctrl.selectRouteCandidate,
                  nextStudentDistanceLabel: ctrl.nextStudentDistanceLabel,
                  liveTrafficBadgeText: ctrl.liveTrafficBadgeText,
                  optimizationGoalLabel: ctrl.activeOptimizationGoalLabel,
                  busCapacity: ctrl.busCapacity,
                  activeEmergencyHospital: emergencyHospital,
                  scenarioOverlay: scenario,
                  onFocusNextStop: _focusNextStop,
                  onStartTrip: _handleStartTrip,
                  onStopTrip: _handleStopTrip,
                  onBoardNextStudent: _handleBoardNextStudent,
                  onBoardLockedTap: _handleBoardLockedTap,
                  onSkipNextStudent: _handleSkipNextStudent,
                  onShowStudentEtaList: _showStudentEtaSheet,
                  onClearEmergency:
                      isEmergency ? ctrl.clearEmergencyMode : null,
                  onToggle3dCockpit: _handleToggle3dCockpit,
                ),
        ),
      ],
      ),
    );
  }
}

class _RoundMapFab extends StatelessWidget {
  const _RoundMapFab({
    required this.buttonKey,
    required this.icon,
    required this.onPressed,
    this.backgroundColor = Colors.white,
    this.foregroundColor = AppTheme.textPrimary,
  });

  final Key buttonKey;
  final IconData icon;
  final VoidCallback onPressed;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      elevation: 4,
      shadowColor: Colors.black.withValues(alpha: 0.2),
      shape: const CircleBorder(),
      child: InkWell(
        key: buttonKey,
        onTap: onPressed,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 46,
          height: 46,
          child: Icon(icon, color: foregroundColor, size: 21),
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
    return Material(
      color: const Color(0xFF0F172A),
      elevation: 4,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        key: const Key('obstacle_mode_banner'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            const Icon(
              Icons.touch_app_rounded,
              color: Colors.amberAccent,
              size: 19,
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Haritada engelli noktaya dokunun',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            TextButton(
              onPressed: onCancel,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white70,
                visualDensity: VisualDensity.compact,
              ),
              child: const Text('İptal'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ObstacleTypeCard extends StatelessWidget {
  const _ObstacleTypeCard({
    required this.cardKey,
    required this.icon,
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Key cardKey;
  final IconData icon;
  final String label;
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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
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

    return Material(
      color: const Color(0xFFFFF5F5),
      elevation: 4,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        key: const Key('map_active_emergency_strip'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: AppTheme.emergencyRed.withValues(alpha: 0.5),
          ),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.emergency_rounded,
              color: AppTheme.emergencyRed,
              size: 19,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Acil Yönlendirme Aktif • $caseTitle • ${hospital.etaMin.toStringAsFixed(1)} dk',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppTheme.emergencyRedDark,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ),
            TextButton(
              onPressed: controller.clearEmergencyMode,
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              child: const Text('Bitir'),
            ),
          ],
        ),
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
    return Material(
      color: Colors.white,
      elevation: 4,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        key: const Key('map_scenario_overlay_strip'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: AppTheme.warningAmber.withValues(alpha: 0.5),
          ),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.alt_route_rounded,
              color: AppTheme.warningAmber,
              size: 19,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${controller.mapScenarioTitle ?? "Alternatif"} • ${sc.delta.durationDiffMin >= 0 ? "+" : ""}${sc.delta.durationDiffMin.toStringAsFixed(1)} dk',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppTheme.textPrimary,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ),
            TextButton(
              onPressed: controller.clearMapScenarioOverlay,
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              child: const Text('Kapat'),
            ),
          ],
        ),
      ),
    );
  }
}

class _KdsMapLayerLegendBar extends StatelessWidget {
  const _KdsMapLayerLegendBar({
    required this.candidates,
    required this.selectedId,
    required this.onSelect,
  });

  final List<RouteCandidateModel> candidates;
  final String selectedId;
  final void Function(String id) onSelect;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.95),
      elevation: 3,
      shadowColor: Colors.black.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        key: const Key('kds_map_layer_legend_bar'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          children: [
            const Icon(
              Icons.layers_outlined,
              size: 15,
              color: AppTheme.textSecondary,
            ),
            const SizedBox(width: 6),
            const Text(
              'KDS Katmanları',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: AppTheme.textSecondary,
              ),
            ),
            const Spacer(),
            for (var i = 0; i < candidates.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              InkWell(
                onTap: () => onSelect(candidates[i].id),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: candidates[i].id == selectedId ? 11 : 8,
                        height: candidates[i].id == selectedId ? 11 : 8,
                        decoration: BoxDecoration(
                          color: candidates[i].color,
                          shape: BoxShape.circle,
                          border: candidates[i].id == selectedId
                              ? Border.all(color: Colors.black87, width: 1.5)
                              : null,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        candidates[i].id == selectedId
                            ? '${candidates[i].title} • Üst'
                            : candidates[i].title,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: candidates[i].id == selectedId
                              ? FontWeight.w900
                              : FontWeight.w700,
                          color: candidates[i].id == selectedId
                              ? candidates[i].casingColor
                              : AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
