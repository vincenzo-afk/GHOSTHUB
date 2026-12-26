import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers/settings_provider.dart';
import 'screens/app_shell.dart';
import 'screens/lock_screen.dart';
import 'services/window_service.dart';
import 'theme.dart';

void main() {
  runApp(const ProviderScope(child: GhosthubApp()));
}

class GhosthubApp extends ConsumerWidget {
  const GhosthubApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(
      settingsProvider.select((s) => s.hideScreen),
      (_, hidden) => WindowService.setHidden(hidden),
    );
    return MaterialApp(
      title: 'Ghosthub',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ref.watch(settingsProvider.select((s) => s.themeMode)),
      builder: (_, child) => LockGate(child: child!),
      home: const AppShell(),
    );
  }
}
