import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../state/kds_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/service_map_view.dart';

enum _ScenarioPreset { roadBlocked, heavyTraffic, custom }

class WhatIfScreen extends StatefulWidget {
  const WhatIfScreen({super.key, required this.controller});

  final KdsController controller;

  @override
  State<WhatIfScreen> createState() => _WhatIfScreenState();
}

class _WhatIfScreenState extends State<WhatIfScreen> {
  _ScenarioPreset _selectedPreset = _ScenarioPreset.roadBlocked;

  void _selectPreset(_ScenarioPreset preset) {
    setState(() => _selectedPreset = preset);
    switch (preset) {
      case _ScenarioPreset.roadBlocked:
        widget.controller.updateWhatIfParameters(
          duration: 0.45,
          distance: 0.25,
          occupancy: 0.30,
          mainRoadBlocked: true,
          scenarioTitle: 'Cadde Kapalı',
        );
      case _ScenarioPreset.heavyTraffic:
        widget.controller.updateWhatIfParameters(
          duration: 0.30,
          distance: 0.20,
          occupancy: 0.50,
          mainRoadBlocked: false,
          scenarioTitle: 'Yoğun Trafik',
        );
      case _ScenarioPreset.custom:
        widget.controller.updateWhatIfParameters(
          scenarioTitle: 'Özel Ağırlık',
        );
    }
    widget.controller.runWhatIfAnalysis();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final res = ctrl.whatIfResponse;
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

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _PresetChipBtn(
                  buttonKey: const Key('preset_road_blocked'),
                  icon: Icons.do_not_disturb_on_rounded,
                  label: 'Cadde Kapalı',
                  selected: _selectedPreset == _ScenarioPreset.roadBlocked,
                  onTap: () => _selectPreset(_ScenarioPreset.roadBlocked),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _PresetChipBtn(
                  buttonKey: const Key('preset_heavy_traffic'),
                  icon: Icons.traffic_rounded,
                  label: 'Yoğun Trafik',
                  selected: _selectedPreset == _ScenarioPreset.heavyTraffic,
                  onTap: () => _selectPreset(_ScenarioPreset.heavyTraffic),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _PresetChipBtn(
                  buttonKey: const Key('preset_custom'),
                  icon: Icons.tune_rounded,
                  label: 'Özel Ağırlık',
                  selected: _selectedPreset == _ScenarioPreset.custom,
                  onTap: () => _selectPreset(_ScenarioPreset.custom),
                ),
              ),
            ],
          ),
          if (ctrl.whatIfMainRoadBlocked) ...[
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
          const SizedBox(height: 12),
          Container(
            height: 185,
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
                      blockedPoints: [scenarioPoint],
                      routeMode: MapRouteMode.alternative,
                      initialCenter: LatLng(
                        scenarioPoint.lat,
                        scenarioPoint.lng,
                      ),
                      initialZoom: 12.6,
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
                          color: Colors.white.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Mevcut ${res.baseline.durationMin.toStringAsFixed(1)} dk',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                            Text(
                              'Senaryo ${res.scenario.durationMin.toStringAsFixed(1)} dk',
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
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
              child: Column(
                children: [
                  _WeightSliderRow(
                    sliderKey: const Key('slider_duration'),
                    icon: Icons.schedule_rounded,
                    label: 'Hızlı Varış',
                    percent: durPct,
                    value: ctrl.weightDuration,
                    color: AppTheme.primaryBlue,
                    onChanged: (v) => ctrl.updateWhatIfParameters(duration: v),
                    onChangeEnd: (_) => ctrl.runWhatIfAnalysis(),
                  ),
                  _WeightSliderRow(
                    sliderKey: const Key('slider_distance'),
                    icon: Icons.local_gas_station_rounded,
                    label: 'Kısa Mesafe',
                    percent: distPct,
                    value: ctrl.weightDistance,
                    color: AppTheme.savingsGreen,
                    onChanged: (v) => ctrl.updateWhatIfParameters(distance: v),
                    onChangeEnd: (_) => ctrl.runWhatIfAnalysis(),
                  ),
                  _WeightSliderRow(
                    sliderKey: const Key('slider_occupancy'),
                    icon: Icons.traffic_rounded,
                    label: 'Trafikten Kaçınma',
                    percent: occPct,
                    value: ctrl.weightOccupancy,
                    color: AppTheme.warningAmber,
                    onChanged: (v) => ctrl.updateWhatIfParameters(occupancy: v),
                    onChangeEnd: (_) => ctrl.runWhatIfAnalysis(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (res != null)
            Container(
              key: const Key('what_if_comparison_card'),
              child: Row(
                children: [
                  Expanded(
                    child: _DeltaMetricCard(
                      label: 'SÜRE FARKI',
                      value:
                          '${res.delta.durationDiffMin >= 0 ? "+" : ""}${res.delta.durationDiffMin.toStringAsFixed(1)} dk',
                      accent: res.delta.durationDiffMin > 3
                          ? AppTheme.warningAmber
                          : AppTheme.savingsGreen,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _DeltaMetricCard(
                      label: 'MESAFE',
                      value:
                          '${res.delta.distanceDiffKm >= 0 ? "+" : ""}${res.delta.distanceDiffKm.toStringAsFixed(1)} km',
                      accent: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _DeltaMetricCard(
                      label: 'YAKIT',
                      value:
                          '${res.delta.fuelDiffLiters >= 0 ? "+" : ""}${res.delta.fuelDiffLiters.toStringAsFixed(2)} L',
                      accent: AppTheme.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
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
        ],
      ),
    );
  }
}

class _PresetChipBtn extends StatelessWidget {
  const _PresetChipBtn({
    required this.buttonKey,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Key buttonKey;
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppTheme.primaryBlue : Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: buttonKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AppTheme.primaryBlue : AppTheme.cardBorder,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : AppTheme.textSecondary,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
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
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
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
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
