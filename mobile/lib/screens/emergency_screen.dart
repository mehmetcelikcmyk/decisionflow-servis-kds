import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../models/kds_models.dart';
import '../services/phone_dialer_service.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/service_map_view.dart';

class EmergencyScreen extends StatelessWidget {
  const EmergencyScreen({super.key, required this.controller});

  final KdsController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final selectedCase = controller.selectedEmergencyType;
        final selectedStudent = controller.selectedEmergencyStudent;
        final rankings =
            controller.emergencyResponse?.rankings.take(3).toList() ?? const [];
        final topRanking = rankings.isNotEmpty ? rankings.first : null;

        return Scaffold(
          appBar: AppBar(
            backgroundColor: AppTheme.emergencyRed,
            foregroundColor: Colors.white,
            titleTextStyle: const TextStyle(
              color: Colors.white,
              fontSize: 17.5,
              fontWeight: FontWeight.w800,
            ),
            title: const Text('Acil Hastane Seçimi'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: FilledButton.icon(
                  key: const Key('call_112_button'),
                  onPressed: () => PhoneDialerService.openDialer(
                    context,
                    '112',
                    label: '112 Acil',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppTheme.emergencyRed,
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const Icon(Icons.call_rounded, size: 17),
                  label: const Text(
                    '112 Ara',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DropdownButtonFormField<int?>(
                          key: const Key('emergency_student_dropdown'),
                          initialValue: controller.selectedEmergencyStudentId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Öğrenci',
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                          items: [
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text('Genel Acil Durum'),
                            ),
                            ...controller.students.map(
                              (s) => DropdownMenuItem<int?>(
                                value: s.id,
                                child: Text(
                                  s.hasHealthAlert
                                      ? '${s.name} • ${s.bloodType}'
                                      : s.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                          onChanged: (id) =>
                              controller.selectEmergencyStudent(id),
                        ),
                        if (selectedStudent != null) ...[
                          const Divider(height: 14),
                          Container(
                            key: const Key('emergency_student_health_summary'),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF5F5),
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: AppTheme.emergencyRed
                                    .withValues(alpha: 0.3),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${selectedStudent.bloodType}'
                                        '${selectedStudent.healthTags.isNotEmpty ? " • ${selectedStudent.healthTags.join(", ")}" : ""}',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                          color: AppTheme.emergencyRedDark,
                                        ),
                                      ),
                                      if (selectedStudent.healthNote.isNotEmpty)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(top: 2),
                                          child: Text(
                                            selectedStudent.healthNote,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppTheme.textPrimary,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                OutlinedButton.icon(
                                  key: const Key(
                                    'emergency_call_parent_button',
                                  ),
                                  onPressed: () => PhoneDialerService.openDialer(
                                    context,
                                    selectedStudent
                                            .emergencyContactPhone.isNotEmpty
                                        ? selectedStudent.emergencyContactPhone
                                        : selectedStudent.parentPhone,
                                    label: '${selectedStudent.name} Velisi',
                                  ),
                                  icon: const Icon(
                                    Icons.phone_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('Veli Ara'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: EmergencyType.values.map((type) {
                    final isSelected = selectedCase == type;
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: type == EmergencyType.values.last ? 0 : 6,
                        ),
                        child: _CompactCaseChip(
                          type: type,
                          selected: isSelected,
                          onTap: () => controller.selectEmergencyCase(type),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                if (topRanking != null &&
                    !controller.isCalculatingEmergency) ...[
                  const SizedBox(height: 12),
                  Container(
                    height: 170,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppTheme.emergencyRed.withValues(alpha: 0.35),
                        width: 1.4,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: Stack(
                        children: [
                          IgnorePointer(
                            child: ServiceMapView(
                              busLocation: controller.busLocation,
                              driverPlate: controller.driverProfile.plate,
                              school: controller.school,
                              students: const [],
                              orderedStopIds: const [],
                              skippedStudentIds: const {},
                              boardedStudentIds: const {},
                              hospitals: controller.hospitals,
                              activePolyline: topRanking.polyline,
                              previousPolyline:
                                  controller.activeRoute?.polyline ?? const [],
                              routeMode: MapRouteMode.emergency,
                              recommendedHospitalId: topRanking.hospitalId,
                              mapPadding: const EdgeInsets.only(bottom: 30),
                              initialCenter: LatLng(
                                controller.busLocation.lat,
                                controller.busLocation.lng,
                              ),
                              initialZoom: 12.6,
                            ),
                          ),
                          Positioned(
                            left: 8,
                            bottom: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.94),
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Text(
                                '${topRanking.etaMin.toStringAsFixed(1)} dk • ${topRanking.distanceKm.toStringAsFixed(1)} km',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.emergencyRedDark,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (selectedCase != null) ...[
                  const SizedBox(height: 12),
                  if (controller.isCalculatingEmergency)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else
                    ...rankings.asMap().entries.map((entry) {
                      final rank = entry.key + 1;
                      final item = entry.value;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _HospitalRecommendationCard(
                          rank: rank,
                          item: item,
                          onSelectRoute: () async {
                            await controller.startEmergencyNavigation(item);
                            if (!context.mounted) return;
                            Navigator.of(context).pop();
                          },
                        ),
                      );
                    }),
                ] else ...[
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.cardBorder),
                    ),
                    child: const Column(
                      children: [
                        Icon(
                          Icons.local_hospital_outlined,
                          size: 32,
                          color: AppTheme.textSecondary,
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Vaka türü seçin',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CompactCaseChip extends StatelessWidget {
  const _CompactCaseChip({
    required this.type,
    required this.selected,
    required this.onTap,
  });

  final EmergencyType type;
  final bool selected;
  final VoidCallback onTap;

  String get _shortLabel {
    switch (type) {
      case EmergencyType.bayilma:
        return 'Bayılma';
      case EmergencyType.travma:
        return 'Travma';
      case EmergencyType.alerji:
        return 'Alerji';
      case EmergencyType.yuksekAtes:
        return 'Ateş';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? type.accentColor : Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: Key('emergency_case_${type.apiValue}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? type.accentColor : AppTheme.cardBorder,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(
                type.icon,
                size: 20,
                color: selected ? Colors.white : type.accentColor,
              ),
              const SizedBox(height: 4),
              Text(
                _shortLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : AppTheme.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HospitalRecommendationCard extends StatelessWidget {
  const _HospitalRecommendationCard({
    required this.rank,
    required this.item,
    required this.onSelectRoute,
  });

  final int rank;
  final HospitalRankingItem item;
  final VoidCallback onSelectRoute;

  Color get _occupancyColor {
    if (item.occupancyPercent <= 50) return AppTheme.savingsGreen;
    if (item.occupancyPercent <= 70) return AppTheme.warningAmber;
    return AppTheme.emergencyRed;
  }

  @override
  Widget build(BuildContext context) {
    final isTop = rank == 1;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isTop ? AppTheme.savingsGreen : AppTheme.cardBorder,
          width: isTop ? 2 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isTop
                        ? const Color(0xFFDCFCE7)
                        : AppTheme.primaryBlue.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    isTop ? '#1 EN UYGUN ÖNERİ' : '#$rank ALTERNATİF',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: isTop
                          ? const Color(0xFF166534)
                          : AppTheme.primaryBlue,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  'TOPSIS ${item.topsisScore.toStringAsFixed(3)}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.savingsGreen,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              item.name,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _HospitalStatTile(
                    icon: Icons.schedule_rounded,
                    label: 'Varış',
                    value: '${item.etaMin.toStringAsFixed(1)} dk',
                    color: AppTheme.primaryBlue,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _HospitalStatTile(
                    icon: Icons.groups_rounded,
                    label: 'Yoğunluk',
                    value: '%${item.occupancyPercent.toInt()}',
                    color: _occupancyColor,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _HospitalStatTile(
                    icon: Icons.child_care_rounded,
                    label: 'Çocuk Acil',
                    value: '${item.pediatricErScore.toStringAsFixed(0)}/10',
                    color: AppTheme.savingsGreen,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: Key('select_hospital_${item.hospitalId}'),
              onPressed: onSelectRoute,
              style: FilledButton.styleFrom(
                backgroundColor:
                    isTop ? AppTheme.emergencyRed : AppTheme.primaryBlue,
                minimumSize: const Size.fromHeight(44),
              ),
              icon: const Icon(Icons.navigation_rounded, size: 19),
              label: Text(
                isTop
                    ? 'Haritada Acil Rotayı Başlat'
                    : 'Bu Hastaneye Yönlendir',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HospitalStatTile extends StatelessWidget {
  const _HospitalStatTile({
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
