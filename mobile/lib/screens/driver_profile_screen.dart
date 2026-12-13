import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/kds_models.dart';
import '../state/kds_controller.dart';
import '../theme/app_theme.dart';
import 'notifications_screen.dart';

class DriverProfileScreen extends StatelessWidget {
  const DriverProfileScreen({super.key, required this.controller});

  final KdsController controller;

  Future<void> _showEditDriverDialog(BuildContext context) async {
    final nameCtrl = TextEditingController(text: controller.driverProfile.name);
    final phoneCtrl =
        TextEditingController(text: controller.driverProfile.phone);

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Şoför Bilgileri'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Ad Soyad'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Telefon'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () async {
              await controller.updateDriverProfile(
                name: nameCtrl.text,
                phone: phoneCtrl.text,
              );
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
  }

  void _openNotificationsModal(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Bildirim Kayıtları')),
          body: NotificationsScreen(controller: controller),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = controller.driverProfile;
    final minCap =
        controller.students.length < 4 ? 4 : controller.students.length;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Sofor Kimlik Karti
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8F0FE),
                      borderRadius: BorderRadius.circular(14),
                    ),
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
                          profile.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${profile.plate} • ${profile.phone}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => _showEditDriverDialog(context),
                    child: const Text('Düzenle'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 2. Veli Davet Kodu Karti
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0F2A4A), Color(0xFF1565C0)],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'VELİ SERVİS DAVET KODU',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF93C5FD),
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        controller.serviceInviteCode,
                        key: const Key('driver_invite_code_text'),
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton.tonalIcon(
                  key: const Key('copy_invite_code_button'),
                  onPressed: () {
                    Clipboard.setData(
                      ClipboardData(text: controller.serviceInviteCode),
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Davet kodu kopyalandı.'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.18),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 40),
                  ),
                  icon: const Icon(Icons.copy_rounded, size: 17),
                  label: const Text('Kopyala'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 3. Canli Telefon GPS Takibi
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.gps_fixed_rounded,
                        color: AppTheme.primaryBlue,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Canlı Telefon GPS Paylaşımı',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            Text(
                              controller.isLiveGpsEnabled
                                  ? 'Aktif • ${controller.busLocation.lat.toStringAsFixed(4)}, ${controller.busLocation.lng.toStringAsFixed(4)}'
                                      '${controller.deviceGpsAccuracyMeters != null ? " • ±${controller.deviceGpsAccuracyMeters!.toStringAsFixed(0)} m" : ""}'
                                  : 'Pilot Konum • ${controller.busLocation.lat.toStringAsFixed(4)}, ${controller.busLocation.lng.toStringAsFixed(4)}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: controller.isLiveGpsEnabled
                                    ? AppTheme.savingsGreen
                                    : AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        key: const Key('profile_live_gps_switch'),
                        value: controller.isLiveGpsEnabled,
                        activeThumbColor: AppTheme.savingsGreen,
                        onChanged: (val) async {
                          if (val) {
                            await controller.updateBusLocationFromGps();
                          } else {
                            controller.stopLiveGpsStream();
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () =>
                              controller.updateBusLocationFromGps(),
                          icon: const Icon(Icons.my_location_rounded, size: 17),
                          label: const Text('GPS Konumu Al'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => controller.resetToPilotBusLocation(),
                          icon: const Icon(Icons.restart_alt_rounded, size: 17),
                          label: const Text('Pilot Bölge'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 4. Hedef Okul ve Koltuk Kapasitesi
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: gaziantepRealSchools
                            .any((s) => s.name == controller.school.name)
                        ? controller.school.name
                        : gaziantepRealSchools.first.name,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Hedef Okul',
                      isDense: true,
                      prefixIcon: const Icon(Icons.school_outlined, size: 20),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    items: gaziantepRealSchools
                        .map(
                          (s) => DropdownMenuItem(
                            value: s.name,
                            child: Text(
                              s.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      final match = gaziantepRealSchools.firstWhere(
                        (s) => s.name == val,
                        orElse: () => gaziantepRealSchools.first,
                      );
                      controller.selectTargetSchool(match);
                    },
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Koltuk Kapasitesi',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            Text(
                              'Kayıtlı ${controller.students.length} öğrenci',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton.filledTonal(
                        key: const Key('settings_capacity_minus'),
                        onPressed: controller.busCapacity > minCap
                            ? () => controller.updateBusCapacity(
                                  controller.busCapacity - 1,
                                )
                            : null,
                        icon: const Icon(Icons.remove, size: 18),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          '${controller.busCapacity} kişi',
                          key: const Key('settings_capacity_value'),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      IconButton.filledTonal(
                        key: const Key('settings_capacity_plus'),
                        onPressed: controller.busCapacity < 55
                            ? () => controller.updateBusCapacity(
                                  controller.busCapacity + 1,
                                )
                            : null,
                        icon: const Icon(Icons.add, size: 18),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 5. Bildirim Kayitlari
          Card(
            child: ListTile(
              key: const Key('open_notifications_log_tile'),
              onTap: () => _openNotificationsModal(context),
              leading: const Icon(
                Icons.notifications_outlined,
                color: AppTheme.primaryBlue,
              ),
              title: const Text(
                'Bildirim Kayıtları',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              trailing: Text(
                '${controller.notifications.length} kayıt',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),

          OutlinedButton.icon(
            key: const Key('driver_logout_button'),
            onPressed: controller.logout,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.emergencyRed,
              side: BorderSide(
                color: AppTheme.emergencyRed.withValues(alpha: 0.45),
              ),
              minimumSize: const Size.fromHeight(46),
            ),
            icon: const Icon(Icons.logout_rounded, size: 19),
            label: const Text('Çıkış Yap'),
          ),
        ],
      ),
    );
  }
}
