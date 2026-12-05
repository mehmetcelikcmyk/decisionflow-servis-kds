import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/kds_models.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';

/// 3. Sekme: Sade ve Görsel Ne Olurdu (What-If) Senaryo Kıyaslama Ekranı.
///
/// Tek bakışta anlaşılacak şekilde:
/// 1) Hızlı senaryo seçimi (Normal Gün / Ana Cadde Kapalı / Yoğun Trafik / Hızlı Varış)
/// 2) Mevcut Rota vs Yeni Senaryo görsel karşılaştırma çubukları (Süre, Mesafe, Yakıt/Maliyet)
/// 3) Net KDS karar önerisi
/// 4) 3 anlaşılır öncelik kaydırma çubuğu (Süre, Mesafe, Yoğunluk)
/// 5) İsteğe bağlı açılır TOPSIS hastane sıralaması önizlemesi
class WhatIfScreen extends StatelessWidget {
  const WhatIfScreen({super.key, required this.controller});

  final KdsController controller;

  @override
  Widget build(BuildContext context) {
    final totalW = controller.weightDuration +
        controller.weightDistance +
        controller.weightOccupancy;
    final durPct =
        totalW > 0 ? ((controller.weightDuration / totalW) * 100).round() : 34;
    final distPct =
        totalW > 0 ? ((controller.weightDistance / totalW) * 100).round() : 33;
    final occPct = (100 - durPct - distPct).clamp(0, 100);

    final result = controller.whatIfResponse;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Anlaşılır 1 cümlelik özet başlık
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.cardBorder),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.auto_graph_rounded,
                  color: AppTheme.primaryBlue,
                  size: 24,
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Yol kapanırsa veya trafik artarsa servis rotası nasıl etkilenir? Senaryo seçip farkı anında görün.',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppTheme.textPrimary,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Hızlı Senaryo Kartları (2x2 sade seçim)
          const Text(
            'Hızlı Senaryo Seç',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 2.6,
            children: [
              _ScenarioQuickCard(
                icon: Icons.check_circle_outline_rounded,
                label: 'Normal Gün',
                selected: !controller.whatIfMainRoadBlocked && occPct <= 25 && durPct < 55 && distPct < 55,
                onTap: () {
                  controller.updateWhatIfParameters(
                    duration: 0.40,
                    distance: 0.40,
                    occupancy: 0.20,
                    mainRoadBlocked: false,
                  );
                  controller.runWhatIfAnalysis();
                },
              ),
              _ScenarioQuickCard(
                icon: Icons.warning_amber_rounded,
                label: 'Ana Cadde Kapalı',
                selected: controller.whatIfMainRoadBlocked,
                accent: AppTheme.emergencyRed,
                onTap: () {
                  controller.updateWhatIfParameters(
                    duration: 0.40,
                    distance: 0.25,
                    occupancy: 0.35,
                    mainRoadBlocked: true,
                  );
                  controller.runWhatIfAnalysis();
                },
              ),
              _ScenarioQuickCard(
                icon: Icons.speed_rounded,
                label: 'Hızlı Varış',
                selected: !controller.whatIfMainRoadBlocked && durPct >= 55,
                accent: AppTheme.primaryBlue,
                onTap: () {
                  controller.updateWhatIfParameters(
                    duration: 0.65,
                    distance: 0.20,
                    occupancy: 0.15,
                    mainRoadBlocked: false,
                  );
                  controller.runWhatIfAnalysis();
                },
              ),
              _ScenarioQuickCard(
                icon: Icons.local_gas_station_rounded,
                label: 'Yakıt Tasarrufu',
                selected: !controller.whatIfMainRoadBlocked && distPct >= 55,
                accent: AppTheme.savingsGreen,
                onTap: () {
                  controller.updateWhatIfParameters(
                    duration: 0.20,
                    distance: 0.65,
                    occupancy: 0.15,
                    mainRoadBlocked: false,
                  );
                  controller.runWhatIfAnalysis();
                },
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Görsel Kıyaslama Kartı (Eski Rota vs Yeni Senaryo)
          if (result != null) ...[
            _VisualComparisonCard(
              result: result,
              isUpdating: controller.isRunningWhatIf,
            ),
            const SizedBox(height: 12),
            _RecommendationBanner(
              text: result.recommendation,
              hasHighDelay: result.delta.durationDiffMin > 4.0,
            ),
            const SizedBox(height: 16),
          ],

          // Sadeleştirilmiş Öncelik Ayarları (3 Kaydırma Çubuğu)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Öncelikleri Kendin Ayarla',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Çubukları kaydırdığınızda yukarıdaki kıyaslama otomatik yenilenir.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _CleanWeightSlider(
                    sliderKey: const Key('slider_duration'),
                    title: 'Süre (Hızlı Varış)',
                    percent: durPct,
                    value: controller.weightDuration,
                    color: AppTheme.primaryBlue,
                    onChanged: (v) =>
                        controller.updateWhatIfParameters(duration: v),
                    onChangeEnd: (_) => controller.runWhatIfAnalysis(),
                  ),
                  _CleanWeightSlider(
                    sliderKey: const Key('slider_distance'),
                    title: 'Mesafe (Yakıt Tasarrufu)',
                    percent: distPct,
                    value: controller.weightDistance,
                    color: AppTheme.savingsGreen,
                    onChanged: (v) =>
                        controller.updateWhatIfParameters(distance: v),
                    onChangeEnd: (_) => controller.runWhatIfAnalysis(),
                  ),
                  _CleanWeightSlider(
                    sliderKey: const Key('slider_occupancy'),
                    title: 'Yoğunluk (Trafikten Kaçın)',
                    percent: occPct,
                    value: controller.weightOccupancy,
                    color: AppTheme.warningAmber,
                    onChanged: (v) =>
                        controller.updateWhatIfParameters(occupancy: v),
                    onChangeEnd: (_) => controller.runWhatIfAnalysis(),
                  ),
                  const Divider(height: 18),
                  SwitchListTile(
                    key: const Key('what_if_road_block_switch'),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text(
                      'Ana Cadde Kapalı Olsun',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    value: controller.whatIfMainRoadBlocked,
                    activeThumbColor: AppTheme.emergencyRed,
                    onChanged: (val) {
                      controller.updateWhatIfParameters(mainRoadBlocked: val);
                      controller.runWhatIfAnalysis();
                    },
                  ),
                ],
              ),
            ),
          ),

          // Açılır-Kapanır TOPSIS Hassasiyet Kartı (ekranı kalabalıklaştırmaz)
          if (controller.whatIfTopsisPreview.isNotEmpty) ...[
            const SizedBox(height: 12),
            Card(
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                shape: const Border(),
                leading: const Icon(
                  Icons.local_hospital_outlined,
                  color: AppTheme.primaryBlue,
                ),
                title: const Text(
                  'Acil Hastane Sıralamasına Etkisi (TOPSIS)',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                subtitle: const Text(
                  'Seçili ağırlıklarla ilk 3 hastane puanı',
                  style: TextStyle(fontSize: 11.5),
                ),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                children: controller.whatIfTopsisPreview
                    .asMap()
                    .entries
                    .map((entry) {
                  final rank = entry.key + 1;
                  final h = entry.value;
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 12,
                          backgroundColor: rank == 1
                              ? AppTheme.savingsGreen
                              : AppTheme.primaryBlue.withValues(alpha: 0.14),
                          child: Text(
                            '$rank',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: rank == 1
                                  ? Colors.white
                                  : AppTheme.primaryBlue,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            h.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          h.topsisScore.toStringAsFixed(3),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.savingsGreen,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ScenarioQuickCard extends StatelessWidget {
  const _ScenarioQuickCard({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.accent = AppTheme.primaryBlue,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? accent : Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? accent : AppTheme.cardBorder,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 19,
                color: selected ? Colors.white : accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : AppTheme.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VisualComparisonCard extends StatelessWidget {
  const _VisualComparisonCard({
    required this.result,
    required this.isUpdating,
  });

  final WhatIfResponse result;
  final bool isUpdating;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: const Key('what_if_comparison_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Eski Rota vs Yeni Rota Kıyaslaması',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
                if (isUpdating)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            // Kısa renk açıklaması
            const Row(
              children: [
                _LegendDot(color: AppTheme.oldRouteGrey, label: 'Mevcut Rota'),
                SizedBox(width: 14),
                _LegendDot(color: AppTheme.primaryBlue, label: 'Yeni Senaryo'),
              ],
            ),
            const SizedBox(height: 16),

            _VisualMetricBar(
              icon: Icons.schedule_rounded,
              title: 'Tahmini Süre',
              oldValue: result.baseline.durationMin,
              newValue: result.scenario.durationMin,
              oldLabel: '${result.baseline.durationMin.toStringAsFixed(1)} dk',
              newLabel: '${result.scenario.durationMin.toStringAsFixed(1)} dk',
              diffLabel:
                  '${result.delta.durationDiffMin >= 0 ? '+' : ''}${result.delta.durationDiffMin.toStringAsFixed(1)} dk',
              isWorse: result.delta.durationDiffMin > 0,
            ),
            const SizedBox(height: 16),

            _VisualMetricBar(
              icon: Icons.route_rounded,
              title: 'Toplam Mesafe',
              oldValue: result.baseline.distanceKm,
              newValue: result.scenario.distanceKm,
              oldLabel: '${result.baseline.distanceKm.toStringAsFixed(1)} km',
              newLabel: '${result.scenario.distanceKm.toStringAsFixed(1)} km',
              diffLabel:
                  '${result.delta.distanceDiffKm >= 0 ? '+' : ''}${result.delta.distanceDiffKm.toStringAsFixed(1)} km',
              isWorse: result.delta.distanceDiffKm > 0,
            ),
            const SizedBox(height: 16),

            _VisualMetricBar(
              icon: Icons.local_gas_station_rounded,
              title: 'Yakıt ve Maliyet',
              oldValue: result.baseline.estimatedFuelLiters,
              newValue: result.scenario.estimatedFuelLiters,
              oldLabel:
                  '${result.baseline.estimatedFuelLiters.toStringAsFixed(2)} L (${result.baseline.estimatedCostTl.toStringAsFixed(0)} ₺)',
              newLabel:
                  '${result.scenario.estimatedFuelLiters.toStringAsFixed(2)} L (${result.scenario.estimatedCostTl.toStringAsFixed(0)} ₺)',
              diffLabel:
                  '${result.delta.fuelDiffLiters >= 0 ? '+' : ''}${result.delta.fuelDiffLiters.toStringAsFixed(2)} L',
              isWorse: result.delta.fuelDiffLiters > 0,
            ),
          ],
        ),
      ),
    );
  }
}

class _VisualMetricBar extends StatelessWidget {
  const _VisualMetricBar({
    required this.icon,
    required this.title,
    required this.oldValue,
    required this.newValue,
    required this.oldLabel,
    required this.newLabel,
    required this.diffLabel,
    required this.isWorse,
  });

  final IconData icon;
  final String title;
  final double oldValue;
  final double newValue;
  final String oldLabel;
  final String newLabel;
  final String diffLabel;
  final bool isWorse;

  @override
  Widget build(BuildContext context) {
    final maxVal = math.max(math.max(oldValue, newValue), 0.1);
    final oldFraction = (oldValue / maxVal).clamp(0.15, 1.0);
    final newFraction = (newValue / maxVal).clamp(0.15, 1.0);
    final diffColor = isWorse ? AppTheme.emergencyRed : AppTheme.savingsGreen;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 17, color: AppTheme.primaryBlue),
            const SizedBox(width: 6),
            Text(
              title,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: diffColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                diffLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: diffColor,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // Eski rota çubuğu
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: oldFraction,
                  minHeight: 8,
                  backgroundColor: AppTheme.scaffoldBg,
                  color: AppTheme.oldRouteGrey,
                ),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 105,
              child: Text(
                oldLabel,
                textAlign: TextAlign.end,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        // Yeni senaryo çubuğu
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: newFraction,
                  minHeight: 9,
                  backgroundColor: AppTheme.scaffoldBg,
                  color: isWorse ? AppTheme.warningAmber : AppTheme.primaryBlue,
                ),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 105,
              child: Text(
                newLabel,
                textAlign: TextAlign.end,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppTheme.textPrimary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            color: AppTheme.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _RecommendationBanner extends StatelessWidget {
  const _RecommendationBanner({
    required this.text,
    required this.hasHighDelay,
  });

  final String text;
  final bool hasHighDelay;

  @override
  Widget build(BuildContext context) {
    final accent = hasHighDelay ? AppTheme.warningAmber : AppTheme.savingsGreen;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            hasHighDelay
                ? Icons.alt_route_rounded
                : Icons.check_circle_rounded,
            color: accent,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasHighDelay ? 'Alternatif Rota Önerisi' : 'Rota Durumu Uygun',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  text,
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
    );
  }
}

class _CleanWeightSlider extends StatelessWidget {
  const _CleanWeightSlider({
    required this.sliderKey,
    required this.title,
    required this.percent,
    required this.value,
    required this.color,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final Key sliderKey;
  final String title;
  final int percent;
  final double value;
  final Color color;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const Spacer(),
            Text(
              '%$percent',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: color,
            thumbColor: color,
            inactiveTrackColor: color.withValues(alpha: 0.18),
          ),
          child: Slider(
            key: sliderKey,
            value: value.clamp(0.05, 0.90),
            min: 0.05,
            max: 0.90,
            divisions: 17,
            onChanged: onChanged,
            onChangeEnd: onChangeEnd,
          ),
        ),
      ],
    );
  }
}
