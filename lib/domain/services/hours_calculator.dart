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

    int effectiveStart;
    int effectiveEnd;

    if (settings.useShiftClamping) {
      effectiveStart = math.max(timeIn, settings.shiftStartMinutes);
      if (timeOut <= settings.shiftEndMinutes) {
        effectiveEnd = timeOut;
      } else {
        switch (settings.overtimeRule) {
          case OvertimeRule.capAtRegular:
            effectiveEnd = settings.shiftEndMinutes;
            break;
          case OvertimeRule.wholeHourOnly:
            final wholeOtHours = (timeOut - settings.shiftEndMinutes) ~/ 60;
            effectiveEnd = settings.shiftEndMinutes + wholeOtHours * 60;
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

  static double _applyDecimalPrecision(double hours, HoursRoundingMode mode) {
    final safeHours = math.max(0.0, hours);
    switch (mode) {
      case HoursRoundingMode.truncate:
        // Tiny epsilon prevents floating-point underflow on exact integers like 8.00.
        return ((safeHours * 100.0) + 1e-9).floor() / 100.0;
      case HoursRoundingMode.round:
        return (safeHours * 100.0).round() / 100.0;
    }
  }

  /// Formats decimal hours as `8.00` or `-` when `null`.
  static String formatDecimalHours(double? hours) {
    if (hours == null) return '-';
    return hours.toStringAsFixed(2);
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

  /// Formats minutes from midnight with AM/PM for UI clarity.
  static String formatTimeWithPeriod(int? minutes) {
    if (minutes == null) return '--:--';
    final normalized = ((minutes % 1440) + 1440) % 1440;
    final hour24 = normalized ~/ 60;
    final period = hour24 >= 12 ? 'PM' : 'AM';
    return '${formatShortTime(normalized)} $period';
  }
}
