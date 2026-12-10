import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ojt_tracker/data/repositories/ojt_repository.dart';
import 'package:ojt_tracker/data/services/notification_service.dart';
import 'package:ojt_tracker/domain/models/attendance_entry.dart';
import 'package:ojt_tracker/domain/models/holiday_entry.dart';
import 'package:ojt_tracker/domain/models/ojt_settings.dart';
import 'package:ojt_tracker/domain/models/weekly_progress_entry.dart';
import 'package:ojt_tracker/main.dart';
import 'package:ojt_tracker/ui/core/widgets/pixel_cat_loader.dart';
import 'package:ojt_tracker/ui/features/attendance/attendance_view.dart';
import 'package:ojt_tracker/ui/features/settings/settings_view.dart';
import 'package:ojt_tracker/ui/view_models/ojt_view_model.dart';

class _InMemoryOjtRepository extends OjtRepository {
  OjtSettings _settings = const OjtSettings();
  final Map<String, AttendanceEntry> _attendance = <String, AttendanceEntry>{};
  final Map<String, WeeklyProgressEntry> _progress =
      <String, WeeklyProgressEntry>{};
  final Map<String, HolidayEntry> _holidays = <String, HolidayEntry>{};

  @override
  Future<OjtSettings> loadSettings() async => _settings;

  @override
  Future<void> saveSettings(OjtSettings settings) async {
    _settings = settings;
  }

  @override
  Future<Map<String, AttendanceEntry>> loadAllAttendance() async =>
      Map<String, AttendanceEntry>.from(_attendance);

  @override
  Future<void> saveAttendance(AttendanceEntry entry) async {
    _attendance[entry.dateKey] = entry;
  }

  @override
  Future<void> deleteAttendance(String dateKey) async {
    _attendance.remove(dateKey);
  }

  @override
  Future<Map<String, WeeklyProgressEntry>> loadAllProgress() async =>
      Map<String, WeeklyProgressEntry>.from(_progress);

  @override
  Future<void> saveProgress(WeeklyProgressEntry entry) async {
    _progress[entry.dateKey] = entry;
  }

  @override
  Future<void> deleteProgress(String dateKey) async {
    _progress.remove(dateKey);
  }

  @override
  Future<Map<String, HolidayEntry>> loadCustomHolidays() async =>
      Map<String, HolidayEntry>.from(_holidays);

  @override
  Future<void> saveCustomHoliday(HolidayEntry entry) async {
    _holidays[entry.dateKey] = entry;
  }

  @override
  Future<void> deleteCustomHoliday(String dateKey) async {
    _holidays.remove(dateKey);
  }
}

void main() {
  testWidgets('OjtTrackerApp renders 5-tab minimalist shell',
      (WidgetTester tester) async {
    final vm = OjtViewModel(
      repository: _InMemoryOjtRepository(),
      notificationService: NotificationService.disabled(),
    );
    await vm.initialize();

    await tester.pumpWidget(OjtTrackerApp(viewModel: vm));
    await tester.pump();

    expect(find.text('ojTracker'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Attendance'), findsOneWidget);
    expect(find.text('Progress'), findsOneWidget);
    expect(find.text('Reports'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);

    expect(find.text('Time In'), findsOneWidget);
    expect(find.text('Time Out'), findsOneWidget);
    expect(find.text('Adjust Times or Day Status'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text("TODAY'S HOURS"),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text("TODAY'S HOURS"), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('OVERTIME (OT) TARGET'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('OVERTIME (OT) TARGET'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('OJT HOURS GOAL'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('OJT HOURS GOAL'), findsOneWidget);
  });

  testWidgets('Switching themePreset updates AppTheme brightness and palette',
      (WidgetTester tester) async {
    final vm = OjtViewModel(
      repository: _InMemoryOjtRepository(),
      notificationService: NotificationService.disabled(),
    );
    await vm.initialize();

    await tester.pumpWidget(OjtTrackerApp(viewModel: vm));
    await tester.pump();

    // Tap Settings tab and verify APPEARANCE card renders all theme names.
    await tester.tap(find.text('Settings'));
    await tester.pump();

    expect(find.text('APPEARANCE'), findsOneWidget);
    expect(find.text('Sage & Cream'), findsOneWidget);
    expect(find.text('Charcoal Sage'), findsOneWidget);

    await vm.updateSettings(
      vm.settings.copyWith(themePreset: AppThemePreset.charcoalSageDark),
    );
    await tester.pump();

    final darkApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(darkApp.theme?.brightness, Brightness.dark);
    expect(darkApp.theme?.scaffoldBackgroundColor, const Color(0xFF1A1D1E));

    await vm.updateSettings(
      vm.settings.copyWith(themePreset: AppThemePreset.slateMist),
    );
    await tester.pump();

    final slateApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(slateApp.theme?.brightness, Brightness.light);
    expect(slateApp.theme?.scaffoldBackgroundColor, const Color(0xFFF8F9FA));
  });

  testWidgets('SystemUiOverlayStyle adapts status bar icons for light and dark themes',
      (WidgetTester tester) async {
    final vm = OjtViewModel(
      repository: _InMemoryOjtRepository(),
      notificationService: NotificationService.disabled(),
    );
    await vm.initialize();

    await tester.pumpWidget(OjtTrackerApp(viewModel: vm));
    await tester.pump();

    AnnotatedRegion<SystemUiOverlayStyle> rootRegion() {
      return tester
          .widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(
            find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
          )
          .first;
    }

    // Light theme -> dark status bar icons
    expect(
      rootRegion().value.statusBarIconBrightness,
      Brightness.dark,
    );
    expect(
      rootRegion().value.systemNavigationBarIconBrightness,
      Brightness.dark,
    );

    // Dark theme -> light status bar icons
    await vm.updateSettings(
      vm.settings.copyWith(themePreset: AppThemePreset.charcoalSageDark),
    );
    await tester.pump();
    expect(
      rootRegion().value.statusBarIconBrightness,
      Brightness.light,
    );
    expect(
      rootRegion().value.systemNavigationBarIconBrightness,
      Brightness.light,
    );

    // Slate & Mist (light) -> dark status bar icons
    await vm.updateSettings(
      vm.settings.copyWith(themePreset: AppThemePreset.slateMist),
    );
    await tester.pump();
    expect(
      rootRegion().value.statusBarIconBrightness,
      Brightness.dark,
    );
  });

  testWidgets('Compact 360dp phone with 1.25x text scale renders all tabs without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final vm = OjtViewModel(
      repository: _InMemoryOjtRepository(),
      notificationService: NotificationService.disabled(),
    );
    await vm.initialize();
    await vm.updateSettings(
      vm.settings.copyWith(
        notificationsEnabled: true,
        useShiftClamping: true,
        notificationMode: NotificationMode.withPreReminders,
      ),
    );

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 720),
          textScaler: TextScaler.linear(1.25),
        ),
        child: OjtTrackerApp(viewModel: vm),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull, reason: 'Exception on initial Home tab');

    // Verify all 5 tabs render without RenderFlex overflow at 360dp + 1.25x scale.
    for (final tab in <String>[
      'Attendance',
      'Progress',
      'Reports',
      'Settings',
      'Home',
    ]) {
      await tester.tap(find.text(tab));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'Exception on $tab tab');
    }

    // Scroll through Settings dropdowns and buttons at 1.25x scale.
    await tester.tap(find.text('Settings'));
    await tester.pump();
    final settingsScroll = find
        .descendant(
          of: find.byType(SettingsView),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('CALCULATION & EXPORT'),
      250,
      scrollable: settingsScroll,
    );
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('SCHEDULE & WORKDAYS'),
      250,
      scrollable: settingsScroll,
    );
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('CUSTOM HOLIDAYS'),
      250,
      scrollable: settingsScroll,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('AppStartupSplash displays PixelCatLoader and ojTracker before entering shell',
      (WidgetTester tester) async {
    expect(PixelCatLoader.frames.length, 4);
    for (final frame in PixelCatLoader.frames) {
      expect(frame.length, PixelCatLoader.gridHeight);
      for (final row in frame) {
        expect(row.length, PixelCatLoader.gridWidth);
      }
    }

    final vm = OjtViewModel(
      repository: _InMemoryOjtRepository(),
      notificationService: NotificationService.disabled(),
    );
    await vm.initialize();

    await tester.pumpWidget(
      OjtTrackerApp(
        viewModel: vm,
        minSplashDuration: const Duration(milliseconds: 1000),
      ),
    );
    await tester.pump();

    expect(find.byType(AppStartupSplash), findsOneWidget);
    expect(find.byType(PixelCatLoader), findsOneWidget);
    expect(find.text('ojTracker'), findsOneWidget);
    expect(find.text('Loading'), findsOneWidget);
    expect(find.text('Time In'), findsNothing);

    // Advance through the 4-frame walk cycle (4 FPS = 250ms per frame).
    for (int i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.takeException(), isNull);
    }

    // Complete AnimatedSwitcher transition into HomeShell.
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AppStartupSplash), findsNothing);
    expect(find.text('Time In'), findsOneWidget);
  });

  testWidgets('Full CRUD, refresh, and Week 1 start sync work consistently',
      (WidgetTester tester) async {
    final repo = _InMemoryOjtRepository();
    final vm = OjtViewModel(
      repository: repo,
      notificationService: NotificationService.disabled(),
    );
    await vm.initialize();

    // Weekly Progress CRUD (Create/Update -> Delete)
    await vm.saveWeeklyProgress(
      const WeeklyProgressEntry(
        dateKey: '2026-12-09',
        duties: <String>['Set up OJT tracker'],
      ),
    );
    expect(vm.progressMap.containsKey('2026-12-09'), isTrue);
    await vm.deleteWeeklyProgress('2026-12-09');
    expect(vm.progressMap.containsKey('2026-12-09'), isFalse);

    // Custom Holiday CRUD (Create -> Update date/name -> Delete)
    await vm.addCustomHoliday(
      const HolidayEntry(
        dateKey: '2026-12-15',
        name: 'Company Foundation Day',
        isSpecial: true,
      ),
    );
    expect(vm.customHolidays['2026-12-15']?.name, 'Company Foundation Day');
    await vm.updateCustomHoliday(
      '2026-12-15',
      const HolidayEntry(
        dateKey: '2026-12-16',
        name: 'Pasig Day',
        isSpecial: false,
      ),
    );
    expect(vm.customHolidays.containsKey('2026-12-15'), isFalse);
    expect(vm.customHolidays['2026-12-16']?.name, 'Pasig Day');
    await vm.deleteCustomHoliday('2026-12-16');
    expect(vm.customHolidays, isEmpty);

    // Setting planned OT back to 0 when unlogged removes phantom entry
    final dec7 = DateTime(2026, 12, 7);
    await vm.setTodayPlannedOt(60, dec7);
    expect(vm.attendanceMap.containsKey('2026-12-07'), isTrue);
    await vm.setTodayPlannedOt(0, dec7);
    expect(vm.attendanceMap.containsKey('2026-12-07'), isFalse);

    // Verify AttendanceView updates immediately when ojtStartDate changes from Dec 1 to Dec 9
    await tester.pumpWidget(OjtTrackerApp(viewModel: vm));
    await tester.pump();
    await tester.tap(find.text('Attendance'));
    await tester.pump();
    expect(find.byType(AttendanceView), findsOneWidget);
    expect(find.textContaining('Dec 1, 2026'), findsOneWidget);

    await vm.updateSettings(
      vm.settings.copyWith(ojtStartDate: '2026-12-09'),
    );
    await tester.pump();
    expect(find.textContaining('Dec 1, 2026'), findsNothing);
    expect(find.textContaining('Dec 9, 2026'), findsOneWidget);

    // Refresh reloads persisted changes without triggering loading splash
    await repo.saveSettings(
      vm.settings.copyWith(ojtStartDate: '2026-12-10'),
    );
    await vm.refresh();
    await tester.pump();
    expect(vm.isLoading, isFalse);
    expect(find.textContaining('Dec 9, 2026'), findsNothing);
    expect(find.textContaining('Dec 10, 2026'), findsOneWidget);

    // Removing a specific non-holiday day deletes its log and hides it from Attendance
    await vm.removeDayFromSchedule('2026-12-10');
    await tester.pump();
    expect(vm.settings.excludedDates, contains('2026-12-10'));
    expect(find.textContaining('Dec 10, 2026'), findsNothing);

    // Restoring the date brings it back cleanly
    await vm.removeExcludedDate('2026-12-10');
    await tester.pump();
    expect(find.textContaining('Dec 10, 2026'), findsOneWidget);
  });
}
