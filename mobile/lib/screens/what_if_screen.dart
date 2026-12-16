import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../state/kds_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/service_map_view.dart';

class WhatIfScreen extends StatelessWidget {
  const WhatIfScreen({super.key, required this.controller});

  final KdsController controller;

  static const double _dieselPricePerLiterTl = 44.5;

  void _selectOptimizationGoal(String goal) {
    switch (goal) {
      case 'distance':
        controller.updateWhatIfParameters(
          optimizationGoal: 'distance',
          duration: 0.15,
          distance: 0.75,
          occupancy: 0.10,
          scenarioTitle: 'En Kısa Mesafe',
        );
      case 'fuel':
        controller.updateWhatIfParameters(
          optimizationGoal: 'fuel',
          duration: 0.20,
          distance: 0.50,
          occupancy: 0.30,
          scenarioTitle: 'Yakıt Tasarrufu',
        );
      case 'time':
        controller.updateWhatIfParameters(
          optimizationGoal: 'time',
          duration: 0.70,
          distance: 0.10,
          occupancy: 0.20,
          scenarioTitle: 'En Hızlı Süre',
        );
      case 'custom':
      default:
        controller.updateWhatIfParameters(
          optimizationGoal: 'custom',
          scenarioTitle: 'Özel Ağırlık',
        );
    }
    controller.runWhatIfAnalysis();
  }

  void _selectRoadCondition(String condition) {
    final title = condition == 'road_closed'
        ? 'Cadde Kapalı'
        : (condition == 'heavy_traffic'
            ? 'Yoğun Trafik'
            : KdsController.optimizationGoalLabel(
                controller.whatIfOptimizationGoal,
              ));
    controller.updateWhatIfParameters(
      roadCondition: condition,
      scenarioTitle: title,
    );
    controller.runWhatIfAnalysis();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = controller;
    final res = ctrl.whatIfResponse;
    final goal = ctrl.whatIfOptimizationGoal;
    final cond = ctrl.whatIfRoadCondition;

    final totalW =
        ctrl.weightDuration + ctrl.weightDistance + ctrl.weightOccupancy;
    final durPct =
        totalW > 0 ? ((ctrl.weightDuration / totalW) * 100).round() : 34;
    final distPct =
        totalW > 0 ? ((ctrl.weightDistance / totalW) * 100).round() : 33;
    final occPct = (100 - durPct - distPct).clamp(0, 100);

    final basePoly = ctrl.activeRoute?.polyline ?? const <List<double>>[];
    final altPoly = ctrl.scenarioAlternativePolyline ?? basePoly;
    final scenarioPoint = ctrl.whatIfScenarioPoint;
    final showObstacle = cond != 'normal';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. OPTIMIZASYON KRITERI SECIMI (Mesafe / Yakit / Sure / Ozel)
          Row(
            children: [
              Expanded(
                child: _GoalTile(
                  buttonKey: const Key('goal_distance_button'),
                  icon: Icons.straighten_rounded,
                  label: 'En Kısa Yol',
                  sub: 'Mesafe',
                  selected: goal == 'distance',
                  accent: AppTheme.primaryBlue,
                  onTap: () => _selectOptimizationGoal('distance'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _GoalTile(
                  buttonKey: const Key('goal_fuel_button'),
                  icon: Icons.local_gas_station_rounded,
                  label: 'En Az Yakıt',
                  sub: 'Tasarruf',
                  selected: goal == 'fuel',
                  accent: AppTheme.savingsGreen,
                  onTap: () => _selectOptimizationGoal('fuel'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _GoalTile(
                  buttonKey: const Key('goal_time_button'),
                  icon: Icons.bolt_rounded,
                  label: 'En Hızlı',
                  sub: 'Canlı Trafik',
                  selected: goal == 'time',
                  accent: const Color(0xFF0D47A1),
                  onTap: () => _selectOptimizationGoal('time'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _GoalTile(
                  buttonKey: const Key('preset_custom'),
                  icon: Icons.tune_rounded,
                  label: 'Özel',
                  sub: 'Ağırlık',
                  selected: goal == 'custom',
                  accent: AppTheme.warningAmber,
                  onTap: () => _selectOptimizationGoal('custom'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // 2. YOL VE TRAFIK SENARYOSU ("NE OLUR" KOSULU)
          Row(
            children: [
              Expanded(
                child: _ConditionChip(
                  buttonKey: const Key('preset_normal_flow'),
                  icon: Icons.directions_car_filled_rounded,
                  label: 'Normal Akış',
                  selected: cond == 'normal',
                  color: AppTheme.savingsGreen,
                  onTap: () => _selectRoadCondition('normal'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ConditionChip(
                  buttonKey: const Key('preset_road_blocked'),
                  icon: Icons.do_not_disturb_on_rounded,
                  label: 'Cadde Kapalı',
                  selected: cond == 'road_closed',
                  color: AppTheme.emergencyRed,
                  onTap: () => _selectRoadCondition('road_closed'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ConditionChip(
                  buttonKey: const Key('preset_heavy_traffic'),
                  icon: Icons.traffic_rounded,
                  label: 'Yoğun Trafik',
                  selected: cond == 'heavy_traffic',
                  color: AppTheme.warningAmber,
                  onTap: () => _selectRoadCondition('heavy_traffic'),
                ),
              ),
            ],
          ),
          if (cond == 'road_closed') ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<int?>(
              key: const Key('scenario_blocked_stop_dropdown'),
              initialValue: ctrl.whatIfBlockedStopId,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Kapalı Bölge',
                isDense: true,
                prefixIcon: const Icon(Icons.place_outlined, size: 20),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('Ana Bulvar Geçişi'),
                ),
                for (final id
                    in ctrl.activeRoute?.orderedStopIds ?? const <int>[])
                  if (ctrl.students.any((s) => s.id == id))
                    DropdownMenuItem<int?>(
                      value: id,
                      child: Text(
                        ctrl.students.firstWhere((s) => s.id == id).stopName,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
              ],
              onChanged: (val) {
                ctrl.selectWhatIfBlockedStop(val);
                ctrl.runWhatIfAnalysis();
              },
            ),
          ],

          // 3. CANLI ROTA KARSILASTIRMA HARITASI
          const SizedBox(height: 12),
          Container(
            height: 190,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.cardBorder),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: Stack(
                children: [
                  IgnorePointer(
                    child: ServiceMapView(
                      busLocation: ctrl.busLocation,
                      driverPlate: ctrl.driverProfile.plate,
                      school: ctrl.school,
                      students: ctrl.students,
                      orderedStopIds:
                          ctrl.activeRoute?.orderedStopIds ?? const [],
                      skippedStudentIds: ctrl.skippedStudentIdSet,
                      boardedStudentIds: ctrl.boardedStudentIdSet,
                      hospitals: const [],
                      showHospitals: false,
                      activePolyline: altPoly,
                      previousPolyline: basePoly,
                      blockedPoints: showObstacle ? [scenarioPoint] : const [],
                      routeMode: MapRouteMode.alternative,
                      mapPadding: const EdgeInsets.only(bottom: 34),
                      initialCenter: LatLng(
                        (ctrl.busLocation.lat + ctrl.school.lat) / 2.0,
                        (ctrl.busLocation.lng + ctrl.school.lng) / 2.0,
                      ),
                      initialZoom: 12.5,
                    ),
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A).withValues(alpha: 0.84),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Aktif Hedef • ${ctrl.activeOptimizationGoalLabel}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  if (res != null)
                    Positioned(
                      left: 8,
                      right: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.95),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Mevcut ${res.baseline.distanceKm.toStringAsFixed(1)} km • ${res.baseline.durationMin.toStringAsFixed(0)} dk',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                            Text(
                              'Yeni ${res.scenario.distanceKm.toStringAsFixed(1)} km • ${res.scenario.durationMin.toStringAsFixed(0)} dk',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.primaryBlue,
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

          // 4. AGIRLIK SURGULERI
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
              child: Column(
                children: [
                  _WeightSliderRow(
                    sliderKey: const Key('slider_duration'),
                    icon: Icons.schedule_rounded,
                    label: 'Süre ve Hızlı Varış',
                    percent: durPct,
                    value: ctrl.weightDuration,
                    color: AppTheme.primaryBlue,
                    onChanged: (v) => ctrl.updateWhatIfParameters(
                      duration: v,
                      optimizationGoal: 'custom',
                    ),
                    onChangeEnd: (_) => ctrl.runWhatIfAnalysis(),
                  ),
                  _WeightSliderRow(
                    sliderKey: const Key('slider_distance'),
                    icon: Icons.local_gas_station_rounded,
                    label: 'Kısa Mesafe ve Yakıt',
                    percent: distPct,
                    value: ctrl.weightDistance,
                    color: AppTheme.savingsGreen,
                    onChanged: (v) => ctrl.updateWhatIfParameters(
                      distance: v,
                      optimizationGoal: 'custom',
                    ),
                    onChangeEnd: (_) => ctrl.runWhatIfAnalysis(),
                  ),
                  _WeightSliderRow(
                    sliderKey: const Key('slider_occupancy'),
                    icon: Icons.traffic_rounded,
                    label: 'Trafik Yoğunluğundan Kaçınma',
                    percent: occPct,
                    value: ctrl.weightOccupancy,
                    color: AppTheme.warningAmber,
                    onChanged: (v) => ctrl.updateWhatIfParameters(
                      occupancy: v,
                      optimizationGoal: 'custom',
                    ),
                    onChangeEnd: (_) => ctrl.runWhatIfAnalysis(),
                  ),
                ],
              ),
            ),
          ),

          // 5. SURE MESAFE VE YAKIT KARSIYLASTIRMA KARTLARI
          const SizedBox(height: 12),
          if (res != null) ...[
            Container(
              key: const Key('what_if_comparison_card'),
              child: Row(
                children: [
                  Expanded(
                    child: _DeltaMetricCard(
                      label: 'SÜRE',
                      mainValue:
                          '${res.scenario.durationMin.toStringAsFixed(1)} dk',
                      deltaValue:
                          '${res.delta.durationDiffMin >= 0 ? "+" : ""}${res.delta.durationDiffMin.toStringAsFixed(1)} dk',
                      accent: res.delta.durationDiffMin <= 0
                          ? AppTheme.savingsGreen
                          : (res.delta.durationDiffMin > 3
                              ? AppTheme.warningAmber
                              : AppTheme.primaryBlue),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _DeltaMetricCard(
                      label: 'MESAFE',
                      mainValue:
                          '${res.scenario.distanceKm.toStringAsFixed(1)} km',
                      deltaValue:
                          '${res.delta.distanceDiffKm >= 0 ? "+" : ""}${res.delta.distanceDiffKm.toStringAsFixed(1)} km',
                      accent: res.delta.distanceDiffKm <= 0
                          ? AppTheme.savingsGreen
                          : AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _DeltaMetricCard(
                      label: 'YAKIT',
                      mainValue:
                          '${res.scenario.estimatedFuelLiters.toStringAsFixed(2)} L',
                      deltaValue:
                          '~${(res.scenario.estimatedFuelLiters * _dieselPricePerLiterTl).round()} TL',
                      accent: res.delta.fuelDiffLiters <= 0
                          ? AppTheme.savingsGreen
                          : AppTheme.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: AppTheme.primaryBlue.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppTheme.primaryBlue.withValues(alpha: 0.2),
                ),
              ),
              child: Text(
                res.recommendation,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),
          ],

          // 6. HARITADA ONIZLE / ROTAYA UYGULA / GOOGLE BASLA
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('show_scenario_on_map_button'),
                  onPressed: () async {
                    await ctrl.runWhatIfAnalysis();
                    ctrl.showWhatIfOnMap();
                  },
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  icon: const Icon(Icons.visibility_outlined, size: 18),
                  label: const Text('Haritada Önizle'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  key: const Key('start_what_if_analysis_button'),
                  onPressed: ctrl.isUpdatingRoute
                      ? null
                      : () => ctrl.applyWhatIfToRoute(),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Rotaya Uygula'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            key: const Key('what_if_start_in_app_nav_button'),
            onPressed: ctrl.isUpdatingRoute
                ? null
                : () async {
                    await ctrl.applyWhatIfToRoute();
                    await ctrl.startTrip();
                  },
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
              backgroundColor: const Color(0xFF1A73E8).withValues(alpha: 0.12),
              foregroundColor: const Color(0xFF174EA6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13),
              ),
            ),
            icon: const Icon(Icons.navigation_rounded, size: 18),
            label: const Text('Uygula ve Uygulama İçi Sürüşü Başlat'),
          ),
        ],
      ),
    );
  }
}

class _GoalTile extends StatelessWidget {
  const _GoalTile({
    required this.buttonKey,
    required this.icon,
    required this.label,
    required this.sub,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final Key buttonKey;
  final IconData icon;
  final String label;
  final String sub;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? accent : Colors.white,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        key: buttonKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: selected ? accent : AppTheme.cardBorder,
            ),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? Colors.white : accent,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : AppTheme.textPrimary,
                ),
              ),
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white70 : AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConditionChip extends StatelessWidget {
  const _ConditionChip({
    required this.buttonKey,
    required this.icon,
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final Key buttonKey;
  final IconData icon;
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? color.withValues(alpha: 0.13) : Colors.white,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        key: buttonKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: selected ? color : AppTheme.cardBorder,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected ? color : AppTheme.textSecondary,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: selected ? color : AppTheme.textPrimary,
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

class _WeightSliderRow extends StatelessWidget {
  const _WeightSliderRow({
    required this.sliderKey,
    required this.icon,
    required this.label,
    required this.percent,
    required this.value,
    required this.color,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final Key sliderKey;
  final IconData icon;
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
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),
            Text(
              '%$percent',
              style: TextStyle(
                fontSize: 12,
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
            inactiveTrackColor: color.withValues(alpha: 0.16),
            trackHeight: 4.5,
          ),
          child: Slider(
            key: sliderKey,
            min: 0.05,
            max: 1.0,
            value: value.clamp(0.05, 1.0),
            onChanged: onChanged,
            onChangeEnd: onChangeEnd,
          ),
        ),
      ],
    );
  }
}

class _DeltaMetricCard extends StatelessWidget {
  const _DeltaMetricCard({
    required this.label,
    required this.mainValue,
    required this.deltaValue,
    required this.accent,
  });

  final String label;
  final String mainValue;
  final String deltaValue;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        child: Column(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              mainValue,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              deltaValue,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
