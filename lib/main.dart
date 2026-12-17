import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/settings/settings_controller.dart';
import 'features/otken/otken_daemon.dart';

void main(List<String> args) async {
  if (args.contains('--otken-daemon')) {
    await runOtkenDaemon(await loadOtkenConfig());
    return;
  }
  WidgetsFlutterBinding.ensureInitialized();
  String? initialPath;
  for (final arg in args) {
    if (arg.trim().isEmpty || arg.startsWith('-')) continue;
    initialPath = arg;
    break;
  }
  runApp(
    ChangeNotifierProvider(
      create: (_) => SettingsController()..load(),
      child: KorunApp(initialPath: initialPath),
    ),
  );
}
