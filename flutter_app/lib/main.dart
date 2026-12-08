import 'package:flutter/material.dart';
import 'screens/app_shell.dart';
import 'services/greennxt_service.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const GreenNxtApp());
}

class GreenNxtApp extends StatefulWidget {
  const GreenNxtApp({super.key});

  @override
  State<GreenNxtApp> createState() => _GreenNxtAppState();
}

class _GreenNxtAppState extends State<GreenNxtApp> {
  late final GreenNxtService _service;

  @override
  void initState() {
    super.initState();
    _service = GreenNxtService();
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GreenNXT Digital Twin',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: AppShell(service: _service),
    );
  }
}
