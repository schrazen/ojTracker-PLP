import '../models/attendance_entry.dart';
import '../models/holiday_entry.dart';
import '../models/ojt_settings.dart';
import 'ph_holiday_calendar.dart';

/// Represents a single OJT week (Monday..Sunday calendar span).
class OjtWeekRange {
  const OjtWeekRange({
    required this.weekNumber,
    required this.monday,
    required this.sunday,
    required this.dates,
    this.exemptedHolidayDates = const <DateTime>[],
  });

  final int weekNumber;
  final DateTime monday;
  final DateTime sunday;
  final List<DateTime> dates;
  final List<DateTime> exemptedHolidayDates;

  DateTime get effectiveStart => dates.isNotEmpty ? dates.first : monday;
  DateTime get effectiveEnd => dates.isNotEmpty ? dates.last : sunday;
}

/// Represents a 2-week Daily Attendance Report group (`Weeks 1-2`, `Weeks 3-4`, ...).
class OjtTwoWeekPair {
  const OjtTwoWeekPair({
    required this.pairIndex,
    required this.week1,
    required this.week2,
  });

  /// 1-based pair index (`1` => Weeks 1-2, `2` => Weeks 3-4, ...).
  final int pairIndex;
  final OjtWeekRange week1;
  final OjtWeekRange week2;

  String get weekNumberLabel =>
      'Weeks ${week1.weekNumber}-${week2.weekNumber}';

  DateTime get periodStart => week1.effectiveStart;
  DateTime get periodEnd => week2.effectiveEnd;
}

/// Organizes calendar dates into OJT Week 1, Week 2, ... and 2-week report pairs.
class WeekOrganizer {
  const WeekOrganizer._();

  /// Returns the Monday of the calendar week containing [date].
  static DateTime startOfWeekMonday(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    return normalized.subtract(Duration(days: normalized.weekday - 1));
  }

  /// Computes the 1-based OJT week number for [date] relative to
  /// [settings.ojtStartDate].
  static int weekNumberForDate(DateTime date, OjtSettings settings) {
    final startAnchor =
        startOfWeekMonday(PhHolidayCalendar.parseDateKey(settings.ojtStartDate));
    final targetMonday = startOfWeekMonday(date);
    final diffWeeks = targetMonday.difference(startAnchor).inDays ~/ 7;
    return diffWeeks < 0 ? 1 : diffWeeks + 1;
  }

  static DateTime? _parseEndCap(OjtSettings settings) {
    final raw = settings.ojtEndDate?.trim();
    if (raw == null || raw.isEmpty) return null;
    try {
      return PhHolidayCalendar.parseDateKey(raw);
    } catch (_) {
      return null;
    }
  }

  /// Builds an [OjtWeekRange] for 1-based [weekNumber], including configured
  /// [settings.workDays] within `ojtStartDate..ojtEndDate` (excluding
  /// [settings.excludedDates] and unlogged holidays when
  /// [settings.includeUnloggedHolidays] is `false`) plus any date with a logged
  /// attendance or progress entry.
  static OjtWeekRange buildWeek(
    int weekNumber,
    OjtSettings settings, {
    Set<String> loggedDateKeys = const <String>{},
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
  }) {
    final safeWeek = weekNumber < 1 ? 1 : weekNumber;
    final startAnchor = PhHolidayCalendar.parseDateKey(settings.ojtStartDate);
    final startNorm =
        DateTime(startAnchor.year, startAnchor.month, startAnchor.day);
    final endCap = _parseEndCap(settings);
    final excludedSet = settings.excludedDates.toSet();
    final anchorMonday = startOfWeekMonday(startAnchor);
    final weekMonday = anchorMonday.add(Duration(days: (safeWeek - 1) * 7));
    final weekSunday = weekMonday.add(const Duration(days: 6));

    final dates = <DateTime>[];
    final exemptedHolidays = <DateTime>[];
    for (int i = 0; i < 7; i++) {
      final day = weekMonday.add(Duration(days: i));
      final key = PhHolidayCalendar.toDateKey(day);
      final isBeforeStart = day.isBefore(startNorm);
      final isAfterEnd = endCap != null && day.isAfter(endCap);
      final isConfiguredWorkday = settings.workDays.contains(day.weekday);
      final isExcluded = excludedSet.contains(key);
      final hasLog = loggedDateKeys.contains(key);
      final holiday =
          PhHolidayCalendar.lookup(day, customHolidays: customHolidays);

      if (hasLog) {
        dates.add(day);
      } else if (isConfiguredWorkday &&
          !isBeforeStart &&
          !isAfterEnd &&
          !isExcluded) {
        if (holiday == null || settings.includeUnloggedHolidays) {
          dates.add(day);
        } else {
          exemptedHolidays.add(day);
        }
      }
    }

    return OjtWeekRange(
      weekNumber: safeWeek,
      monday: weekMonday,
      sunday: weekSunday,
      dates: dates,
      exemptedHolidayDates: exemptedHolidays,
    );
  }

  /// Builds a 2-week pair where [pairIndex] = 1 yields Weeks 1-2, 2 yields Weeks 3-4.
  static OjtTwoWeekPair buildTwoWeekPair(
    int pairIndex,
    OjtSettings settings, {
    Map<String, AttendanceEntry> attendanceMap =
        const <String, AttendanceEntry>{},
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
  }) {
    final safePair = pairIndex < 1 ? 1 : pairIndex;
    final firstWeekNum = (safePair - 1) * 2 + 1;
    final secondWeekNum = firstWeekNum + 1;
    final loggedKeys = attendanceMap.entries
        .where((e) => e.value.hasLoggedActivity)
        .map((e) => e.key)
        .toSet();

    return OjtTwoWeekPair(
      pairIndex: safePair,
      week1: buildWeek(
        firstWeekNum,
        settings,
        loggedDateKeys: loggedKeys,
        customHolidays: customHolidays,
      ),
      week2: buildWeek(
        secondWeekNum,
        settings,
        loggedDateKeys: loggedKeys,
        customHolidays: customHolidays,
      ),
    );
  }

  /// Returns filtered active dates between [start] and [end] inclusive,
  /// respecting [settings.workDays], [settings.excludedDates],
  /// [settings.includeUnloggedHolidays], and [loggedDateKeys].
  static List<DateTime> buildDatesInRange({
    required DateTime start,
    required DateTime end,
    required OjtSettings settings,
    Set<String> loggedDateKeys = const <String>{},
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
  }) {
    final s = DateTime(start.year, start.month, start.day);
    final e = DateTime(end.year, end.month, end.day);
    final effectiveEnd = e.isBefore(s) ? s : e;
    final excludedSet = settings.excludedDates.toSet();

    final result = <DateTime>[];
    for (var day = s;
        !day.isAfter(effectiveEnd);
        day = DateTime(day.year, day.month, day.day + 1)) {
      final key = PhHolidayCalendar.toDateKey(day);
      final hasLog = loggedDateKeys.contains(key);
      final isWorkday = settings.workDays.contains(day.weekday);
      final isExcluded = excludedSet.contains(key);
      final holiday =
          PhHolidayCalendar.lookup(day, customHolidays: customHolidays);

      if (hasLog ||
          (isWorkday &&
              !isExcluded &&
              (holiday == null || settings.includeUnloggedHolidays))) {
        result.add(day);
      }
    }
    return result;
  }

  /// Splits an arbitrary date range `[start..end]` into a first calendar week
  /// group and remaining dates so the Daily Attendance Report retains the
  /// 1-blank-row separator between week 1 and subsequent week(s).
  static (List<DateTime>, List<DateTime>) splitRangeIntoTwoWeekGroups({
    required DateTime start,
    required DateTime end,
    required OjtSettings settings,
    Set<String> loggedDateKeys = const <String>{},
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
  }) {
    final dates = buildDatesInRange(
      start: start,
      end: end,
      settings: settings,
      loggedDateKeys: loggedDateKeys,
      customHolidays: customHolidays,
    );
    if (dates.isEmpty) {
      return (const <DateTime>[], const <DateTime>[]);
    }

    final firstWeekMonday = startOfWeekMonday(dates.first);
    final firstWeekSunday = firstWeekMonday.add(const Duration(days: 6));

    final group1 = <DateTime>[];
    final group2 = <DateTime>[];
    for (final d in dates) {
      if (!d.isAfter(firstWeekSunday)) {
        group1.add(d);
      } else {
        group2.add(d);
      }
    }
    return (group1, group2);
  }
}
