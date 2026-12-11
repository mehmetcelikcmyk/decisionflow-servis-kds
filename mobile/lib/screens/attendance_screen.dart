import 'package:flutter/material.dart';

import '../models/kds_models.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/date_strip.dart';
import '../widgets/student_management_sheet.dart';

/// 2. Sekme: Öğrenci Yoklama, Öğrenci Ekle/Çıkar ve Dinamik Rota Güncelleme Ekranı.
///
/// Şoför gelmeyecek öğrencileri anahtardan kapatabilir, yeni öğrenci ekleyebilir
/// veya öğrenciyi listeden çıkarabilir. Tüm öğrenciler gelmeyecekse sefer iptal edilir.
class AttendanceScreen extends StatelessWidget {
  const AttendanceScreen({super.key, required this.controller});

  final KdsController controller;

  Future<void> _confirmRemoveStudent(
    BuildContext context,
    StudentModel student,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Öğrenciyi Çıkar'),
        content: Text(
          '${student.name} (${student.stopName}) servis listesinden çıkarılıp rota yeniden hesaplansın mı?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            key: const Key('confirm_remove_student_button'),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.emergencyRed,
              minimumSize: const Size(0, 40),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Çıkar'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.removeStudent(student.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final route = controller.activeRoute;
    final filtered = controller.filteredStudents;
    final willCancelTrip = controller.attendingCount == 0;

    return Column(
      children: [
        // Tek satırlık tarihe dayalı yoklama takvim şeridi
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: AttendanceDateStrip(controller: controller),
        ),

        // Güzergah Özeti / Sefer İptal Bandı
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: _RouteSummaryBanner(
            route: route,
            schoolName: controller.school.name,
            dateLabel:
                '${KdsController.formatWeekdayLabel(controller.selectedDate)} (${KdsController.formatShortTurkishDate(controller.selectedDate)})',
            attendingCount: controller.attendingCount,
            totalCount: controller.students.length,
            busCapacity: controller.busCapacity,
            isTripCancelled: controller.isTripCancelled,
            hasPendingChanges: controller.hasPendingAttendanceChanges,
          ),
        ),

        // Arama, + Öğrenci Ekle ve özet çipleri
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
              FilledButton.tonalIcon(
                key: const Key('add_student_button'),
                onPressed: () => showAddStudentSheet(context, controller),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
                label: const Text(
                  'Ekle',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 6),
              _CountPill(
                label: 'Geliyor',
                count: controller.attendingCount,
                color: AppTheme.savingsGreen,
              ),
            ],
          ),
        ),

        // Öğrenci listesi
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Listede gösterilecek öğrenci yok.',
                        style: TextStyle(color: AppTheme.textSecondary),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () =>
                            showAddStudentSheet(context, controller),
                        icon: const Icon(Icons.person_add_alt_1_rounded),
                        label: const Text('Yeni Öğrenci Ekle'),
                      ),
                    ],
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
                      onRemove: () => _confirmRemoveStudent(context, student),
                    );
                  },
                ),
        ),

        // Alt sabit "Rotayı Güncelle" / "Seferi İptal Et" aksiyon alanı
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
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Icon(
                        willCancelTrip
                            ? Icons.cancel_outlined
                            : Icons.info_outline_rounded,
                        size: 16,
                        color: willCancelTrip
                            ? AppTheme.emergencyRed
                            : AppTheme.warningAmber,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          willCancelTrip
                              ? 'Tüm öğrenciler gelmeyecek işaretlendi. Onaylandığında sefer iptal edilir.'
                              : 'Yoklamada değişiklik yapıldı. Daha kısa yeni güzergah için rotayı güncelleyin.',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: willCancelTrip
                                ? AppTheme.emergencyRed
                                : AppTheme.warningAmber,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              FilledButton.icon(
                key: const Key('update_route_button'),
                style: willCancelTrip
                    ? FilledButton.styleFrom(
                        backgroundColor: AppTheme.emergencyRed,
                      )
                    : null,
                onPressed: controller.isUpdatingRoute
                    ? null
                    : () async {
                        final res = await controller
                            .applyAttendanceAndOptimizeRoute();
                        if (!context.mounted) return;
                        if (res != null && !controller.isTripCancelled) {
                          controller.setTabIndex(0);
                        }
                        if (controller.isTripCancelled) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              behavior: SnackBarBehavior.floating,
                              backgroundColor: AppTheme.emergencyRed,
                              content: Text(
                                'Sefer iptal edildi: Gelecek öğrenci kalmadığı için veli ve okula bildirildi.',
                              ),
                            ),
                          );
                        } else if (res != null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              behavior: SnackBarBehavior.floating,
                              backgroundColor: AppTheme.savingsGreen,
                              content: Text(res.summaryText),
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
                    : Icon(
                        willCancelTrip
                            ? Icons.cancel_rounded
                            : Icons.alt_route_rounded,
                      ),
                label: Text(
                  controller.isUpdatingRoute
                      ? 'Rota Hesaplanıyor...'
                      : (willCancelTrip
                          ? 'Seferi İptal Et (0 Öğrenci)'
                          : 'Rotayı Güncelle (${controller.attendingCount} Öğrenci)'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RouteSummaryBanner extends StatelessWidget {
  const _RouteSummaryBanner({
    required this.route,
    required this.schoolName,
    required this.dateLabel,
    required this.attendingCount,
    required this.totalCount,
    required this.busCapacity,
    required this.isTripCancelled,
    required this.hasPendingChanges,
  });

  final OptimizeRouteResult? route;
  final String schoolName;
  final String dateLabel;
  final int attendingCount;
  final int totalCount;
  final int busCapacity;
  final bool isTripCancelled;
  final bool hasPendingChanges;

  @override
  Widget build(BuildContext context) {
    final skippedCount = route?.skippedStudentIds.length ?? 0;
    final accent = isTripCancelled ? AppTheme.emergencyRed : AppTheme.primaryBlue;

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
                isTripCancelled
                    ? Icons.cancel_rounded
                    : Icons.directions_bus_filled_rounded,
                color: accent,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isTripCancelled
                      ? '$dateLabel • SEFER İPTAL EDİLDİ'
                      : '$dateLabel • $schoolName',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
            isTripCancelled
                ? 'Gelecek öğrenci olmadığı için bu tarihteki servis seferi iptal edildi.'
                : (route?.summaryText ??
                    '$attendingCount/$totalCount öğrenci aktif güzergahta.'),
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary,
            ),
          ),
          if (!isTripCancelled) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (route != null)
                  _MetricBadge(
                    icon: Icons.route_rounded,
                    text:
                        '${route!.totalDistanceKm.toStringAsFixed(1)} km • ${route!.totalDurationMin.toStringAsFixed(1)} dk',
                    color: AppTheme.primaryBlue,
                  ),
                _MetricBadge(
                  icon: Icons.event_seat_rounded,
                  text: 'Kapasite: $totalCount/$busCapacity kişi',
                  color: AppTheme.savingsGreen,
                ),
                if (skippedCount > 0)
                  _MetricBadge(
                    icon: Icons.remove_circle_outline_rounded,
                    text: '$skippedCount durak çıkarıldı',
                    color: AppTheme.warningAmber,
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
    required this.onRemove,
  });

  final StudentModel student;
  final StudentDayStatus dayStatus;
  final bool showBoardingButton;
  final int? stopOrder;
  final ValueChanged<bool> onChanged;
  final VoidCallback onToggleBoarded;
  final VoidCallback onRemove;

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
              IconButton(
                key: Key('remove_student_${student.id}'),
                tooltip: 'Öğrenciyi Listeden Çıkar',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 19,
                  color: AppTheme.textSecondary,
                ),
                onPressed: onRemove,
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
