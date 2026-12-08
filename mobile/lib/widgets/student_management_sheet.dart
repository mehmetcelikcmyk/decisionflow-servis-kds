import 'package:flutter/material.dart';

import '../models/kds_models.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';

/// Yeni öğrenci eklemek için ortak alt pencere (giriş ekranı ve yoklama ekranında kullanılır).
/// Şoför öğrenci adı, veli adı soyadı, veli telefon numarası, varsa öğrenci numarası
/// ve durak konumunu girer.
Future<void> showAddStudentSheet(
  BuildContext context,
  KdsController controller,
) async {
  final nameCtrl = TextEditingController();
  final parentNameCtrl = TextEditingController();
  final parentPhoneCtrl = TextEditingController();
  final studentCodeCtrl = TextEditingController();
  var selectedPreset = gaziantepStopPresets.first;
  final stopNameCtrl = TextEditingController(text: selectedPreset.label);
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
              16,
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
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Yeni Öğrenci Ekle',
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
                          '${controller.students.length}/${controller.busCapacity} kişi',
                          style: TextStyle(
                            fontSize: 11.5,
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
                      labelText: 'Öğrenci Adı Soyadı *',
                      hintText: 'Örn: Emirhan Kaya',
                      prefixIcon: const Icon(Icons.person_add_alt_1_rounded),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('new_student_parent_name_field'),
                    controller: parentNameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'Veli Adı Soyadı *',
                      hintText: 'Örn: Ayşe Kaya',
                      prefixIcon: const Icon(Icons.family_restroom_rounded),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('new_student_parent_phone_field'),
                    controller: parentPhoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'Veli Telefon Numarası *',
                      hintText: 'Örn: 0532 555 44 33',
                      prefixIcon: const Icon(Icons.phone_outlined),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('new_student_code_field'),
                    controller: studentCodeCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Öğrenci Numarası (Varsa / İsteğe Bağlı)',
                      hintText: 'Örn: 1025 (boş bırakılırsa otomatik verilir)',
                      prefixIcon: const Icon(Icons.badge_outlined),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<StopPresetModel>(
                    key: const Key('new_student_preset_dropdown'),
                    initialValue: selectedPreset,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Gaziantep Bölge / Konum Seç',
                      prefixIcon: const Icon(Icons.map_outlined),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    items: gaziantepStopPresets
                        .map(
                          (p) => DropdownMenuItem<StopPresetModel>(
                            value: p,
                            child:
                                Text(p.label, overflow: TextOverflow.ellipsis),
                          ),
                        )
                        .toList(),
                    onChanged: (preset) {
                      if (preset == null) return;
                      setModalState(() {
                        selectedPreset = preset;
                        stopNameCtrl.text = preset.label;
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('new_student_stop_field'),
                    controller: stopNameCtrl,
                    decoration: InputDecoration(
                      labelText: 'Durak Adı *',
                      hintText: 'Örn: Binevler Meydanı Durağı',
                      prefixIcon: const Icon(Icons.place_outlined),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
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
                  FilledButton.icon(
                    key: const Key('confirm_add_student_button'),
                    onPressed: () async {
                      if (parentNameCtrl.text.trim().isEmpty ||
                          parentPhoneCtrl.text.trim().isEmpty) {
                        setModalState(
                          () => formError =
                              'Lütfen veli adı soyadı ve veli telefon numarasını girin.',
                        );
                        return;
                      }
                      final err = await controller.addStudent(
                        name: nameCtrl.text,
                        stopName: stopNameCtrl.text,
                        lat: selectedPreset.lat,
                        lng: selectedPreset.lng,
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
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Öğrenciyi Ekle ve Rotayı Güncelle'),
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

/// Giriş ekranında şoförün öğrenci listesini hızlıca ekleyip çıkarabileceği pencere.
Future<void> showDriverStudentSetupSheet(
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
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.68,
        minChildSize: 0.45,
        maxChildSize: 0.9,
        builder: (ctx, scrollController) {
          return ListenableBuilder(
            listenable: controller,
            builder: (ctx, _) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                child: Column(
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
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Servis Öğrenci Listesi',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              Text(
                                'Kapasite: ${controller.students.length} / ${controller.busCapacity} kişi',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        FilledButton.icon(
                          key: const Key('setup_add_student_button'),
                          onPressed: () => showAddStudentSheet(ctx, controller),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 38),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          icon: const Icon(Icons.person_add_rounded, size: 17),
                          label: const Text('Ekle'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: controller.students.isEmpty
                          ? const Center(
                              child: Text(
                                'Listede öğrenci yok. Yukarıdan yeni öğrenci ekleyebilirsiniz.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: AppTheme.textSecondary),
                              ),
                            )
                          : ListView.separated(
                              controller: scrollController,
                              itemCount: controller.students.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (ctx, i) {
                                final s = controller.students[i];
                                final parentLine = s.parentName != null &&
                                        s.parentName!.isNotEmpty
                                    ? 'Veli: ${s.parentName} • ${s.parentPhone}'
                                    : 'No: ${s.studentCode} • Veli: ${s.parentPhone}';
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.scaffoldBg,
                                    borderRadius: BorderRadius.circular(12),
                                    border:
                                        Border.all(color: AppTheme.cardBorder),
                                  ),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 15,
                                        backgroundColor: AppTheme.primaryBlue
                                            .withValues(alpha: 0.14),
                                        child: Text(
                                          '${i + 1}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: AppTheme.primaryBlue,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${s.name} (No: ${s.studentCode})',
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            Text(
                                              s.stopName,
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                color: AppTheme.textSecondary,
                                              ),
                                            ),
                                            Text(
                                              parentLine,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: AppTheme.primaryBlue,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Öğrenciyi Çıkar',
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          color: AppTheme.emergencyRed,
                                          size: 20,
                                        ),
                                        onPressed: () =>
                                            controller.removeStudent(s.id),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('Tamam'),
                    ),
                  ],
                ),
              );
            },
          );
        },
      );
    },
  );
}
