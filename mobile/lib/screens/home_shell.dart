import 'package:flutter/material.dart';

import '../state/kds_controller.dart';
import '../theme/app_theme.dart';
import 'attendance_screen.dart';
import 'emergency_screen.dart';
import 'map_integration_screen.dart';
import 'notifications_screen.dart';
import 'what_if_screen.dart';

/// Uygulamanın 4 sekmeli ana kabuğu (BottomNavigationBar).
///
/// 1. Harita Ekranı      -> Şerife'nin geliştirdiği harita bileşeni için hazır yuva
/// 2. Öğrenci Yoklama    -> Gelmeyen öğrenci anahtarı ve tasarruf bandı
/// 3. Ne Olurdu Analizi  -> Süre, Mesafe, Yoğunluk kaydırma çubukları ve kıyaslama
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
    'DecisionFlow Harita',
    'Öğrenci Yoklama',
    'Ne Olurdu Analizi',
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
                    'Veri Kaynağı Ayarı',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'İlk günlerde sabit örnek JSON verisiyle çevrimdışı çalışabilir, '
                    'FastAPI sunucusu açıldığında tek anahtarla canlı moda geçebilirsiniz.',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Canlı FastAPI Backend Kullan',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      liveSelected
                          ? 'İstekler FastAPI sunucusuna gönderilir (erişilemezse örnek veriye düşer).'
                          : 'assets/mock_responses.json ve yerel TOPSIS motoru aktif.',
                    ),
                    value: liveSelected,
                    onChanged: (v) => setModalState(() => liveSelected = v),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: urlController,
                    enabled: liveSelected,
                    decoration: const InputDecoration(
                      labelText: 'FastAPI Sunucu Adresi',
                      hintText: 'http://127.0.0.1:8000 (Android emülatör: 10.0.2.2)',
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
                    child: const Text('Kaydet ve Yenile'),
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

        if (ctrl.isLoading) {
          return const Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('DecisionFlow KDS verileri yükleniyor...'),
                ],
              ),
            ),
          );
        }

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
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_tabTitles[ctrl.currentTabIndex]),
                Text(
                  ctrl.school.name,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
            actions: [
              // Veri modu göstergesi (Örnek Veri / Canlı API)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: ActionChip(
                  avatar: Icon(
                    ctrl.isConnectedToBackend
                        ? Icons.cloud_done_rounded
                        : Icons.storage_rounded,
                    size: 16,
                    color: ctrl.isConnectedToBackend
                        ? AppTheme.savingsGreen
                        : AppTheme.primaryBlue,
                  ),
                  label: Text(
                    ctrl.isConnectedToBackend ? 'Canlı API' : 'Örnek Veri',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: _showBackendSettingsSheet,
                ),
              ),
              // Her sekmeden tek tuşla acil durum ekranını açma kısayolu
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: FilledButton.icon(
                  key: const Key('appbar_emergency_button'),
                  onPressed: _openEmergencyScreen,
                  icon: const Icon(Icons.emergency_rounded, size: 18),
                  label: const Text('ACİL'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.emergencyRed,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    textStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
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
                icon: Icon(Icons.tune_outlined),
                selectedIcon: Icon(Icons.tune_rounded),
                label: 'Ne Olurdu',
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
