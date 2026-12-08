import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../state/kds_controller.dart';
import 'driver_map_screen.dart';

/// 1. Sekme: Harita Entegrasyon Giriş Noktası.
///
/// Elif'in [HomeShell] alt gezinme kabuğu ile Şerife Yasin'in gerçek
/// OpenStreetMap tabanlı [DriverMapScreen] harita ekranını birleştirir.
class MapIntegrationScreen extends StatelessWidget {
  const MapIntegrationScreen({
    super.key,
    required this.controller,
    required this.onOpenEmergency,
    this.tileProvider,
  });

  final KdsController controller;
  final VoidCallback onOpenEmergency;
  final TileProvider? tileProvider;

  @override
  Widget build(BuildContext context) {
    return DriverMapScreen(
      controller: controller,
      onOpenEmergency: onOpenEmergency,
      tileProvider: tileProvider,
    );
  }
}
