import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../view_models/ojt_view_model.dart';
import '../attendance/attendance_view.dart';
import '../progress/progress_view.dart';
import '../reports/reports_view.dart';
import '../settings/settings_view.dart';
import '../today/today_view.dart';

/// Root 5-tab minimalist shell (`Home`, `Attendance`, `Progress`, `Reports`, `Settings`).
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.viewModel});

  final OjtViewModel viewModel;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;

  static const List<_NavTabSpec> _tabs = <_NavTabSpec>[
    _NavTabSpec(
      label: 'Home',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    _NavTabSpec(
      label: 'Attendance',
      icon: Icons.schedule_outlined,
      activeIcon: Icons.schedule_rounded,
    ),
    _NavTabSpec(
      label: 'Progress',
      icon: Icons.article_outlined,
      activeIcon: Icons.article_rounded,
    ),
    _NavTabSpec(
      label: 'Reports',
      icon: Icons.description_outlined,
      activeIcon: Icons.description_rounded,
    ),
    _NavTabSpec(
      label: 'Settings',
      icon: Icons.tune_outlined,
      activeIcon: Icons.tune_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        if (widget.viewModel.isLoading) {
          return Scaffold(
            backgroundColor: p.background,
            body: Center(
              child: CircularProgressIndicator(color: p.accentDark),
            ),
          );
        }

        final pages = <Widget>[
          TodayView(viewModel: widget.viewModel),
          AttendanceView(viewModel: widget.viewModel),
          ProgressView(viewModel: widget.viewModel),
          ReportsView(viewModel: widget.viewModel),
          SettingsView(viewModel: widget.viewModel),
        ];

        return Scaffold(
          backgroundColor: p.background,
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: IndexedStack(
                index: _selectedIndex,
                children: pages,
              ),
            ),
          ),
          bottomNavigationBar: _MinimalBottomNavBar(
            tabs: _tabs,
            selectedIndex: _selectedIndex,
            onSelected: (idx) => setState(() => _selectedIndex = idx),
          ),
        );
      },
    );
  }
}

class _NavTabSpec {
  const _NavTabSpec({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

class _MinimalBottomNavBar extends StatelessWidget {
  const _MinimalBottomNavBar({
    required this.tabs,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<_NavTabSpec> tabs;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.background,
        border: Border(
          top: BorderSide(color: p.border, width: 1),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1.0,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: List<Widget>.generate(tabs.length, (index) {
                  final tab = tabs[index];
                  final isActive = index == selectedIndex;
                  final fgColor = isActive ? p.accentDark : p.textTertiary;

                  return Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelected(index),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            isActive ? tab.activeIcon : tab.icon,
                            size: 22,
                            color: fgColor,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            tab.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              fontSize: 11,
                              fontWeight:
                                  isActive ? FontWeight.w600 : FontWeight.w500,
                              color: fgColor,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            width: 4,
                            height: 4,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isActive ? p.accent : Colors.transparent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
