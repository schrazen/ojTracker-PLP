import 'package:flutter_test/flutter_test.dart';
import 'package:ojt_tracker/data/services/database_service.dart';
import 'package:ojt_tracker/domain/models/attendance_entry.dart';
import 'package:ojt_tracker/domain/models/export_document.dart';
import 'package:ojt_tracker/domain/models/holiday_entry.dart';
import 'package:ojt_tracker/domain/models/ojt_settings.dart';
import 'package:ojt_tracker/domain/models/weekly_progress_entry.dart';
import 'package:ojt_tracker/domain/services/backup_service.dart';

void main() {
  group('Export drafts persistence & backup', () {
    test('DatabaseService defines schema v5 with export_drafts table SQL', () {
      expect(DatabaseService.dbVersion, 5);
      expect(
        DatabaseService.createExportDraftsTableSql,
        contains('export_drafts'),
      );
      expect(
        DatabaseService.createExportDraftsTableSql,
        contains('draft_key TEXT PRIMARY KEY'),
      );
      expect(
        DatabaseService.createExportDraftsTableSql,
        contains('payload_json TEXT NOT NULL'),
      );
    });

    test('BackupService round-trips exportDrafts and OjtSettings.exportTemplate', () {
      const settings = OjtSettings(
        familyName: 'Reyes',
        givenName: 'Ana',
        exportTemplate: ExportTemplate(
          customAttendanceTitle: 'CUSTOM DTR',
          defaultFooterNote: 'HR Approved',
        ),
      );
      final draft = SavedExportDraft(
        draftKey: 'attendance_pair_1',
        reportType: 'dailyAttendance',
        title: 'Weeks 1-2 Custom',
        updatedAt: DateTime.utc(2026, 12, 27, 8, 30),
        payloadJson: '{"draftKey":"attendance_pair_1"}',
      );
      final summaryDraft = SavedExportDraft(
        draftKey: 'text_summary',
        reportType: 'textSummary',
        title: 'OJT Progress Summary',
        updatedAt: DateTime.utc(2026, 12, 27, 9, 0),
        payloadJson: '{"text":"My custom summary"}',
      );

      final encoded = BackupService.encodeBackupJson(
        settings: settings,
        attendanceMap: const <String, AttendanceEntry>{},
        progressMap: const <String, WeeklyProgressEntry>{},
        customHolidays: const <String, HolidayEntry>{},
        exportDrafts: <SavedExportDraft>[draft, summaryDraft],
      );

      final parsed = BackupService.parseBackupJson(encoded);
      expect(parsed.settings.exportTemplate?.customAttendanceTitle, 'CUSTOM DTR');
      expect(parsed.exportDrafts.length, 2);
      expect(
        parsed.exportDrafts.any((d) => d.draftKey == 'attendance_pair_1'),
        isTrue,
      );
      expect(
        parsed.exportDrafts.any((d) => d.draftKey == 'text_summary'),
        isTrue,
      );
    });

    test('BackupService stays backward compatible when exportDrafts is absent', () {
      final legacyJson = BackupService.encodeBackupJson(
        settings: const OjtSettings(familyName: 'Old'),
        attendanceMap: const <String, AttendanceEntry>{},
        progressMap: const <String, WeeklyProgressEntry>{},
        customHolidays: const <String, HolidayEntry>{},
      );
      final parsed = BackupService.parseBackupJson(legacyJson);
      expect(parsed.settings.familyName, 'Old');
      expect(parsed.exportDrafts, isEmpty);
    });
  });
}
