import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:ojt_tracker/data/repositories/ojt_repository.dart';
import 'package:ojt_tracker/data/services/notification_service.dart';
import 'package:ojt_tracker/domain/models/attendance_entry.dart';
import 'package:ojt_tracker/domain/models/export_document.dart';
import 'package:ojt_tracker/domain/models/holiday_entry.dart';
import 'package:ojt_tracker/domain/models/ojt_settings.dart';
import 'package:ojt_tracker/domain/models/weekly_progress_entry.dart';
import 'package:ojt_tracker/domain/services/backup_service.dart';
import 'package:ojt_tracker/domain/services/ph_holiday_calendar.dart';
import 'package:ojt_tracker/domain/services/week_organizer.dart';
import 'package:ojt_tracker/main.dart';
import 'package:ojt_tracker/ui/core/theme/app_theme.dart';
import 'package:ojt_tracker/ui/core/widgets/pixel_cat_loader.dart';
import 'package:ojt_tracker/ui/features/attendance/attendance_editor_sheet.dart';
import 'package:ojt_tracker/ui/features/attendance/attendance_view.dart';
import 'package:ojt_tracker/ui/features/reports/export_editor_screen.dart';
import 'package:ojt_tracker/ui/features/reports/reports_view.dart';
import 'package:ojt_tracker/ui/features/reports/text_summary_editor_sheet.dart';
import 'package:ojt_tracker/ui/features/settings/settings_view.dart';
import 'package:ojt_tracker/ui/view_models/ojt_view_model.dart';

class _InMemoryOjtRepository extends OjtRepository {
  OjtSettings _settings = const OjtSettings();
  final Map<String, AttendanceEntry> _attendance = <String, AttendanceEntry>{};
  final Map<String, WeeklyProgressEntry> _progress =
      <String, WeeklyProgressEntry>{};
  final Map<String, HolidayEntry> _holidays = <String, HolidayEntry>{};
  final Map<String, SavedExportDraft> _exportDrafts =
      <String, SavedExportDraft>{};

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

  @override
  Future<Map<String, SavedExportDraft>> loadAllExportDrafts() async =>
      Map<String, SavedExportDraft>.from(_exportDrafts);

  @override
  Future<void> saveExportDraft(SavedExportDraft draft) async {
    _exportDrafts[draft.draftKey] = draft;
  }

  @override
  Future<void> deleteExportDraft(String draftKey) async {
    _exportDrafts.remove(draftKey);
  }

  @override
  Future<void> restoreAllData({
    required OjtSettings settings,
    required List<AttendanceEntry> attendance,
    required List<WeeklyProgressEntry> progress,
    required List<HolidayEntry> customHolidays,
    List<SavedExportDraft> exportDrafts = const <SavedExportDraft>[],
  }) async {
    _settings = settings;
    _attendance
      ..clear()
      ..addEntries(attendance.map((e) => MapEntry(e.dateKey, e)));
    _progress
      ..clear()
      ..addEntries(progress.map((e) => MapEntry(e.dateKey, e)));
    _holidays
      ..clear()
      ..addEntries(customHolidays.map((e) => MapEntry(e.dateKey, e)));
    _exportDrafts
      ..clear()
      ..addEntries(exportDrafts.map((e) => MapEntry(e.draftKey, e)));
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

    // On a holiday the banner pushes these below the visible area.
    for (final text in <String>['Time Out', 'Adjust Times or Day Status']) {
      await tester.scrollUntilVisible(
        find.text(text),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(text), findsOneWidget);
    }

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
      find.text('Strict Exact-Time Reminders'),
      250,
      scrollable: settingsScroll,
    );
    expect(tester.takeException(), isNull);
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
      find.text('APP & UPDATES'),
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

    await tester.tap(find.text('Reports'));
    await tester.pump();
    final reportsScroll = find
        .descendant(
          of: find.byType(ReportsView),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('FULL OJT COMPILATION'),
      250,
      scrollable: reportsScroll,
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

    // Verify AttendanceView updates immediately when ojtStartDate changes.
    // AttendanceView opens on the weeks around today, so these dates are relative
    // to today. Unlogged holidays stay listed so any of them can be a holiday.
    final thisMonday = WeekOrganizer.startOfWeekMonday(DateTime.now());
    DateTime fromMonday(int days) =>
        DateTime(thisMonday.year, thisMonday.month, thisMonday.day + days);
    String label(DateTime date) => DateFormat('MMM d, yyyy').format(date);
    final lastMonday = fromMonday(-7);
    final lastWednesday = fromMonday(-5);
    final lastThursday = fromMonday(-4);
    final lastThursdayKey = PhHolidayCalendar.toDateKey(lastThursday);

    await vm.updateSettings(
      vm.settings.copyWith(
        ojtStartDate: PhHolidayCalendar.toDateKey(lastMonday),
        includeUnloggedHolidays: true,
      ),
    );
    await tester.pumpWidget(OjtTrackerApp(viewModel: vm));
    await tester.pump();
    await tester.tap(find.text('Attendance'));
    await tester.pump();
    expect(find.byType(AttendanceView), findsOneWidget);
    expect(find.textContaining(label(lastMonday)), findsOneWidget);

    await vm.updateSettings(
      vm.settings.copyWith(
        ojtStartDate: PhHolidayCalendar.toDateKey(thisMonday),
      ),
    );
    await tester.pump();
    expect(find.textContaining(label(lastMonday)), findsNothing);
    expect(find.textContaining(label(thisMonday)), findsOneWidget);

    // Refresh reloads persisted changes without triggering loading splash
    await repo.saveSettings(
      vm.settings.copyWith(ojtStartDate: lastThursdayKey),
    );
    await vm.refresh();
    await tester.pump();
    expect(vm.isLoading, isFalse);
    expect(find.textContaining(label(lastWednesday)), findsNothing);
    expect(find.textContaining(label(lastThursday)), findsOneWidget);

    // Removing a specific day deletes its log and hides it from Attendance
    await vm.removeDayFromSchedule(lastThursdayKey);
    await tester.pump();
    expect(vm.settings.excludedDates, contains(lastThursdayKey));
    expect(find.textContaining(label(lastThursday)), findsNothing);

    // Restoring the date brings it back cleanly
    await vm.removeExcludedDate(lastThursdayKey);
    await tester.pump();
    expect(find.textContaining(label(lastThursday)), findsOneWidget);
  });

  testWidgets('Goal forecast sheet, duty chips, and Paste Backup restore work end-to-end',
      (WidgetTester tester) async {
    final repo = _InMemoryOjtRepository();
    final vm = OjtViewModel(
      repository: repo,
      notificationService: NotificationService.disabled(),
    );
    await vm.initialize();

    await tester.pumpWidget(OjtTrackerApp(viewModel: vm));
    await tester.pump();

    // 1. Scroll Goal card solidly into view, inspect forecast text, and tap to open Completion Planner
    await tester.scrollUntilVisible(
      find.text('Lunch Break Deduction (1 hr)'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.textContaining('Est. finish:'), findsOneWidget);

    await tester.tap(find.textContaining('Est. finish:'));
    await tester.pumpAndSettle();
    expect(find.text('Completion Planner'), findsOneWidget);
    expect(find.text('+1h OT'), findsOneWidget);

    await tester.tap(find.text('+1h OT'));
    await tester.pump();
    expect(find.text('Apply +1h as Default Daily OT'), findsOneWidget);

    await tester.tap(find.text('Apply +1h as Default Daily OT'));
    await tester.pumpAndSettle();
    expect(vm.settings.defaultPlannedOtMinutes, 60);

    // 2. Time-In then Time-Out shows snackbar with Log Duties -> opens Progress editor + Quick Duty Chips
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 600));
    await tester.pump();
    final now = DateTime.now();
    final todayFloor = DateTime(now.year, now.month, now.day, 0, 1);
    final testTimeIn = now.difference(todayFloor).inMinutes >= 120
        ? now.subtract(const Duration(hours: 2))
        : todayFloor;
    await vm.timeInNow(testTimeIn);
    await tester.pump();

    final timeOutFinder = find.text('Time Out');
    await tester.tap(timeOutFinder);
    await tester.pumpAndSettle();

    // Accept the Time Guard dialog if prompted (depends on local clock vs default 8am-5pm)
    final guardDialog = find.byType(AlertDialog);
    if (guardDialog.evaluate().isNotEmpty) {
      await tester.tap(
        find.descendant(of: guardDialog, matching: find.byType(FilledButton)).last,
      );
      await tester.pumpAndSettle();
    }

    expect(find.text('Log Duties'), findsOneWidget);
    await tester.tap(find.text('Log Duties'));
    await tester.pumpAndSettle();

    // Editor opens automatically with QUICK DUTY CHIPS
    expect(find.text('WEEKLY PROGRESS ENTRY'), findsOneWidget);
    expect(find.text('QUICK DUTY CHIPS'), findsOneWidget);

    await tester.tap(find.text('+ Save Chip'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Duty template'),
      'Monitored ticketing queue',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(vm.settings.savedDutySnippets, <String>['Monitored ticketing queue']);
    await tester.tap(find.text('+ Monitored ticketing queue'));
    await tester.pump();
    await tester.tap(find.text('Save Progress'));
    await tester.pumpAndSettle();

    final todayKey = PhHolidayCalendar.toDateKey(DateTime.now());
    expect(
      vm.progressMap[todayKey]?.duties,
      contains('Monitored ticketing queue'),
    );

    // 3. Settings: Ongoing On Duty Notification toggle + Paste Backup JSON restore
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
      find.text('Ongoing "On Duty" Notification'),
      100,
      scrollable: settingsScroll,
    );
    expect(find.text('Ongoing "On Duty" Notification'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('BACKUP & RESTORE'),
      250,
      scrollable: settingsScroll,
    );
    expect(find.text('BACKUP & RESTORE'), findsOneWidget);

    final backupJson = BackupService.encodeBackupJson(
      settings: const OjtSettings(
        givenName: 'Maria',
        familyName: 'Santos',
        ojtStartDate: '2026-12-07',
      ),
      attendanceMap: const <String, AttendanceEntry>{
        '2026-12-07': AttendanceEntry(
          dateKey: '2026-12-07',
          status: AttendanceStatus.present,
          manualHoursOverride: 8.0,
        ),
      },
      progressMap: const <String, WeeklyProgressEntry>{},
      customHolidays: const <String, HolidayEntry>{},
    );

    await tester.scrollUntilVisible(
      find.text('Reset Settings to Defaults'),
      250,
      scrollable: settingsScroll,
    );
    await tester.pump();
    expect(find.text('APP & UPDATES'), findsOneWidget);
    expect(find.text('Check for Updates'), findsOneWidget);

    await tester.tap(find.text('Paste Backup JSON'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Backup JSON'),
      backupJson,
    );
    await tester.tap(find.text('Validate'));
    await tester.pumpAndSettle();

    expect(find.text('Restore Backup?'), findsOneWidget);
    expect(find.textContaining('Santos Maria'), findsOneWidget);
    await tester.tap(find.text('Restore Backup'));
    await tester.pumpAndSettle();

    expect(vm.settings.givenName, 'Maria');
    expect(vm.totalRenderedHours, 8.0);

    // 4. Reports tab shows Full OJT Compilation section
    await tester.tap(find.text('Reports'));
    await tester.pump();
    final reportsScroll = find
        .descendant(
          of: find.byType(ReportsView),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('All Weekly Progress (Compiled PDF)'),
      250,
      scrollable: reportsScroll,
    );
    expect(find.text('FULL OJT COMPILATION'), findsOneWidget);
    expect(find.text('All Daily Attendance (Compiled PDF)'), findsOneWidget);
    expect(find.text('All Weekly Progress (Compiled PDF)'), findsOneWidget);
  });

  testWidgets('2x OT pill and Early Time-Out target choice dialog work properly',
      (WidgetTester tester) async {
    final repo = _InMemoryOjtRepository();
    final vm = OjtViewModel(
      repository: repo,
      notificationService: NotificationService.disabled(),
    );
    await vm.initialize();

    final now = DateTime.now();
    // Set shift far enough ahead so current local time is guaranteed "early" (> 15 mins before target out).
    final farShiftEnd = ((now.hour * 60 + now.minute) + 180).clamp(0, 1430);
    final farShiftStart = (farShiftEnd - 540).clamp(0, 1400);
    await vm.updateSettings(
      vm.settings.copyWith(
        shiftStartMinutes: farShiftStart,
        shiftEndMinutes: farShiftEnd,
        enableTimeGuardWarnings: true,
      ),
    );

    await tester.pumpWidget(OjtTrackerApp(viewModel: vm));
    await tester.pump();

    // Tap 2x OT pill -> enables 2x OT and defaults planned OT to +2h (120m)
    await tester.scrollUntilVisible(
      find.text('OJT HOURS GOAL'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.text('2× OT'), findsOneWidget);
    await tester.tap(find.text('2× OT'));
    await tester.pump();

    expect(vm.isDoubleOtForDate(now), isTrue);
    expect(vm.effectivePlannedOtForDate(now), 120);
    expect(find.textContaining('2× OT active'), findsOneWidget);

    // Time in early and then tap Time Out -> Early Time-Out offers both Target Out and Actual options
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 600));
    await tester.pump();
    await vm.timeInNow(now);
    await tester.pump();

    await tester.tap(find.text('Time Out'));
    await tester.pumpAndSettle();

    expect(find.text('Early Time-Out Confirmation'), findsOneWidget);
    expect(find.textContaining('Log Target Out ('), findsOneWidget);
    expect(find.textContaining('Log Actual ('), findsOneWidget);

    await tester.tap(find.textContaining('Log Target Out ('));
    await tester.pumpAndSettle();

    final todayKey = PhHolidayCalendar.toDateKey(now);
    final savedEntry = vm.attendanceMap[todayKey];
    expect(savedEntry?.timeOutMinutes, isNotNull);
    // Logged times stop at 11:59 PM (1439), so an evening run cannot go past it.
    expect(
      savedEntry!.timeOutMinutes!,
      greaterThanOrEqualTo((farShiftEnd + 120).clamp(0, 1439)),
    );
  });

  testWidgets(
      'AttendanceEditorSheet preserves isDoubleOt and saves custom per-day shift overrides',
      (WidgetTester tester) async {
    final repo = _InMemoryOjtRepository();
    final vm = OjtViewModel(
      repository: repo,
      notificationService: NotificationService.disabled(),
    );
    await vm.initialize();

    final date = DateTime(2026, 12, 9);
    const dateKey = '2026-12-09';
    await vm.saveAttendance(
      const AttendanceEntry(
        dateKey: dateKey,
        status: AttendanceStatus.present,
        timeInMinutes: 540,
        timeOutMinutes: 1080,
        plannedOtMinutes: 120,
        isDoubleOt: true,
        shiftStartMinutes: 540,
        shiftEndMinutes: 1080,
        note: 'Custom day',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.fromPreset(AppThemePreset.sageCream),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showAttendanceEditorSheet(
                context: context,
                viewModel: vm,
                date: date,
              ),
              child: const Text('Open Editor'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Editor'));
    await tester.pumpAndSettle();

    expect(find.text('DAY SHIFT SCHEDULE'), findsOneWidget);
    expect(find.textContaining('Shift In: 9:00 AM'), findsOneWidget);
    expect(find.textContaining('Shift Out: 6:00 PM'), findsOneWidget);

    final saveButton = find.widgetWithText(FilledButton, 'Save');
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    final saved = vm.attendanceMap[dateKey];
    expect(saved, isNotNull);
    expect(saved!.status, AttendanceStatus.present);
    expect(saved.isDoubleOt, isTrue);
    expect(saved.plannedOtMinutes, 120);
    expect(saved.shiftStartMinutes, 540);
    expect(saved.shiftEndMinutes, 1080);
    expect(saved.timeInMinutes, 540);
    expect(saved.timeOutMinutes, 1080);
    expect(saved.note, 'Custom day');
  });

  testWidgets(
      'Reports tab exposes Customize, Word (.docx), Edit Summary and saves detached drafts',
      (WidgetTester tester) async {
    final repo = _InMemoryOjtRepository();
    final vm = OjtViewModel(
      repository: repo,
      notificationService: NotificationService.disabled(),
    );
    await vm.initialize();
    await vm.saveAttendance(
      const AttendanceEntry(
        dateKey: '2026-12-01',
        timeInMinutes: 480,
        timeOutMinutes: 1020,
      ),
    );
    final initialHours = vm.totalRenderedHours;
    expect(initialHours, 8.0);

    await tester.pumpWidget(OjtTrackerApp(viewModel: vm));
    await tester.pump();
    await tester.tap(find.text('Reports'));
    await tester.pump();

    final reportsScroll = find
        .descendant(
          of: find.byType(ReportsView),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        )
        .first;

    await tester.scrollUntilVisible(
      find.text('Customize').first,
      200,
      scrollable: reportsScroll,
    );
    await tester.pump();
    expect(find.text('Customize'), findsWidgets);
    expect(find.text('Word (.docx)'), findsWidgets);

    await tester.tap(find.text('Customize').first);
    await tester.pumpAndSettle();
    expect(find.byType(ExportEditorScreen), findsOneWidget);
    expect(find.text('Customize Export'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.textContaining('Saved Draft'), findsWidgets);
    expect(vm.totalRenderedHours, initialHours);

    await tester.scrollUntilVisible(
      find.text('Edit Summary'),
      250,
      scrollable: reportsScroll,
    );
    await tester.pump();
    expect(find.text('Edit Summary'), findsOneWidget);
    await tester.tap(find.text('Edit Summary'));
    await tester.pumpAndSettle();
    expect(find.byType(TextSummaryEditorSheet), findsOneWidget);
  });
}
