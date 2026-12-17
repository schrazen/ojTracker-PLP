import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ojt_tracker/domain/models/attendance_entry.dart';
import 'package:ojt_tracker/domain/models/holiday_entry.dart';
import 'package:ojt_tracker/domain/models/ojt_settings.dart';
import 'package:ojt_tracker/domain/models/weekly_progress_entry.dart';
import 'package:ojt_tracker/domain/services/backup_service.dart';
import 'package:ojt_tracker/domain/services/ojt_forecast_service.dart';

void main() {
  group('Model serialization compatibility', () {
    test('AttendanceEntry.fromMap stays backward compatible with legacy maps',
        () {
      final legacy = AttendanceEntry.fromMap(<String, Object?>{
        'date_key': '2026-12-07',
        'status': 'present',
        'time_in_minutes': 480,
        'time_out_minutes': 1020,
        'manual_hours_override': null,
        'planned_ot_minutes': 60,
        'is_double_ot': 1,
        'note': 'Legacy entry',
      });
      expect(legacy.timeInMinutes, 480);
      expect(legacy.timeOutMinutes, 1020);
      expect(legacy.plannedOtMinutes, 60);
      expect(legacy.isDoubleOt, isTrue);
      expect(legacy.note, 'Legacy entry');
      expect(legacy.shiftStartMinutes, isNull);
      expect(legacy.shiftEndMinutes, isNull);

      final withSnapshot = AttendanceEntry.fromMap(<String, Object?>{
        ...legacy.toMap(),
        'shift_start_minutes': 540,
        'shift_end_minutes': 1080,
      });
      expect(withSnapshot.shiftStartMinutes, 540);
      expect(withSnapshot.shiftEndMinutes, 1080);

      final reparsed = AttendanceEntry.fromMap(withSnapshot.toMap());
      expect(reparsed.shiftStartMinutes, 540);
      expect(reparsed.shiftEndMinutes, 1080);
    });

    test('OjtSettings.removeExtraPdfRows defaults false and round-trips JSON',
        () {
      const defaults = OjtSettings();
      expect(defaults.removeExtraPdfRows, isFalse);
      expect(
        OjtSettings.fromJson(defaults.toJson()).removeExtraPdfRows,
        isFalse,
      );

      final enabled = defaults.copyWith(removeExtraPdfRows: true);
      expect(OjtSettings.fromJson(enabled.toJson()).removeExtraPdfRows, isTrue);

      // Legacy JSON payloads without the new key default to false.
      final decoded =
          jsonDecode(defaults.toJson()) as Map<String, dynamic>;
      decoded.remove('removeExtraPdfRows');
      expect(
        OjtSettings.fromJson(jsonEncode(decoded)).removeExtraPdfRows,
        isFalse,
      );
    });
  });

  group('BackupService', () {
    test('round-trips full OJT settings, attendance, progress, and holidays',
        () {
      const settings = OjtSettings(
        familyName: 'Dela Cruz',
        givenName: 'Juan',
        ojtStartDate: '2026-12-07',
        ojtEndDate: '2027-02-23',
        requiredTotalHours: 486.0,
        workDays: <int>[1, 2, 3, 4, 5, 6],
        excludedDates: <String>['2026-12-26'],
        showOnDutyNotification: false,
        savedDutySnippets: <String>[
          'Assisted with helpdesk tickets',
          'Updated documentation',
        ],
        themePreset: AppThemePreset.charcoalSageDark,
      );

      final attendanceMap = <String, AttendanceEntry>{
        '2026-12-07': const AttendanceEntry(
          dateKey: '2026-12-07',
          status: AttendanceStatus.present,
          timeInMinutes: 480,
          timeOutMinutes: 1080,
          plannedOtMinutes: 60,
          isDoubleOt: true,
          note: 'First day OT',
        ),
        '2026-12-08': const AttendanceEntry(
          dateKey: '2026-12-08',
          status: AttendanceStatus.holiday,
          note: 'Feast of the Immaculate Conception',
        ),
        '2026-12-09': const AttendanceEntry(
          dateKey: '2026-12-09',
          status: AttendanceStatus.present,
          manualHoursOverride: 8.0,
        ),
      };

      final progressMap = <String, WeeklyProgressEntry>{
        '2026-12-07': const WeeklyProgressEntry(
          dateKey: '2026-12-07',
          duties: <String>['Orientation', 'Setup workstation'],
          problemsEncountered: <String>['Slow VPN'],
          remarks: 'Completed onboarding',
        ),
        // Empty entry should be omitted on export.
        '2026-12-08': const WeeklyProgressEntry(dateKey: '2026-12-08'),
      };

      final customHolidays = <String, HolidayEntry>{
        '2026-12-15': const HolidayEntry(
          dateKey: '2026-12-15',
          name: 'Company Foundation Day',
          isSpecial: true,
          isCustom: true,
        ),
      };

      final encoded = BackupService.encodeBackupJson(
        settings: settings,
        attendanceMap: attendanceMap,
        progressMap: progressMap,
        customHolidays: customHolidays,
        exportedAt: DateTime.utc(2026, 12, 10, 8, 30),
      );

      final parsed = BackupService.parseBackupJson(encoded);

      expect(parsed.schemaVersion, BackupService.currentSchemaVersion);
      expect(parsed.exportedAt, DateTime.utc(2026, 12, 10, 8, 30));
      expect(parsed.settings.familyName, 'Dela Cruz');
      expect(parsed.settings.showOnDutyNotification, isFalse);
      expect(parsed.settings.savedDutySnippets, <String>[
        'Assisted with helpdesk tickets',
        'Updated documentation',
      ]);
      expect(parsed.settings.themePreset, AppThemePreset.charcoalSageDark);
      expect(parsed.attendanceCount, 3);
      expect(parsed.attendance[0].plannedOtMinutes, 60);
      expect(parsed.attendance[0].isDoubleOt, isTrue);
      expect(parsed.attendance[2].manualHoursOverride, 8.0);
      expect(parsed.progressCount, 1);
      expect(parsed.weeklyProgress.first.duties.length, 2);
      expect(parsed.customHolidayCount, 1);
      expect(parsed.customHolidays.first.name, 'Company Foundation Day');
      // 9.0 (with +1h OT) + 8.0 (manual override) = 17.0
      expect(parsed.computeTotalHours(), 17.0);
    });

    test('rejects invalid JSON, wrong app identifier, future schema, and bad date keys',
        () {
      expect(
        () => BackupService.parseBackupJson('not json'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => BackupService.parseBackupJson('{"app":"other","schemaVersion":1,"settings":{}}'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => BackupService.parseBackupJson(
          '{"app":"ojTracker","schemaVersion":99,"settings":{}}',
        ),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => BackupService.parseBackupJson(
          '{"app":"ojTracker","schemaVersion":1,"settings":{"ojtStartDate":"2026-12-07"},"attendance":[{"date_key":"2026-02-31","status":"present"}]}',
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('deduplicates duplicate attendance date_key entries cleanly', () {
      const json = '''
{
  "app": "ojTracker",
  "schemaVersion": 1,
  "settings": {"ojtStartDate": "2026-12-07"},
  "attendance": [
    {"date_key": "2026-12-07", "status": "present", "time_in_minutes": 480, "time_out_minutes": 1020},
    {"date_key": "2026-12-07", "status": "present", "manual_hours_override": 9.0}
  ],
  "weeklyProgress": [],
  "customHolidays": []
}
''';
      final parsed = BackupService.parseBackupJson(json);
      expect(parsed.attendanceCount, 1);
      expect(parsed.attendance.first.manualHoursOverride, 9.0);
    });
  });

  group('OjtForecastService', () {
    test('skips weekends, PH holidays, custom holidays, and excluded dates',
        () {
      const settings = OjtSettings(
        ojtStartDate: '2026-12-07',
        requiredTotalHours: 24.0, // 3 regular 8h days needed
        workDays: <int>[1, 2, 3, 4, 5],
        excludedDates: <String>['2026-12-09'],
      );
      final customHolidays = <String, HolidayEntry>{
        '2026-12-10': const HolidayEntry(
          dateKey: '2026-12-10',
          name: 'Company Holiday',
          isCustom: true,
        ),
      };

      // Dec 7 (Mon) = logged 8h? Let's start Monday morning Dec 7 unlogged:
      // Dec 7 (Mon) +8h, Dec 8 (Tue = Immaculate Conception PH holiday, skipped),
      // Dec 9 (Wed = excluded, skipped), Dec 10 (Thu = custom holiday, skipped),
      // Dec 11 (Fri) +8h = 16h, Dec 12-13 weekend, Dec 14 (Mon) +8h = 24h!
      final result = OjtForecastService.calculate(
        settings: settings,
        attendanceMap: const <String, AttendanceEntry>{},
        customHolidays: customHolidays,
        now: DateTime(2026, 12, 7, 7, 30),
      );

      expect(result.status, OjtForecastStatus.openSchedule);
      expect(result.workdaysNeeded, 3);
      expect(result.holidaysSkipped, 2); // Dec 8 PH + Dec 10 Custom
      expect(result.estimatedFinishDate, DateTime(2026, 12, 14));
    });

    test('counts active On-Duty today and starts tomorrow once finalized', () {
      const settings = OjtSettings(
        ojtStartDate: '2026-12-07',
        requiredTotalHours: 16.0,
        workDays: <int>[1, 2, 3, 4, 5],
      );

      // Monday Dec 7 already timed in at 8:00 AM, not timed out yet -> today counts as day 1 (8h) + Dec 9 (Wed, skipping Dec 8 holiday) = 16h.
      final onDutyResult = OjtForecastService.calculate(
        settings: settings,
        attendanceMap: const <String, AttendanceEntry>{
          '2026-12-07': AttendanceEntry(
            dateKey: '2026-12-07',
            status: AttendanceStatus.present,
            timeInMinutes: 480,
          ),
        },
        customHolidays: const <String, HolidayEntry>{},
        now: DateTime(2026, 12, 7, 10, 0),
      );
      expect(onDutyResult.workdaysNeeded, 2);
      expect(onDutyResult.estimatedFinishDate, DateTime(2026, 12, 9));

      // Once Monday Dec 7 is timed out (8h complete), remaining is 8h -> finishes Dec 9 (1 workday needed).
      final finalizedResult = OjtForecastService.calculate(
        settings: settings,
        attendanceMap: const <String, AttendanceEntry>{
          '2026-12-07': AttendanceEntry(
            dateKey: '2026-12-07',
            status: AttendanceStatus.present,
            timeInMinutes: 480,
            timeOutMinutes: 1020,
          ),
        },
        customHolidays: const <String, HolidayEntry>{},
        now: DateTime(2026, 12, 7, 17, 5),
      );
      expect(finalizedResult.completedHours, 8.0);
      expect(finalizedResult.remainingHours, 8.0);
      expect(finalizedResult.workdaysNeeded, 1);
      expect(finalizedResult.estimatedFinishDate, DateTime(2026, 12, 9));
    });

    test('classifies ahead, onTrack, and behind with What-If OT & capAtRegular',
        () {
      // Dec 14-18 (Mon-Fri) = 5 workdays = 40 regular hours.
      // Behind with 48h required (short by 8h): finishes Dec 21 (Mon).
      const behindSettings = OjtSettings(
        ojtStartDate: '2026-12-14',
        ojtEndDate: '2026-12-18',
        requiredTotalHours: 48.0,
        workDays: <int>[1, 2, 3, 4, 5],
      );
      final behind = OjtForecastService.calculate(
        settings: behindSettings,
        attendanceMap: const <String, AttendanceEntry>{},
        customHolidays: const <String, HolidayEntry>{},
        now: DateTime(2026, 12, 14, 7, 0),
      );
      expect(behind.status, OjtForecastStatus.behind);
      expect(behind.shortfallHours, 8.0);
      expect(behind.extraOneHourOtDaysNeeded, 8);
      expect(behind.estimatedFinishDate, DateTime(2026, 12, 21));

      // What-If +120m (+2h OT -> 10h/day): 50h in 5 days -> finishes Dec 18 (onTrack)!
      final withTwoHoursOt = OjtForecastService.calculate(
        settings: behindSettings,
        attendanceMap: const <String, AttendanceEntry>{},
        customHolidays: const <String, HolidayEntry>{},
        now: DateTime(2026, 12, 14, 7, 0),
        dailyOtMinutesOverride: 120,
      );
      expect(withTwoHoursOt.status, OjtForecastStatus.onTrack);
      expect(withTwoHoursOt.effectiveDailyHours, 10.0);
      expect(withTwoHoursOt.estimatedFinishDate, DateTime(2026, 12, 18));

      // Ahead when target is Dec 21 and +2h OT finishes Dec 18 (1 duty day ahead).
      final ahead = OjtForecastService.calculate(
        settings: behindSettings.copyWith(ojtEndDate: '2026-12-21'),
        attendanceMap: const <String, AttendanceEntry>{},
        customHolidays: const <String, HolidayEntry>{},
        now: DateTime(2026, 12, 14, 7, 0),
        dailyOtMinutesOverride: 120,
      );
      expect(ahead.status, OjtForecastStatus.ahead);
      expect(ahead.workdaysAheadOfTarget, 1);

      // Cap at regular flags isOtCappedByRule.
      final capped = OjtForecastService.calculate(
        settings: behindSettings.copyWith(
          overtimeRule: OvertimeRule.capAtRegular,
        ),
        attendanceMap: const <String, AttendanceEntry>{},
        customHolidays: const <String, HolidayEntry>{},
        now: DateTime(2026, 12, 14, 7, 0),
        dailyOtMinutesOverride: 120,
      );
      expect(capped.isOtCappedByRule, isTrue);
      expect(capped.effectiveDailyHours, 8.0);
    });

    test('handles completed and unachievable schedules cleanly', () {
      const base = OjtSettings(
        ojtStartDate: '2026-12-07',
        requiredTotalHours: 8.0,
        workDays: <int>[1, 2, 3, 4, 5],
      );
      final completed = OjtForecastService.calculate(
        settings: base,
        attendanceMap: const <String, AttendanceEntry>{
          '2026-12-07': AttendanceEntry(
            dateKey: '2026-12-07',
            status: AttendanceStatus.present,
            manualHoursOverride: 8.0,
          ),
        },
        customHolidays: const <String, HolidayEntry>{},
        now: DateTime(2026, 12, 8),
      );
      expect(completed.status, OjtForecastStatus.completed);
      expect(completed.remainingHours, 0.0);

      final unachievable = OjtForecastService.calculate(
        settings: base.copyWith(workDays: const <int>[]),
        attendanceMap: const <String, AttendanceEntry>{},
        customHolidays: const <String, HolidayEntry>{},
        now: DateTime(2026, 12, 8),
      );
      expect(unachievable.status, OjtForecastStatus.unachievable);
    });

    test('keeps logged present entries on PH holidays in the future loop', () {
      const settings = OjtSettings(
        ojtStartDate: '2026-12-07',
        requiredTotalHours: 24.0,
        workDays: <int>[1, 2, 3, 4, 5],
        includeUnloggedHolidays: false,
      );
      // Dec 8 is a PH holiday, but it has a logged Present manual override.
      final result = OjtForecastService.calculate(
        settings: settings,
        attendanceMap: const <String, AttendanceEntry>{
          '2026-12-08': AttendanceEntry(
            dateKey: '2026-12-08',
            status: AttendanceStatus.present,
            manualHoursOverride: 8.0,
          ),
        },
        customHolidays: const <String, HolidayEntry>{},
        now: DateTime(2026, 12, 7, 7, 0),
      );

      expect(result.completedHours, 8.0);
      expect(result.estimatedFinishDate, DateTime(2026, 12, 8));
      expect(result.workdaysNeeded, 2);
      expect(result.holidaysSkipped, 0);
    });

    test('honors override hours and per-day shift snapshots in future loop',
        () {
      const settings = OjtSettings(
        ojtStartDate: '2026-12-07',
        requiredTotalHours: 26.0,
        workDays: <int>[1, 2, 3, 4, 5],
        shiftStartMinutes: 540, // Global 9:00 AM - 7:00 PM => 9h/day
        shiftEndMinutes: 1140,
      );
      // Logged future entry uses a per-day 8:00 AM - 5:00 PM snapshot => 8h
      // instead of the projected 9h global schedule.
      final result = OjtForecastService.calculate(
        settings: settings,
        attendanceMap: const <String, AttendanceEntry>{
          '2026-12-09': AttendanceEntry(
            dateKey: '2026-12-09',
            status: AttendanceStatus.present,
            timeInMinutes: 480,
            timeOutMinutes: 1020,
            shiftStartMinutes: 480,
            shiftEndMinutes: 1020,
          ),
        },
        customHolidays: const <String, HolidayEntry>{},
        now: DateTime(2026, 12, 7, 7, 0),
      );

      expect(result.completedHours, 8.0);
      expect(result.remainingHours, 18.0);
      expect(result.estimatedFinishDate, DateTime(2026, 12, 10));
      expect(result.workdaysNeeded, 3);
    });
  });
}
