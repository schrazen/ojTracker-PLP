import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ojt_tracker/data/repositories/ojt_repository.dart';
import 'package:ojt_tracker/data/services/notification_service.dart';
import 'package:ojt_tracker/domain/models/attendance_entry.dart';
import 'package:ojt_tracker/domain/models/export_document.dart';
import 'package:ojt_tracker/domain/models/holiday_entry.dart';
import 'package:ojt_tracker/domain/models/ojt_settings.dart';
import 'package:ojt_tracker/domain/models/weekly_progress_entry.dart';
import 'package:ojt_tracker/ui/core/theme/app_theme.dart';
import 'package:ojt_tracker/ui/features/reports/export_editor_screen.dart';
import 'package:ojt_tracker/ui/features/reports/reports_view.dart';
import 'package:ojt_tracker/ui/features/reports/text_summary_editor_sheet.dart';
import 'package:ojt_tracker/ui/view_models/ojt_view_model.dart';

class _InMemoryReportsRepo extends OjtRepository {
  OjtSettings _settings = const OjtSettings(
    familyName: 'Santos',
    givenName: 'Maria',
    ojtStartDate: '2026-12-01',
  );
  final Map<String, AttendanceEntry> _attendance = <String, AttendanceEntry>{
    '2026-12-01': const AttendanceEntry(
      dateKey: '2026-12-01',
      timeInMinutes: 480,
      timeOutMinutes: 1020,
    ),
  };
  final Map<String, WeeklyProgressEntry> _progress =
      <String, WeeklyProgressEntry>{};
  final Map<String, HolidayEntry> _holidays = <String, HolidayEntry>{};
  final Map<String, SavedExportDraft> _drafts = <String, SavedExportDraft>{};

  @override
  Future<OjtSettings> loadSettings() async => _settings;

  @override
  Future<void> saveSettings(OjtSettings settings) async => _settings = settings;

  @override
  Future<Map<String, AttendanceEntry>> loadAllAttendance() async =>
      Map<String, AttendanceEntry>.from(_attendance);

  @override
  Future<void> saveAttendance(AttendanceEntry entry) async =>
      _attendance[entry.dateKey] = entry;

  @override
  Future<void> deleteAttendance(String dateKey) async =>
      _attendance.remove(dateKey);

  @override
  Future<Map<String, WeeklyProgressEntry>> loadAllProgress() async =>
      Map<String, WeeklyProgressEntry>.from(_progress);

  @override
  Future<void> saveProgress(WeeklyProgressEntry entry) async =>
      _progress[entry.dateKey] = entry;

  @override
  Future<void> deleteProgress(String dateKey) async =>
      _progress.remove(dateKey);

  @override
  Future<Map<String, HolidayEntry>> loadCustomHolidays() async =>
      Map<String, HolidayEntry>.from(_holidays);

  @override
  Future<void> saveCustomHoliday(HolidayEntry entry) async =>
      _holidays[entry.dateKey] = entry;

  @override
  Future<void> deleteCustomHoliday(String dateKey) async =>
      _holidays.remove(dateKey);

  @override
  Future<Map<String, SavedExportDraft>> loadAllExportDrafts() async =>
      Map<String, SavedExportDraft>.from(_drafts);

  @override
  Future<void> saveExportDraft(SavedExportDraft draft) async =>
      _drafts[draft.draftKey] = draft;

  @override
  Future<void> deleteExportDraft(String draftKey) async =>
      _drafts.remove(draftKey);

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
    _drafts
      ..clear()
      ..addEntries(exportDrafts.map((e) => MapEntry(e.draftKey, e)));
  }
}

void main() {
  testWidgets('ReportsView opens ExportEditorScreen, saves detached draft, and opens TextSummaryEditorSheet',
      (WidgetTester tester) async {
    final vm = OjtViewModel(
      repository: _InMemoryReportsRepo(),
      notificationService: NotificationService.disabled(),
    );
    await vm.initialize();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AnimatedBuilder(
            animation: vm,
            builder: (context, _) => ReportsView(viewModel: vm),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scrollable = find.byType(Scrollable).first;

    // Daily Attendance card exposes Customize & Word (.docx) alongside Preview & Export PDF
    await tester.scrollUntilVisible(
      find.text('Customize').first,
      200,
      scrollable: scrollable,
    );
    await tester.pump();
    expect(find.text('Word (.docx)'), findsWidgets);
    expect(find.text('Preview'), findsWidgets);
    expect(find.text('Export PDF'), findsWidgets);

    // Open ExportEditorScreen, save a detached draft, and return to ReportsView
    await tester.tap(find.text('Customize').first);
    await tester.pumpAndSettle();
    expect(find.byType(ExportEditorScreen), findsOneWidget);
    expect(find.text('Customize Export'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    await tester.pageBack();
    await tester.pumpAndSettle();

    // Saved draft badge appears and tracked OJT hours are untouched
    expect(find.textContaining('Saved Draft'), findsWidgets);
    expect(vm.totalRenderedHours, 8.0);

    // Quick Export Text Summary offers Edit Summary modal
    await tester.scrollUntilVisible(
      find.text('Edit Summary'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.tap(find.text('Edit Summary'));
    await tester.pumpAndSettle();
    expect(find.byType(TextSummaryEditorSheet), findsOneWidget);
  });
}
