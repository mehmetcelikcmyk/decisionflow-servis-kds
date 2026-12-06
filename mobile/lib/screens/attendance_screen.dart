import 'package:flutter/material.dart';

import '../models/kds_models.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/date_strip.dart';

/// 2. Sekme: Öğrenci Yoklama ve Dinamik Durak Atlama Ekranı.
///
/// Şoför gelmeyecek öğrencileri tek dokunuşla anahtardan kapatır,
/// "Rotayı Güncelle" butonuna bastığında yeni optimize rota ile
/// kazanılan dakika ve yakıt tasarrufu üstteki tasarruf bandında gösterilir.
class AttendanceScreen extends StatelessWidget {
  const AttendanceScreen({super.key, required this.controller});

  final KdsController controller;

  @override
  Widget build(BuildContext context) {
    final route = controller.activeRoute;
    final filtered = controller.filteredStudents;

    return Column(
      children: [
        // Tek satırlık tarihe dayalı yoklama takvim şeridi
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: AttendanceDateStrip(controller: controller),
        ),

        // Tasarruf Bildirim Bandı
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: _SavingsBanner(
            route: route,
            dateLabel:
                '${KdsController.formatWeekdayLabel(controller.selectedDate)} (${KdsController.formatShortTurkishDate(controller.selectedDate)})',
            attendingCount: controller.attendingCount,
            totalCount: controller.students.length,
            hasPendingChanges: controller.hasPendingAttendanceChanges,
          ),
        ),

        // Arama ve özet çipleri
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: controller.setAttendanceSearch,
                  decoration: InputDecoration(
                    hintText: 'Öğrenci veya durak ara...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    filled: true,
                    fillColor: Colors.white,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppTheme.cardBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppTheme.cardBorder),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _CountPill(
                label: 'Geliyor',
                count: controller.attendingCount,
                color: AppTheme.savingsGreen,
              ),
              const SizedBox(width: 6),
              _CountPill(
                label: 'Yok',
                count: controller.absentCount,
                color: AppTheme.warningAmber,
              ),
            ],
          ),
        ),

        // Öğrenci listesi
        Expanded(
          child: filtered.isEmpty
              ? const Center(
                  child: Text(
                    'Arama kriterine uyan öğrenci bulunamadı.',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final student = filtered[index];
                    final stopOrder =
                        route?.orderedStopIds.indexOf(student.id) ?? -1;
                    final dayStatus = controller.getStudentDayStatus(
                      student.id,
                      controller.selectedDate,
                    );
                    return _StudentAttendanceCard(
                      student: student,
                      dayStatus: dayStatus,
                      showBoardingButton: controller.isSelectedDateToday,
                      stopOrder: stopOrder >= 0 ? stopOrder + 1 : null,
                      onChanged: (value) => controller.toggleStudentAttendance(
                        student.id,
                        value,
                        date: controller.selectedDate,
                      ),
                      onToggleBoarded: () =>
                          controller.toggleStudentBoarded(student.id),
                    );
                  },
                ),
        ),

        // Alt sabit "Rotayı Güncelle" aksiyon alanı
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppTheme.cardBorder)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (controller.hasPendingAttendanceChanges)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 16,
                        color: AppTheme.warningAmber,
                      ),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Yoklamada değişiklik yapıldı. Yeni tasarrufu hesaplamak için rotayı güncelleyin.',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.warningAmber,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              FilledButton.icon(
                key: const Key('update_route_button'),
                onPressed: controller.isUpdatingRoute
                    ? null
                    : () async {
                        final res = await controller
                            .applyAttendanceAndOptimizeRoute();
                        if (!context.mounted) return;
                        if (res != null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              behavior: SnackBarBehavior.floating,
                              backgroundColor: AppTheme.savingsGreen,
                              content: Text(res.summaryText),
                            ),
                          );
                        } else if (controller.errorMessage != null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              behavior: SnackBarBehavior.floating,
                              backgroundColor: AppTheme.emergencyRed,
                              content: Text(controller.errorMessage!),
                            ),
                          );
                        }
                      },
                icon: controller.isUpdatingRoute
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.alt_route_rounded),
                label: Text(
                  controller.isUpdatingRoute
                      ? 'Rota Hesaplanıyor...'
                      : 'Rotayı Güncelle (${controller.attendingCount} Öğrenci)',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SavingsBanner extends StatelessWidget {
  const _SavingsBanner({
    required this.route,
    required this.dateLabel,
    required this.attendingCount,
    required this.totalCount,
    required this.hasPendingChanges,
  });

  final OptimizeRouteResult? route;
  final String dateLabel;
  final int attendingCount;
  final int totalCount;
  final bool hasPendingChanges;

  @override
  Widget build(BuildContext context) {
    final skippedCount = route?.skippedStudentIds.length ?? 0;
    final hasSavings = skippedCount > 0 && (route?.savedDurationMin ?? 0) > 0;
    final accent = hasSavings ? AppTheme.savingsGreen : AppTheme.primaryBlue;

    return Container(
      key: const Key('savings_banner'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                hasSavings
                    ? Icons.eco_rounded
                    : Icons.directions_bus_filled_rounded,
                color: accent,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  hasSavings
                      ? '$dateLabel • Durak Atlama Tasarrufu'
                      : '$dateLabel • Güzergah Özeti',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
              ),
              if (hasPendingChanges)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.warningAmber,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'Güncelleme Bekliyor',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            route?.summaryText ??
                '$attendingCount/$totalCount öğrenci aktif güzergahta.',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary,
            ),
          ),
          if (route != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _MetricBadge(
                  icon: Icons.timer_outlined,
                  text: '+${route!.savedDurationMin.toStringAsFixed(1)} dk kazanç',
                  color: AppTheme.savingsGreen,
                ),
                _MetricBadge(
                  icon: Icons.local_gas_station_rounded,
                  text: '${route!.savedFuelLiters.toStringAsFixed(2)} L yakıt',
                  color: AppTheme.savingsGreen,
                ),
                _MetricBadge(
                  icon: Icons.route_rounded,
                  text:
                      '${route!.totalDistanceKm.toStringAsFixed(1)} km • ${route!.totalDurationMin.toStringAsFixed(1)} dk',
                  color: AppTheme.primaryBlue,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _StudentAttendanceCard extends StatelessWidget {
  const _StudentAttendanceCard({
    required this.student,
    required this.dayStatus,
    required this.showBoardingButton,
    required this.stopOrder,
    required this.onChanged,
    required this.onToggleBoarded,
  });

  final StudentModel student;
  final StudentDayStatus dayStatus;
  final bool showBoardingButton;
  final int? stopOrder;
  final ValueChanged<bool> onChanged;
  final VoidCallback onToggleBoarded;

  void _showHealthDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(
              Icons.medical_information_rounded,
              color: AppTheme.emergencyRed,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                student.name,
                style: const TextStyle(fontSize: 17),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Kan Grubu: ${student.bloodType}'),
            const SizedBox(height: 6),
            Text(
              'Durum / Alerji: ${student.healthTags.isEmpty ? "Yok" : student.healthTags.join(", ")}',
            ),
            if (student.healthNote.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Acil İlaç / Not: ${student.healthNote}'),
            ],
            if (student.emergencyContactPhone.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('2. Acil Telefon: ${student.emergencyContactPhone}'),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tamam'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final attending = dayStatus.attending;
    final boarded = dayStatus.boarded && showBoardingButton;

    return Card(
      color: attending ? Colors.white : const Color(0xFFF8FAFC),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: student.hasHealthAlert ? () => _showHealthDialog(context) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: attending
                      ? (boarded
                          ? AppTheme.savingsGreen.withValues(alpha: 0.14)
                          : AppTheme.primaryBlue.withValues(alpha: 0.12))
                      : AppTheme.oldRouteGrey.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: boarded && attending
                    ? const Icon(
                        Icons.check_rounded,
                        color: AppTheme.savingsGreen,
                        size: 20,
                      )
                    : Text(
                        attending && stopOrder != null ? '#$stopOrder' : 'ATLA',
                        style: TextStyle(
                          fontSize: attending ? 13 : 10,
                          fontWeight: FontWeight.w800,
                          color: attending
                              ? AppTheme.primaryBlue
                              : AppTheme.textSecondary,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            student.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: attending
                                  ? AppTheme.textPrimary
                                  : AppTheme.textSecondary,
                              decoration: attending
                                  ? null
                                  : TextDecoration.lineThrough,
                            ),
                          ),
                        ),
                        if (student.hasHealthAlert) ...[
                          const SizedBox(width: 6),
                          const Tooltip(
                            message: 'Sağlık / Alerji bilgisi için dokunun',
                            child: Icon(
                              Icons.medical_information_rounded,
                              size: 16,
                              color: AppTheme.emergencyRed,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 14,
                          color: AppTheme.textSecondary,
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            student.stopName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (!attending) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Gelmeyecek • ${dayStatus.absenceScope}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.warningAmber,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (attending && showBoardingButton) ...[
                const SizedBox(width: 6),
                InkWell(
                  key: Key('student_boarded_${student.id}'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: onToggleBoarded,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: boarded
                          ? AppTheme.savingsGreen
                          : AppTheme.scaffoldBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: boarded
                            ? AppTheme.savingsGreen
                            : AppTheme.cardBorder,
                      ),
                    ),
                    child: Text(
                      boarded ? 'Bindi ✓' : 'Bindi',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: boarded
                            ? Colors.white
                            : AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 4),
              Switch(
                key: Key('student_switch_${student.id}'),
                value: attending,
                activeThumbColor: AppTheme.savingsGreen,
                onChanged: onChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CountPill extends StatelessWidget {
  const _CountPill({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '$label: $count',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}

class _MetricBadge extends StatelessWidget {
  const _MetricBadge({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
