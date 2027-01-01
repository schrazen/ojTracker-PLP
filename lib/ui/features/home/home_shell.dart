import 'dart:async';

import 'package:flutter/material.dart';

import '../../../data/services/app_icon_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/pixel_cat_loader.dart';
import '../../view_models/ojt_view_model.dart';
import '../attendance/attendance_view.dart';
import '../progress/progress_view.dart';
import '../reports/reports_view.dart';
import '../settings/settings_view.dart';
import '../today/today_view.dart';

/// Root 5-tab minimalist shell (`Home`, `Attendance`, `Progress`, `Reports`, `Settings`).
class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.viewModel,
    this.minSplashDuration = Duration.zero,
  });

  final OjtViewModel viewModel;
  final Duration minSplashDuration;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _selectedIndex = 0;
  DateTime? _pendingProgressDate;
  late bool _splashHoldActive;
  Timer? _splashTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _splashHoldActive = widget.minSplashDuration > Duration.zero;
    if (_splashHoldActive) {
      _splashTimer = Timer(widget.minSplashDuration, () {
        if (mounted) {
          setState(() => _splashHoldActive = false);
        }
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _splashTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.paused || widget.viewModel.isLoading) return;
    // An open sheet, dialog, or editor may hold unsaved text, and Android may
    // close the app when its icon changes. Wait for a later exit instead.
    if (Navigator.of(context).canPop()) return;
    const AppIconService().apply(widget.viewModel.settings.themePreset);
  }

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
        final showSplash = widget.viewModel.isLoading || _splashHoldActive;
        final Widget content;
        if (showSplash) {
          content = const AppStartupSplash(key: ValueKey<bool>(true));
        } else {
          final pages = <Widget>[
            TodayView(
              viewModel: widget.viewModel,
              onOpenProgressForDate: (date) {
                setState(() {
                  _pendingProgressDate = date;
                  _selectedIndex = 2;
                });
              },
            ),
            AttendanceView(viewModel: widget.viewModel),
            ProgressView(
              viewModel: widget.viewModel,
              pendingOpenDate: _pendingProgressDate,
              onPendingOpenDateHandled: () {
                if (mounted && _pendingProgressDate != null) {
                  setState(() => _pendingProgressDate = null);
                }
              },
            ),
            ReportsView(viewModel: widget.viewModel),
            SettingsView(viewModel: widget.viewModel),
          ];

          content = Scaffold(
            key: const ValueKey<bool>(false),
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
        }

        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: content,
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
