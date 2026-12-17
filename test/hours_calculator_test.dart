import 'package:flutter_test/flutter_test.dart';
import 'package:ojt_tracker/domain/models/attendance_entry.dart';
import 'package:ojt_tracker/domain/models/ojt_settings.dart';
import 'package:ojt_tracker/domain/services/hours_calculator.dart';
import 'package:ojt_tracker/domain/services/ph_holiday_calendar.dart';
import 'package:ojt_tracker/domain/services/week_organizer.dart';

void main() {
  group('HoursCalculator matching uploaded Word sample', () {
    const defaultSettings = OjtSettings();

    int hm(int hour24, int minute) => hour24 * 60 + minute;

    test('matches all Dec 1-12 sample entries', () {
      final cases = <(AttendanceEntry, String)>[
        (
          AttendanceEntry(
            dateKey: '2026-12-01',
            timeInMinutes: hm(8, 0),
            timeOutMinutes: hm(17, 15),
          ),
          '8.0',
        ),
        (
          AttendanceEntry(
            dateKey: '2026-12-02',
            timeInMinutes: hm(8, 5),
            timeOutMinutes: hm(17, 0),
          ),
          '7.0',
        ),
        (
          AttendanceEntry(
            dateKey: '2026-12-03',
            timeInMinutes: hm(7, 58),
            timeOutMinutes: hm(17, 0),
          ),
          '8.0',
        ),
        (
          AttendanceEntry(
            dateKey: '2026-12-04',
            timeInMinutes: hm(7, 30),
            timeOutMinutes: hm(17, 5),
          ),
          '8.0',
        ),
        (
          AttendanceEntry(
            dateKey: '2026-12-05',
            timeInMinutes: hm(8, 0),
            timeOutMinutes: hm(17, 30),
          ),
          '8.0',
        ),
        (
          AttendanceEntry(
            dateKey: '2026-12-07',
            timeInMinutes: hm(8, 0),
            timeOutMinutes: hm(19, 5),
          ),
          '10.0',
        ),
        (
          const AttendanceEntry(
            dateKey: '2026-12-08',
            status: AttendanceStatus.holiday,
          ),
          '-',
        ),
        (
          AttendanceEntry(
            dateKey: '2026-12-09',
            timeInMinutes: hm(7, 45),
            timeOutMinutes: hm(17, 0),
          ),
          '8.0',
        ),
        (
          const AttendanceEntry(
            dateKey: '2026-12-10',
            status: AttendanceStatus.absent,
          ),
          '-',
        ),
        (
          AttendanceEntry(
            dateKey: '2026-12-11',
            timeInMinutes: hm(10, 0),
            timeOutMinutes: hm(17, 0),
          ),
          '6.0',
        ),
        (
          const AttendanceEntry(
            dateKey: '2026-12-12',
            status: AttendanceStatus.absent,
          ),
          '-',
        ),
      ];

      for (final (entry, expected) in cases) {
        final computed =
            HoursCalculator.computeDecimalHours(entry, defaultSettings);
        expect(
          HoursCalculator.formatDecimalHours(computed),
          expected,
          reason: 'Mismatch for ${entry.dateKey}',
        );
      }
    });

    test('lunch break toggle OFF includes full 9.0 hours for 8:00-5:00', () {
      const noLunchSettings = OjtSettings(deductLunchBreak: false);
      final entry = AttendanceEntry(
        dateKey: '2026-12-01',
        timeInMinutes: hm(8, 0),
        timeOutMinutes: hm(17, 0),
      );
      final hrs = HoursCalculator.computeDecimalHours(entry, noLunchSettings);
      expect(HoursCalculator.formatDecimalHours(hrs), '9.0');
    });

    test('whole-hour floor vs round mode on 8:05-5:00 (7h 55m)', () {
      final entry = AttendanceEntry(
        dateKey: '2026-12-02',
        timeInMinutes: hm(8, 5),
        timeOutMinutes: hm(17, 0),
      );
      final truncated = HoursCalculator.computeDecimalHours(
        entry,
        const OjtSettings(roundingMode: HoursRoundingMode.truncate),
      );
      final rounded = HoursCalculator.computeDecimalHours(
        entry,
        const OjtSettings(roundingMode: HoursRoundingMode.round),
      );
      expect(HoursCalculator.formatDecimalHours(truncated), '7.0');
      expect(HoursCalculator.formatDecimalHours(rounded), '8.0');
    });

    test('exact elapsed mode without shift clamping and strictly .0 formatting',
        () {
      const exactSettings = OjtSettings(
        useShiftClamping: false,
        deductLunchBreak: true,
      );
      final entry = AttendanceEntry(
        dateKey: '2026-12-01',
        timeInMinutes: hm(7, 30),
        timeOutMinutes: hm(17, 30),
      );
      final hrs = HoursCalculator.computeDecimalHours(entry, exactSettings);
      expect(HoursCalculator.formatDecimalHours(hrs), '9.0');

      for (int m = 1; m < 60; m++) {
        final partial = AttendanceEntry(
          dateKey: '2026-12-09',
          timeInMinutes: hm(8, m),
          timeOutMinutes: hm(17, 0),
        );
        final formatted = HoursCalculator.formatDecimalHours(
          HoursCalculator.computeDecimalHours(partial, exactSettings),
        );
        expect(formatted, matches(RegExp(r'^\d+\.0$')));
      }
    });

    test('computeLiveDecimalHours updates while On Duty before Time-Out', () {
      final entry = AttendanceEntry(
        dateKey: '2026-12-10',
        timeInMinutes: hm(5, 57),
      );
      final now = DateTime(2026, 12, 10, 9, 6);

      // With shift clamping at 8:00 AM: 9:06 - 8:00 = 1h 06m -> 1.0 hr
      expect(
        HoursCalculator.computeLiveElapsedMinutes(entry, now, defaultSettings),
        66,
      );
      expect(
        HoursCalculator.formatDecimalHours(
          HoursCalculator.computeLiveDecimalHours(entry, now, defaultSettings),
        ),
        '1.0',
      );

      // Without shift clamping: 9:06 - 5:57 = 3h 09m -> 3.0 hrs
      const exactSettings = OjtSettings(useShiftClamping: false);
      expect(
        HoursCalculator.computeLiveElapsedMinutes(entry, now, exactSettings),
        189,
      );
      expect(
        HoursCalculator.formatDecimalHours(
          HoursCalculator.computeLiveDecimalHours(entry, now, exactSettings),
        ),
        '3.0',
      );

      // Overnight live shift without clamping: 10:00 PM -> 1:00 AM = 3h.
      final overnightEntry = AttendanceEntry(
        dateKey: '2026-12-10',
        timeInMinutes: hm(22, 0),
      );
      final overnightNow = DateTime(2026, 12, 11, 1, 0);
      expect(
        HoursCalculator.computeLiveElapsedMinutes(
          overnightEntry,
          overnightNow,
          exactSettings,
        ),
        180,
      );
      expect(
        HoursCalculator.formatDecimalHours(
          HoursCalculator.computeLiveDecimalHours(
              overnightEntry, overnightNow, exactSettings),
        ),
        '3.0',
      );
      // With shift clamping enabled, a clock time before Time-In still yields 0.
      expect(
        HoursCalculator.computeLiveElapsedMinutes(
          overnightEntry,
          overnightNow,
          defaultSettings,
        ),
        0,
      );
      expect(HoursCalculator.formatTimeWithPeriod(hm(5, 57)), '5:57 AM');
      expect(HoursCalculator.formatTimeWithPeriod(hm(12, 0)), '12:00 PM');
      expect(HoursCalculator.formatTimeWithPeriod(hm(17, 15)), '5:15 PM');
      expect(HoursCalculator.formatTimeWithPeriod(hm(0, 0)), '12:00 AM');
    });

    test('per-entry shift snapshots stay immune to global settings changes',
        () {
      final snapshotEntry = AttendanceEntry(
        dateKey: '2026-12-01',
        timeInMinutes: hm(8, 0),
        timeOutMinutes: hm(17, 0),
        shiftStartMinutes: hm(8, 0),
        shiftEndMinutes: hm(17, 0),
      );
      const changedGlobalSettings = OjtSettings(
        shiftStartMinutes: 540, // 9:00 AM
        shiftEndMinutes: 1110, // 6:30 PM
        useShiftClamping: true,
        overtimeRule: OvertimeRule.capAtRegular,
      );
      expect(
        HoursCalculator.formatDecimalHours(
          HoursCalculator.computeDecimalHours(
            snapshotEntry,
            changedGlobalSettings,
          ),
        ),
        '8.0',
      );

      // Without a snapshot, the changed global shift clamps the 8:00 AM Time-In
      // to 9:00 AM and yields only 7.0 hours.
      final legacyEntry = AttendanceEntry(
        dateKey: '2026-12-02',
        timeInMinutes: hm(8, 0),
        timeOutMinutes: hm(17, 0),
      );
      expect(
        HoursCalculator.formatDecimalHours(
          HoursCalculator.computeDecimalHours(
            legacyEntry,
            changedGlobalSettings,
          ),
        ),
        '7.0',
      );

      // Live elapsed minutes also honor the per-day shift snapshot.
      final liveEntry = AttendanceEntry(
        dateKey: '2026-12-03',
        timeInMinutes: hm(8, 0),
        shiftStartMinutes: hm(8, 0),
        shiftEndMinutes: hm(17, 0),
      );
      expect(
        HoursCalculator.computeLiveElapsedMinutes(
          liveEntry,
          DateTime(2026, 12, 3, 10, 0),
          changedGlobalSettings,
        ),
        120,
      );
    });
  });

  group('PhHolidayCalendar & WeekOrganizer', () {
    test('detects Dec 8 Immaculate Conception holiday', () {
      final holiday = PhHolidayCalendar.lookup(DateTime(2026, 12, 8));
      expect(holiday, isNotNull);
      expect(holiday!.name, contains('Immaculate Conception'));
      expect(holiday.isSpecial, isTrue);
    });

    test('organizes Weeks 1-2 cleanly with Saturday logged', () {
      const settings = OjtSettings(
        ojtStartDate: '2026-12-01',
        workDays: <int>[1, 2, 3, 4, 5],
      );
      final attendance = <String, AttendanceEntry>{
        '2026-12-05': const AttendanceEntry(
          dateKey: '2026-12-05',
          timeInMinutes: 480,
          timeOutMinutes: 1050,
        ),
      };
      final pair = WeekOrganizer.buildTwoWeekPair(
        1,
        settings,
        attendanceMap: attendance,
      );
      expect(pair.weekNumberLabel, 'Weeks 1-2');
      expect(pair.week1.dates.length, 5); // Dec 1..5
      expect(pair.week2.dates.length, 4); // Dec 7, 9, 10, 11 (Dec 8 exempted)
      expect(pair.week2.exemptedHolidayDates.length, 1);
      expect(pair.week2.exemptedHolidayDates.first, DateTime(2026, 12, 8));
    });

    test('exempts Christmas Day in Week 4 unless logged or toggle enabled', () {
      const defaultSettings = OjtSettings(
        ojtStartDate: '2026-12-01',
        workDays: <int>[1, 2, 3, 4, 5],
      );

      final pairExempted = WeekOrganizer.buildTwoWeekPair(2, defaultSettings);
      expect(pairExempted.weekNumberLabel, 'Weeks 3-4');
      expect(
        pairExempted.week2.dates.any((d) => d == DateTime(2026, 12, 25)),
        isFalse,
      );
      expect(
        pairExempted.week2.exemptedHolidayDates
            .any((d) => d == DateTime(2026, 12, 25)),
        isTrue,
      );

      final pairLogged = WeekOrganizer.buildTwoWeekPair(
        2,
        defaultSettings,
        attendanceMap: const <String, AttendanceEntry>{
          '2026-12-25': AttendanceEntry(
            dateKey: '2026-12-25',
            status: AttendanceStatus.holiday,
          ),
        },
      );
      expect(
        pairLogged.week2.dates.any((d) => d == DateTime(2026, 12, 25)),
        isTrue,
      );

      final pairIncludeAll = WeekOrganizer.buildTwoWeekPair(
        2,
        defaultSettings.copyWith(includeUnloggedHolidays: true),
      );
      expect(
        pairIncludeAll.week2.dates.any((d) => d == DateTime(2026, 12, 25)),
        isTrue,
      );
    });

    test('buildDatesInRange and splitRangeIntoTwoWeekGroups respect overrides',
        () {
      const settings = OjtSettings(
        ojtStartDate: '2026-12-01',
        workDays: <int>[1, 2, 3, 4, 5],
      );
      final (g1, g2) = WeekOrganizer.splitRangeIntoTwoWeekGroups(
        start: DateTime(2026, 12, 2),
        end: DateTime(2026, 12, 10),
        settings: settings,
      );
      expect(g1, <DateTime>[
        DateTime(2026, 12, 2),
        DateTime(2026, 12, 3),
        DateTime(2026, 12, 4),
      ]);
      // Dec 8 is exempted by default
      expect(g2, <DateTime>[
        DateTime(2026, 12, 7),
        DateTime(2026, 12, 9),
        DateTime(2026, 12, 10),
      ]);
    });

    test(
        'Week 1 anchored at Dec 9 excludes Dec 7-8 even with phantom OT-only entry',
        () {
      const settings = OjtSettings(
        ojtStartDate: '2026-12-09',
        workDays: <int>[1, 2, 3, 4, 5],
      );
      final pair = WeekOrganizer.buildTwoWeekPair(
        1,
        settings,
        attendanceMap: const <String, AttendanceEntry>{
          '2026-12-07': AttendanceEntry(
            dateKey: '2026-12-07',
            plannedOtMinutes: 60,
          ),
        },
      );
      expect(pair.week1.effectiveStart, DateTime(2026, 12, 9));
      expect(
        pair.week1.dates.any((d) => d.isBefore(DateTime(2026, 12, 9))),
        isFalse,
      );
    });

    test('PhHolidayCalendar.parseDateKey handles malformed strings safely', () {
      expect(PhHolidayCalendar.parseDateKey(''), DateTime(2026, 12, 1));
      expect(PhHolidayCalendar.parseDateKey('bad-date'), DateTime(2026, 12, 1));
      expect(PhHolidayCalendar.parseDateKey('2026-12-10'), DateTime(2026, 12, 10));
    });
  });
}
