import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ui/core/theme/app_theme.dart';
import 'ui/features/home/home_shell.dart';
import 'ui/view_models/ojt_view_model.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final viewModel = OjtViewModel()..initialize();
  runApp(
    OjtTrackerApp(
      viewModel: viewModel,
      minSplashDuration: const Duration(milliseconds: 1100),
    ),
  );
}

/// Root MaterialApp for the offline OJT Attendance & Weekly Progress Tracker.
class OjtTrackerApp extends StatelessWidget {
  const OjtTrackerApp({
    super.key,
    required this.viewModel,
    this.minSplashDuration = Duration.zero,
  });

  final OjtViewModel viewModel;
  final Duration minSplashDuration;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final palette = AppPalette.forPreset(viewModel.settings.themePreset);
        final overlay = AppTheme.systemOverlayStyle(palette);
        SystemChrome.setSystemUIOverlayStyle(overlay);
        return MaterialApp(
          title: 'ojTracker',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.fromPreset(viewModel.settings.themePreset),
          builder: (context, child) {
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: overlay,
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: HomeShell(
            viewModel: viewModel,
            minSplashDuration: minSplashDuration,
          ),
        );
      },
    );
  }
}
