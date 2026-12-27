import 'dart:typed_data';

import '../../domain/models/attendance_entry.dart';
import '../../domain/models/export_document.dart';
import '../../domain/models/holiday_entry.dart';
import '../../domain/models/ojt_settings.dart';
import '../../domain/models/weekly_progress_entry.dart';
import '../../domain/services/hours_calculator.dart';
import '../../domain/services/ph_holiday_calendar.dart';
import '../../domain/services/week_organizer.dart';
import '../services/database_service.dart';
import '../services/docx_export_service.dart';
import '../services/pdf_export_service.dart';
import '../services/settings_service.dart';

/// Single source of truth coordinating SQLite storage, settings, calendar
/// lookup, hour calculations, and Folio PDF/DOCX exports.
class OjtRepository {
  OjtRepository({
    DatabaseService? databaseService,
    SettingsService? settingsService,
    PdfExportService? pdfExportService,
    DocxExportService? docxExportService,
  })  : _db = databaseService ?? DatabaseService(),
        _settingsService = settingsService ?? SettingsService(),
        _pdfExportService = pdfExportService ?? const PdfExportService(),
        _docxExportService =
            docxExportService ?? const DocxExportService();

  final DatabaseService _db;
  final SettingsService _settingsService;
  final PdfExportService _pdfExportService;
  final DocxExportService _docxExportService;

  Future<OjtSettings> loadSettings() => _settingsService.loadSettings();
  Future<void> saveSettings(OjtSettings settings) =>
      _settingsService.saveSettings(settings);

  Future<Map<String, AttendanceEntry>> loadAllAttendance() =>
      _db.loadAllAttendance();

  Future<void> saveAttendance(AttendanceEntry entry) =>
      _db.upsertAttendance(entry);

  Future<void> deleteAttendance(String dateKey) =>
      _db.deleteAttendance(dateKey);

  Future<Map<String, WeeklyProgressEntry>> loadAllProgress() =>
      _db.loadAllProgress();

  Future<void> saveProgress(WeeklyProgressEntry entry) =>
      _db.upsertProgress(entry);

  Future<void> deleteProgress(String dateKey) => _db.deleteProgress(dateKey);

  Future<Map<String, HolidayEntry>> loadCustomHolidays() =>
      _db.loadCustomHolidays();

  Future<void> saveCustomHoliday(HolidayEntry entry) =>
      _db.upsertCustomHoliday(entry);

  Future<void> deleteCustomHoliday(String dateKey) =>
      _db.deleteCustomHoliday(dateKey);

  Future<Map<String, SavedExportDraft>> loadAllExportDrafts() =>
      _db.loadAllExportDrafts();

  Future<void> saveExportDraft(SavedExportDraft draft) =>
      _db.upsertExportDraft(draft);

  Future<void> deleteExportDraft(String draftKey) =>
      _db.deleteExportDraft(draftKey);

  Future<void> restoreAllData({
    required OjtSettings settings,
    required List<AttendanceEntry> attendance,
    required List<WeeklyProgressEntry> progress,
    required List<HolidayEntry> customHolidays,
    List<SavedExportDraft> exportDrafts = const <SavedExportDraft>[],
  }) async {
    await _db.replaceAllData(
      attendance: attendance,
      progress: progress,
      customHolidays: customHolidays,
      exportDrafts: exportDrafts,
    );
    await _settingsService.saveSettings(settings);
  }

  HolidayEntry? lookupHoliday(
    DateTime date,
    Map<String, HolidayEntry> customHolidays,
  ) {
    return PhHolidayCalendar.lookup(date, customHolidays: customHolidays);
  }

  double? computeHours(AttendanceEntry entry, OjtSettings settings) {
    return HoursCalculator.computeDecimalHours(entry, settings);
  }

  Future<Uint8List> exportDailyAttendancePdf({
    required OjtSettings settings,
    required OjtTwoWeekPair pair,
    required Map<String, AttendanceEntry> attendanceMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
    DateTime? periodStartOverride,
    DateTime? periodEndOverride,
  }) {
    return _pdfExportService.buildDailyAttendancePdf(
      settings: settings,
      pair: pair,
      attendanceMap: attendanceMap,
      customHolidays: customHolidays,
      periodStartOverride: periodStartOverride,
      periodEndOverride: periodEndOverride,
    );
  }

  Future<Uint8List> exportWeeklyProgressPdf({
    required OjtSettings settings,
    required OjtWeekRange week,
    required Map<String, WeeklyProgressEntry> progressMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
    DateTime? periodStartOverride,
    DateTime? periodEndOverride,
  }) {
    return _pdfExportService.buildWeeklyProgressPdf(
      settings: settings,
      week: week,
      progressMap: progressMap,
      customHolidays: customHolidays,
      periodStartOverride: periodStartOverride,
      periodEndOverride: periodEndOverride,
    );
  }

  Future<Uint8List> exportCompiledDailyAttendancePdf({
    required OjtSettings settings,
    required List<OjtTwoWeekPair> pairs,
    required Map<String, AttendanceEntry> attendanceMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
  }) {
    return _pdfExportService.buildCompiledDailyAttendancePdf(
      settings: settings,
      pairs: pairs,
      attendanceMap: attendanceMap,
      customHolidays: customHolidays,
    );
  }

  Future<Uint8List> exportCompiledWeeklyProgressPdf({
    required OjtSettings settings,
    required List<OjtWeekRange> weeks,
    required Map<String, WeeklyProgressEntry> progressMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
  }) {
    return _pdfExportService.buildCompiledWeeklyProgressPdf(
      settings: settings,
      weeks: weeks,
      progressMap: progressMap,
      customHolidays: customHolidays,
    );
  }

  Future<Uint8List> exportPdfFromDocument({
    required ExportDocument document,
    required OjtSettings settings,
    Uint8List? leftLogoBytes,
    Uint8List? rightLogoBytes,
    Uint8List? combinedHeaderBytes,
    bool loadAssetLogos = true,
  }) {
    return _pdfExportService.buildPdfFromDocument(
      document: document,
      settings: settings,
      leftLogoBytes: leftLogoBytes,
      rightLogoBytes: rightLogoBytes,
      combinedHeaderBytes: combinedHeaderBytes,
      loadAssetLogos: loadAssetLogos,
    );
  }

  Future<Uint8List> exportDocxFromDocument({
    required ExportDocument document,
    required OjtSettings settings,
    Uint8List? leftLogoBytes,
    Uint8List? rightLogoBytes,
    Uint8List? combinedHeaderBytes,
    bool loadAssetLogos = true,
  }) {
    return _docxExportService.buildDocxFromDocument(
      document: document,
      settings: settings,
      leftLogoBytes: leftLogoBytes,
      rightLogoBytes: rightLogoBytes,
      combinedHeaderBytes: combinedHeaderBytes,
      loadAssetLogos: loadAssetLogos,
    );
  }

  Future<Uint8List> exportDailyAttendanceDocx({
    required OjtSettings settings,
    required OjtTwoWeekPair pair,
    required Map<String, AttendanceEntry> attendanceMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
    DateTime? periodStartOverride,
    DateTime? periodEndOverride,
    Uint8List? leftLogoBytes,
    Uint8List? rightLogoBytes,
    Uint8List? combinedHeaderBytes,
    bool loadAssetLogos = true,
  }) {
    return _docxExportService.buildDailyAttendanceDocx(
      settings: settings,
      pair: pair,
      attendanceMap: attendanceMap,
      customHolidays: customHolidays,
      periodStartOverride: periodStartOverride,
      periodEndOverride: periodEndOverride,
      leftLogoBytes: leftLogoBytes,
      rightLogoBytes: rightLogoBytes,
      combinedHeaderBytes: combinedHeaderBytes,
      loadAssetLogos: loadAssetLogos,
    );
  }

  Future<Uint8List> exportWeeklyProgressDocx({
    required OjtSettings settings,
    required OjtWeekRange week,
    required Map<String, WeeklyProgressEntry> progressMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
    DateTime? periodStartOverride,
    DateTime? periodEndOverride,
    Uint8List? leftLogoBytes,
    Uint8List? rightLogoBytes,
    Uint8List? combinedHeaderBytes,
    bool loadAssetLogos = true,
  }) {
    return _docxExportService.buildWeeklyProgressDocx(
      settings: settings,
      week: week,
      progressMap: progressMap,
      customHolidays: customHolidays,
      periodStartOverride: periodStartOverride,
      periodEndOverride: periodEndOverride,
      leftLogoBytes: leftLogoBytes,
      rightLogoBytes: rightLogoBytes,
      combinedHeaderBytes: combinedHeaderBytes,
      loadAssetLogos: loadAssetLogos,
    );
  }

  Future<Uint8List> exportCompiledDailyAttendanceDocx({
    required OjtSettings settings,
    required List<OjtTwoWeekPair> pairs,
    required Map<String, AttendanceEntry> attendanceMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
    Uint8List? leftLogoBytes,
    Uint8List? rightLogoBytes,
    Uint8List? combinedHeaderBytes,
    bool loadAssetLogos = true,
  }) {
    return _docxExportService.buildCompiledDailyAttendanceDocx(
      settings: settings,
      pairs: pairs,
      attendanceMap: attendanceMap,
      customHolidays: customHolidays,
      leftLogoBytes: leftLogoBytes,
      rightLogoBytes: rightLogoBytes,
      combinedHeaderBytes: combinedHeaderBytes,
      loadAssetLogos: loadAssetLogos,
    );
  }

  Future<Uint8List> exportCompiledWeeklyProgressDocx({
    required OjtSettings settings,
    required List<OjtWeekRange> weeks,
    required Map<String, WeeklyProgressEntry> progressMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
    Uint8List? leftLogoBytes,
    Uint8List? rightLogoBytes,
    Uint8List? combinedHeaderBytes,
    bool loadAssetLogos = true,
  }) {
    return _docxExportService.buildCompiledWeeklyProgressDocx(
      settings: settings,
      weeks: weeks,
      progressMap: progressMap,
      customHolidays: customHolidays,
      leftLogoBytes: leftLogoBytes,
      rightLogoBytes: rightLogoBytes,
      combinedHeaderBytes: combinedHeaderBytes,
      loadAssetLogos: loadAssetLogos,
    );
  }
}
