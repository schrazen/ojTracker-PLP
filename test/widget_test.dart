import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ojt_tracker/data/repositories/ojt_repository.dart';
import 'package:ojt_tracker/data/services/notification_service.dart';
import 'package:ojt_tracker/domain/models/attendance_entry.dart';
import 'package:ojt_tracker/domain/models/holiday_entry.dart';
import 'package:ojt_tracker/domain/models/ojt_settings.dart';
import 'package:ojt_tracker/domain/models/weekly_progress_entry.dart';
import 'package:ojt_tracker/main.dart';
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
}
