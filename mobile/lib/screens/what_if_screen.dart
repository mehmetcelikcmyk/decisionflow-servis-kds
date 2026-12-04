import 'package:flutter/material.dart';

import '../models/kds_models.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';

/// 3. Sekme: Ne Olurdu (What-If) Senaryo Kıyaslama ve Ağırlık Hassasiyeti Ekranı.
///
/// Üç kaydırma çubuğu (Süre, Mesafe, Yoğunluk) ile kriter ağırlıklarını değiştirir,
/// eski rota ile yeni rotayı süre, mesafe ve yakıt/maliyet bazında yan yana
/// kıyaslar ve kriter ağırlığının TOPSIS hastane sıralamasına etkisini anlık gösterir.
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
          // Hızlı Senaryo Ön Ayarları
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _PresetChip(
                  label: 'Ana Cadde Kapalı',
                  icon: Icons.warning_amber_rounded,
                  selected: controller.whatIfMainRoadBlocked && occPct >= 25,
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
                const SizedBox(width: 8),
                _PresetChip(
                  label: 'Süre Öncelikli',
                  icon: Icons.speed_rounded,
                  selected: !controller.whatIfMainRoadBlocked && durPct >= 55,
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
                const SizedBox(width: 8),
                _PresetChip(
                  label: 'Yakıt / Mesafe Öncelikli',
                  icon: Icons.local_gas_station_rounded,
                  selected: !controller.whatIfMainRoadBlocked && distPct >= 55,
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
          ),
          const SizedBox(height: 12),

          // 3 Kaydırma Çubuğu (Süre, Mesafe, Yoğunluk) + Yol Engeli Anahtarı
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.tune_rounded,
                        color: AppTheme.primaryBlue,
                        size: 20,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Kriter Ağırlıkları (Ne Olurdu?)',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Kaydırma çubuklarını hareket ettirerek kriter önceliklerinin rota ve karar çıktısına etkisini anlık test edin.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),

                  _WeightSliderRow(
                    sliderKey: const Key('slider_duration'),
                    label: 'Süre Ağırlığı',
                    percent: durPct,
                    value: controller.weightDuration,
                    color: AppTheme.primaryBlue,
                    onChanged: (v) =>
                        controller.updateWhatIfParameters(duration: v),
                    onChangeEnd: (_) => controller.runWhatIfAnalysis(),
                  ),
                  _WeightSliderRow(
                    sliderKey: const Key('slider_distance'),
                    label: 'Mesafe Ağırlığı',
                    percent: distPct,
                    value: controller.weightDistance,
                    color: AppTheme.savingsGreen,
                    onChanged: (v) =>
                        controller.updateWhatIfParameters(distance: v),
                    onChangeEnd: (_) => controller.runWhatIfAnalysis(),
                  ),
                  _WeightSliderRow(
                    sliderKey: const Key('slider_occupancy'),
                    label: 'Yoğunluk Ağırlığı',
                    percent: occPct,
                    value: controller.weightOccupancy,
                    color: AppTheme.warningAmber,
                    onChanged: (v) =>
                        controller.updateWhatIfParameters(occupancy: v),
                    onChangeEnd: (_) => controller.runWhatIfAnalysis(),
                  ),

                  const Divider(height: 20),
                  SwitchListTile(
                    key: const Key('what_if_road_block_switch'),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text(
                      'Ana Cadde Kapalı (Yol Engeli Simülasyonu)',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: const Text(
                      'Gaziantep ana arterinde yol çalışması / kapanma varsayar.',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: controller.whatIfMainRoadBlocked,
                    activeThumbColor: AppTheme.emergencyRed,
                    onChanged: (val) {
                      controller.updateWhatIfParameters(mainRoadBlocked: val);
                      controller.runWhatIfAnalysis();
                    },
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    key: const Key('run_what_if_button'),
                    onPressed: controller.isRunningWhatIf
                        ? null
                        : controller.runWhatIfAnalysis,
                    icon: controller.isRunningWhatIf
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.compare_arrows_rounded),
                    label: Text(
                      controller.isRunningWhatIf
                          ? 'Senaryo Hesaplanıyor...'
                          : 'Senaryoyu Kıyasla',
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Eski Rota vs Yeni Rota Kıyaslama Kartı
          if (result != null) ...[
            _ComparisonCard(result: result),
            const SizedBox(height: 14),
            _RecommendationBox(text: result.recommendation),
          ],

          // Ağırlık Hassasiyeti: TOPSIS İlk 3 Hastane Önizlemesi
          if (controller.whatIfTopsisPreview.isNotEmpty) ...[
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.analytics_outlined,
                          size: 20,
                          color: AppTheme.primaryBlue,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Ağırlık Hassasiyeti (TOPSIS Sıralaması)',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ...controller.whatIfTopsisPreview.asMap().entries.map(
                      (entry) {
                        final idx = entry.key + 1;
                        final h = entry.value;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 13,
                                backgroundColor: idx == 1
                                    ? AppTheme.savingsGreen
                                    : AppTheme.primaryBlue
                                        .withValues(alpha: 0.14),
                                child: Text(
                                  '$idx',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: idx == 1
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
                              const SizedBox(width: 8),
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
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WeightSliderRow extends StatelessWidget {
  const _WeightSliderRow({
    required this.sliderKey,
    required this.label,
    required this.percent,
    required this.value,
    required this.color,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final Key sliderKey;
  final String label;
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
              label,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '%$percent',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: color,
            thumbColor: color,
            inactiveTrackColor: color.withValues(alpha: 0.2),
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

class _ComparisonCard extends StatelessWidget {
  const _ComparisonCard({required this.result});

  final WhatIfResponse result;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: const Key('what_if_comparison_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Eski Rota vs Yeni Rota Kıyaslaması',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            // Sütun başlıkları
            const Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(
                    'Kriter',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Eski Rota',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Yeni Rota',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primaryBlue,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Fark',
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 16),
            _ComparisonRow(
              icon: Icons.schedule_rounded,
              label: 'Süre',
              oldValue: '${result.baseline.durationMin.toStringAsFixed(1)} dk',
              newValue: '${result.scenario.durationMin.toStringAsFixed(1)} dk',
              diffValue:
                  '${result.delta.durationDiffMin >= 0 ? '+' : ''}${result.delta.durationDiffMin.toStringAsFixed(1)} dk',
              isWorse: result.delta.durationDiffMin > 0,
            ),
            const Divider(height: 18),
            _ComparisonRow(
              icon: Icons.straighten_rounded,
              label: 'Mesafe',
              oldValue: '${result.baseline.distanceKm.toStringAsFixed(1)} km',
              newValue: '${result.scenario.distanceKm.toStringAsFixed(1)} km',
              diffValue:
                  '${result.delta.distanceDiffKm >= 0 ? '+' : ''}${result.delta.distanceDiffKm.toStringAsFixed(1)} km',
              isWorse: result.delta.distanceDiffKm > 0,
            ),
            const Divider(height: 18),
            _ComparisonRow(
              icon: Icons.local_gas_station_rounded,
              label: 'Yakıt / Maliyet',
              oldValue:
                  '${result.baseline.estimatedFuelLiters.toStringAsFixed(2)} L\n(${result.baseline.estimatedCostTl.toStringAsFixed(0)} ₺)',
              newValue:
                  '${result.scenario.estimatedFuelLiters.toStringAsFixed(2)} L\n(${result.scenario.estimatedCostTl.toStringAsFixed(0)} ₺)',
              diffValue:
                  '${result.delta.fuelDiffLiters >= 0 ? '+' : ''}${result.delta.fuelDiffLiters.toStringAsFixed(2)} L',
              isWorse: result.delta.fuelDiffLiters > 0,
            ),
          ],
        ),
      ),
    );
  }
}

class _ComparisonRow extends StatelessWidget {
  const _ComparisonRow({
    required this.icon,
    required this.label,
    required this.oldValue,
    required this.newValue,
    required this.diffValue,
    required this.isWorse,
  });

  final IconData icon;
  final String label;
  final String oldValue;
  final String newValue;
  final String diffValue;
  final bool isWorse;

  @override
  Widget build(BuildContext context) {
    final diffColor = isWorse ? AppTheme.emergencyRed : AppTheme.savingsGreen;

    return Row(
      children: [
        Expanded(
          flex: 3,
          child: Row(
            children: [
              Icon(icon, size: 17, color: AppTheme.primaryBlue),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          flex: 2,
          child: Text(
            oldValue,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppTheme.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          flex: 2,
          child: Text(
            newValue,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: AppTheme.textPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Expanded(
          flex: 2,
          child: Align(
            alignment: Alignment.centerRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(
                color: diffColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                diffValue,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: diffColor,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RecommendationBox extends StatelessWidget {
  const _RecommendationBox({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.primaryBlue.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTheme.primaryBlue.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.assistant_direction_rounded,
            color: AppTheme.primaryBlue,
            size: 24,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'KDS Karar Önerisi',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primaryBlue,
                  ),
                ),
                const SizedBox(height: 4),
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

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      avatar: Icon(
        icon,
        size: 16,
        color: selected ? Colors.white : AppTheme.primaryBlue,
      ),
      label: Text(label),
      selected: selected,
      selectedColor: AppTheme.primaryBlue,
      labelStyle: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: selected ? Colors.white : AppTheme.textPrimary,
      ),
      onSelected: (_) => onTap(),
    );
  }
}
