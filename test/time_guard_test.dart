import 'package:flutter_test/flutter_test.dart';
import 'package:ojt_tracker/domain/models/attendance_entry.dart';
import 'package:ojt_tracker/domain/models/holiday_entry.dart';
import 'package:ojt_tracker/domain/models/ojt_settings.dart';
import 'package:ojt_tracker/domain/services/hours_calculator.dart';
import 'package:ojt_tracker/domain/services/ph_holiday_calendar.dart';
import 'package:ojt_tracker/domain/services/time_guard_service.dart';
import 'package:ojt_tracker/domain/services/week_organizer.dart';

void main() {
  const defaultSettings = OjtSettings(
    ojtStartDate: '2026-12-07',
    workDays: <int>[1, 2, 3, 4, 5, 6],
    shiftStartMinutes: 480, // 8:00 AM
    shiftEndMinutes: 1020, // 5:00 PM
  );

  group('TimeGuardService', () {
    test('allows normal Time-In window (7:45 AM, 8:00 AM, 8:10 AM)', () {
      for (final dt in <DateTime>[
        DateTime(2026, 12, 9, 7, 45),
        DateTime(2026, 12, 9, 8, 0),
        DateTime(2026, 12, 9, 8, 10),
      ]) {
        final res = TimeGuardService.evaluateTimeIn(
          now: dt,
          settings: defaultSettings,
          holiday: null,
        );
        expect(res.severity, TimeGuardSeverity.none);
      }
    });

    test('shows notice for moderate early (7:10 AM) and late (8:35 AM)', () {
      final early = TimeGuardService.evaluateTimeIn(
        now: DateTime(2026, 12, 9, 7, 10),
        settings: defaultSettings,
        holiday: null,
      );
      expect(early.severity, TimeGuardSeverity.notice);
      expect(early.title, 'Early Time-In Notice');

      final late = TimeGuardService.evaluateTimeIn(
        now: DateTime(2026, 12, 9, 8, 35),
        settings: defaultSettings,
        holiday: null,
      );
      expect(late.severity, TimeGuardSeverity.notice);
      expect(late.title, 'Late Time-In Notice');
    });

    test('requires confirmation when far from Time-In (5:30 AM or 10:30 AM)',
        () {
      final farEarly = TimeGuardService.evaluateTimeIn(
        now: DateTime(2026, 12, 9, 5, 30),
        settings: defaultSettings,
        holiday: null,
      );
      expect(farEarly.severity, TimeGuardSeverity.confirm);
      expect(farEarly.title, 'Unusual Time-In Confirmation');
      expect(farEarly.message, contains('Are you sure'));

      final farLate = TimeGuardService.evaluateTimeIn(
        now: DateTime(2026, 12, 9, 10, 30),
        settings: defaultSettings,
        holiday: null,
      );
      expect(farLate.severity, TimeGuardSeverity.confirm);
      expect(farLate.title, 'Unusual Time-In Confirmation');
    });

    test('requires confirmation on Holiday or Rest Day', () {
      final onHoliday = TimeGuardService.evaluateTimeIn(
        now: DateTime(2026, 12, 8, 8, 0),
        settings: defaultSettings,
        holiday: const HolidayEntry(
          dateKey: '2026-12-08',
          name: 'Feast of the Immaculate Conception',
          isSpecial: true,
        ),
      );
      expect(onHoliday.severity, TimeGuardSeverity.confirm);
      expect(onHoliday.title, 'Non-Duty Day Time-In Confirmation');

      final onSunday = TimeGuardService.evaluateTimeIn(
        now: DateTime(2026, 12, 13, 8, 0),
        settings: defaultSettings,
        holiday: null,
      );
      expect(onSunday.severity, TimeGuardSeverity.confirm);
      expect(onSunday.title, 'Non-Duty Day Time-In Confirmation');
    });

    test('evaluates Time-Out against regular shift and planned OT target', () {
      // Regular 5:00 PM target, clocking out at 4:00 PM -> confirm
      final earlyRegular = TimeGuardService.evaluateTimeOut(
        now: DateTime(2026, 12, 9, 16, 0),
        settings: defaultSettings,
        plannedOtMinutes: 0,
      );
      expect(earlyRegular.severity, TimeGuardSeverity.confirm);
      expect(earlyRegular.title, 'Early Time-Out Confirmation');

      // +2h OT target = 7:00 PM; clocking out at 5:30 PM -> confirm
      final earlyOt = TimeGuardService.evaluateTimeOut(
        now: DateTime(2026, 12, 9, 17, 30),
        settings: defaultSettings,
        plannedOtMinutes: 120,
      );
      expect(earlyOt.severity, TimeGuardSeverity.confirm);
      expect(earlyOt.message, contains('planned OT'));

      // Clocking out at 7:05 PM with +2h OT -> none
      final onTimeOt = TimeGuardService.evaluateTimeOut(
        now: DateTime(2026, 12, 9, 19, 5),
        settings: defaultSettings,
        plannedOtMinutes: 120,
      );
      expect(onTimeOt.severity, TimeGuardSeverity.none);

      // With 2x OT active on +2h OT, physical target is 6:00 PM (1080 mins).
      expect(
        HoursCalculator.physicalTargetOutMinutes(
          settings: defaultSettings,
          plannedOtMinutes: 120,
          isDoubleOt: true,
        ),
        1080,
      );

      // Clocking out at 6:00 PM with 2x OT (+2h) -> on time (no early warning)
      final onTimeDoubleOt = TimeGuardService.evaluateTimeOut(
        now: DateTime(2026, 12, 9, 18, 0),
        settings: defaultSettings,
        plannedOtMinutes: 120,
        isDoubleOt: true,
      );
      expect(onTimeDoubleOt.severity, TimeGuardSeverity.none);
      expect(onTimeDoubleOt.isEarlyTimeOut, isFalse);

      // Clocking out at 5:30 PM with 2x OT (+2h) -> early warning relative to 6:00 PM
      final earlyDoubleOt = TimeGuardService.evaluateTimeOut(
        now: DateTime(2026, 12, 9, 17, 30),
        settings: defaultSettings,
        plannedOtMinutes: 120,
        isDoubleOt: true,
      );
      expect(earlyDoubleOt.severity, TimeGuardSeverity.confirm);
      expect(earlyDoubleOt.isEarlyTimeOut, isTrue);
      expect(earlyDoubleOt.message, contains('2x OT leave time'));

      // Natural shifted Time-Out math: max(targetEnd, now + bonus)
      // +2h OT: bonus = 60 mins; targetEnd = 1140 (7:00 PM)
      expect(
        HoursCalculator.computeCreditedTimeOutMinutes(
          nowMinutes: 18 * 60 + 3, // 6:03 PM
          settings: defaultSettings,
          plannedOtMinutes: 120,
        ),
        19 * 60 + 3, // 7:03 PM
      );
      // Leaving slightly early at 5:58 PM still snaps safely to 7:00 PM
      expect(
        HoursCalculator.computeCreditedTimeOutMinutes(
          nowMinutes: 17 * 60 + 58, // 5:58 PM
          settings: defaultSettings,
          plannedOtMinutes: 120,
        ),
        19 * 60, // 7:00 PM
      );
      // +1h OT: bonus = 30 mins; 5:34 PM -> 6:04 PM
      expect(
        HoursCalculator.computeCreditedTimeOutMinutes(
          nowMinutes: 17 * 60 + 34,
          settings: defaultSettings,
          plannedOtMinutes: 60,
        ),
        18 * 60 + 4,
      );
    });

    test('2x OT late clock-out keeps actual time without adding a bonus', () {
      // +2h OT target end = 7:00 PM (1140). Leaving late at 7:05 PM should log
      // the actual 7:05 PM instead of double-crediting to 8:05 PM.
      expect(
        HoursCalculator.computeCreditedTimeOutMinutes(
          nowMinutes: 19 * 60 + 5,
          settings: defaultSettings,
          plannedOtMinutes: 120,
          isDoubleOt: true,
        ),
        19 * 60 + 5,
      );

      // Exactly at the target end, keep the real clock-out time as-is.
      expect(
        HoursCalculator.computeCreditedTimeOutMinutes(
          nowMinutes: 19 * 60,
          settings: defaultSettings,
          plannedOtMinutes: 120,
          isDoubleOt: true,
        ),
        19 * 60,
      );

      // Leaving before the credited target still applies the 2x OT bonus:
      // 6:03 PM (1083) + 60m bonus = 7:03 PM (1143).
      expect(
        HoursCalculator.computeCreditedTimeOutMinutes(
          nowMinutes: 18 * 60 + 3,
          settings: defaultSettings,
          plannedOtMinutes: 120,
          isDoubleOt: true,
        ),
        19 * 60 + 3,
      );

      // No overtime: late clock-out returns the actual time.
      expect(
        HoursCalculator.computeCreditedTimeOutMinutes(
          nowMinutes: 17 * 60 + 30,
          settings: defaultSettings,
          plannedOtMinutes: 0,
        ),
        17 * 60 + 30,
      );
    });

    test('TimeGuard prefers per-day shift snapshots and respects clamping flag',
        () {
      final entry = const AttendanceEntry(
        dateKey: '2026-12-09',
        timeInMinutes: 600,
        shiftStartMinutes: 600, // 10:00 AM
        shiftEndMinutes: 1080, // 6:00 PM
      );

      // 8:00 AM is on time for default 8:00 AM, but 2h early for snapshot 10:00.
      final timeIn = TimeGuardService.evaluateTimeIn(
        now: DateTime(2026, 12, 9, 8, 0),
        settings: defaultSettings,
        holiday: null,
        entry: entry,
      );
      expect(timeIn.severity, TimeGuardSeverity.confirm);
      expect(timeIn.title, 'Unusual Time-In Confirmation');

      // 5:35 PM is after default 5:00 PM target, but early for snapshot 6:00 PM.
      final timeOut = TimeGuardService.evaluateTimeOut(
        now: DateTime(2026, 12, 9, 17, 35),
        settings: defaultSettings,
        plannedOtMinutes: 0,
        entry: entry,
      );
      expect(timeOut.severity, TimeGuardSeverity.confirm);
      expect(timeOut.isEarlyTimeOut, isTrue);

      // Early Time-In notice omits shift-clamping text when clamping is off.
      final noClampEarly = TimeGuardService.evaluateTimeIn(
        now: DateTime(2026, 12, 9, 7, 10),
        settings: defaultSettings.copyWith(useShiftClamping: false),
        holiday: null,
      );
      expect(noClampEarly.severity, TimeGuardSeverity.notice);
      expect(noClampEarly.message, isNot(contains('Under shift clamping')));
    });
  });

  group('Dec 2026 - Feb 2027 Schedule Preset', () {
    test('matches Dec 7-Feb 23 active weeks and skips break/holiday dates',
        () {
      final decFeb = const OjtSettings().withDecFebSchedulePreset();
      final activeKeys = WeekOrganizer.buildDatesInRange(
        start: DateTime(2026, 12, 7),
        end: DateTime(2027, 2, 23),
        settings: decFeb,
      ).map(PhHolidayCalendar.toDateKey).toSet();

      // Dec 7-12, 14-19, 21-23, 28-29
      expect(activeKeys.contains('2026-12-07'), isTrue);
      expect(activeKeys.contains('2026-12-12'), isTrue);
      expect(activeKeys.contains('2026-12-23'), isTrue);
      expect(activeKeys.contains('2026-12-24'), isFalse); // Christmas Eve
      expect(activeKeys.contains('2026-12-25'), isFalse); // Christmas Day
      expect(activeKeys.contains('2026-12-26'), isFalse); // Skipped Saturday
      expect(activeKeys.contains('2026-12-28'), isTrue);
      expect(activeKeys.contains('2026-12-29'), isTrue);
      expect(activeKeys.contains('2026-12-30'), isFalse); // Rizal Day
      expect(activeKeys.contains('2026-12-31'), isFalse); // Last Day of Year

      // Jan 1-2 skipped; Jan 4-9, Jan 25-29 active; Jan 30 skipped
      expect(activeKeys.contains('2027-01-01'), isFalse);
      expect(activeKeys.contains('2027-01-02'), isFalse);
      expect(activeKeys.contains('2027-01-04'), isTrue);
      expect(activeKeys.contains('2027-01-29'), isTrue);
      expect(activeKeys.contains('2027-01-30'), isFalse);

      // Feb 22-23 active; Week 12 caps cleanly at Feb 23
      final week12 = WeekOrganizer.buildWeek(12, decFeb);
      expect(week12.dates, <DateTime>[
        DateTime(2027, 2, 22),
        DateTime(2027, 2, 23),
      ]);
    });
  });
}
