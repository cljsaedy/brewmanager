import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/database_helper.dart';
import 'layout/app_layout.dart';
import 'setup/setup_wizard.dart';
import 'theme/app_theme.dart';
import 'widgets/app_error_box.dart';

Future<void> main() async {
  // to setup connection from flutter to android before runApp(), needed for the orientation lock below
  WidgetsFlutterBinding.ensureInitialized();

  // set landscape orientation since the app is landscape only
  // (the manifest also has sensorLandscape so it doesnt flash portrait on start)
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  // hide the status bar and nav bar, swipe from the edge shows them for a bit then they hide again
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  // a part of a screen that breaks shows a plain message instead of a grey box
  // only in the real (release) build, a debug run keeps flutter's red error screen so bugs are easy to see
  if (kReleaseMode) {
    ErrorWidget.builder = (_) => const AppErrorBox();
  }

  // open the database before showing anything, makes the tables on the very first launch
  await DatabaseHelper.database;

  runApp(const BrewManagerApp());
}

class BrewManagerApp extends StatelessWidget {
  const BrewManagerApp({super.key, this.home = const StartScreen()});

  // a fresh install (no owner pin) opens the setup wizard first,
  // after that the barista has no login so the app opens straight to the app layout (count tab)
  // tests pass their own layout here so it doesnt open the real database
  final Widget home;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BrewManager',
      // hide the red "debug" ribbon on the top right
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      // lets the app layout know when the owner section closes
      navigatorObservers: [appRouteObserver],
      home: home,
    );
  }
}
