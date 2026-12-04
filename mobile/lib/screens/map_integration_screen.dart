import 'package:flutter/material.dart';

import '../state/kds_controller.dart';
import '../theme/app_theme.dart';

/// 1. Sekme: Harita Entegrasyon Yuvası (Şerife'nin Harita Ekranı için ortak arayüz).
///
/// 5. günde birleştirme yapılırken Şerife'nin OpenStreetMap harita bileşeni
/// doğrudan `HomeShell(mapScreenBuilder: ...)` üzerinden bu ekranın yerine
/// bağlanabilir. O zamana kadar üstteki sabit Kırmızı Acil Durum butonunu,
/// aktif öğrenci rotasını ve acil hastane seçim tetikleyicisini görsel olarak
/// uçtan uca test etmeyi sağlar.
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

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Üstte sabit büyük Kırmızı Tek Tuş Acil Durum Butonu
          _OneTapEmergencyCard(
            isEmergencyActive: isEmergency,
            onPressed: onOpenEmergency,
          ),
          const SizedBox(height: 14),

          // Acil hastane yönlendirmesi tetiklendiyse kırmızı canlı rota kartı
          if (isEmergency) ...[
            _ActiveEmergencyRouteCard(
              controller: controller,
              onChangeHospital: onOpenEmergency,
            ),
            const SizedBox(height: 14),
          ],

          // Harita Alanı Önizlemesi (Şerife'nin flutter_map katmanı entegrasyon noktası)
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 220,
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
                              AppTheme.primaryBlue.withValues(alpha: 0.10),
                              const Color(0xFFE3F2FD),
                            ],
                    ),
                  ),
                  child: Stack(
                    children: [
                      // Dekoratif koordinat ızgarası
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _RoutePreviewPainter(
                            isEmergency: isEmergency,
                          ),
                        ),
                      ),
                      Positioned(
                        top: 12,
                        left: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.94),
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
                                    ? 'ACİL HASTANE ROTASI (KIRMIZI)'
                                    : 'Gaziantep OSM Harita Katmanı',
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
                      Center(
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 20),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isEmergency
                                  ? AppTheme.emergencyRed.withValues(alpha: 0.4)
                                  : AppTheme.primaryBlue.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isEmergency
                                    ? Icons.emergency_share_rounded
                                    : Icons.directions_bus_rounded,
                                size: 32,
                                color: isEmergency
                                    ? AppTheme.emergencyRed
                                    : AppTheme.primaryBlue,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                isEmergency
                                    ? 'Hedef: ${emergencyHospital.name}'
                                    : 'Hedef: ${controller.school.name}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isEmergency
                                    ? '${emergencyHospital.polyline.length} rota koordinatı harita bileşenine aktarıldı'
                                    : 'Şerife harita ekranı (feat/mobile-map) bu yuvaya bağlanacak',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Şoför Alt Özet Kartı',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _MiniMetricTile(
                              label: 'Alınacak Öğrenci',
                              value:
                                  '${controller.attendingCount}/${controller.students.length}',
                              icon: Icons.people_alt_rounded,
                              color: AppTheme.primaryBlue,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _MiniMetricTile(
                              label: 'Kalan Mesafe',
                              value: route != null
                                  ? '${route.totalDistanceKm.toStringAsFixed(1)} km'
                                  : '--',
                              icon: Icons.route_rounded,
                              color: AppTheme.savingsGreen,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _MiniMetricTile(
                              label: 'Tahmini Süre',
                              value: route != null
                                  ? '${route.totalDurationMin.toStringAsFixed(1)} dk'
                                  : '--',
                              icon: Icons.schedule_rounded,
                              color: AppTheme.warningAmber,
                            ),
                          ),
                        ],
                      ),
                      if (route != null && route.summaryText.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.scaffoldBg,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            route.summaryText,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Hızlı KDS Ekran Kısayolları
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => controller.setTabIndex(1),
                  icon: const Icon(Icons.fact_check_rounded),
                  label: const Text('Yoklamayı Aç'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => controller.setTabIndex(2),
                  icon: const Icon(Icons.tune_rounded),
                  label: const Text('Ne Olurdu Analizi'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OneTapEmergencyCard extends StatelessWidget {
  const _OneTapEmergencyCard({
    required this.isEmergencyActive,
    required this.onPressed,
  });

  final bool isEmergencyActive;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.emergencyRed,
      borderRadius: BorderRadius.circular(18),
      elevation: 3,
      shadowColor: AppTheme.emergencyRed.withValues(alpha: 0.35),
      child: InkWell(
        key: const Key('one_tap_emergency_button'),
        borderRadius: BorderRadius.circular(18),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.sos_rounded,
                  color: Colors.white,
                  size: 30,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isEmergencyActive
                          ? 'ACİL DURUM AKTİF — HASTANEYİ DEĞİŞTİR'
                          : 'TEK TUŞ ACİL DURUM',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Vaka seç, TOPSIS puanlı en uygun hastaneye yönlen',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios_rounded,
                color: Colors.white,
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActiveEmergencyRouteCard extends StatelessWidget {
  const _ActiveEmergencyRouteCard({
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
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF5F5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppTheme.emergencyRed.withValues(alpha: 0.45),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.emergency_rounded,
                color: AppTheme.emergencyRed,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Acil Yönlendirme Aktif • $caseTitle',
                  style: const TextStyle(
                    color: AppTheme.emergencyRedDark,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.emergencyRed,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'TOPSIS ${hospital.topsisScore.toStringAsFixed(3)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            hospital.name,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Tahmini varış ${hospital.etaMin.toStringAsFixed(1)} dk • '
            '${hospital.distanceKm.toStringAsFixed(1)} km • '
            'Acil yoğunluk %${hospital.occupancyPercent.toInt()}',
            style: const TextStyle(
              fontSize: 13,
              color: AppTheme.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onChangeHospital,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.emergencyRed,
                    side: const BorderSide(color: AppTheme.emergencyRed),
                  ),
                  child: const Text('Alternatif Seç'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: controller.clearEmergencyMode,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.textPrimary,
                    minimumSize: const Size.fromHeight(40),
                  ),
                  child: const Text('Normal Rotaya Dön'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniMetricTile extends StatelessWidget {
  const _MiniMetricTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: AppTheme.textSecondary,
            ),
          ),
        ],
      ),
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
    for (double x = 24; x < size.width; x += 36) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 24; y < size.height; y += 36) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final routePaint = Paint()
      ..color = (isEmergency ? AppTheme.emergencyRed : AppTheme.primaryBlue)
          .withValues(alpha: 0.55)
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final path = Path()
      ..moveTo(size.width * 0.1, size.height * 0.78)
      ..quadraticBezierTo(
        size.width * 0.35,
        size.height * 0.25,
        size.width * 0.58,
        size.height * 0.55,
      )
      ..quadraticBezierTo(
        size.width * 0.78,
        size.height * 0.80,
        size.width * 0.9,
        size.height * 0.24,
      );
    canvas.drawPath(path, routePaint);
  }

  @override
  bool shouldRepaint(covariant _RoutePreviewPainter oldDelegate) =>
      oldDelegate.isEmergency != isEmergency;
}
