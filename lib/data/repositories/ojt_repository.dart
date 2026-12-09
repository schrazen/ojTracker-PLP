import 'dart:typed_data';

import '../../domain/models/attendance_entry.dart';
import '../../domain/models/holiday_entry.dart';
import '../../domain/models/ojt_settings.dart';
import '../../domain/models/weekly_progress_entry.dart';
import '../../domain/services/hours_calculator.dart';
import '../../domain/services/ph_holiday_calendar.dart';
import '../../domain/services/week_organizer.dart';
import '../services/database_service.dart';
import '../services/pdf_export_service.dart';
import '../services/settings_service.dart';

/// Single source of truth coordinating SQLite storage, settings, calendar
/// lookup, hour calculations, and Folio PDF exports.
class OjtRepository {
  OjtRepository({
    DatabaseService? databaseService,
    SettingsService? settingsService,
    PdfExportService? pdfExportService,
  })  : _db = databaseService ?? DatabaseService(),
        _settingsService = settingsService ?? SettingsService(),
        _pdfExportService = pdfExportService ?? const PdfExportService();

  final DatabaseService _db;
  final SettingsService _settingsService;
  final PdfExportService _pdfExportService;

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
}
