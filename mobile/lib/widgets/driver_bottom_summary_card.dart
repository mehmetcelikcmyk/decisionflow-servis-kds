import 'package:flutter/material.dart';

import '../models/kds_models.dart';
import '../theme/app_theme.dart';

/// Harita ekranının altında sabit duran şoför özet bilgi kartı.
///
/// Gösterdiği bilgiler:
/// - Sıradaki alınacak öğrenci durağı ve tahmini geliş süresi (veya acil durumda hedef hastane)
/// - Kalan mesafe (km), okula/hastaneye varış süresi (dk), öğrenci sayısı
/// - Tek dokunuşla "Sefere Başla" (öğrencilere durak & ETA bildirimi) ve "Acil" geçişi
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
    required this.onOpenEmergency,
    this.nextStopEtaMin,
    this.nextStopClock,
    this.activeEmergencyHospital,
    this.scenarioOverlay,
    this.onFocusNextStop,
    this.onStartTrip,
    this.onStopTrip,
    this.onBoardNextStudent,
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
  final VoidCallback onOpenEmergency;
  final HospitalRankingItem? activeEmergencyHospital;
  final WhatIfResponse? scenarioOverlay;
  final VoidCallback? onFocusNextStop;
  final VoidCallback? onStartTrip;
  final VoidCallback? onStopTrip;
  final VoidCallback? onBoardNextStudent;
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
      headingLabel = 'SEFER İPTAL EDİLDİ';
      primaryTitle = 'Gelecek Öğrenci Bulunmuyor';
      secondaryText =
          'Yoklama sekmesinden öğrenci ekleyebilir veya katılımı açabilirsiniz';
      accentColor = AppTheme.emergencyRed;
      leadingIcon = Icons.cancel_rounded;
    } else if (nextStudent != null) {
      final orderTag = nextStopOrder != null ? '#$nextStopOrder ' : '';
      headingLabel =
          isTripStarted ? 'SEFER AKTİF • SIRADAKİ DURAK' : 'SIRADAKİ ÖĞRENCİ DURAĞI';
      primaryTitle = '$orderTag${nextStudent!.stopName}';
      final etaChunk = nextStopEtaMin != null
          ? ' • ~${nextStopEtaMin!.toStringAsFixed(0)} dk'
              '${nextStopClock != null ? " ($nextStopClock)" : ""}'
          : '';
      secondaryText =
          '${nextStudent!.name}$etaChunk • $remainingStopCount durak kaldı';
      accentColor = isScenario
          ? AppTheme.warningAmber
          : (isTripStarted ? AppTheme.savingsGreen : AppTheme.primaryBlue);
      leadingIcon = Icons.person_pin_circle_rounded;
    } else {
      headingLabel = 'TÜM ÖĞRENCİLER SERVİSTE • HEDEF OKUL';
      primaryTitle = schoolName;
      secondaryText = '$attendingCount öğrenci serviste, okula gidiliyor';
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
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isEmergency
              ? AppTheme.emergencyRed.withValues(alpha: 0.6)
              : (isTripStarted
                  ? AppTheme.savingsGreen.withValues(alpha: 0.55)
                  : AppTheme.cardBorder),
          width: isEmergency || isTripStarted ? 1.8 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Üst satır: Sıradaki durak / hedef + tek tuş acil durum geçişi
          Row(
            children: [
              InkWell(
                onTap: onFocusNextStop,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: isUpdatingRoute
                      ? Padding(
                          padding: const EdgeInsets.all(9),
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: accentColor,
                          ),
                        )
                      : Icon(leadingIcon, color: accentColor, size: 22),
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
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: accentColor,
                                letterSpacing: 0.3,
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
                          fontSize: 14,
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
              // Tek tuşla acil durum ekranına geçiş bağlantısı
              FilledButton.icon(
                key: const Key('one_tap_emergency_button'),
                onPressed: onOpenEmergency,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.emergencyRed,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                icon: const Icon(Icons.sos_rounded, size: 17),
                label: Text(isEmergency ? 'Değiştir' : 'Acil'),
              ),
            ],
          ),

          const SizedBox(height: 9),
          const Divider(height: 1, color: AppTheme.cardBorder),
          const SizedBox(height: 9),

          // Orta satır: 3 yüksek kontrastlı sürüş metriği
          Row(
            children: [
              Expanded(
                child: _SummaryMetricTile(
                  icon: Icons.route_rounded,
                  label: 'Kalan Mesafe',
                  value: '${displayDistance.toStringAsFixed(1)} km',
                  color: AppTheme.primaryBlue,
                ),
              ),
              Container(width: 1, height: 28, color: AppTheme.cardBorder),
              Expanded(
                child: _SummaryMetricTile(
                  icon: Icons.schedule_rounded,
                  label: isEmergency ? 'Hastane Varış' : 'Okula Varış',
                  value: '${displayEta.toStringAsFixed(1)} dk',
                  color: isEmergency
                      ? AppTheme.emergencyRed
                      : AppTheme.warningAmber,
                ),
              ),
              Container(width: 1, height: 28, color: AppTheme.cardBorder),
              Expanded(
                child: _SummaryMetricTile(
                  icon: Icons.people_alt_rounded,
                  label: 'Kapasite ($busCapacity)',
                  value: '$attendingCount/$totalStudentCount',
                  color: isTripCancelled
                      ? AppTheme.emergencyRed
                      : AppTheme.savingsGreen,
                ),
              ),
            ],
          ),

          // Alt aksiyon satırı: Sefer İptali / Sefere Başla / Canlı Sefer Kontrolleri veya Acil Bitir
          if (isEmergency && onClearEmergency != null) ...[
            const SizedBox(height: 9),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const Key('bottom_card_end_emergency_button'),
                onPressed: onClearEmergency,
                icon: const Icon(Icons.check_circle_outline_rounded, size: 17),
                label: const Text('Acil Yönlendirmeyi Bitir • Normal Rotaya Dön'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.emergencyRedDark,
                  side: BorderSide(
                    color: AppTheme.emergencyRed.withValues(alpha: 0.45),
                  ),
                  minimumSize: const Size.fromHeight(38),
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ] else if (isTripCancelled) ...[
            const SizedBox(height: 9),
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
                    'Sefer İptal Edildi • Tüm Öğrenciler Gelmiyor',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.emergencyRedDark,
                    ),
                  ),
                ],
              ),
            ),
          ] else if (!isEmergency) ...[
            const SizedBox(height: 9),
            if (!isTripStarted)
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const Key('start_trip_button'),
                  onPressed: isUpdatingRoute ? null : onStartTrip,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.savingsGreen,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(42),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  icon: const Icon(Icons.play_arrow_rounded, size: 22),
                  label: const Text('Sefere Başla • Öğrencilere Bildir'),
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
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        icon: const Icon(Icons.check_circle_rounded, size: 17),
                        label: Text(
                          '${nextStudent!.name.split(' ').first} Bindi ✓',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    flex: 5,
                    child: FilledButton.tonalIcon(
                      key: const Key('show_student_eta_list_button'),
                      onPressed: onShowStudentEtaList,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      icon: const Icon(Icons.notifications_active_rounded,
                          size: 16),
                      label: const Text(
                        'Durak Varışları',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.outlined(
                    key: const Key('stop_trip_button'),
                    onPressed: onStopTrip,
                    tooltip: 'Seferi Bitir',
                    icon: const Icon(
                      Icons.stop_circle_outlined,
                      size: 20,
                      color: AppTheme.emergencyRed,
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

class _SummaryMetricTile extends StatelessWidget {
  const _SummaryMetricTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, color: color, size: 17),
        const SizedBox(width: 5),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.textPrimary,
                ),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
