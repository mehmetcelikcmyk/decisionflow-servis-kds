import 'package:flutter/material.dart';

import '../models/kds_models.dart';
import '../services/phone_dialer_service.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/date_strip.dart';
import '../widgets/map_stop_picker_sheet.dart';
import '../widgets/student_management_sheet.dart';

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
        content: Text('${student.name} servisten çıkarılsın mı?'),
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
    final skippedCount = route?.skippedStudentIds.length ?? 0;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: AttendanceDateStrip(controller: controller),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
          child: Container(
            key: const Key('savings_banner'),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            decoration: BoxDecoration(
              color: willCancelTrip
                  ? const Color(0xFFFFF5F5)
                  : (skippedCount > 0
                      ? const Color(0xFFECFDF5)
                      : Colors.white),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: willCancelTrip
                    ? AppTheme.emergencyRed.withValues(alpha: 0.35)
                    : (skippedCount > 0
                        ? const Color(0xFFA7F3D0)
                        : AppTheme.cardBorder),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  willCancelTrip
                      ? Icons.cancel_outlined
                      : (skippedCount > 0
                          ? Icons.bolt_rounded
                          : Icons.directions_bus_outlined),
                  size: 20,
                  color: willCancelTrip
                      ? AppTheme.emergencyRed
                      : (skippedCount > 0
                          ? AppTheme.savingsGreen
                          : AppTheme.primaryBlue),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    willCancelTrip
                        ? 'Aktif öğrenci kalmadı • Sefer iptal edilecek'
                        : (skippedCount > 0 && route != null
                            ? '$skippedCount durak atlandı • ${route.savedDurationMin.toStringAsFixed(1)} dk • ${route.savedFuelLiters.toStringAsFixed(2)} L tasarruf'
                            : '${controller.attendingCount} binici • Kapasite ${controller.students.length}/${controller.busCapacity}'),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: willCancelTrip
                          ? AppTheme.emergencyRedDark
                          : AppTheme.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: controller.setAttendanceSearch,
                  decoration: InputDecoration(
                    hintText: 'Öğrenci veya durak ara',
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
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
                label: const Text('Öğrenci Ata'),
              ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: OutlinedButton.icon(
                    onPressed: () => showAddStudentSheet(context, controller),
                    icon: const Icon(Icons.person_add_alt_1_rounded),
                    label: const Text('Öğrenci Ata'),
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
                    final etaMin = controller.getEtaMinutesForStudent(
                      student.id,
                    );
                    return _CleanStudentCard(
                      student: student,
                      dayStatus: dayStatus,
                      showBoardingButton: controller.isSelectedDateToday,
                      stopOrder: stopOrder >= 0 ? stopOrder + 1 : null,
                      etaMin: etaMin,
                      onCallParent: () => PhoneDialerService.openDialer(
                        context,
                        student.parentPhone,
                        label: student.name,
                      ),
                      onChanged: (value) => controller.toggleStudentAttendance(
                        student.id,
                        value,
                        date: controller.selectedDate,
                      ),
                      onToggleBoarded: () =>
                          controller.toggleStudentBoarded(student.id),
                      onEditStop: () async {
                        final picked = await showMapStopPickerSheet(
                          context: context,
                          controller: controller,
                          initialStopName: student.stopName,
                          initialLat: student.lat,
                          initialLng: student.lng,
                        );
                        if (picked != null) {
                          await controller.updateStudentStopLocation(
                            studentId: student.id,
                            stopName: picked.stopName,
                            lat: picked.lat,
                            lng: picked.lng,
                          );
                        }
                      },
                      onRemove: () => _confirmRemoveStudent(context, student),
                    );
                  },
                ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppTheme.cardBorder)),
          ),
          child: FilledButton.icon(
            key: const Key('update_route_button'),
            style: willCancelTrip
                ? FilledButton.styleFrom(backgroundColor: AppTheme.emergencyRed)
                : null,
            onPressed: controller.isUpdatingRoute
                ? null
                : () async {
                    final res =
                        await controller.applyAttendanceAndOptimizeRoute();
                    if (!context.mounted) return;
                    if (res != null && !controller.isTripCancelled) {
                      controller.setTabIndex(0);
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
                  ? 'Hesaplanıyor'
                  : (willCancelTrip
                      ? 'Seferi İptal Et'
                      : 'Rotayı Optimize Et ve Haritada Göster'),
            ),
          ),
        ),
      ],
    );
  }
}

class _CleanStudentCard extends StatelessWidget {
  const _CleanStudentCard({
    required this.student,
    required this.dayStatus,
    required this.showBoardingButton,
    required this.stopOrder,
    required this.etaMin,
    required this.onCallParent,
    required this.onChanged,
    required this.onToggleBoarded,
    required this.onEditStop,
    required this.onRemove,
  });

  final StudentModel student;
  final StudentDayStatus dayStatus;
  final bool showBoardingButton;
  final int? stopOrder;
  final double etaMin;
  final VoidCallback onCallParent;
  final ValueChanged<bool> onChanged;
  final VoidCallback onToggleBoarded;
  final VoidCallback onEditStop;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final isAttending = dayStatus.attending;
    final isBoarded = isAttending && dayStatus.boarded && showBoardingButton;

    return Card(
      color: isAttending ? Colors.white : const Color(0xFFF8FAFC),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: !isAttending
                    ? const Color(0xFFFEF3C7)
                    : (isBoarded
                        ? const Color(0xFFDCFCE7)
                        : const Color(0xFFE8F0FE)),
              ),
              child: Text(
                !isAttending ? '—' : '${stopOrder ?? "•"}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: !isAttending
                      ? const Color(0xFFB45309)
                      : (isBoarded
                          ? const Color(0xFF166534)
                          : AppTheme.primaryBlue),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: InkWell(
                onLongPress: onRemove,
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
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: isAttending
                                  ? AppTheme.textPrimary
                                  : AppTheme.textSecondary,
                              decoration: isAttending
                                  ? null
                                  : TextDecoration.lineThrough,
                            ),
                          ),
                        ),
                        if (student.hasHealthAlert) ...[
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEE2E2),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              student.healthTags.isNotEmpty
                                  ? student.healthTags.first
                                  : student.bloodType,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF991B1B),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      !isAttending
                          ? 'Gelmeyecek • ${dayStatus.absenceScope}'
                          : (isBoarded
                              ? '${student.stopName} • ${dayStatus.boardedTime ?? "Bindi"}'
                              : '${student.stopName}${etaMin > 0 ? " • ${etaMin.toStringAsFixed(0)} dk" : ""}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight:
                            !isAttending ? FontWeight.w700 : FontWeight.w500,
                        color: !isAttending
                            ? const Color(0xFFB45309)
                            : AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              key: Key('call_parent_${student.id}'),
              onPressed: onCallParent,
              visualDensity: VisualDensity.compact,
              tooltip: 'Veli Ara',
              icon: const Icon(
                Icons.phone_rounded,
                size: 19,
                color: AppTheme.savingsGreen,
              ),
            ),
            if (isAttending && showBoardingButton)
              InkWell(
                key: Key('student_boarded_${student.id}'),
                onTap: onToggleBoarded,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: isBoarded
                        ? const Color(0xFFDCFCE7)
                        : AppTheme.scaffoldBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isBoarded
                          ? const Color(0xFF86EFAC)
                          : AppTheme.cardBorder,
                    ),
                  ),
                  child: Text(
                    isBoarded ? 'Serviste' : 'Bindi',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: isBoarded
                          ? const Color(0xFF166534)
                          : AppTheme.textPrimary,
                    ),
                  ),
                ),
              ),
            const SizedBox(width: 4),
            Switch(
              key: Key('attendance_switch_${student.id}'),
              value: isAttending,
              activeThumbColor: AppTheme.primaryBlue,
              onChanged: onChanged,
            ),
            PopupMenuButton<String>(
              key: Key('student_menu_${student.id}'),
              padding: EdgeInsets.zero,
              icon: const Icon(
                Icons.more_vert_rounded,
                size: 19,
                color: AppTheme.textSecondary,
              ),
              onSelected: (val) {
                if (val == 'stop') {
                  onEditStop();
                } else if (val == 'remove') {
                  onRemove();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'stop',
                  child: Text('Durağı Haritada Güncelle'),
                ),
                PopupMenuItem(
                  value: 'remove',
                  child: Text(
                    'Servisten Çıkar',
                    style: TextStyle(color: AppTheme.emergencyRed),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
