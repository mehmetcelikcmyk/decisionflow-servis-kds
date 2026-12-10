import 'package:flutter/material.dart';

import '../state/kds_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/service_settings_sheet.dart';
import 'attendance_screen.dart';
import 'emergency_screen.dart';
import 'map_integration_screen.dart';
import 'notifications_screen.dart';
import 'what_if_screen.dart';

/// Şoför Tarafı 4 Sekmeli Ana Kabuk (BottomNavigationBar).
///
/// 1. Harita Ekranı      -> Büyük harita alanı + Şerife'nin harita yuvası
/// 2. Öğrenci Yoklama    -> Gelmeyen öğrenci anahtarı ve tasarruf bandı
/// 3. Ne Olurdu Analizi  -> Görsel rota kıyaslama ve öncelik çubukları
/// 4. Bildirim Geçmişi   -> Veli ve okul yönetimine giden otomatik uyarılar
class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.controller,
    this.mapScreenBuilder,
  });

  final KdsController controller;

  /// Şerife'nin `feat/mobile-map` dalındaki harita ekranını entegre ederken
  /// bu builder'ı geçmek yeterlidir.
  final Widget Function(
    BuildContext context,
    KdsController controller,
    VoidCallback openEmergency,
  )? mapScreenBuilder;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  static const _tabTitles = [
    'Servis Haritası',
    'Öğrenci Yoklama',
    'Senaryo Analizi',
    'Bildirim Geçmişi',
  ];

  void _openEmergencyScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EmergencyScreen(controller: widget.controller),
      ),
    );
  }

  void _showBackendSettingsSheet() {
    final urlController =
        TextEditingController(text: widget.controller.backendUrl);
    var liveSelected = widget.controller.useLiveBackend;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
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
                    'Sunucu Bağlantı Ayarı',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Canlı FastAPI sunucusuna bağlanmak için bu ayarı açabilirsiniz.',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Canlı Sunucu Bağlantısı',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      liveSelected
                          ? 'Veriler FastAPI sunucusundan alınır.'
                          : 'Çevrimdışı demo verileri kullanılır.',
                    ),
                    value: liveSelected,
                    onChanged: (v) => setModalState(() => liveSelected = v),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: urlController,
                    enabled: liveSelected,
                    decoration: const InputDecoration(
                      labelText: 'Sunucu Adresi',
                      hintText: 'http://127.0.0.1:8000',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      await widget.controller.toggleBackendMode(
                        live: liveSelected,
                        customUrl: urlController.text,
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
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;

        final pages = [
          widget.mapScreenBuilder != null
              ? widget.mapScreenBuilder!(context, ctrl, _openEmergencyScreen)
              : MapIntegrationScreen(
                  controller: ctrl,
                  onOpenEmergency: _openEmergencyScreen,
                ),
          AttendanceScreen(controller: ctrl),
          WhatIfScreen(controller: ctrl),
          NotificationsScreen(controller: ctrl),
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
                        _tabTitles[ctrl.currentTabIndex],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        'GüvenServis • ${ctrl.driverProfile.plate}',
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
              // Her sekmeden tek tuşla acil durum ekranını açma kısayolu
              FilledButton.icon(
                key: const Key('appbar_emergency_button'),
                onPressed: _openEmergencyScreen,
                icon: const Icon(Icons.emergency_rounded, size: 17),
                label: const Text('ACİL'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.emergencyRed,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  textStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                key: const Key('driver_more_menu'),
                icon: const Icon(Icons.more_vert_rounded),
                onSelected: (value) {
                  if (value == 'settings') {
                    showServiceSettingsSheet(context, widget.controller);
                  } else if (value == 'server') {
                    _showBackendSettingsSheet();
                  } else if (value == 'logout') {
                    ctrl.logout();
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'settings',
                    child: Row(
                      children: [
                        Icon(Icons.tune_rounded, size: 18),
                        SizedBox(width: 10),
                        Flexible(child: Text('Servis Ayarları')),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'server',
                    child: Row(
                      children: [
                        Icon(Icons.settings_ethernet_rounded, size: 18),
                        SizedBox(width: 10),
                        Flexible(child: Text('Sunucu Bağlantısı')),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'logout',
                    child: Row(
                      children: [
                        Icon(
                          Icons.logout_rounded,
                          size: 18,
                          color: AppTheme.emergencyRed,
                        ),
                        SizedBox(width: 10),
                        Text(
                          'Çıkış Yap',
                          style: TextStyle(color: AppTheme.emergencyRed),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          body: IndexedStack(
            index: ctrl.currentTabIndex,
            children: pages,
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: ctrl.currentTabIndex,
            onDestinationSelected: ctrl.setTabIndex,
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.map_outlined),
                selectedIcon: Icon(Icons.map_rounded),
                label: 'Harita',
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: ctrl.absentCount > 0,
                  label: Text('${ctrl.absentCount}'),
                  backgroundColor: AppTheme.warningAmber,
                  child: const Icon(Icons.fact_check_outlined),
                ),
                selectedIcon: Badge(
                  isLabelVisible: ctrl.absentCount > 0,
                  label: Text('${ctrl.absentCount}'),
                  backgroundColor: AppTheme.warningAmber,
                  child: const Icon(Icons.fact_check_rounded),
                ),
                label: 'Yoklama',
              ),
              const NavigationDestination(
                icon: Icon(Icons.compare_arrows_outlined),
                selectedIcon: Icon(Icons.compare_arrows_rounded),
                label: 'Senaryo',
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: ctrl.notifications.isNotEmpty,
                  label: Text('${ctrl.notifications.length}'),
                  backgroundColor: ctrl.isEmergencyModeActive
                      ? AppTheme.emergencyRed
                      : AppTheme.primaryBlue,
                  child: const Icon(Icons.notifications_outlined),
                ),
                selectedIcon: Badge(
                  isLabelVisible: ctrl.notifications.isNotEmpty,
                  label: Text('${ctrl.notifications.length}'),
                  backgroundColor: ctrl.isEmergencyModeActive
                      ? AppTheme.emergencyRed
                      : AppTheme.primaryBlue,
                  child: const Icon(Icons.notifications_active_rounded),
                ),
                label: 'Bildirimler',
              ),
            ],
          ),
        );
      },
    );
  }
}
