import 'package:flutter/material.dart';

import '../models/kds_models.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';
import 'map_stop_picker_sheet.dart';

Future<void> showAddStudentSheet(
  BuildContext context,
  KdsController controller,
) async {
  final nameCtrl = TextEditingController();
  final parentNameCtrl = TextEditingController();
  final parentPhoneCtrl = TextEditingController();
  final studentCodeCtrl = TextEditingController();
  var stopName = gaziantepStopPresets.first.label;
  var stopLat = gaziantepStopPresets.first.lat;
  var stopLng = gaziantepStopPresets.first.lng;
  String? formError;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          final remainingSeats =
              (controller.busCapacity - controller.students.length)
                  .clamp(0, controller.busCapacity);

          return Padding(
            padding: EdgeInsets.fromLTRB(
              18,
              14,
              18,
              MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppTheme.cardBorder,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Servise Öğrenci Ata',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: (remainingSeats > 0
                                  ? AppTheme.primaryBlue
                                  : AppTheme.emergencyRed)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${controller.students.length}/${controller.busCapacity}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: remainingSeats > 0
                                ? AppTheme.primaryBlue
                                : AppTheme.emergencyRed,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('new_student_name_field'),
                    controller: nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'Öğrenci Adı Soyadı',
                      isDense: true,
                      prefixIcon: const Icon(Icons.person_outline, size: 20),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('new_student_parent_name_field'),
                          controller: parentNameCtrl,
                          textCapitalization: TextCapitalization.words,
                          decoration: InputDecoration(
                            labelText: 'Veli Adı',
                            isDense: true,
                            prefixIcon: const Icon(
                              Icons.family_restroom_rounded,
                              size: 20,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 118,
                        child: TextField(
                          key: const Key('new_student_code_field'),
                          controller: studentCodeCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Öğrenci No',
                            isDense: true,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('new_student_parent_phone_field'),
                    controller: parentPhoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'Veli Telefonu',
                      isDense: true,
                      prefixIcon: const Icon(Icons.phone_outlined, size: 20),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.scaffoldBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.cardBorder),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.place_rounded,
                          color: AppTheme.primaryBlue,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                stopName,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              Text(
                                '${stopLat.toStringAsFixed(4)}, ${stopLng.toStringAsFixed(4)}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton.icon(
                          key: const Key('new_student_pick_map_button'),
                          onPressed: () async {
                            final picked = await showMapStopPickerSheet(
                              context: ctx,
                              controller: controller,
                              initialStopName: stopName,
                              initialLat: stopLat,
                              initialLng: stopLng,
                            );
                            if (picked != null) {
                              setModalState(() {
                                stopName = picked.stopName;
                                stopLat = picked.lat;
                                stopLng = picked.lng;
                              });
                            }
                          },
                          icon: const Icon(Icons.map_outlined, size: 17),
                          label: const Text('Harita'),
                        ),
                      ],
                    ),
                  ),
                  if (formError != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      key: const Key('add_student_error_banner'),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF5F5),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppTheme.emergencyRed.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        formError!,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.emergencyRedDark,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  FilledButton(
                    key: const Key('confirm_add_student_button'),
                    onPressed: () async {
                      if (parentPhoneCtrl.text.trim().isEmpty) {
                        setModalState(
                          () => formError = 'Veli telefon numarasını girin.',
                        );
                        return;
                      }
                      final err = await controller.addStudent(
                        name: nameCtrl.text,
                        stopName: stopName,
                        lat: stopLat,
                        lng: stopLng,
                        parentName: parentNameCtrl.text,
                        parentPhone: parentPhoneCtrl.text,
                        studentCode: studentCodeCtrl.text,
                      );
                      if (err != null) {
                        setModalState(() => formError = err);
                        return;
                      }
                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                    },
                    child: const Text('Öğrenciyi Kaydet'),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
