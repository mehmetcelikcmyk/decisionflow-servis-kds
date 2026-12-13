import 'package:flutter/material.dart';

import '../models/kds_models.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';

enum _ScenarioPreset { roadBlocked, heavyTraffic, custom }

/// 3. Sekme: 2 Adımlı, Animasyonlu ve Harita Bağlantılı Senaryo (Ne Olurdu?) Ekranı.
///
/// 1. Adım (Seçim): Sadece "Hangi durumu test etmek istiyorsun?" + Analizi Başlat.
/// 2. Adım (Animasyon → Sonuç): Mini rota haritası (eski vs yeni), 3 büyük
///    özet kutu (Süre, Mesafe, Maliyet), tek cümle öneri ve "Haritada Göster".
class WhatIfScreen extends StatefulWidget {
  const WhatIfScreen({super.key, required this.controller});

  final KdsController controller;

  @override
  State<WhatIfScreen> createState() => _WhatIfScreenState();
}

class _WhatIfScreenState extends State<WhatIfScreen> {
  _ScenarioPreset _selectedPreset = _ScenarioPreset.roadBlocked;
  bool _showSliders = false;
  bool _isAnimating = false;
  bool _showResult = false;

  void _selectPreset(_ScenarioPreset preset) {
    setState(() {
      _selectedPreset = preset;
      if (preset == _ScenarioPreset.custom) {
        _showSliders = true;
      }
    });

    switch (preset) {
      case _ScenarioPreset.roadBlocked:
        widget.controller.updateWhatIfParameters(
          duration: 0.40,
          distance: 0.25,
          occupancy: 0.35,
          mainRoadBlocked: true,
          scenarioTitle: 'Ana Cadde Kapalı',
        );
      case _ScenarioPreset.heavyTraffic:
        widget.controller.updateWhatIfParameters(
          duration: 0.30,
          distance: 0.20,
          occupancy: 0.50,
          mainRoadBlocked: false,
          scenarioTitle: 'Yoğun Sabah Trafiği',
        );
      case _ScenarioPreset.custom:
        widget.controller.updateWhatIfParameters(
          scenarioTitle: 'Özel Öncelik Senaryosu',
        );
    }
  }

  Future<void> _startAnalysis() async {
    setState(() {
      _isAnimating = true;
      _showResult = false;
    });

    await Future.wait([
      widget.controller.runWhatIfAnalysis(),
      Future<void>.delayed(const Duration(milliseconds: 550)),
    ]);

    if (!mounted) return;
    setState(() {
      _isAnimating = false;
      _showResult = true;
    });
  }

  void _resetToSelection() {
    setState(() {
      _showResult = false;
      _isAnimating = false;
    });
  }

  void _showTopsisModal(BuildContext context) {
    final items = widget.controller.whatIfTopsisPreview;
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ağırlıkların Acil Hastane Sıralamasına Etkisi',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Seçtiğiniz Süre / Mesafe / Yoğunluk öncelikleriyle TOPSIS ilk 3 hastane puanı:',
              style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 14),
            ...items.asMap().entries.map((entry) {
              final rank = entry.key + 1;
              final h = entry.value;
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  radius: 14,
                  backgroundColor: rank == 1
                      ? AppTheme.savingsGreen
                      : AppTheme.primaryBlue.withValues(alpha: 0.14),
                  child: Text(
                    '$rank',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: rank == 1 ? Colors.white : AppTheme.primaryBlue,
                    ),
                  ),
                ),
                title: Text(
                  h.name,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  '${h.etaMin.toStringAsFixed(1)} dk • Yoğunluk %${h.occupancyPercent.toInt()}',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: Text(
                  h.topsisScore.toStringAsFixed(3),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.savingsGreen,
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: _isAnimating
          ? _buildLoadingAnimation()
          : (_showResult && widget.controller.whatIfResponse != null)
              ? _buildResultView(context, widget.controller.whatIfResponse!)
              : _buildSelectionStep(),
    );
  }

  Widget _buildSelectionStep() {
    final ctrl = widget.controller;
    final totalW =
        ctrl.weightDuration + ctrl.weightDistance + ctrl.weightOccupancy;
    final durPct =
        totalW > 0 ? ((ctrl.weightDuration / totalW) * 100).round() : 34;
    final distPct =
        totalW > 0 ? ((ctrl.weightDistance / totalW) * 100).round() : 33;
    final occPct = (100 - durPct - distPct).clamp(0, 100);

    return SingleChildScrollView(
      key: const ValueKey('scenario_step_select'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Hangi durumu test etmek istiyorsun?',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Bir senaryo seçip analizi başlattığınızda eski ve yeni rota farkı görsel olarak hazırlanır.',
            style: TextStyle(
              fontSize: 13,
              color: AppTheme.textSecondary,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 18),

          _ScenarioChoiceCard(
            cardKey: const Key('preset_road_blocked'),
            icon: Icons.warning_amber_rounded,
            accent: AppTheme.emergencyRed,
            title: 'Ana Cadde Kapalı',
            subtitle: 'Yol çalışması veya kaza varsa alternatif rota ne kadar uzar?',
            selected: _selectedPreset == _ScenarioPreset.roadBlocked,
            onTap: () => _selectPreset(_ScenarioPreset.roadBlocked),
          ),
          const SizedBox(height: 10),
          _ScenarioChoiceCard(
            cardKey: const Key('preset_heavy_traffic'),
            icon: Icons.traffic_rounded,
            accent: AppTheme.warningAmber,
            title: 'Yoğun Sabah Trafiği',
            subtitle: 'Trafik yoğunluğu artarsa okula varış süresi nasıl etkilenir?',
            selected: _selectedPreset == _ScenarioPreset.heavyTraffic,
            onTap: () => _selectPreset(_ScenarioPreset.heavyTraffic),
          ),
          const SizedBox(height: 10),
          _ScenarioChoiceCard(
            cardKey: const Key('preset_custom'),
            icon: Icons.tune_rounded,
            accent: AppTheme.primaryBlue,
            title: 'Özel Öncelik Belirle',
            subtitle: 'Süre, mesafe ve yoğunluk ağırlıklarını kendin ayarla.',
            selected: _selectedPreset == _ScenarioPreset.custom,
            onTap: () => _selectPreset(_ScenarioPreset.custom),
          ),
          const SizedBox(height: 14),

          // Yol kapalı senaryosunda hangi durağın yakınının kapanacağını seçme
          if (widget.controller.whatIfMainRoadBlocked)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: DropdownButtonFormField<int?>(
                key: const Key('scenario_blocked_stop_dropdown'),
                initialValue: widget.controller.whatIfBlockedStopId,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Hangi durak yakınında yol kapalı?',
                  prefixIcon: const Icon(Icons.do_not_disturb_on_rounded),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('Ana cadde (otomatik)'),
                  ),
                  for (final id in widget.controller.activeRoute?.orderedStopIds ??
                      const <int>[])
                    if (widget.controller.students.any((s) => s.id == id))
                      DropdownMenuItem<int?>(
                        value: id,
                        child: Text(
                          widget.controller.students
                              .firstWhere((s) => s.id == id)
                              .stopName,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                ],
                onChanged: widget.controller.selectWhatIfBlockedStop,
              ),
            ),

          // İsteğe bağlı açılan 3 öncelik kaydırma çubuğu (kalabalık yapmaz)
          Card(
            child: Column(
              children: [
                ListTile(
                  key: const Key('toggle_sliders_tile'),
                  dense: true,
                  leading: const Icon(
                    Icons.tune_rounded,
                    size: 20,
                    color: AppTheme.primaryBlue,
                  ),
                  title: const Text(
                    'Öncelik Ağırlıkları (Süre • Mesafe • Yoğunluk)',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(
                    'Süre %$durPct • Mesafe %$distPct • Yoğunluk %$occPct',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  trailing: Icon(
                    _showSliders
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                  ),
                  onTap: () => setState(() => _showSliders = !_showSliders),
                ),
                if (_showSliders)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Column(
                      children: [
                        const Divider(height: 10),
                        _SliderRow(
                          sliderKey: const Key('slider_duration'),
                          label: 'Süre (Hızlı Varış)',
                          percent: durPct,
                          value: ctrl.weightDuration,
                          color: AppTheme.primaryBlue,
                          onChanged: (v) =>
                              ctrl.updateWhatIfParameters(duration: v),
                        ),
                        _SliderRow(
                          sliderKey: const Key('slider_distance'),
                          label: 'Mesafe (Yakıt Tasarrufu)',
                          percent: distPct,
                          value: ctrl.weightDistance,
                          color: AppTheme.savingsGreen,
                          onChanged: (v) =>
                              ctrl.updateWhatIfParameters(distance: v),
                        ),
                        _SliderRow(
                          sliderKey: const Key('slider_occupancy'),
                          label: 'Yoğunluk (Trafikten Kaçın)',
                          percent: occPct,
                          value: ctrl.weightOccupancy,
                          color: AppTheme.warningAmber,
                          onChanged: (v) =>
                              ctrl.updateWhatIfParameters(occupancy: v),
                        ),
                        SwitchListTile(
                          key: const Key('what_if_road_block_switch'),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text(
                            'Ana Cadde Kapalı Olsun',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          value: ctrl.whatIfMainRoadBlocked,
                          activeThumbColor: AppTheme.emergencyRed,
                          onChanged: (val) => ctrl.updateWhatIfParameters(
                            mainRoadBlocked: val,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 20),
          FilledButton.icon(
            key: const Key('start_what_if_analysis_button'),
            onPressed: _startAnalysis,
            icon: const Icon(Icons.play_arrow_rounded, size: 24),
            label: const Text('Analizi Başlat'),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingAnimation() {
    return Center(
      key: const ValueKey('scenario_step_loading'),
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppTheme.primaryBlue.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Padding(
                padding: EdgeInsets.all(18),
                child: CircularProgressIndicator(strokeWidth: 3.5),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              '${widget.controller.activeScenarioTitle} hesaplanıyor...',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Eski rota ile alternatif güzergah süre, mesafe ve yakıt açısından kıyaslanıyor.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultView(BuildContext context, WhatIfResponse result) {
    final hasDelay = result.delta.durationDiffMin > 3.5;
    final accent = hasDelay ? AppTheme.warningAmber : AppTheme.savingsGreen;

    return SingleChildScrollView(
      key: const ValueKey('scenario_step_result'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Üst başlık + seçili senaryo etiketi
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.controller.activeScenarioTitle,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              TextButton.icon(
                key: const Key('reset_scenario_button'),
                onPressed: _resetToSelection,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Değiştir'),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Mini Görsel Harita Önizlemesi (Kesikli Gri Eski vs Canlı Yeni Rota)
          Card(
            key: const Key('what_if_comparison_card'),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                SizedBox(
                  height: 145,
                  width: double.infinity,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          AppTheme.primaryBlue.withValues(alpha: 0.08),
                          const Color(0xFFFFF8E1),
                        ],
                      ),
                    ),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _MiniScenarioMapPainter(
                              roadBlocked:
                                  widget.controller.whatIfMainRoadBlocked,
                            ),
                          ),
                        ),
                        Positioned(
                          left: 12,
                          bottom: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.94),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _MiniLegend(
                                  color: AppTheme.oldRouteGrey,
                                  label: 'Mevcut Rota',
                                ),
                                SizedBox(width: 12),
                                _MiniLegend(
                                  color: AppTheme.warningAmber,
                                  label: 'Alternatif Rota',
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // 3 Büyük Sade Özet Kutusu (Süre • Mesafe • Maliyet)
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Expanded(
                        child: _ResultMetricBox(
                          label: 'Süre',
                          oldText:
                              '${result.baseline.durationMin.toStringAsFixed(1)} dk',
                          newText:
                              '${result.scenario.durationMin.toStringAsFixed(1)} dk',
                          diffText:
                              '${result.delta.durationDiffMin >= 0 ? '+' : ''}${result.delta.durationDiffMin.toStringAsFixed(1)} dk',
                          isWorse: result.delta.durationDiffMin > 0,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _ResultMetricBox(
                          label: 'Mesafe',
                          oldText:
                              '${result.baseline.distanceKm.toStringAsFixed(1)} km',
                          newText:
                              '${result.scenario.distanceKm.toStringAsFixed(1)} km',
                          diffText:
                              '${result.delta.distanceDiffKm >= 0 ? '+' : ''}${result.delta.distanceDiffKm.toStringAsFixed(1)} km',
                          isWorse: result.delta.distanceDiffKm > 0,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _ResultMetricBox(
                          label: 'Maliyet',
                          oldText:
                              '${result.baseline.estimatedCostTl.toStringAsFixed(0)} ₺',
                          newText:
                              '${result.scenario.estimatedCostTl.toStringAsFixed(0)} ₺',
                          diffText:
                              '${result.delta.costDiffTl >= 0 ? '+' : ''}${result.delta.costDiffTl.toStringAsFixed(0)} ₺',
                          isWorse: result.delta.fuelDiffLiters > 0,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Net 1 cümlelik KDS Önerisi
          Container(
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
                  hasDelay
                      ? Icons.alt_route_rounded
                      : Icons.check_circle_rounded,
                  color: accent,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    result.recommendation,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.textPrimary,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Ana Aksiyon: Senaryoyu gerçek rotaya uygula
          FilledButton.icon(
            key: const Key('apply_scenario_button'),
            onPressed: widget.controller.applyWhatIfToRoute,
            icon: const Icon(Icons.alt_route_rounded),
            label: const Text('Rotaya Uygula'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('show_scenario_on_map_button'),
            onPressed: widget.controller.showWhatIfOnMap,
            icon: const Icon(Icons.map_rounded),
            label: const Text('Sadece Haritada Önizle'),
          ),
          const SizedBox(height: 8),

          // İkincil ince link: TOPSIS hastane etkisi (ekranı kalabalıklaştırmaz)
          TextButton.icon(
            onPressed: () => _showTopsisModal(context),
            icon: const Icon(Icons.local_hospital_outlined, size: 18),
            label: const Text('Acil Hastane Sıralamasına Etkisi (TOPSIS)'),
          ),
        ],
      ),
    );
  }
}

class _ScenarioChoiceCard extends StatelessWidget {
  const _ScenarioChoiceCard({
    required this.cardKey,
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final Key cardKey;
  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? accent.withValues(alpha: 0.08) : Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: cardKey,
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? accent : AppTheme.cardBorder,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: accent, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked,
                color: selected ? accent : AppTheme.oldRouteGrey,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResultMetricBox extends StatelessWidget {
  const _ResultMetricBox({
    required this.label,
    required this.oldText,
    required this.newText,
    required this.diffText,
    required this.isWorse,
  });

  final String label;
  final String oldText;
  final String newText;
  final String diffText;
  final bool isWorse;

  @override
  Widget build(BuildContext context) {
    final color = isWorse ? AppTheme.emergencyRed : AppTheme.savingsGreen;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.scaffoldBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            newText,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: AppTheme.textPrimary,
            ),
          ),
          Text(
            'Eski: $oldText',
            style: const TextStyle(
              fontSize: 10.5,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 5),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              diffText,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.sliderKey,
    required this.label,
    required this.percent,
    required this.value,
    required this.color,
    required this.onChanged,
  });

  final Key sliderKey;
  final String label;
  final int percent;
  final double value;
  final Color color;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const Spacer(),
            Text(
              '%$percent',
              style: TextStyle(
                fontSize: 12.5,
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
            inactiveTrackColor: color.withValues(alpha: 0.2),
          ),
          child: Slider(
            key: sliderKey,
            value: value.clamp(0.05, 0.90),
            min: 0.05,
            max: 0.90,
            divisions: 17,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _MiniLegend extends StatelessWidget {
  const _MiniLegend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppTheme.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _MiniScenarioMapPainter extends CustomPainter {
  const _MiniScenarioMapPainter({required this.roadBlocked});

  final bool roadBlocked;

  @override
  void paint(Canvas canvas, Size size) {
    final oldPath = Path()
      ..moveTo(size.width * 0.08, size.height * 0.72)
      ..quadraticBezierTo(
        size.width * 0.45,
        size.height * 0.68,
        size.width * 0.92,
        size.height * 0.30,
      );
    final oldPaint = Paint()
      ..color = AppTheme.oldRouteGrey
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    for (final metric in oldPath.computeMetrics()) {
      double d = 0;
      while (d < metric.length) {
        final next = (d + 8).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(d, next), oldPaint);
        d += 14;
      }
    }

    final newPath = Path()
      ..moveTo(size.width * 0.08, size.height * 0.72)
      ..quadraticBezierTo(
        size.width * 0.36,
        size.height * 0.14,
        size.width * 0.92,
        size.height * 0.30,
      );
    canvas.drawPath(
      newPath,
      Paint()
        ..color = AppTheme.warningAmber
        ..strokeWidth = 4
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );

    // Başlangıç ve bitiş noktaları
    canvas.drawCircle(
      Offset(size.width * 0.08, size.height * 0.72),
      6,
      Paint()..color = AppTheme.primaryBlue,
    );
    canvas.drawCircle(
      Offset(size.width * 0.92, size.height * 0.30),
      6,
      Paint()..color = AppTheme.savingsGreen,
    );

    if (roadBlocked) {
      final blk = Offset(size.width * 0.50, size.height * 0.55);
      canvas.drawCircle(blk, 9, Paint()..color = AppTheme.emergencyRed);
      canvas.drawLine(
        blk + const Offset(-3.5, -3.5),
        blk + const Offset(3.5, 3.5),
        Paint()
          ..color = Colors.white
          ..strokeWidth = 2,
      );
      canvas.drawLine(
        blk + const Offset(3.5, -3.5),
        blk + const Offset(-3.5, 3.5),
        Paint()
          ..color = Colors.white
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MiniScenarioMapPainter oldDelegate) =>
      oldDelegate.roadBlocked != roadBlocked;
}
