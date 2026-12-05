import 'package:flutter/material.dart';

import '../state/kds_controller.dart';
import '../theme/app_theme.dart';

/// 1. Sekme: Geniş Harita Ekranı (Şerife'nin Harita Katmanı için Entegrasyon Yuvası).
///
/// Alt menü zaten bulunduğu için gereksiz kısayol butonları kaldırıldı ve
/// harita alanı ekranın neredeyse tamamını kaplayacak şekilde büyütüldü.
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
            _ActiveEmergencyStrip(
              controller: controller,
              onChangeHospital: onOpenEmergency,
            ),
            const SizedBox(height: 10),
          ],

          // Büyütülmüş Ana Harita Alanı (ekranın kalan tüm alanını kaplar)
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
                              : [
                                  AppTheme.primaryBlue.withValues(alpha: 0.09),
                                  const Color(0xFFE3F2FD),
                                ],
                        ),
                      ),
                      child: CustomPaint(
                        painter: _RoutePreviewPainter(
                          isEmergency: isEmergency,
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
                                : Icons.map_rounded,
                            size: 16,
                            color: isEmergency
                                ? AppTheme.emergencyRed
                                : AppTheme.primaryBlue,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            isEmergency
                                ? 'Acil Hastane Rotası'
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
                              : AppTheme.primaryBlue.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isEmergency
                                ? Icons.emergency_share_rounded
                                : Icons.directions_bus_rounded,
                            size: 34,
                            color: isEmergency
                                ? AppTheme.emergencyRed
                                : AppTheme.primaryBlue,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            isEmergency
                                ? emergencyHospital.name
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

                  // Alt şoför özet bandı (harita üzerinde sade yüzen kart)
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
                              value: route != null
                                  ? '${route.totalDistanceKm.toStringAsFixed(1)} km'
                                  : '--',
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
                              value: route != null
                                  ? '${route.totalDurationMin.toStringAsFixed(1)} dk'
                                  : '--',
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
  const _ActiveEmergencyStrip({
    required this.controller,
    required this.onChangeHospital,
  });

  final KdsController controller;
  final VoidCallback onChangeHospital;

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
  const _RoutePreviewPainter({required this.isEmergency});

  final bool isEmergency;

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

    final routePaint = Paint()
      ..color = (isEmergency ? AppTheme.emergencyRed : AppTheme.primaryBlue)
          .withValues(alpha: 0.55)
      ..strokeWidth = 4.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final path = Path()
      ..moveTo(size.width * 0.12, size.height * 0.78)
      ..quadraticBezierTo(
        size.width * 0.34,
        size.height * 0.22,
        size.width * 0.56,
        size.height * 0.52,
      )
      ..quadraticBezierTo(
        size.width * 0.78,
        size.height * 0.76,
        size.width * 0.88,
        size.height * 0.22,
      );
    canvas.drawPath(path, routePaint);
  }

  @override
  bool shouldRepaint(covariant _RoutePreviewPainter oldDelegate) =>
      oldDelegate.isEmergency != isEmergency;
}
