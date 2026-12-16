import 'package:flutter/material.dart';

import '../models/kds_models.dart';
import '../theme/app_theme.dart';

class DriverBottomSummaryCard extends StatelessWidget {
  const DriverBottomSummaryCard({
    super.key,
    required this.nextStudent,
    required this.nextStopOrder,
    required this.schoolName,
    required this.remainingDistanceKm,
    required this.estimatedArrivalMin,
    required this.attendingCount,
    required this.totalStudentCount,
    required this.remainingStopCount,
    required this.blockedCount,
    required this.isUpdatingRoute,
    required this.isTripStarted,
    this.isTripCancelled = false,
    this.isLiveGpsEnabled = false,
    this.isBoardingUnlocked = true,
    this.is3dCockpitEnabled = true,
    this.routeCandidates = const [],
    this.selectedRouteCandidateId,
    this.onSelectRouteCandidate,
    this.nextStudentDistanceLabel,
    this.liveTrafficBadgeText,
    this.optimizationGoalLabel,
    this.busCapacity = 16,
    this.nextStopEtaMin,
    this.nextStopClock,
    this.activeEmergencyHospital,
    this.scenarioOverlay,
    this.onFocusNextStop,
    this.onStartTrip,
    this.onStopTrip,
    this.onBoardNextStudent,
    this.onBoardLockedTap,
    this.onSkipNextStudent,
    this.onShowStudentEtaList,
    this.onClearEmergency,
    this.onToggle3dCockpit,
  });

  final StudentModel? nextStudent;
  final int? nextStopOrder;
  final String schoolName;
  final double remainingDistanceKm;
  final double estimatedArrivalMin;
  final int attendingCount;
  final int totalStudentCount;
  final int remainingStopCount;
  final int blockedCount;
  final bool isUpdatingRoute;
  final bool isTripStarted;
  final bool isTripCancelled;
  final bool isLiveGpsEnabled;
  final bool isBoardingUnlocked;
  final bool is3dCockpitEnabled;
  final List<RouteCandidateModel> routeCandidates;
  final String? selectedRouteCandidateId;
  final void Function(String candidateId)? onSelectRouteCandidate;
  final String? nextStudentDistanceLabel;
  final String? liveTrafficBadgeText;
  final String? optimizationGoalLabel;
  final int busCapacity;
  final double? nextStopEtaMin;
  final String? nextStopClock;
  final HospitalRankingItem? activeEmergencyHospital;
  final WhatIfResponse? scenarioOverlay;
  final VoidCallback? onFocusNextStop;
  final VoidCallback? onStartTrip;
  final VoidCallback? onStopTrip;
  final VoidCallback? onBoardNextStudent;
  final VoidCallback? onBoardLockedTap;
  final VoidCallback? onSkipNextStudent;
  final VoidCallback? onShowStudentEtaList;
  final VoidCallback? onClearEmergency;
  final VoidCallback? onToggle3dCockpit;

  @override
  Widget build(BuildContext context) {
    final emergency = activeEmergencyHospital;
    final isEmergency = emergency != null;
    final isScenario = !isEmergency && scenarioOverlay != null;
    final showKdsCandidates =
        !isTripStarted && !isTripCancelled && !isEmergency && routeCandidates.isNotEmpty;

    RouteCandidateModel? selectedCandidate;
    if (showKdsCandidates) {
      final idx =
          routeCandidates.indexWhere((c) => c.id == selectedRouteCandidateId);
      selectedCandidate = idx != -1 ? routeCandidates[idx] : routeCandidates.first;
    }

    final String headingLabel;
    final String primaryTitle;
    final String secondaryText;
    final Color accentColor;
    final IconData leadingIcon;

    if (isEmergency) {
      headingLabel = 'UYGULAMA İÇİ ACİL NAVİGASYON';
      primaryTitle = emergency.name;
      secondaryText =
          'TOPSIS ${emergency.topsisScore.toStringAsFixed(3)} • Yoğunluk %${emergency.occupancyPercent.toInt()}';
      accentColor = AppTheme.emergencyRed;
      leadingIcon = Icons.local_hospital_rounded;
    } else if (isTripCancelled) {
      headingLabel = 'SEFER İPTAL';
      primaryTitle = 'Aktif Öğrenci Yok';
      secondaryText = 'Öğrenciler sekmesinden katılım açabilirsiniz';
      accentColor = AppTheme.emergencyRed;
      leadingIcon = Icons.cancel_rounded;
    } else if (nextStudent != null) {
      final orderTag = nextStopOrder != null ? '$nextStopOrder. Durak • ' : '';
      if (isLiveGpsEnabled && isBoardingUnlocked && isTripStarted) {
        headingLabel = nextStudentDistanceLabel != null
            ? 'DURAĞA YAKLAŞILDI • $nextStudentDistanceLabel'
            : 'DURAĞA YAKLAŞILDI';
      } else if (isLiveGpsEnabled &&
          nextStudentDistanceLabel != null &&
          isTripStarted) {
        headingLabel = 'EN YAKIN ÖĞRENCİ • $nextStudentDistanceLabel';
      } else if (showKdsCandidates && selectedCandidate != null) {
        headingLabel = selectedCandidate.isRecommended
            ? 'KDS ÖNERİLEN GÜZERGAH • %${selectedCandidate.kdsScore} UYUM'
            : 'SEÇİLİ ALTERNATİF • %${selectedCandidate.kdsScore} UYUM';
      } else {
        headingLabel = isTripStarted ? 'SIRADAKİ DURAK' : 'BAŞLANGIÇ DURAĞI';
      }
      primaryTitle = '$orderTag${nextStudent!.stopName}';
      final etaChunk = nextStopEtaMin != null
          ? ' • ${nextStopEtaMin!.toStringAsFixed(0)} dk'
          : '';
      final trafficChunk =
          (liveTrafficBadgeText != null && liveTrafficBadgeText!.isNotEmpty)
              ? ' • $liveTrafficBadgeText'
              : '';
      secondaryText =
          '${nextStudent!.name}$etaChunk • $remainingStopCount durak$trafficChunk';
      accentColor = isScenario
          ? AppTheme.warningAmber
          : (selectedCandidate != null
              ? selectedCandidate.color
              : ((isTripStarted && isBoardingUnlocked)
                  ? AppTheme.savingsGreen
                  : AppTheme.primaryBlue));
      leadingIcon = showKdsCandidates
          ? Icons.alt_route_rounded
          : Icons.person_pin_circle_rounded;
    } else {
      headingLabel = 'TÜM ÖĞRENCİLER ALINDI';
      primaryTitle = schoolName;
      secondaryText = '$attendingCount öğrenci serviste • Okula ilerleyin';
      accentColor = AppTheme.savingsGreen;
      leadingIcon = Icons.school_rounded;
    }

    final displayDistance = isEmergency
        ? emergency.distanceKm
        : (isScenario
            ? scenarioOverlay!.scenario.distanceKm
            : remainingDistanceKm);
    final displayEta = isEmergency
        ? emergency.etaMin
        : (isScenario
            ? scenarioOverlay!.scenario.durationMin
            : estimatedArrivalMin);

    return Container(
      key: const Key('driver_bottom_summary_card'),
      padding: showKdsCandidates
          ? const EdgeInsets.fromLTRB(13, 7, 13, 10)
          : const EdgeInsets.fromLTRB(14, 9, 14, 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isEmergency
              ? AppTheme.emergencyRed.withValues(alpha: 0.55)
              : AppTheme.cardBorder,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.16),
            blurRadius: 22,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 4,
            margin: EdgeInsets.only(bottom: showKdsCandidates ? 6 : 9),
            decoration: BoxDecoration(
              color: const Color(0xFFCBD5E1),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Row(
            children: [
              InkWell(
                onTap: onFocusNextStop,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: isUpdatingRoute
                      ? Padding(
                          padding: const EdgeInsets.all(10),
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: accentColor,
                          ),
                        )
                      : Icon(leadingIcon, color: accentColor, size: 21),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  onTap: onFocusNextStop,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              headingLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: accentColor,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                          if (blockedCount > 0 && !isEmergency) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.warningAmber
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '$blockedCount Engel',
                                style: const TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.warningAmber,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        primaryTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      Text(
                        secondaryText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.scaffoldBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${displayEta.toStringAsFixed(0)} dk',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w900,
                        color: isEmergency
                            ? AppTheme.emergencyRed
                            : AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      '${displayDistance.toStringAsFixed(1)} km',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // SEFER ONCESI 3 ALTERNATIFLI KDS ROTA KARAR DESTEK SECICI
          if (showKdsCandidates) ...[
            const SizedBox(height: 7),
            Row(
              children: [
                for (var i = 0; i < routeCandidates.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: _KdsRouteCandidateTile(
                      candidate: routeCandidates[i],
                      isSelected:
                          routeCandidates[i].id == selectedCandidate?.id,
                      onTap: () => onSelectRouteCandidate
                          ?.call(routeCandidates[i].id),
                    ),
                  ),
                ],
              ],
            ),
            if (selectedCandidate != null) ...[
              const SizedBox(height: 5),
              Container(
                key: const Key('kds_route_decision_reason_bar'),
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: selectedCandidate.color.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.analytics_outlined,
                      size: 13,
                      color: selectedCandidate.color,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        selectedCandidate.decisionReason,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: selectedCandidate.casingColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],

          SizedBox(height: showKdsCandidates ? 7 : 10),
          if (isEmergency)
            Row(
              children: [
                if (onToggle3dCockpit != null) ...[
                  FilledButton.tonalIcon(
                    key: const Key('emergency_3d_cockpit_button'),
                    onPressed: onToggle3dCockpit,
                    style: FilledButton.styleFrom(
                      backgroundColor:
                          AppTheme.emergencyRed.withValues(alpha: 0.12),
                      foregroundColor: AppTheme.emergencyRedDark,
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.navigation_rounded, size: 17),
                    label: Text(is3dCockpitEnabled ? '3B Aktif' : '2B Görünüm'),
                  ),
                  const SizedBox(width: 8),
                ],
                if (onClearEmergency != null)
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('bottom_card_end_emergency_button'),
                      onPressed: onClearEmergency,
                      icon: const Icon(
                        Icons.check_circle_outline_rounded,
                        size: 18,
                      ),
                      label: const Text('Acil Rotayı Sonlandır'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.emergencyRedDark,
                        side: BorderSide(
                          color: AppTheme.emergencyRed.withValues(alpha: 0.45),
                        ),
                        minimumSize: const Size(0, 42),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
              ],
            )
          else if (isTripCancelled)
            Container(
              key: const Key('trip_cancelled_card_banner'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF5F5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppTheme.emergencyRed.withValues(alpha: 0.45),
                ),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.cancel_outlined,
                    size: 18,
                    color: AppTheme.emergencyRed,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Sefer İptal Edildi',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.emergencyRedDark,
                    ),
                  ),
                ],
              ),
            )
          else if (!isTripStarted)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('start_trip_button'),
                onPressed: isUpdatingRoute ? null : onStartTrip,
                style: FilledButton.styleFrom(
                  backgroundColor: selectedCandidate != null
                      ? selectedCandidate.color
                      : AppTheme.savingsGreen,
                  foregroundColor: Colors.white,
                  minimumSize: Size.fromHeight(showKdsCandidates ? 40 : 44),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                icon: const Icon(Icons.navigation_rounded, size: 18),
                label: Text(
                  selectedCandidate != null
                      ? '${selectedCandidate.title} Rotayla Başla'
                      : 'Başla',
                ),
              ),
            )
          else
            Row(
              children: [
                if (nextStudent != null && onBoardNextStudent != null) ...[
                  Expanded(
                    flex: 5,
                    child: FilledButton.icon(
                      key: const Key('board_next_student_button'),
                      onPressed: isBoardingUnlocked
                          ? onBoardNextStudent
                          : onBoardLockedTap,
                      onLongPress:
                          !isBoardingUnlocked ? onBoardNextStudent : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: isBoardingUnlocked
                            ? AppTheme.savingsGreen
                            : const Color(0xFF94A3B8),
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 42),
                        padding: const EdgeInsets.symmetric(horizontal: 9),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      icon: Icon(
                        isBoardingUnlocked
                            ? Icons.check_rounded
                            : Icons.near_me_disabled_rounded,
                        size: 17,
                      ),
                      label: Text(
                        isBoardingUnlocked
                            ? '${nextStudent!.name.split(' ').first} Alındı'
                            : '${nextStudentDistanceLabel ?? "Uzak"} • Yaklaşın',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                if (onToggle3dCockpit != null) ...[
                  FilledButton.tonal(
                    key: const Key('toggle_3d_cockpit_button'),
                    onPressed: onToggle3dCockpit,
                    style: FilledButton.styleFrom(
                      backgroundColor: is3dCockpitEnabled
                          ? const Color(0xFF1A73E8).withValues(alpha: 0.16)
                          : AppTheme.scaffoldBg,
                      foregroundColor: is3dCockpitEnabled
                          ? const Color(0xFF174EA6)
                          : AppTheme.textSecondary,
                      minimumSize: const Size(44, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    child: Text(is3dCockpitEnabled ? '3B' : '2B'),
                  ),
                  const SizedBox(width: 6),
                ],
                if (nextStudent != null && onSkipNextStudent != null) ...[
                  OutlinedButton(
                    key: const Key('skip_next_student_button'),
                    onPressed: onSkipNextStudent,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Atla',
                      style: TextStyle(fontSize: 12.5),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                IconButton.filledTonal(
                  key: const Key('show_student_eta_list_button'),
                  onPressed: onShowStudentEtaList,
                  tooltip: 'Durak Listesi',
                  style: IconButton.styleFrom(
                    minimumSize: const Size(40, 42),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(
                    Icons.format_list_numbered_rounded,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 4),
                IconButton.outlined(
                  key: const Key('stop_trip_button'),
                  onPressed: onStopTrip,
                  tooltip: 'Seferi Bitir',
                  style: IconButton.styleFrom(
                    minimumSize: const Size(40, 42),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(
                    Icons.stop_rounded,
                    size: 19,
                    color: AppTheme.emergencyRed,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _KdsRouteCandidateTile extends StatelessWidget {
  const _KdsRouteCandidateTile({
    required this.candidate,
    required this.isSelected,
    required this.onTap,
  });

  final RouteCandidateModel candidate;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = candidate.color;
    return Material(
      color: isSelected ? c.withValues(alpha: 0.11) : AppTheme.scaffoldBg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: Key('kds_route_candidate_${candidate.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: isSelected ? c : AppTheme.cardBorder,
              width: isSelected ? 1.8 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      candidate.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: isSelected ? candidate.casingColor : AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '${candidate.durationMin.toStringAsFixed(0)} dk • ${candidate.distanceKm.toStringAsFixed(1)} km',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 1),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      '${candidate.estimatedFuelLiters.toStringAsFixed(1)} L',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: candidate.isRecommended
                          ? AppTheme.savingsGreen
                          : c.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      candidate.isRecommended
                          ? 'ÖNERİ'
                          : '%${candidate.kdsScore}',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        color: candidate.isRecommended ? Colors.white : c,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
