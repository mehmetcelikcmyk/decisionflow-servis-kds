import 'package:flutter/material.dart';

import '../models/kds_models.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/date_strip.dart';

/// Veli / Öğrenci Tarafı Sade 3 Sekmeli Arayüz.
///
/// 1. Servis Takip -> Canlı servis konumu, 3 adımlı yolculuk durumu ve
///                    "Bugün Gelmeyecek / Sabah-Tüm Gün / Ne Zaman Dönecek?"
/// 2. Bildirimler  -> Sadece veliye gelen otomatik uyarılar
/// 3. İletişim     -> Şoför & okul iletişim, Sağlık & Alerji Kartı ve çıkış
class ParentHomeShell extends StatelessWidget {
  const ParentHomeShell({super.key, required this.controller});

  final KdsController controller;

  static const _titles = [
    'Servis Takip',
    'Bildirimlerim',
    'İletişim & Bilgiler',
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final student = controller.loggedInStudent;
        if (student == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final pages = [
          _ParentTrackingTab(controller: controller, student: student),
          _ParentNotificationsTab(controller: controller),
          _ParentContactTab(controller: controller, student: student),
        ];

        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: Image.asset(
                    'assets/app_logo.png',
                    width: 34,
                    height: 34,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _titles[controller.parentTabIndex],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${student.name} • No: ${student.studentCode}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                key: const Key('parent_logout_button'),
                tooltip: 'Çıkış Yap / Hesap Değiştir',
                icon: const Icon(Icons.logout_rounded),
                onPressed: controller.logout,
              ),
            ],
          ),
          body: IndexedStack(
            index: controller.parentTabIndex,
            children: pages,
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: controller.parentTabIndex,
            onDestinationSelected: controller.setParentTabIndex,
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.location_on_outlined),
                selectedIcon: Icon(Icons.location_on_rounded),
                label: 'Servis Takip',
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: controller.parentNotifications.isNotEmpty,
                  label: Text('${controller.parentNotifications.length}'),
                  backgroundColor: controller.isEmergencyModeActive
                      ? AppTheme.emergencyRed
                      : AppTheme.primaryBlue,
                  child: const Icon(Icons.notifications_outlined),
                ),
                selectedIcon: const Icon(Icons.notifications_active_rounded),
                label: 'Bildirimler',
              ),
              const NavigationDestination(
                icon: Icon(Icons.call_outlined),
                selectedIcon: Icon(Icons.call_rounded),
                label: 'İletişim',
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ParentTrackingTab extends StatelessWidget {
  const _ParentTrackingTab({
    required this.controller,
    required this.student,
  });

  final KdsController controller;
  final StudentModel student;

  static const _scopeOptions = ['Sadece Sabah', 'Tüm Gün'];

  @override
  Widget build(BuildContext context) {
    final eta = controller.estimatedPickupMinutesForLoggedInStudent;
    final stopsAway = controller.stopsAwayForLoggedInStudent;
    final etaClock = controller.estimatedPickupClockForLoggedInStudent;
    final emergencyHospital = controller.activeEmergencyHospital;
    final dayStatus =
        controller.getStudentDayStatus(student.id, controller.selectedDate);
    final selectedDateText =
        '${KdsController.formatWeekdayLabel(controller.selectedDate)} (${KdsController.formatShortTurkishDate(controller.selectedDate)})';

    final String statusText;
    final Color statusColor;
    if (controller.isTripCancelled && controller.isSelectedDateToday) {
      statusText = 'Bugün Sefer İptal Edildi (Gelecek öğrenci yok)';
      statusColor = AppTheme.emergencyRed;
    } else if (!dayStatus.attending) {
      statusText = '$selectedDateText • Durak atlandı (${dayStatus.absenceScope})';
      statusColor = AppTheme.warningAmber;
    } else if (dayStatus.boarded && controller.isSelectedDateToday) {
      statusText = 'Öğrenciniz servise bindi (${dayStatus.boardedTime ?? ''})';
      statusColor = AppTheme.savingsGreen;
    } else if (controller.isSelectedDateToday) {
      final stopLabel =
          stopsAway <= 1 ? 'Sıradaki durak!' : '$stopsAway durak sonra';
      statusText = controller.isTripStarted
          ? '$stopLabel • Tahmini ~${eta.toStringAsFixed(0)} dk ($etaClock)'
          : 'Planlanan: $stopLabel • ~${eta.toStringAsFixed(0)} dk ($etaClock)';
      statusColor =
          controller.isTripStarted ? AppTheme.savingsGreen : AppTheme.primaryBlue;
    } else {
      statusText = '$selectedDateText • Servisi kullanacak';
      statusColor = AppTheme.savingsGreen;
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Acil durum varsa net kırmızı uyarı
          if (emergencyHospital != null) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF5F5),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppTheme.emergencyRed.withValues(alpha: 0.5),
                  width: 1.5,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.emergency_rounded,
                    color: AppTheme.emergencyRed,
                    size: 24,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Acil Durum Bilgilendirmesi',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppTheme.emergencyRedDark,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Servis aracı ${emergencyHospital.name} yönüne yönlendirildi '
                          '(Tahmini varış ${emergencyHospital.etaMin.toStringAsFixed(1)} dk).',
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Sade Canlı Servis Konumu ve 3 Adımlı Yolculuk Kartı
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 195,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        AppTheme.primaryBlue.withValues(alpha: 0.12),
                        const Color(0xFFE3F2FD),
                      ],
                    ),
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        top: 12,
                        left: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.95),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: controller.isTripStarted
                                        ? AppTheme.savingsGreen
                                        : AppTheme.warningAmber,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  controller.isTripStarted
                                      ? 'Sefer Başladı • ${controller.driverProfile.plate}'
                                      : 'Sefer Bekleniyor • ${controller.driverProfile.plate}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: statusColor.withValues(alpha: 0.2),
                                    blurRadius: 12,
                                  ),
                                ],
                              ),
                              child: Icon(
                                (dayStatus.boarded &&
                                        controller.isSelectedDateToday)
                                    ? Icons.check_circle_rounded
                                    : Icons.directions_bus_rounded,
                                size: 32,
                                color: statusColor,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.95),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(
                                statusText,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: statusColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Kaç durak sonra + Tahmini geliş zamanı özet kutuları
                if (dayStatus.attending &&
                    !dayStatus.boarded &&
                    controller.isSelectedDateToday)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
                    child: Row(
                      key: const Key('parent_live_eta_boxes'),
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  AppTheme.primaryBlue.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppTheme.primaryBlue
                                    .withValues(alpha: 0.25),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Kaç Durak Sonra',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  stopsAway <= 1
                                      ? 'Sıradaki Durak!'
                                      : '$stopsAway Durak Sonra',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                    color: AppTheme.primaryBlue,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.savingsGreen
                                  .withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppTheme.savingsGreen
                                    .withValues(alpha: 0.25),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Tahmini Geliş',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '~${eta.toStringAsFixed(0)} dk ($etaClock)',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                    color: AppTheme.savingsGreen,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // 3 adımlı çok sade yolculuk çubuğu (sadece bugün aktifse)
                if (dayStatus.attending && controller.isSelectedDateToday)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: _JourneyProgressStrip(
                      tripStarted: controller.isTripStarted,
                      boarded: dayStatus.boarded,
                      boardedTime: dayStatus.boardedTime,
                    ),
                  ),

                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.place_rounded,
                        color: AppTheme.primaryBlue,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Kayıtlı Durağınız',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                            Text(
                              student.stopName,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () => controller.setParentTabIndex(2),
                        icon: const Icon(Icons.call_rounded, size: 17),
                        label: const Text('Şoförü Ara'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 40),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Tarihe Dayalı Servis Kullanım Takvimi (Yoklama)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Tarihe Göre Servis Kullanımı',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'İstediğiniz günü seçip çocuğunuzun o gün servise binip binmeyeceğini bildirin.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),

                  AttendanceDateStrip(
                    controller: controller,
                    statusDotBuilder: (date) {
                      final st =
                          controller.getStudentDayStatus(student.id, date);
                      return st.attending
                          ? AppTheme.savingsGreen
                          : AppTheme.warningAmber;
                    },
                  ),
                  const Divider(height: 22),

                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$selectedDateText servisi kullanacak mı?',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              dayStatus.attending
                                  ? 'Alınacak listesinde.'
                                  : 'Şoföre gelmeyeceği bildirildi.',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        key: const Key('parent_attendance_switch'),
                        value: dayStatus.attending,
                        activeThumbColor: AppTheme.savingsGreen,
                        onChanged: (val) async {
                          await controller.toggleStudentAttendance(
                            student.id,
                            val,
                            date: controller.selectedDate,
                            absenceScope: 'Tüm Gün',
                            initiatedByParent: true,
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              behavior: SnackBarBehavior.floating,
                              backgroundColor: val
                                  ? AppTheme.savingsGreen
                                  : AppTheme.warningAmber,
                              content: Text(
                                val
                                    ? '$selectedDateText için servis listesine eklendi.'
                                    : '$selectedDateText için gelmeyecek bilgisi şoföre iletildi.',
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),

                  if (!dayStatus.attending) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: _scopeOptions.map((scope) {
                        final selected = dayStatus.absenceScope == scope;
                        return Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(
                              right: scope == _scopeOptions.first ? 8 : 0,
                            ),
                            child: ChoiceChip(
                              key: Key('absence_scope_$scope'),
                              label: SizedBox(
                                width: double.infinity,
                                child: Text(
                                  scope,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                              selected: selected,
                              selectedColor: AppTheme.primaryBlue,
                              labelStyle: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: selected
                                    ? Colors.white
                                    : AppTheme.textPrimary,
                              ),
                              onSelected: (_) {
                                controller.updateAbsenceScopeForDate(
                                  student.id,
                                  scope,
                                  date: controller.selectedDate,
                                );
                              },
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _JourneyProgressStrip extends StatelessWidget {
  const _JourneyProgressStrip({
    required this.tripStarted,
    required this.boarded,
    required this.boardedTime,
  });

  final bool tripStarted;
  final bool boarded;
  final String? boardedTime;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _JourneyStep(
          label: tripStarted ? 'Yola Çıktı' : 'Hazırlanıyor',
          done: tripStarted,
        ),
        Expanded(
          child: Container(
            height: 2.5,
            color: boarded ? AppTheme.savingsGreen : AppTheme.cardBorder,
          ),
        ),
        _JourneyStep(
          label: boarded ? 'Bindi (${boardedTime ?? ''})' : 'Servise Binecek',
          done: boarded,
        ),
        Expanded(
          child: Container(
            height: 2.5,
            color: AppTheme.cardBorder,
          ),
        ),
        const _JourneyStep(
          label: 'Okula Ulaştı',
          done: false,
        ),
      ],
    );
  }
}

class _JourneyStep extends StatelessWidget {
  const _JourneyStep({required this.label, required this.done});

  final String label;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final color = done ? AppTheme.savingsGreen : AppTheme.oldRouteGrey;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          done ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
          size: 18,
          color: color,
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: done ? FontWeight.w700 : FontWeight.w500,
            color: done ? AppTheme.textPrimary : AppTheme.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _ParentNotificationsTab extends StatelessWidget {
  const _ParentNotificationsTab({required this.controller});

  final KdsController controller;

  @override
  Widget build(BuildContext context) {
    final items = controller.parentNotifications;
    if (items.isEmpty) {
      return const Center(
        child: Text(
          'Henüz bir bildiriminiz yok.',
          style: TextStyle(color: AppTheme.textSecondary),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final item = items[index];
        final isEmergency = item.category == 'acil_durum';
        final color = isEmergency ? AppTheme.emergencyRed : AppTheme.primaryBlue;

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    isEmergency
                        ? Icons.emergency_rounded
                        : Icons.notifications_active_rounded,
                    color: color,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            item.categoryLabel,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: color,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            item.timestamp,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.message,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppTheme.textPrimary,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ParentContactTab extends StatelessWidget {
  const _ParentContactTab({
    required this.controller,
    required this.student,
  });

  final KdsController controller;
  final StudentModel student;

  static const _bloodTypes = [
    'A Rh+',
    'A Rh-',
    'B Rh+',
    'B Rh-',
    'AB Rh+',
    'AB Rh-',
    '0 Rh+',
    '0 Rh-',
    'Bilinmiyor',
  ];

  static const _healthTagOptions = [
    'Alerji',
    'Astım',
    'Epilepsi',
    'Diyabet',
    'Kalp',
  ];

  void _showCallFeedback(BuildContext context, String title, String phone) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('$title aranıyor: $phone'),
      ),
    );
  }

  void _showHealthEditSheet(BuildContext context) {
    var selectedBlood = _bloodTypes.contains(student.bloodType)
        ? student.bloodType
        : 'Bilinmiyor';
    final selectedTags = Set<String>.from(student.healthTags);
    final noteController = TextEditingController(text: student.healthNote);
    final phoneController =
        TextEditingController(text: student.emergencyContactPhone);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Öğrenci Sağlık & Alerji Kartı',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Bu bilgiler acil bir durumda şoförün doğru hastaneyi seçmesine yardımcı olur.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 16),

                  DropdownButtonFormField<String>(
                    initialValue: selectedBlood,
                    decoration: InputDecoration(
                      labelText: 'Kan Grubu',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    items: _bloodTypes
                        .map(
                          (b) => DropdownMenuItem(value: b, child: Text(b)),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setModalState(() => selectedBlood = v);
                    },
                  ),
                  const SizedBox(height: 14),

                  const Text(
                    'Alerji veya Kronik Durum',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: _healthTagOptions.map((tag) {
                      final active = selectedTags.contains(tag);
                      return FilterChip(
                        key: Key('health_tag_$tag'),
                        label: Text(tag),
                        selected: active,
                        selectedColor:
                            AppTheme.emergencyRed.withValues(alpha: 0.16),
                        checkmarkColor: AppTheme.emergencyRed,
                        onSelected: (v) {
                          setModalState(() {
                            if (v) {
                              selectedTags.add(tag);
                            } else {
                              selectedTags.remove(tag);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),

                  TextField(
                    key: const Key('health_note_field'),
                    controller: noteController,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'Alerji / Acil İlaç Notu',
                      hintText: 'Örn: Fıstık alerjisi, çantasında EpiPen var',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  TextField(
                    key: const Key('health_emergency_phone_field'),
                    controller: phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'Acil Durumda Aranacak 2. Kişi',
                      hintText: '0533 210 10 01',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  FilledButton(
                    key: const Key('save_health_info_button'),
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      await controller.updateStudentHealthInfo(
                        studentId: student.id,
                        bloodType: selectedBlood,
                        healthTags: selectedTags.toList(),
                        healthNote: noteController.text,
                        emergencyContactPhone: phoneController.text,
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          behavior: SnackBarBehavior.floating,
                          backgroundColor: AppTheme.savingsGreen,
                          content: Text(
                            'Sağlık ve alerji bilgileri şoförle paylaşıldı.',
                          ),
                        ),
                      );
                    },
                    child: const Text('Kaydet'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final driver = controller.driverProfile;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Sağlık & Alerji Kartı (Sade özet + Düzenle butonu)
          Card(
            key: const Key('parent_health_card'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.medical_information_outlined,
                        color: AppTheme.emergencyRed,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Sağlık & Alerji Kartı',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        key: const Key('edit_health_card_button'),
                        onPressed: () => _showHealthEditSheet(context),
                        icon: const Icon(Icons.edit_outlined, size: 17),
                        label: const Text('Düzenle'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  _InfoLine(label: 'Kan Grubu', value: student.bloodType),
                  _InfoLine(
                    label: 'Durum / Alerji',
                    value: student.healthTags.isEmpty
                        ? 'Belirtilmedi'
                        : student.healthTags.join(', '),
                  ),
                  if (student.healthNote.isNotEmpty)
                    _InfoLine(label: 'Acil İlaç / Not', value: student.healthNote),
                  if (student.emergencyContactPhone.isNotEmpty)
                    _InfoLine(
                      label: '2. Acil Telefon',
                      value: student.emergencyContactPhone,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Şoför İletişim Kartı (Okul Yönetimi Atama Rozeti ile)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        'Atanan Servis & Şoför',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryBlue.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Okul Yönetimi Ataması',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primaryBlue,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor:
                            AppTheme.primaryBlue.withValues(alpha: 0.12),
                        child: const Icon(
                          Icons.person_rounded,
                          color: AppTheme.primaryBlue,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              driver.name,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            Text(
                              'Plaka: ${driver.plate} • ${driver.phone}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => _showCallFeedback(
                            context,
                            driver.name,
                            driver.phone,
                          ),
                          icon: const Icon(Icons.call_rounded, size: 17),
                          label: const Text('Şoförü Ara'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(42),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                behavior: SnackBarBehavior.floating,
                                content: Text(
                                  '${driver.name} (${driver.phone}) için mesaj penceresi açılıyor...',
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.message_outlined, size: 17),
                          label: const Text('Mesaj Yaz'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(42),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Okul Yönetimi İletişim Kartı
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 8,
              ),
              leading: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppTheme.savingsGreen.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.school_rounded,
                  color: AppTheme.savingsGreen,
                ),
              ),
              title: Text(
                controller.school.name,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              subtitle: Text('Okul Yönetimi • ${driver.schoolPhone}'),
              trailing: IconButton.filledTonal(
                onPressed: () => _showCallFeedback(
                  context,
                  controller.school.name,
                  driver.schoolPhone,
                ),
                icon: const Icon(Icons.call_rounded),
              ),
            ),
          ),
          const SizedBox(height: 14),

          OutlinedButton.icon(
            onPressed: controller.logout,
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Çıkış Yap / Hesap Değiştir'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.emergencyRed,
              side: BorderSide(
                color: AppTheme.emergencyRed.withValues(alpha: 0.5),
              ),
              minimumSize: const Size.fromHeight(46),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
