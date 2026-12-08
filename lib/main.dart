import 'package:flutter/material.dart';

import 'ui/core/theme/app_theme.dart';
import 'ui/features/home/home_shell.dart';
import 'ui/view_models/ojt_view_model.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final viewModel = OjtViewModel()..initialize();
  runApp(OjtTrackerApp(viewModel: viewModel));
}

/// Root MaterialApp for the offline OJT Attendance & Weekly Progress Tracker.
class OjtTrackerApp extends StatelessWidget {
  const OjtTrackerApp({super.key, required this.viewModel});

  final OjtViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        return MaterialApp(
          title: 'ojTracker',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.fromPreset(viewModel.settings.themePreset),
          home: HomeShell(viewModel: viewModel),
        );
      },
    );
  }
}
