import 'package:flutter/material.dart';

import '../models/kds_models.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';
import 'student_management_sheet.dart';

/// Şoförün hedef okulu, araç kapasitesini ve öğrenci listesini tek yerden
/// ayarladığı pencere. Eskiden bu alanlar giriş ekranını kalabalık yapıyordu.
Future<void> showServiceSettingsSheet(
  BuildContext context,
  KdsController controller,
) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) {
      return ListenableBuilder(
        listenable: controller,
        builder: (ctx, _) {
          final matchIdx = gaziantepRealSchools
              .indexWhere((s) => s.name == controller.school.name);
          final selectedSchool = matchIdx != -1
              ? gaziantepRealSchools[matchIdx]
              : gaziantepRealSchools.first;
          // Kapasite, listedeki öğrenci sayısının altına indirilemez.
          final minCapacity = controller.students.length < 4
              ? 4
              : controller.students.length;
          final capacity = controller.busCapacity;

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
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppTheme.cardBorder,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Servis Ayarları',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<SchoolModel>(
                    key: const Key('settings_school_dropdown'),
                    initialValue: selectedSchool,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Gidilecek okul',
                      prefixIcon: const Icon(Icons.school_rounded, size: 20),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    items: gaziantepRealSchools
                        .map(
                          (s) => DropdownMenuItem<SchoolModel>(
                            value: s,
                            child: Text(s.name, overflow: TextOverflow.ellipsis),
                          ),
                        )
                        .toList(),
                    onChanged: (school) {
                      if (school != null) controller.selectTargetSchool(school);
                    },
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(color: AppTheme.cardBorder),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.event_seat_rounded,
                          size: 20,
                          color: AppTheme.textSecondary,
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Araç kapasitesi',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        IconButton(
                          key: const Key('settings_capacity_minus'),
                          tooltip: 'Azalt',
                          onPressed: capacity > minCapacity
                              ? () => controller.updateBusCapacity(capacity - 1)
                              : null,
                          icon: const Icon(Icons.remove_circle_outline_rounded),
                        ),
                        Text(
                          '$capacity kişi',
                          key: const Key('settings_capacity_value'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        IconButton(
                          key: const Key('settings_capacity_plus'),
                          tooltip: 'Artır',
                          onPressed: capacity < 55
                              ? () => controller.updateBusCapacity(capacity + 1)
                              : null,
                          icon: const Icon(Icons.add_circle_outline_rounded),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    key: const Key('settings_manage_students_button'),
                    onPressed: () => showDriverStudentSetupSheet(ctx, controller),
                    icon: const Icon(Icons.groups_rounded, size: 19),
                    label: Text(
                      'Öğrenci listesi  ${controller.students.length}/$capacity',
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Tamam'),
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
