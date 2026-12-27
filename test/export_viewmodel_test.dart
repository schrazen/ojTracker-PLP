import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ojt_tracker/data/repositories/ojt_repository.dart';
import 'package:ojt_tracker/data/services/notification_service.dart';
import 'package:ojt_tracker/data/services/simple_zip_encoder.dart';
import 'package:ojt_tracker/domain/models/attendance_entry.dart';
import 'package:ojt_tracker/domain/models/export_document.dart';
import 'package:ojt_tracker/domain/models/holiday_entry.dart';
import 'package:ojt_tracker/domain/models/ojt_settings.dart';
import 'package:ojt_tracker/domain/models/weekly_progress_entry.dart';
import 'package:ojt_tracker/ui/view_models/ojt_view_model.dart';

class _InMemoryRepo extends OjtRepository {
  OjtSettings _settings = const OjtSettings(
    familyName: 'Dela Cruz',
    givenName: 'Juan',
    ojtStartDate: '2026-12-01',
  );
  final Map<String, AttendanceEntry> _attendance = <String, AttendanceEntry>{};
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
  test('OjtViewModel manages detached export drafts, reusable template, PDF/DOCX exports, and backup restore', () async {
    final repo = _InMemoryRepo();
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
    expect(vm.totalRenderedHours, 8.0);

    // Build editable document & modify it WITHOUT affecting tracked attendance logs
    final autoDoc = vm.buildDailyAttendanceDocument(pairIndex: 1);
    final editedSheet = autoDoc.sheets.first.copyWith(
      documentTitle: 'EDITED EXPORT TITLE',
      autoCalculateTotalHours: false,
      totalHoursOverride: '99.0',
    );
    final editedDoc = autoDoc.copyWith(sheets: <ExportSheet>[editedSheet]);

    await vm.saveExportDraft(editedDoc);
    expect(vm.hasExportDraft(OjtViewModel.attendanceDraftKey(1)), isTrue);
    expect(vm.getExportDraftDocument(OjtViewModel.attendanceDraftKey(1))?.sheets.first.documentTitle, 'EDITED EXPORT TITLE');
    // Tracked SQLite log remains untouched!
    expect(vm.totalRenderedHours, 8.0);

    // Export both PDF and DOCX from the customized document
    final pdfBytes = await vm.buildPdfFromDocument(editedDoc, loadAssetLogos: false);
    expect(ascii.decode(pdfBytes.sublist(0, 5)), '%PDF-');

    final docxBytes = await vm.buildDocxFromDocument(editedDoc, loadAssetLogos: false);
    final entries = SimpleZipReader.extractEntries(docxBytes);
    expect(utf8.decode(entries['word/document.xml']!), contains('EDITED EXPORT TITLE'));

    // Save & reset text summary draft
    await vm.saveTextSummaryDraft('Custom summary text');
    expect(vm.getTextSummaryDraft(), 'Custom summary text');

    // Save reusable template
    await vm.saveExportTemplate(editedDoc.extractTemplate());
    expect(vm.settings.exportTemplate?.customAttendanceTitle, 'EDITED EXPORT TITLE');

    // Backup & Restore preserves drafts and template
    final backupJson = vm.exportBackupJson();
    await vm.deleteExportDraft(OjtViewModel.attendanceDraftKey(1));
    await vm.resetExportTemplate();
    expect(vm.hasExportDraft(OjtViewModel.attendanceDraftKey(1)), isFalse);
    expect(vm.settings.exportTemplate, isNull);

    final bundle = vm.parseBackupJson(backupJson);
    await vm.restoreFromBackup(bundle);
    expect(vm.hasExportDraft(OjtViewModel.attendanceDraftKey(1)), isTrue);
    expect(vm.getTextSummaryDraft(), 'Custom summary text');
    expect(vm.settings.exportTemplate?.customAttendanceTitle, 'EDITED EXPORT TITLE');
  });
}
