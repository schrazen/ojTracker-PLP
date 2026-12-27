import 'dart:convert';

import '../models/attendance_entry.dart';
import '../models/export_document.dart';
import '../models/holiday_entry.dart';
import '../models/ojt_settings.dart';
import '../models/weekly_progress_entry.dart';
import 'hours_calculator.dart';
import 'ph_holiday_calendar.dart';

/// Parsed, validated snapshot of all offline ojTracker data ready for preview
/// and restore.
class OjtBackupBundle {
  const OjtBackupBundle({
    required this.schemaVersion,
    required this.exportedAt,
    required this.settings,
    required this.attendance,
    required this.weeklyProgress,
    required this.customHolidays,
    this.exportDrafts = const <SavedExportDraft>[],
  });

  final int schemaVersion;
  final DateTime? exportedAt;
  final OjtSettings settings;
  final List<AttendanceEntry> attendance;
  final List<WeeklyProgressEntry> weeklyProgress;
  final List<HolidayEntry> customHolidays;
  final List<SavedExportDraft> exportDrafts;

  int get attendanceCount => attendance.length;
  int get progressCount => weeklyProgress.length;
  int get customHolidayCount => customHolidays.length;

  /// Total rendered decimal hours represented by [attendance] under [settings].
  double computeTotalHours() {
    double sum = 0.0;
    for (final entry in attendance) {
      final hrs = HoursCalculator.computeDecimalHours(entry, settings);
      if (hrs != null) {
        sum += hrs;
      }
    }
    return sum;
  }
}

/// Pure Dart serializer and validator for offline `.json` backups.
class BackupService {
  const BackupService._();

  static const int currentSchemaVersion = 1;
  static const String appIdentifier = 'ojTracker';

  static final RegExp _isoDatePattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  /// Encodes all user data into a formatted UTF-8 JSON backup string.
  static String encodeBackupJson({
    required OjtSettings settings,
    required Map<String, AttendanceEntry> attendanceMap,
    required Map<String, WeeklyProgressEntry> progressMap,
    required Map<String, HolidayEntry> customHolidays,
    List<SavedExportDraft> exportDrafts = const <SavedExportDraft>[],
    DateTime? exportedAt,
  }) {
    final sortedAttendance = attendanceMap.values.toList()
      ..sort((a, b) => a.dateKey.compareTo(b.dateKey));
    final sortedProgress =
        progressMap.values.where((e) => !e.isEmpty).toList()
          ..sort((a, b) => a.dateKey.compareTo(b.dateKey));
    final sortedHolidays = customHolidays.values.toList()
      ..sort((a, b) => a.dateKey.compareTo(b.dateKey));
    final sortedDrafts = exportDrafts.toList()
      ..sort((a, b) => a.draftKey.compareTo(b.draftKey));

    final payload = <String, Object?>{
      'app': appIdentifier,
      'schemaVersion': currentSchemaVersion,
      'exportedAt': (exportedAt ?? DateTime.now()).toIso8601String(),
      'settings': settings.toMap(),
      'attendance': sortedAttendance.map((e) => e.toMap()).toList(),
      'weeklyProgress': sortedProgress.map((e) => e.toMap()).toList(),
      'customHolidays': sortedHolidays.map((e) => e.toMap()).toList(),
      'exportDrafts': sortedDrafts.map((e) => e.toMap()).toList(),
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Validates and parses [rawJson] into an [OjtBackupBundle], throwing a
  /// descriptive [FormatException] when malformed or incompatible.
  static OjtBackupBundle parseBackupJson(String rawJson) {
    final trimmed = rawJson.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Backup content is empty.');
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(trimmed);
    } catch (_) {
      throw const FormatException('Selected file is not valid JSON.');
    }

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Backup root must be a JSON object.');
    }

    final app = decoded['app'];
    if (app != appIdentifier) {
      throw const FormatException(
        'This file is not a valid ojTracker backup.',
      );
    }

    final rawVersion = decoded['schemaVersion'];
    if (rawVersion is! int || rawVersion < 1) {
      throw const FormatException('Invalid backup schema version.');
    }
    if (rawVersion > currentSchemaVersion) {
      throw const FormatException(
        'This backup was created by a newer version of ojTracker. Please update the app first.',
      );
    }

    DateTime? exportedAt;
    final rawExportedAt = decoded['exportedAt'];
    if (rawExportedAt is String && rawExportedAt.trim().isNotEmpty) {
      exportedAt = DateTime.tryParse(rawExportedAt.trim());
    }

    final rawSettings = decoded['settings'];
    if (rawSettings is! Map<String, dynamic>) {
      throw const FormatException('Backup is missing valid settings data.');
    }
    OjtSettings settings =
        OjtSettings.fromMap(rawSettings.cast<String, Object?>());
    if (settings.requiredTotalHours <= 0) {
      settings = settings.copyWith(requiredTotalHours: 486.0);
    }
    if (!_isValidIsoDateKey(settings.ojtStartDate)) {
      throw const FormatException(
        'Backup settings contain an invalid OJT start date.',
      );
    }
    if (settings.ojtEndDate != null &&
        settings.ojtEndDate!.trim().isNotEmpty &&
        !_isValidIsoDateKey(settings.ojtEndDate!.trim())) {
      settings = settings.copyWith(clearOjtEndDate: true);
    }

    final attendance = _parseAttendanceList(decoded['attendance']);
    final progress = _parseProgressList(decoded['weeklyProgress']);
    final holidays = _parseHolidayList(decoded['customHolidays']);
    final exportDrafts = _parseExportDraftList(decoded['exportDrafts']);

    return OjtBackupBundle(
      schemaVersion: rawVersion,
      exportedAt: exportedAt,
      settings: settings,
      attendance: attendance,
      weeklyProgress: progress,
      customHolidays: holidays,
      exportDrafts: exportDrafts,
    );
  }

  static List<AttendanceEntry> _parseAttendanceList(Object? raw) {
    if (raw == null) return const <AttendanceEntry>[];
    if (raw is! List) {
      throw const FormatException('Backup attendance section must be a list.');
    }
    final byDate = <String, AttendanceEntry>{};
    for (final item in raw) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Invalid attendance record in backup.');
      }
      final dateKey = item['date_key'];
      if (dateKey is! String || !_isValidIsoDateKey(dateKey)) {
        throw const FormatException(
          'Attendance record contains an invalid date_key.',
        );
      }
      final entry = AttendanceEntry.fromMap(item.cast<String, Object?>());
      byDate[entry.dateKey] = entry;
    }
    final sorted = byDate.values.toList()
      ..sort((a, b) => a.dateKey.compareTo(b.dateKey));
    return sorted;
  }

  static List<WeeklyProgressEntry> _parseProgressList(Object? raw) {
    if (raw == null) return const <WeeklyProgressEntry>[];
    if (raw is! List) {
      throw const FormatException(
        'Backup weeklyProgress section must be a list.',
      );
    }
    final byDate = <String, WeeklyProgressEntry>{};
    for (final item in raw) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Invalid progress record in backup.');
      }
      final dateKey = item['date_key'];
      if (dateKey is! String || !_isValidIsoDateKey(dateKey)) {
        throw const FormatException(
          'Progress record contains an invalid date_key.',
        );
      }
      final entry =
          WeeklyProgressEntry.fromMap(item.cast<String, Object?>());
      if (entry.isEmpty) {
        byDate.remove(entry.dateKey);
      } else {
        byDate[entry.dateKey] = entry;
      }
    }
    final sorted = byDate.values.toList()
      ..sort((a, b) => a.dateKey.compareTo(b.dateKey));
    return sorted;
  }

  static List<HolidayEntry> _parseHolidayList(Object? raw) {
    if (raw == null) return const <HolidayEntry>[];
    if (raw is! List) {
      throw const FormatException(
        'Backup customHolidays section must be a list.',
      );
    }
    final byDate = <String, HolidayEntry>{};
    for (final item in raw) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Invalid custom holiday record in backup.');
      }
      final dateKey = item['date_key'];
      if (dateKey is! String || !_isValidIsoDateKey(dateKey)) {
        throw const FormatException(
          'Custom holiday record contains an invalid date_key.',
        );
      }
      final rawName = item['name'];
      if (rawName is! String || rawName.trim().isEmpty) {
        throw const FormatException(
          'Custom holiday record is missing a valid name.',
        );
      }
      final entry = HolidayEntry.fromCustomMap(item.cast<String, Object?>())
          .copyWith(name: rawName.trim());
      byDate[entry.dateKey] = entry;
    }
    final sorted = byDate.values.toList()
      ..sort((a, b) => a.dateKey.compareTo(b.dateKey));
    return sorted;
  }

  static List<SavedExportDraft> _parseExportDraftList(Object? raw) {
    if (raw == null) return const <SavedExportDraft>[];
    if (raw is! List) {
      throw const FormatException('Backup exportDrafts section must be a list.');
    }
    final byKey = <String, SavedExportDraft>{};
    for (final item in raw) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Invalid export draft record in backup.');
      }
      final draft = SavedExportDraft.fromMap(item.cast<String, Object?>());
      if (draft.draftKey.trim().isEmpty) continue;
      byKey[draft.draftKey] = draft;
    }
    final sorted = byKey.values.toList()
      ..sort((a, b) => a.draftKey.compareTo(b.draftKey));
    return sorted;
  }

  static bool _isValidIsoDateKey(String key) {
    final trimmed = key.trim();
    if (!_isoDatePattern.hasMatch(trimmed)) return false;
    final parsed = PhHolidayCalendar.parseDateKey(trimmed);
    return PhHolidayCalendar.toDateKey(parsed) == trimmed;
  }
}
