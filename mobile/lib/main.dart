import 'package:flutter/material.dart';

import 'screens/home_shell.dart';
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
  late final KdsController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? KdsController();
    _controller.initialize();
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
      title: 'DecisionFlow Servis KDS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: HomeShell(controller: _controller),
    );
  }
}
