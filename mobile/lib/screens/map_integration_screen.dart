import 'package:flutter/material.dart';

import '../state/kds_controller.dart';
import '../theme/app_theme.dart';

/// 1. Sekme: Geniş Harita Ekranı (Şerife'nin Harita Katmanı için Entegrasyon Yuvası).
///
/// Hem normal rotayı, hem acil hastane rotasını hem de Senaryo ekranından
/// "Haritada Göster" denildiğinde Eski Rota (kesikli gri) vs Yeni Alternatif
/// Rota karşılaştırmasını doğrudan harita üzerinde gösterir.
class MapIntegrationScreen extends StatelessWidget {
  const MapIntegrationScreen({
    super.key,
    required this.controller,
    required this.onOpenEmergency,
  });

  final KdsController controller;
  final VoidCallback onOpenEmergency;

  @override
  Widget build(BuildContext context) {
    final route = controller.activeRoute;
    final emergencyHospital = controller.activeEmergencyHospital;
    final isEmergency = emergencyHospital != null;
    final scenario = controller.mapScenarioOverlay;
    final isScenarioPreview = !isEmergency && scenario != null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Üstte sabit kompakt Kırmızı Tek Tuş Acil Durum çubuğu
          _OneTapEmergencyBar(
            isEmergencyActive: isEmergency,
            onPressed: onOpenEmergency,
          ),
          const SizedBox(height: 10),

          // Acil yönlendirme aktifse kırmızı özet bandı
          if (isEmergency) ...[
            _ActiveEmergencyStrip(controller: controller),
            const SizedBox(height: 10),
          ] else if (isScenarioPreview) ...[
            _ScenarioPreviewStrip(controller: controller),
            const SizedBox(height: 10),
          ],

          // Büyütülmüş Ana Harita Alanı
          Expanded(
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: isEmergency
                              ? [
                                  AppTheme.emergencyRed.withValues(alpha: 0.12),
                                  const Color(0xFFFFEBEE),
                                ]
                              : isScenarioPreview
                                  ? [
                                      AppTheme.warningAmber
                                          .withValues(alpha: 0.10),
                                      const Color(0xFFFFF8E1),
                                    ]
                                  : [
                                      AppTheme.primaryBlue
                                          .withValues(alpha: 0.09),
                                      const Color(0xFFE3F2FD),
                                    ],
                        ),
                      ),
                      child: CustomPaint(
                        painter: _RoutePreviewPainter(
                          isEmergency: isEmergency,
                          showScenarioComparison: isScenarioPreview,
                          roadBlocked: controller.mapScenarioRoadBlocked,
                        ),
                      ),
                    ),
                  ),

                  // Sol üst rota durum etiketi
                  Positioned(
                    top: 12,
                    left: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.95),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppTheme.cardBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isEmergency
                                ? Icons.local_hospital_rounded
                                : isScenarioPreview
                                    ? Icons.alt_route_rounded
                                    : Icons.map_rounded,
                            size: 16,
                            color: isEmergency
                                ? AppTheme.emergencyRed
                                : isScenarioPreview
                                    ? AppTheme.warningAmber
                                    : AppTheme.primaryBlue,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            isEmergency
                                ? 'Acil Hastane Rotası'
                                : isScenarioPreview
                                    ? 'Eski (Gri) vs Alternatif Rota'
                                    : 'Gaziantep Canlı Güzergah',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: isEmergency
                                  ? AppTheme.emergencyRed
                                  : AppTheme.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Merkez hedef kartı
                  Center(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 24),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.95),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isEmergency
                              ? AppTheme.emergencyRed.withValues(alpha: 0.4)
                              : isScenarioPreview
                                  ? AppTheme.warningAmber
                                      .withValues(alpha: 0.45)
                                  : AppTheme.primaryBlue
                                      .withValues(alpha: 0.25),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isEmergency
                                ? Icons.emergency_share_rounded
                                : isScenarioPreview
                                    ? Icons.compare_arrows_rounded
                                    : Icons.directions_bus_rounded,
                            size: 34,
                            color: isEmergency
                                ? AppTheme.emergencyRed
                                : isScenarioPreview
                                    ? AppTheme.warningAmber
                                    : AppTheme.primaryBlue,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            isEmergency
                                ? emergencyHospital.name
                                : isScenarioPreview
                                    ? '${controller.mapScenarioTitle ?? "Alternatif Senaryo"}'
                                    : controller.school.name,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isEmergency
                                ? 'Tahmini varış ${emergencyHospital.etaMin.toStringAsFixed(1)} dk • ${emergencyHospital.distanceKm.toStringAsFixed(1)} km'
                                : isScenarioPreview
                                    ? 'Yeni süre: ${scenario.scenario.durationMin.toStringAsFixed(1)} dk (${scenario.delta.durationDiffMin >= 0 ? '+' : ''}${scenario.delta.durationDiffMin.toStringAsFixed(1)} dk fark)'
                                    : '${controller.attendingCount} aktif öğrenci durağı haritada izleniyor',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Alt şoför özet bandı
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.96),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppTheme.cardBorder),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _CompactStat(
                              icon: Icons.people_alt_rounded,
                              label: 'Öğrenci',
                              value:
                                  '${controller.attendingCount}/${controller.students.length}',
                              color: AppTheme.primaryBlue,
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 28,
                            color: AppTheme.cardBorder,
                          ),
                          Expanded(
                            child: _CompactStat(
                              icon: Icons.route_rounded,
                              label: 'Mesafe',
                              value: isScenarioPreview
                                  ? '${scenario.scenario.distanceKm.toStringAsFixed(1)} km'
                                  : (route != null
                                      ? '${route.totalDistanceKm.toStringAsFixed(1)} km'
                                      : '--'),
                              color: AppTheme.savingsGreen,
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 28,
                            color: AppTheme.cardBorder,
                          ),
                          Expanded(
                            child: _CompactStat(
                              icon: Icons.schedule_rounded,
                              label: 'Varış',
                              value: isScenarioPreview
                                  ? '${scenario.scenario.durationMin.toStringAsFixed(1)} dk'
                                  : (route != null
                                      ? '${route.totalDurationMin.toStringAsFixed(1)} dk'
                                      : '--'),
                              color: AppTheme.warningAmber,
                            ),
                          ),
                        ],
                      ),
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

class _OneTapEmergencyBar extends StatelessWidget {
  const _OneTapEmergencyBar({
    required this.isEmergencyActive,
    required this.onPressed,
  });

  final bool isEmergencyActive;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.emergencyRed,
      borderRadius: BorderRadius.circular(14),
      elevation: 2,
      shadowColor: AppTheme.emergencyRed.withValues(alpha: 0.3),
      child: InkWell(
        key: const Key('one_tap_emergency_button'),
        borderRadius: BorderRadius.circular(14),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              const Icon(Icons.sos_rounded, color: Colors.white, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isEmergencyActive
                      ? 'ACİL DURUM AKTİF — HASTANEYİ DEĞİŞTİR'
                      : 'TEK TUŞ ACİL DURUM • HASTANE ÖNERİSİ',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios_rounded,
                color: Colors.white,
                size: 16,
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
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF5F5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTheme.emergencyRed.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Acil Yönlendirme Aktif • $caseTitle',
                  style: const TextStyle(
                    color: AppTheme.emergencyRedDark,
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${hospital.name} (${hospital.etaMin.toStringAsFixed(1)} dk)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: controller.clearEmergencyMode,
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
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.warningAmber.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTheme.warningAmber.withValues(alpha: 0.4),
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
                    fontSize: 12.5,
                  ),
                ),
                Text(
                  'Süre ${sc.delta.durationDiffMin >= 0 ? '+' : ''}${sc.delta.durationDiffMin.toStringAsFixed(1)} dk • '
                  'Mesafe ${sc.delta.distanceDiffKm >= 0 ? '+' : ''}${sc.delta.distanceDiffKm.toStringAsFixed(1)} km',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: controller.clearMapScenarioOverlay,
            child: const Text('Kapat'),
          ),
        ],
      ),
    );
  }
}

class _CompactStat extends StatelessWidget {
  const _CompactStat({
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
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            Text(
              label,
              style: const TextStyle(
                fontSize: 10.5,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _RoutePreviewPainter extends CustomPainter {
  const _RoutePreviewPainter({
    required this.isEmergency,
    required this.showScenarioComparison,
    required this.roadBlocked,
  });

  final bool isEmergency;
  final bool showScenarioComparison;
  final bool roadBlocked;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.45)
      ..strokeWidth = 1;
    for (double x = 28; x < size.width; x += 40) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 28; y < size.height; y += 40) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final basePath = Path()
      ..moveTo(size.width * 0.12, size.height * 0.76)
      ..quadraticBezierTo(
        size.width * 0.34,
        size.height * 0.24,
        size.width * 0.56,
        size.height * 0.52,
      )
      ..quadraticBezierTo(
        size.width * 0.78,
        size.height * 0.74,
        size.width * 0.88,
        size.height * 0.24,
      );

    if (showScenarioComparison) {
      // Eski rota kesikli gri
      final oldPaint = Paint()
        ..color = AppTheme.oldRouteGrey
        ..strokeWidth = 3.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      for (final metric in basePath.computeMetrics()) {
        double dist = 0;
        while (dist < metric.length) {
          final next = (dist + 10).clamp(0.0, metric.length);
          canvas.drawPath(metric.extractPath(dist, next), oldPaint);
          dist += 18;
        }
      }

      // Alternatif yeni rota canlı turuncu/mavi
      final altPath = Path()
        ..moveTo(size.width * 0.12, size.height * 0.76)
        ..quadraticBezierTo(
          size.width * 0.30,
          size.height * 0.14,
          size.width * 0.62,
          size.height * 0.22,
        )
        ..quadraticBezierTo(
          size.width * 0.82,
          size.height * 0.28,
          size.width * 0.88,
          size.height * 0.24,
        );
      final altPaint = Paint()
        ..color = AppTheme.warningAmber
        ..strokeWidth = 4.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(altPath, altPaint);

      if (roadBlocked) {
        final center = Offset(size.width * 0.52, size.height * 0.48);
        canvas.drawCircle(
          center,
          10,
          Paint()..color = AppTheme.emergencyRed,
        );
        canvas.drawLine(
          center + const Offset(-4, -4),
          center + const Offset(4, 4),
          Paint()
            ..color = Colors.white
            ..strokeWidth = 2.2,
        );
        canvas.drawLine(
          center + const Offset(4, -4),
          center + const Offset(-4, 4),
          Paint()
            ..color = Colors.white
            ..strokeWidth = 2.2,
        );
      }
      return;
    }

    final routePaint = Paint()
      ..color = (isEmergency ? AppTheme.emergencyRed : AppTheme.primaryBlue)
          .withValues(alpha: 0.55)
      ..strokeWidth = 4.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(basePath, routePaint);
  }

  @override
  bool shouldRepaint(covariant _RoutePreviewPainter oldDelegate) =>
      oldDelegate.isEmergency != isEmergency ||
      oldDelegate.showScenarioComparison != showScenarioComparison ||
      oldDelegate.roadBlocked != roadBlocked;
}
