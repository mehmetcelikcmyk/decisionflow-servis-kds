import 'package:flutter/material.dart';

import '../state/kds_controller.dart';
import '../theme/app_theme.dart';
import 'attendance_screen.dart';
import 'driver_profile_screen.dart';
import 'emergency_screen.dart';
import 'map_integration_screen.dart';
import 'what_if_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.controller,
    this.mapScreenBuilder,
  });

  final KdsController controller;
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
    'Harita',
    'Öğrenciler ve Yoklama',
    'Karar Merkezi',
    'Profil ve Servis',
  ];

  void _openEmergencyScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EmergencyScreen(controller: widget.controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final isFullMapTab = ctrl.currentTabIndex == 0;

        final pages = [
          widget.mapScreenBuilder != null
              ? widget.mapScreenBuilder!(context, ctrl, _openEmergencyScreen)
              : MapIntegrationScreen(
                  controller: ctrl,
                  onOpenEmergency: _openEmergencyScreen,
                ),
          AttendanceScreen(controller: ctrl),
          WhatIfScreen(controller: ctrl),
          DriverProfileScreen(controller: ctrl),
        ];

        return Scaffold(
          appBar: isFullMapTab
              ? null
              : AppBar(
                  title: Text(_tabTitles[ctrl.currentTabIndex]),
                  actions: [
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: FilledButton.icon(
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
                    ),
                  ],
                ),
          body: IndexedStack(
            sizing: StackFit.expand,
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
                  child: const Icon(Icons.people_outline_rounded),
                ),
                selectedIcon: Badge(
                  isLabelVisible: ctrl.absentCount > 0,
                  label: Text('${ctrl.absentCount}'),
                  backgroundColor: AppTheme.warningAmber,
                  child: const Icon(Icons.people_alt_rounded),
                ),
                label: 'Öğrenciler',
              ),
              const NavigationDestination(
                icon: Icon(Icons.alt_route_rounded),
                selectedIcon: Icon(Icons.alt_route_rounded),
                label: 'Karar',
              ),
              const NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'Profil',
              ),
            ],
          ),
        );
      },
    );
  }
}
