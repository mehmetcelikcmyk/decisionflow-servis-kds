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
    this.busCapacity = 16,
    this.nextStopEtaMin,
    this.nextStopClock,
    this.activeEmergencyHospital,
    this.scenarioOverlay,
    this.onFocusNextStop,
    this.onStartTrip,
    this.onStopTrip,
    this.onBoardNextStudent,
    this.onSkipNextStudent,
    this.onShowStudentEtaList,
    this.onClearEmergency,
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
  final int busCapacity;
  final double? nextStopEtaMin;
  final String? nextStopClock;
  final HospitalRankingItem? activeEmergencyHospital;
  final WhatIfResponse? scenarioOverlay;
  final VoidCallback? onFocusNextStop;
  final VoidCallback? onStartTrip;
  final VoidCallback? onStopTrip;
  final VoidCallback? onBoardNextStudent;
  final VoidCallback? onSkipNextStudent;
  final VoidCallback? onShowStudentEtaList;
  final VoidCallback? onClearEmergency;

  @override
  Widget build(BuildContext context) {
    final emergency = activeEmergencyHospital;
    final isEmergency = emergency != null;
    final isScenario = !isEmergency && scenarioOverlay != null;

    final String headingLabel;
    final String primaryTitle;
    final String secondaryText;
    final Color accentColor;
    final IconData leadingIcon;

    if (isEmergency) {
      headingLabel = 'ACİL HASTANE ROTASI';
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
      headingLabel =
          isTripStarted ? 'SIRADAKİ DURAK' : 'BAŞLANGIÇ DURAĞI';
      primaryTitle = '$orderTag${nextStudent!.stopName}';
      final etaChunk = nextStopEtaMin != null
          ? ' • ${nextStopEtaMin!.toStringAsFixed(0)} dk'
          : '';
      secondaryText =
          '${nextStudent!.name}$etaChunk • $remainingStopCount durak kaldı';
      accentColor = isScenario
          ? AppTheme.warningAmber
          : (isTripStarted ? AppTheme.savingsGreen : AppTheme.primaryBlue);
      leadingIcon = Icons.person_pin_circle_rounded;
    } else {
      headingLabel = 'TÜM ÖĞRENCİLER ALINDI';
      primaryTitle = schoolName;
      secondaryText = '$attendingCount öğrenci serviste';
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
      padding: const EdgeInsets.fromLTRB(15, 9, 15, 13),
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
            margin: const EdgeInsets.only(bottom: 10),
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
                  width: 42,
                  height: 42,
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
                      : Icon(leadingIcon, color: accentColor, size: 22),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: InkWell(
                  onTap: onFocusNextStop,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            headingLabel,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: accentColor,
                              letterSpacing: 0.3,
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
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      Text(
                        secondaryText,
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
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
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
                        fontSize: 15,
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
          const SizedBox(height: 11),
          if (isEmergency && onClearEmergency != null)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const Key('bottom_card_end_emergency_button'),
                onPressed: onClearEmergency,
                icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                label: const Text('Acil Rotayı Sonlandır'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.emergencyRedDark,
                  side: BorderSide(
                    color: AppTheme.emergencyRed.withValues(alpha: 0.45),
                  ),
                  minimumSize: const Size.fromHeight(40),
                ),
              ),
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
                  backgroundColor: AppTheme.savingsGreen,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                icon: const Icon(Icons.play_arrow_rounded, size: 22),
                label: const Text('Sefere Başla'),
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
                      onPressed: onBoardNextStudent,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.savingsGreen,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 42),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: Text(
                        '${nextStudent!.name.split(' ').first} Bindi',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                if (nextStudent != null && onSkipNextStudent != null) ...[
                  OutlinedButton(
                    key: const Key('skip_next_student_button'),
                    onPressed: onSkipNextStudent,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Gelmedi'),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  flex: 3,
                  child: FilledButton.tonalIcon(
                    key: const Key('show_student_eta_list_button'),
                    onPressed: onShowStudentEtaList,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    icon: const Icon(Icons.format_list_numbered_rounded, size: 17),
                    label: const Text('Liste'),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.outlined(
                  key: const Key('stop_trip_button'),
                  onPressed: onStopTrip,
                  tooltip: 'Seferi Bitir',
                  icon: const Icon(
                    Icons.stop_rounded,
                    size: 20,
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
