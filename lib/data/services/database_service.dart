import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../domain/models/attendance_entry.dart';
import '../../domain/models/export_document.dart';
import '../../domain/models/holiday_entry.dart';
import '../../domain/models/weekly_progress_entry.dart';

/// Local SQLite database wrapper for 100% offline attendance, progress, and
/// custom holiday persistence.
class DatabaseService {
  static const _dbName = 'ojt_tracker.db';
  static const int dbVersion = 5;

  static const _attendanceTable = 'attendance_entries';
  static const _progressTable = 'weekly_progress_entries';
  static const _holidaysTable = 'custom_holidays';
  static const String exportDraftsTable = 'export_drafts';

  static const String createExportDraftsTableSql = '''
          CREATE TABLE $exportDraftsTable (
            draft_key TEXT PRIMARY KEY,
            report_type TEXT NOT NULL,
            title TEXT NOT NULL DEFAULT '',
            updated_at TEXT NOT NULL,
            payload_json TEXT NOT NULL
          )
        ''';

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, _dbName);
    _db = await openDatabase(
      fullPath,
      version: dbVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_attendanceTable (
            date_key TEXT PRIMARY KEY,
            status TEXT NOT NULL,
            time_in_minutes INTEGER,
            time_out_minutes INTEGER,
            manual_hours_override REAL,
            planned_ot_minutes INTEGER NOT NULL DEFAULT 0,
            is_double_ot INTEGER NOT NULL DEFAULT 0,
            note TEXT NOT NULL DEFAULT '',
            shift_start_minutes INTEGER,
            shift_end_minutes INTEGER
          )
        ''');

        await db.execute('''
          CREATE TABLE $_progressTable (
            date_key TEXT PRIMARY KEY,
            duties_json TEXT NOT NULL,
            problems_json TEXT NOT NULL,
            remarks TEXT NOT NULL DEFAULT ''
          )
        ''');

        await db.execute('''
          CREATE TABLE $_holidaysTable (
            date_key TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            is_special INTEGER NOT NULL DEFAULT 0
          )
        ''');

        await db.execute(createExportDraftsTableSql);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            'ALTER TABLE $_attendanceTable ADD COLUMN planned_ot_minutes INTEGER NOT NULL DEFAULT 0',
          );
        }
        if (oldVersion < 3) {
          await db.execute(
            'ALTER TABLE $_attendanceTable ADD COLUMN is_double_ot INTEGER NOT NULL DEFAULT 0',
          );
        }
        if (oldVersion < 4) {
          await db.execute(
            'ALTER TABLE $_attendanceTable ADD COLUMN shift_start_minutes INTEGER',
          );
          await db.execute(
            'ALTER TABLE $_attendanceTable ADD COLUMN shift_end_minutes INTEGER',
          );
        }
        if (oldVersion < 5) {
          await db.execute(createExportDraftsTableSql);
        }
      },
    );
    return _db!;
  }

  Future<Map<String, AttendanceEntry>> loadAllAttendance() async {
    final db = await database;
    final rows = await db.query(_attendanceTable);
    final result = <String, AttendanceEntry>{};
    for (final row in rows) {
      final entry = AttendanceEntry.fromMap(row);
      result[entry.dateKey] = entry;
    }
    return result;
  }

  Future<void> upsertAttendance(AttendanceEntry entry) async {
    final db = await database;
    await db.insert(
      _attendanceTable,
      entry.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteAttendance(String dateKey) async {
    final db = await database;
    await db.delete(
      _attendanceTable,
      where: 'date_key = ?',
      whereArgs: <Object?>[dateKey],
    );
  }

  Future<Map<String, WeeklyProgressEntry>> loadAllProgress() async {
    final db = await database;
    final rows = await db.query(_progressTable);
    final result = <String, WeeklyProgressEntry>{};
    for (final row in rows) {
      final entry = WeeklyProgressEntry.fromMap(row);
      result[entry.dateKey] = entry;
    }
    return result;
  }

  Future<void> upsertProgress(WeeklyProgressEntry entry) async {
    final db = await database;
    if (entry.isEmpty) {
      await deleteProgress(entry.dateKey);
      return;
    }
    await db.insert(
      _progressTable,
      entry.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteProgress(String dateKey) async {
    final db = await database;
    await db.delete(
      _progressTable,
      where: 'date_key = ?',
      whereArgs: <Object?>[dateKey],
    );
  }

  Future<Map<String, HolidayEntry>> loadCustomHolidays() async {
    final db = await database;
    final rows = await db.query(_holidaysTable);
    final result = <String, HolidayEntry>{};
    for (final row in rows) {
      final entry = HolidayEntry.fromCustomMap(row);
      result[entry.dateKey] = entry;
    }
    return result;
  }

  Future<void> upsertCustomHoliday(HolidayEntry entry) async {
    final db = await database;
    await db.insert(
      _holidaysTable,
      entry.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteCustomHoliday(String dateKey) async {
    final db = await database;
    await db.delete(
      _holidaysTable,
      where: 'date_key = ?',
      whereArgs: <Object?>[dateKey],
    );
  }

  Future<Map<String, SavedExportDraft>> loadAllExportDrafts() async {
    final db = await database;
    final rows = await db.query(exportDraftsTable);
    final result = <String, SavedExportDraft>{};
    for (final row in rows) {
      final draft = SavedExportDraft.fromMap(row);
      result[draft.draftKey] = draft;
    }
    return result;
  }

  Future<void> upsertExportDraft(SavedExportDraft draft) async {
    final db = await database;
    await db.insert(
      exportDraftsTable,
      draft.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteExportDraft(String draftKey) async {
    final db = await database;
    await db.delete(
      exportDraftsTable,
      where: 'draft_key = ?',
      whereArgs: <Object?>[draftKey],
    );
  }

  Future<void> clearAllExportDrafts() async {
    final db = await database;
    await db.delete(exportDraftsTable);
  }

  /// Atomically replaces all attendance, progress, and custom holiday rows in
  /// SQLite during a backup restore.
  Future<void> replaceAllData({
    required List<AttendanceEntry> attendance,
    required List<WeeklyProgressEntry> progress,
    required List<HolidayEntry> customHolidays,
    List<SavedExportDraft> exportDrafts = const <SavedExportDraft>[],
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(_attendanceTable);
      await txn.delete(_progressTable);
      await txn.delete(_holidaysTable);
      await txn.delete(exportDraftsTable);

      for (final entry in attendance) {
        await txn.insert(
          _attendanceTable,
          entry.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final entry in progress) {
        if (entry.isEmpty) continue;
        await txn.insert(
          _progressTable,
          entry.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final entry in customHolidays) {
        await txn.insert(
          _holidaysTable,
          entry.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final draft in exportDrafts) {
        await txn.insert(
          exportDraftsTable,
          draft.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }
}
