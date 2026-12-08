import 'package:flutter/material.dart';

import 'models/kds_models.dart';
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
      title: 'GüvenServis',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          if (_controller.isLoading) {
            return const Scaffold(
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text('GüvenServis yükleniyor...'),
                  ],
                ),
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
