import 'dart:math' as math;

import '../models/attendance_entry.dart';
import '../models/ojt_settings.dart';

/// Pure calculation and formatting utilities for OJT decimal hours and times.
class HoursCalculator {
  const HoursCalculator._();

  /// Computes decimal hours worked (e.g., `8.00`, `7.91`, `10.00`) or `null`
  /// when the entry represents Holiday, Absent, Rest Day, or incomplete times.
  static double? computeDecimalHours(
    AttendanceEntry entry,
    OjtSettings settings,
  ) {
    if (entry.status != AttendanceStatus.present) {
      return null;
    }
    if (entry.manualHoursOverride != null) {
      return _applyDecimalPrecision(
        entry.manualHoursOverride!,
        settings.roundingMode,
      );
    }

    final timeIn = entry.timeInMinutes;
    final timeOut = entry.timeOutMinutes;
    if (timeIn == null || timeOut == null) {
      return null;
    }

    // Prefer the per-day shift snapshot when present so later Settings changes
    // never retroactively alter already-logged hours.
    final shiftStart = entry.shiftStartMinutes ?? settings.shiftStartMinutes;
    final shiftEnd = entry.shiftEndMinutes ?? settings.shiftEndMinutes;

    int effectiveStart;
    int effectiveEnd;

    if (settings.useShiftClamping) {
      effectiveStart = math.max(timeIn, shiftStart);
      if (timeOut <= shiftEnd) {
        effectiveEnd = timeOut;
      } else {
        switch (settings.overtimeRule) {
          case OvertimeRule.capAtRegular:
            effectiveEnd = shiftEnd;
            break;
          case OvertimeRule.wholeHourOnly:
            final wholeOtHours = (timeOut - shiftEnd) ~/ 60;
            effectiveEnd = shiftEnd + wholeOtHours * 60;
            break;
          case OvertimeRule.exactMinutes:
            effectiveEnd = timeOut;
            break;
        }
      }
    } else {
      effectiveStart = timeIn;
      // Support overnight shifts when shift clamping is disabled.
      effectiveEnd = timeOut < timeIn ? timeOut + 1440 : timeOut;
    }

    int elapsedMinutes = effectiveEnd - effectiveStart;
    if (elapsedMinutes <= 0) {
      return 0.0;
    }

    if (settings.deductLunchBreak &&
        elapsedMinutes >= settings.lunchMinElapsedMinutes) {
      elapsedMinutes = math.max(0, elapsedMinutes - settings.lunchBreakMinutes);
    }

    final rawHours = elapsedMinutes / 60.0;
    return _applyDecimalPrecision(rawHours, settings.roundingMode);
  }

  /// Computes live elapsed working minutes for an active On-Duty entry
  /// (`timeInMinutes != null && timeOutMinutes == null`) as of [now].
  static int computeLiveElapsedMinutes(
    AttendanceEntry entry,
    DateTime now,
    OjtSettings settings,
  ) {
    if (entry.status != AttendanceStatus.present || entry.timeInMinutes == null) {
      return 0;
    }
    final timeIn = entry.timeInMinutes!;
    final shiftStart = entry.shiftStartMinutes ?? settings.shiftStartMinutes;
    final shiftEnd = entry.shiftEndMinutes ?? settings.shiftEndMinutes;
    int nowMinutes = now.hour * 60 + now.minute;

    if (settings.useShiftClamping) {
      if (nowMinutes <= timeIn) {
        return 0;
      }
    } else if (nowMinutes < timeIn) {
      // Support live overnight shifts when shift clamping is disabled: the
      // wall clock has already crossed midnight into the next day.
      nowMinutes += 1440;
    }

    final int effectiveStart = settings.useShiftClamping
        ? math.max(timeIn, shiftStart)
        : timeIn;
    int effectiveEnd = nowMinutes;

    if (settings.useShiftClamping && nowMinutes > shiftEnd) {
      switch (settings.overtimeRule) {
        case OvertimeRule.capAtRegular:
          effectiveEnd = shiftEnd;
          break;
        case OvertimeRule.wholeHourOnly:
          final wholeOtHours = (nowMinutes - shiftEnd) ~/ 60;
          effectiveEnd = shiftEnd + wholeOtHours * 60;
          break;
        case OvertimeRule.exactMinutes:
          effectiveEnd = nowMinutes;
          break;
      }
    }

    int elapsedMinutes = effectiveEnd - effectiveStart;
    if (elapsedMinutes <= 0) {
      return 0;
    }

    if (settings.deductLunchBreak &&
        elapsedMinutes >= settings.lunchMinElapsedMinutes) {
      elapsedMinutes = math.max(0, elapsedMinutes - settings.lunchBreakMinutes);
    }
    return elapsedMinutes;
  }

  /// Computes live whole `.0` hours for an active On-Duty entry as of [now],
  /// or falls back to [computeDecimalHours] once Time-Out or manual override is set.
  static double? computeLiveDecimalHours(
    AttendanceEntry entry,
    DateTime now,
    OjtSettings settings,
  ) {
    if (entry.status != AttendanceStatus.present) {
      return null;
    }
    if (entry.manualHoursOverride != null || entry.timeOutMinutes != null) {
      return computeDecimalHours(entry, settings);
    }
    if (entry.timeInMinutes == null) {
      return null;
    }
    final elapsed = computeLiveElapsedMinutes(entry, now, settings);
    return _applyDecimalPrecision(elapsed / 60.0, settings.roundingMode);
  }

  static double _applyDecimalPrecision(double hours, HoursRoundingMode mode) {
    final safeHours = math.max(0.0, hours);
    switch (mode) {
      case HoursRoundingMode.truncate:
        // Tiny epsilon prevents floating-point underflow on exact integers like 8.0.
        return (safeHours + 1e-9).floorToDouble();
      case HoursRoundingMode.round:
        return (safeHours + 1e-9).roundToDouble();
    }
  }

  /// Formats whole rendered hours as `8.0` or `-` when `null`.
  static String formatDecimalHours(double? hours) {
    if (hours == null) return '-';
    return hours.toStringAsFixed(1);
  }

  /// Formats minutes from midnight in 12-hour short form without AM/PM,
  /// matching the PLP attendance form (e.g., `8:00`, `5:15`, `10:00`).
  static String formatShortTime(int? minutes) {
    if (minutes == null) return '';
    final normalized = ((minutes % 1440) + 1440) % 1440;
    final hour24 = normalized ~/ 60;
    final minute = normalized % 60;
    final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
    final mm = minute.toString().padLeft(2, '0');
    return '$hour12:$mm';
  }

  /// Physical target Time-Out minutes for a shift. Under 2x OT credit, the
  /// required physical overtime stay is half of [plannedOtMinutes].
  ///
  /// [shiftEndMinutesOverride] lets callers use a per-day shift snapshot
  /// instead of the global [OjtSettings.shiftEndMinutes].
  static int physicalTargetOutMinutes({
    required OjtSettings settings,
    int plannedOtMinutes = 0,
    bool isDoubleOt = false,
    int? shiftEndMinutesOverride,
  }) {
    final shiftEnd = shiftEndMinutesOverride ?? settings.shiftEndMinutes;
    final safeOt = math.max(0, plannedOtMinutes);
    if (!isDoubleOt || safeOt <= 0) {
      return shiftEnd + safeOt;
    }
    return shiftEnd + (safeOt ~/ 2);
  }

  /// Computes natural shifted Time-Out minutes (`max(targetEnd, now + bonus)`)
  /// so clocking out under 2x OT preserves full credited hours without
  /// unnatural exact `:00` timestamps when staying a few minutes past leave time.
  ///
  /// When the clock-out already reaches the credited target, the logged time is
  /// returned as-is so 2x OT never double-credits late clock-outs.
  static int computeCreditedTimeOutMinutes({
    required int nowMinutes,
    required OjtSettings settings,
    int plannedOtMinutes = 0,
    bool isDoubleOt = false,
    int? shiftEndMinutesOverride,
  }) {
    final shiftEnd = shiftEndMinutesOverride ?? settings.shiftEndMinutes;
    final safeOt = math.max(0, plannedOtMinutes);
    final targetEnd = shiftEnd + safeOt;

    // Already at or past the credited target: keep the real clock-out time.
    if (nowMinutes >= targetEnd) {
      return nowMinutes.clamp(0, 1439);
    }

    // Only shift the logged time when the user leaves before the credited
    // target (e.g., leaving at the 2x physical target still logs full OT).
    final bonus = safeOt > 0 ? (safeOt - (safeOt ~/ 2)) : 0;
    return math.max(targetEnd, nowMinutes + bonus).clamp(0, 1439);
  }

  /// Formats minutes from midnight with AM/PM for UI clarity.
  static String formatTimeWithPeriod(int? minutes) {
    if (minutes == null) return '--:--';
    final normalized = ((minutes % 1440) + 1440) % 1440;
    final hour24 = normalized ~/ 60;
    final period = hour24 >= 12 ? 'PM' : 'AM';
    return '${formatShortTime(normalized)} $period';
  }
}
