import 'dart:math' as math;

import '../models/attendance_entry.dart';
import '../models/holiday_entry.dart';
import '../models/ojt_settings.dart';
import 'hours_calculator.dart';
import 'ph_holiday_calendar.dart';

/// Pace classification of the projected OJT completion date against the user's
/// target schedule.
enum OjtForecastStatus {
  completed,
  ahead,
  onTrack,
  behind,
  openSchedule,
  unachievable,
}

/// Calculated OJT completion forecast and overtime pace metrics.
class OjtForecastResult {
  const OjtForecastResult({
    required this.completedHours,
    required this.requiredHours,
    required this.remainingHours,
    required this.regularDailyHours,
    required this.effectiveDailyHours,
    required this.dailyOtMinutesUsed,
    required this.isOtCappedByRule,
    required this.estimatedFinishDate,
    required this.targetEndDate,
    required this.workdaysNeeded,
    required this.holidaysSkipped,
    required this.workdaysAvailableBeforeTarget,
    required this.shortfallHours,
    required this.workdaysAheadOfTarget,
    required this.extraOneHourOtDaysNeeded,
    required this.extraHoursPerDayNeeded,
    required this.status,
  });

  final double completedHours;
  final double requiredHours;
  final double remainingHours;
  final double regularDailyHours;
  final double effectiveDailyHours;
  final int dailyOtMinutesUsed;
  final bool isOtCappedByRule;
  final DateTime? estimatedFinishDate;
  final DateTime? targetEndDate;
  final int workdaysNeeded;
  final int holidaysSkipped;
  final int workdaysAvailableBeforeTarget;
  final double shortfallHours;
  final int workdaysAheadOfTarget;
  final int? extraOneHourOtDaysNeeded;
  final double? extraHoursPerDayNeeded;
  final OjtForecastStatus status;
}

/// Pure Dart calculator projecting OJT completion date and OT pace insights
/// from active workdays, PH/custom holidays, excluded dates, and shift rules.
class OjtForecastService {
  const OjtForecastService._();

  static const int _maxHorizonDays = 730;

  /// Computes the expected decimal hours earned on a single duty day with
  /// [otMinutes] of planned overtime beyond [OjtSettings.shiftEndMinutes].
  static double expectedDailyHours(
    OjtSettings settings, {
    int otMinutes = 0,
  }) {
    final safeOt = otMinutes < 0 ? 0 : otMinutes;
    final sample = AttendanceEntry(
      dateKey: '2000-01-01',
      status: AttendanceStatus.present,
      timeInMinutes: settings.shiftStartMinutes,
      timeOutMinutes: settings.shiftEndMinutes + safeOt,
    );
    return HoursCalculator.computeDecimalHours(sample, settings) ?? 0.0;
  }

  /// Calculates remaining hours, projected finish date, skipped holidays, and
  /// OT pace recommendations as of [now].
  static OjtForecastResult calculate({
    required OjtSettings settings,
    required Map<String, AttendanceEntry> attendanceMap,
    required Map<String, HolidayEntry> customHolidays,
    DateTime? now,
    int? dailyOtMinutesOverride,
  }) {
    final current = now ?? DateTime.now();
    final today = DateTime(current.year, current.month, current.day);

    double completedHours = 0.0;
    for (final entry in attendanceMap.values) {
      final hrs = HoursCalculator.computeDecimalHours(entry, settings);
      if (hrs != null) {
        completedHours += hrs;
      }
    }

    final requiredHours = settings.requiredTotalHours;
    final remainingHours = math.max(0.0, requiredHours - completedHours);

    final startAnchor = PhHolidayCalendar.parseDateKey(settings.ojtStartDate);
    final startNorm =
        DateTime(startAnchor.year, startAnchor.month, startAnchor.day);
    final targetEndDate = _parseOptionalDate(settings.ojtEndDate);
    final excludedSet = settings.excludedDates.toSet();

    final dailyOtUsed =
        dailyOtMinutesOverride ?? settings.defaultPlannedOtMinutes;
    final regularDailyHours = expectedDailyHours(settings, otMinutes: 0);
    final effectiveDailyHours = expectedDailyHours(
      settings,
      otMinutes: dailyOtUsed,
    );
    final isOtCappedByRule = settings.useShiftClamping &&
        settings.overtimeRule == OvertimeRule.capAtRegular;

    if (remainingHours <= 1e-9) {
      return OjtForecastResult(
        completedHours: completedHours,
        requiredHours: requiredHours,
        remainingHours: 0.0,
        regularDailyHours: regularDailyHours,
        effectiveDailyHours: effectiveDailyHours,
        dailyOtMinutesUsed: dailyOtUsed,
        isOtCappedByRule: isOtCappedByRule,
        estimatedFinishDate: null,
        targetEndDate: targetEndDate,
        workdaysNeeded: 0,
        holidaysSkipped: 0,
        workdaysAvailableBeforeTarget: 0,
        shortfallHours: 0.0,
        workdaysAheadOfTarget: 0,
        extraOneHourOtDaysNeeded: null,
        extraHoursPerDayNeeded: null,
        status: OjtForecastStatus.completed,
      );
    }

    final todayKey = PhHolidayCalendar.toDateKey(today);
    final todayEntry = attendanceMap[todayKey];
    final todayIsAlreadyFinalized = todayEntry != null &&
        (HoursCalculator.computeDecimalHours(todayEntry, settings) != null ||
            todayEntry.status != AttendanceStatus.present);
    final todayIsActiveOnDuty = todayEntry != null &&
        todayEntry.status == AttendanceStatus.present &&
        todayEntry.timeInMinutes != null &&
        todayEntry.timeOutMinutes == null &&
        todayEntry.manualHoursOverride == null;

    if ((settings.workDays.isEmpty && !todayIsActiveOnDuty) ||
        effectiveDailyHours <= 0) {
      return OjtForecastResult(
        completedHours: completedHours,
        requiredHours: requiredHours,
        remainingHours: remainingHours,
        regularDailyHours: regularDailyHours,
        effectiveDailyHours: effectiveDailyHours,
        dailyOtMinutesUsed: dailyOtUsed,
        isOtCappedByRule: isOtCappedByRule,
        estimatedFinishDate: null,
        targetEndDate: targetEndDate,
        workdaysNeeded: 0,
        holidaysSkipped: 0,
        workdaysAvailableBeforeTarget: 0,
        shortfallHours: remainingHours,
        workdaysAheadOfTarget: 0,
        extraOneHourOtDaysNeeded: null,
        extraHoursPerDayNeeded: null,
        status: OjtForecastStatus.unachievable,
      );
    }

    final scanStartOffset = todayIsAlreadyFinalized ? 1 : 0;

    double accumulated = 0.0;
    int daysCount = 0;
    int holidaysSkipped = 0;
    int workdaysAvailableBeforeTarget = 0;
    double hoursBeforeTarget = 0.0;
    DateTime? estimatedFinishDate;
    int workdaysNeeded = 0;
    int workdaysAheadOfTarget = 0;

    for (int offset = scanStartOffset;
        offset < scanStartOffset + _maxHorizonDays;
        offset++) {
      final d = DateTime(today.year, today.month, today.day + offset);
      if (d.isBefore(startNorm)) {
        continue;
      }

      final key = PhHolidayCalendar.toDateKey(d);
      final entry = attendanceMap[key];
      final holiday =
          PhHolidayCalendar.lookup(d, customHolidays: customHolidays);

      final isTodayLive = offset == 0 && todayIsActiveOnDuty;
      final bool isScheduledWorkday = settings.workDays.contains(d.weekday) &&
          !excludedSet.contains(key) &&
          (entry == null || entry.status == AttendanceStatus.present);
      final bool hasLoggedPresentDay = entry != null &&
          entry.status == AttendanceStatus.present &&
          entry.hasLoggedActivity;

      if (!isTodayLive) {
        if (!isScheduledWorkday) {
          continue;
        }
        // A holiday that was actually logged as Present still counts as work,
        // even when unlogged holidays are otherwise excluded from the forecast.
        if (holiday != null &&
            !settings.includeUnloggedHolidays &&
            !hasLoggedPresentDay) {
          if (estimatedFinishDate == null) {
            holidaysSkipped++;
          }
          continue;
        }
      }

      // Real logged hours (manual override or both times) always win over the
      // projected schedule hours, including per-day shift snapshots.
      final double dayHrs;
      if (entry != null &&
          entry.status == AttendanceStatus.present &&
          (entry.manualHoursOverride != null || entry.hasBothTimes)) {
        dayHrs = HoursCalculator.computeDecimalHours(entry, settings) ?? 0.0;
      } else {
        final int dayOt = dailyOtMinutesOverride ??
            (entry != null
                ? entry.plannedOtMinutes
                : settings.defaultPlannedOtMinutes);
        dayHrs = expectedDailyHours(settings, otMinutes: dayOt);
      }
      if (dayHrs <= 0) {
        continue;
      }

      accumulated += dayHrs;
      daysCount++;

      if (targetEndDate != null && !d.isAfter(targetEndDate)) {
        workdaysAvailableBeforeTarget++;
        hoursBeforeTarget += dayHrs;
      }

      if (estimatedFinishDate == null &&
          accumulated + 1e-9 >= remainingHours) {
        estimatedFinishDate = d;
        workdaysNeeded = daysCount;
      } else if (estimatedFinishDate != null &&
          targetEndDate != null &&
          d.isAfter(estimatedFinishDate) &&
          !d.isAfter(targetEndDate)) {
        workdaysAheadOfTarget++;
      }

      if (estimatedFinishDate != null &&
          (targetEndDate == null || !d.isBefore(targetEndDate))) {
        break;
      }
    }

    if (estimatedFinishDate == null) {
      return OjtForecastResult(
        completedHours: completedHours,
        requiredHours: requiredHours,
        remainingHours: remainingHours,
        regularDailyHours: regularDailyHours,
        effectiveDailyHours: effectiveDailyHours,
        dailyOtMinutesUsed: dailyOtUsed,
        isOtCappedByRule: isOtCappedByRule,
        estimatedFinishDate: null,
        targetEndDate: targetEndDate,
        workdaysNeeded: daysCount,
        holidaysSkipped: holidaysSkipped,
        workdaysAvailableBeforeTarget: workdaysAvailableBeforeTarget,
        shortfallHours: targetEndDate != null
            ? math.max(0.0, remainingHours - hoursBeforeTarget)
            : remainingHours,
        workdaysAheadOfTarget: 0,
        extraOneHourOtDaysNeeded: null,
        extraHoursPerDayNeeded: null,
        status: OjtForecastStatus.unachievable,
      );
    }

    final OjtForecastStatus status;
    double shortfallHours = 0.0;
    int? extraOneHourOtDaysNeeded;
    double? extraHoursPerDayNeeded;

    if (targetEndDate == null) {
      status = OjtForecastStatus.openSchedule;
    } else if (estimatedFinishDate.isAfter(targetEndDate)) {
      status = OjtForecastStatus.behind;
      shortfallHours = math.max(0.0, remainingHours - hoursBeforeTarget);
      if (shortfallHours > 0) {
        extraOneHourOtDaysNeeded = shortfallHours.ceil();
        if (workdaysAvailableBeforeTarget > 0) {
          extraHoursPerDayNeeded =
              shortfallHours / workdaysAvailableBeforeTarget;
        }
      }
    } else if (workdaysAheadOfTarget > 0) {
      status = OjtForecastStatus.ahead;
    } else {
      status = OjtForecastStatus.onTrack;
    }

    return OjtForecastResult(
      completedHours: completedHours,
      requiredHours: requiredHours,
      remainingHours: remainingHours,
      regularDailyHours: regularDailyHours,
      effectiveDailyHours: effectiveDailyHours,
      dailyOtMinutesUsed: dailyOtUsed,
      isOtCappedByRule: isOtCappedByRule,
      estimatedFinishDate: estimatedFinishDate,
      targetEndDate: targetEndDate,
      workdaysNeeded: workdaysNeeded,
      holidaysSkipped: holidaysSkipped,
      workdaysAvailableBeforeTarget: workdaysAvailableBeforeTarget,
      shortfallHours: shortfallHours,
      workdaysAheadOfTarget: workdaysAheadOfTarget,
      extraOneHourOtDaysNeeded: extraOneHourOtDaysNeeded,
      extraHoursPerDayNeeded: extraHoursPerDayNeeded,
      status: status,
    );
  }

  static DateTime? _parseOptionalDate(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    final parsed = PhHolidayCalendar.parseDateKey(trimmed);
    return PhHolidayCalendar.toDateKey(parsed) == trimmed ? parsed : null;
  }
}
