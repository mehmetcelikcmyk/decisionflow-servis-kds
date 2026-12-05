import 'package:flutter/material.dart';

import '../models/kds_models.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';

/// Tek Tuş Acil Durum Vaka Seçimi ve TOPSIS Puanlı Hastane Öneri Ekranı.
///
/// Şoför 4 büyük vaka butonundan (Bayılma, Travma, Alerjik Reaksiyon,
/// Yüksek Ateş) birini seçtiğinde TOPSIS algoritması ilk 3 hastaneyi
/// varış süresi, yoğunluk yüzdesi, çocuk acil puanı ve karar gerekçesiyle
/// listeler. Hastane seçildiğinde harita sekmesine acil rota tetiklenir.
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

        return Scaffold(
          appBar: AppBar(
            backgroundColor: AppTheme.emergencyRed,
            foregroundColor: Colors.white,
            titleTextStyle: const TextStyle(
              color: Colors.white,
              fontSize: 17.5,
              fontWeight: FontWeight.w800,
            ),
            title: const Text('Acil Durum Önerisi'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: FilledButton.icon(
                  key: const Key('call_112_button'),
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        behavior: SnackBarBehavior.floating,
                        backgroundColor: AppTheme.emergencyRedDark,
                        content: Text('112 Acil Yardım aranıyor...'),
                      ),
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppTheme.emergencyRed,
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const Icon(Icons.call_rounded, size: 17),
                  label: const Text(
                    '112',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // İsteğe bağlı öğrenci seçimi (sağlık & alerji kartı otomatik gelir)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DropdownButtonFormField<int?>(
                          key: const Key('emergency_student_dropdown'),
                          initialValue: controller.selectedEmergencyStudentId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Öğrenci Seç (Sağlık Kartı İçin İsteğe Bağlı)',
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
                                      ? '${s.name} • Sağlık Uyarısı'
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
                          const Divider(height: 16),
                          Container(
                            key: const Key('emergency_student_health_summary'),
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF5F5),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AppTheme.emergencyRed
                                    .withValues(alpha: 0.3),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Kan Grubu: ${selectedStudent.bloodType}'
                                  '${selectedStudent.healthTags.isNotEmpty ? " • ${selectedStudent.healthTags.join(", ")}" : ""}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.emergencyRedDark,
                                  ),
                                ),
                                if (selectedStudent.healthNote.isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    selectedStudent.healthNote,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                ],
                                if (selectedStudent
                                    .emergencyContactPhone.isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    'Veli Acil Tel: ${selectedStudent.emergencyContactPhone}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.textSecondary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                const Text(
                  '1. Vaka Türünü Seçin',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),

                // 4 Büyük Vaka Butonu (2x2 Grid)
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.48,
                  children: EmergencyType.values.map((type) {
                    final isSelected = selectedCase == type;
                    return _EmergencyCaseButton(
                      type: type,
                      selected: isSelected,
                      onTap: () => controller.selectEmergencyCase(type),
                    );
                  }).toList(),
                ),

                if (selectedCase != null) ...[
                  const SizedBox(height: 16),
                  _ActiveWeightsBar(weights: selectedCase.defaultWeights),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          '2. Önerilen İlk 3 Hastane (TOPSIS)',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        selectedCase.title,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.emergencyRed,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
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
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _HospitalRecommendationCard(
                          rank: rank,
                          item: item,
                          onSelectRoute: () async {
                            await controller.startEmergencyNavigation(item);
                            if (!context.mounted) return;
                            Navigator.of(context).pop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                behavior: SnackBarBehavior.floating,
                                backgroundColor: AppTheme.emergencyRed,
                                content: Text(
                                  'Acil rota başlatıldı: ${item.name} (${item.etaMin.toStringAsFixed(1)} dk). Veli ve okula bildirim gönderildi.',
                                ),
                              ),
                            );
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
                          Icons.touch_app_rounded,
                          size: 36,
                          color: AppTheme.textSecondary,
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Hastane önerilerini görmek için yukarıdan bir vaka seçin',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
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

class _EmergencyCaseButton extends StatelessWidget {
  const _EmergencyCaseButton({
    required this.type,
    required this.selected,
    required this.onTap,
  });

  final EmergencyType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? type.accentColor : Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: Key('emergency_case_${type.apiValue}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? type.accentColor : AppTheme.cardBorder,
              width: selected ? 2 : 1.2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                type.icon,
                size: 28,
                color: selected ? Colors.white : type.accentColor,
              ),
              const SizedBox(height: 8),
              Text(
                type.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                type.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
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

class _ActiveWeightsBar extends StatelessWidget {
  const _ActiveWeightsBar({required this.weights});

  final EmergencyWeights weights;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.cardBorder),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 6,
        children: [
          const Text(
            'TOPSIS Ağırlıkları:',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
            ),
          ),
          Text(
            'Varış %${(weights.duration * 100).round()}',
            style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
          ),
          Text(
            'Yoğunluk %${(weights.occupancy * 100).round()}',
            style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
          ),
          Text(
            'Çocuk Acil %${(weights.pediatricEr * 100).round()}',
            style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
          ),
          Text(
            'Vaka Uyumu %${(weights.caseMatch * 100).round()}',
            style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
          ),
        ],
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
          color: isTop ? AppTheme.emergencyRed : AppTheme.cardBorder,
          width: isTop ? 2 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Üst satır: Sıra rozeti ve TOPSIS skoru
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isTop
                        ? AppTheme.emergencyRed
                        : AppTheme.primaryBlue.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    isTop ? '#1 EN UYGUN ÖNERİ' : '#$rank ALTERNATİF',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: isTop ? Colors.white : AppTheme.primaryBlue,
                    ),
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.savingsGreen.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'TOPSIS: ${item.topsisScore.toStringAsFixed(3)}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.savingsGreen,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            Text(
              item.name,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 8),

            // TOPSIS skor çubuğu
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: item.topsisScore.clamp(0.0, 1.0),
                minHeight: 7,
                backgroundColor: AppTheme.cardBorder,
                color: isTop ? AppTheme.savingsGreen : AppTheme.primaryBlue,
              ),
            ),
            const SizedBox(height: 12),

            // 3 temel metrik (Varış dk, Acil Yoğunluk %, Çocuk Acil /10)
            Row(
              children: [
                Expanded(
                  child: _HospitalStatTile(
                    icon: Icons.schedule_rounded,
                    label: 'Tahmini Varış',
                    value: '${item.etaMin.toStringAsFixed(1)} dk',
                    subValue: '${item.distanceKm.toStringAsFixed(1)} km',
                    color: AppTheme.primaryBlue,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _HospitalStatTile(
                    icon: Icons.groups_rounded,
                    label: 'Acil Yoğunluk',
                    value: '%${item.occupancyPercent.toInt()}',
                    subValue: item.occupancyPercent <= 50
                        ? 'Düşük'
                        : item.occupancyPercent <= 70
                            ? 'Orta'
                            : 'Yüksek',
                    color: _occupancyColor,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _HospitalStatTile(
                    icon: Icons.child_care_rounded,
                    label: 'Çocuk Acil',
                    value: '${item.pediatricErScore.toStringAsFixed(0)}/10',
                    subValue: 'Donanım',
                    color: AppTheme.savingsGreen,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Karar gerekçesi kutusu
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: AppTheme.scaffoldBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.lightbulb_outline_rounded,
                    size: 18,
                    color: AppTheme.primaryBlue,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item.reason,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.textPrimary,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Harita sekmesine acil rota çizdirme tetikleyicisi
            FilledButton.icon(
              key: Key('select_hospital_${item.hospitalId}'),
              onPressed: onSelectRoute,
              style: FilledButton.styleFrom(
                backgroundColor:
                    isTop ? AppTheme.emergencyRed : AppTheme.primaryBlue,
                minimumSize: const Size.fromHeight(46),
              ),
              icon: const Icon(Icons.navigation_rounded, size: 20),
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
    required this.subValue,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final String subValue;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: color),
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
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          Text(
            subValue,
            style: const TextStyle(
              fontSize: 10.5,
              color: AppTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
