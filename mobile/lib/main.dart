import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models/kds_models.dart';
import 'screens/emergency_screen.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'screens/parent_home_shell.dart';
import 'state/kds_controller.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const DecisionFlowApp());
}

class DecisionFlowApp extends StatefulWidget {
  const DecisionFlowApp({super.key, this.controller});

  final KdsController? controller;

  @override
  State<DecisionFlowApp> createState() => _DecisionFlowAppState();
}

class _DecisionFlowAppState extends State<DecisionFlowApp> {
  static const MethodChannel _debugChannel =
      MethodChannel('tr.edu.gibtu.decisionflow/debug');

  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  late final KdsController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? KdsController();
    if (_ownsController || _controller.students.isEmpty) {
      _controller.initialize();
    }
    if (kDebugMode) {
      _debugChannel.setMethodCallHandler((call) async {
        if (call.method == 'openDebugScreen') {
          final target = call.arguments as String?;
          if (target != null) {
            await _applyDebugScreen(target);
          }
        }
      });
    }
  }

  Future<void> _applyDebugScreen(String target) async {
    _navKey.currentState?.popUntil((route) => route.isFirst);
    switch (target) {
      case 'login':
        _controller.logout();
      case 'parent_map':
        _controller.loginAsParent(studentCodeOrPhone: '1001', pin: '1234');
        _controller.setParentTabIndex(0);
      case 'parent_notifications':
        _controller.loginAsParent(studentCodeOrPhone: '1001', pin: '1234');
        _controller.setParentTabIndex(1);
      case 'parent_profile':
        _controller.loginAsParent(studentCodeOrPhone: '1001', pin: '1234');
        _controller.setParentTabIndex(2);
      case 'driver_map':
        await _controller.stopTrip();
        await _controller.clearEmergencyMode();
        _controller.loginAsDriver(plateOrCode: '27 S 1042', pin: '1234');
        _controller.setTabIndex(0);
      case 'driver_nav_3d':
        await _controller.clearEmergencyMode();
        _controller.loginAsDriver(plateOrCode: '27 S 1042', pin: '1234');
        _controller.setTabIndex(0);
        await _controller.startTrip();
      case 'driver_students':
        _controller.loginAsDriver(plateOrCode: '27 S 1042', pin: '1234');
        _controller.setTabIndex(1);
      case 'driver_what_if':
        _controller.loginAsDriver(plateOrCode: '27 S 1042', pin: '1234');
        _controller.setTabIndex(2);
        await _controller.runWhatIfAnalysis();
      case 'driver_profile':
        _controller.loginAsDriver(plateOrCode: '27 S 1042', pin: '1234');
        _controller.setTabIndex(3);
      case 'driver_emergency':
        _controller.loginAsDriver(plateOrCode: '27 S 1042', pin: '1234');
        _controller.setTabIndex(0);
        await _controller.selectEmergencyCase(EmergencyType.bayilma);
        _navKey.currentState?.push(
          MaterialPageRoute<void>(
            builder: (_) => EmergencyScreen(controller: _controller),
          ),
        );
    }
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navKey,
      title: 'GüvenServis',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          if (_controller.isLoading) {
            return const Scaffold(
              body: Center(
                child: CircularProgressIndicator(),
              ),
            );
          }

          switch (_controller.currentRole) {
            case UserRole.driver:
              return HomeShell(controller: _controller);
            case UserRole.parent:
              return ParentHomeShell(controller: _controller);
            case null:
              return LoginScreen(controller: _controller);
          }
        },
      ),
    );
  }
}
