import '../models/attendance_entry.dart';
import '../models/holiday_entry.dart';
import '../models/ojt_settings.dart';
import 'hours_calculator.dart';
import 'ph_holiday_calendar.dart';

/// How strongly a Time-In / Time-Out attempt should warn the user.
enum TimeGuardSeverity {
  none,
  notice,
  confirm,
}

/// Evaluation result returned by [TimeGuardService] before recording a log.
class TimeGuardResult {
  const TimeGuardResult({
    required this.severity,
    this.isEarlyTimeOut = false,
    this.title = '',
    this.message = '',
    this.confirmLabel = 'Confirm',
  });

  static const TimeGuardResult ok =
      TimeGuardResult(severity: TimeGuardSeverity.none);

  final TimeGuardSeverity severity;
  final bool isEarlyTimeOut;
  final String title;
  final String message;
  final String confirmLabel;

  bool get requiresPrompt => severity != TimeGuardSeverity.none;
}

/// Evaluates whether a Time-In or Time-Out action is noticeably early, late,
/// far outside official schedule, or occurring on a non-duty day.
class TimeGuardService {
  const TimeGuardService._();

  static const int _normalEarlyToleranceMins = 30;
  static const int _normalLateToleranceMins = 15;
  static const int _farDeviationMins = 90;

  /// Evaluates a Time-In attempt. When [entry] is supplied, its per-day shift
  /// snapshot (`shiftStartMinutes`) takes precedence over global settings.
  static TimeGuardResult evaluateTimeIn({
    required DateTime now,
    required OjtSettings settings,
    required HolidayEntry? holiday,
    AttendanceEntry? entry,
  }) {
    if (!settings.enableTimeGuardWarnings) {
      return TimeGuardResult.ok;
    }

    final dateKey = PhHolidayCalendar.toDateKey(now);
    final isExcluded = settings.excludedDates.contains(dateKey);
    final isWorkday = settings.workDays.contains(now.weekday);

    if (holiday != null || isExcluded || !isWorkday) {
      final reason = holiday != null
          ? 'today is marked as a holiday (${holiday.name})'
          : (isExcluded
              ? 'today is listed in your skipped non-duty dates'
              : 'today is outside your configured OJT workdays');
      return TimeGuardResult(
        severity: TimeGuardSeverity.confirm,
        title: 'Non-Duty Day Time-In Confirmation',
        message:
            'Please verify: $reason. Are you sure you want to record Time-In for ${HoursCalculator.formatTimeWithPeriod(now.hour * 60 + now.minute)}?',
        confirmLabel: 'Yes, Record Time-In',
      );
    }

    final shiftStart = entry?.shiftStartMinutes ?? settings.shiftStartMinutes;
    final currentMins = now.hour * 60 + now.minute;
    final diff = currentMins - shiftStart;
    final shiftStartLabel =
        HoursCalculator.formatTimeWithPeriod(shiftStart);
    final nowLabel = HoursCalculator.formatTimeWithPeriod(currentMins);

    if (diff >= -_normalEarlyToleranceMins && diff <= _normalLateToleranceMins) {
      return TimeGuardResult.ok;
    }

    if (diff < -_farDeviationMins || diff > _farDeviationMins) {
      final direction = diff < 0 ? 'earlier than' : 'later than';
      final spanText = _formatDuration(diff.abs());
      return TimeGuardResult(
        severity: TimeGuardSeverity.confirm,
        title: 'Unusual Time-In Confirmation',
        message:
            'Your current time ($nowLabel) is $spanText $direction your scheduled shift start ($shiftStartLabel). Are you sure you want to record Time-In now?',
        confirmLabel: 'Yes, Record Time-In',
      );
    }

    if (diff < -_normalEarlyToleranceMins) {
      final clampNote = settings.useShiftClamping
          ? ' Under shift clamping, hours will begin counting at $shiftStartLabel.'
          : '';
      return TimeGuardResult(
        severity: TimeGuardSeverity.notice,
        title: 'Early Time-In Notice',
        message:
            'You are clocking in ${_formatDuration(diff.abs())} ahead of your scheduled start ($shiftStartLabel).$clampNote Proceed with recording Time-In at $nowLabel?',
        confirmLabel: 'Proceed Time-In',
      );
    }

    return TimeGuardResult(
      severity: TimeGuardSeverity.notice,
      title: 'Late Time-In Notice',
      message:
          'You are clocking in ${_formatDuration(diff)} past your scheduled start ($shiftStartLabel). Proceed with recording Time-In at $nowLabel?',
      confirmLabel: 'Proceed Time-In',
    );
  }

  /// Evaluates a Time-Out attempt. When [entry] is supplied, its per-day shift
  /// snapshot (`shiftEndMinutes`) drives the target instead of global settings.
  static TimeGuardResult evaluateTimeOut({
    required DateTime now,
    required OjtSettings settings,
    required int plannedOtMinutes,
    bool isDoubleOt = false,
    AttendanceEntry? entry,
  }) {
    if (!settings.enableTimeGuardWarnings) {
      return TimeGuardResult.ok;
    }

    final shiftEnd = entry?.shiftEndMinutes ?? settings.shiftEndMinutes;
    final currentMins = now.hour * 60 + now.minute;
    final physicalTarget = HoursCalculator.physicalTargetOutMinutes(
      settings: settings,
      plannedOtMinutes: plannedOtMinutes,
      isDoubleOt: isDoubleOt,
      shiftEndMinutesOverride: shiftEnd,
    );
    final creditedTarget =
        shiftEnd + (plannedOtMinutes > 0 ? plannedOtMinutes : 0);
    final diff = currentMins - physicalTarget;
    final targetLabel = HoursCalculator.formatTimeWithPeriod(physicalTarget);
    final creditedLabel = HoursCalculator.formatTimeWithPeriod(creditedTarget);
    final nowLabel = HoursCalculator.formatTimeWithPeriod(currentMins);

    if (diff < -15) {
      final otText = plannedOtMinutes > 0
          ? (isDoubleOt
              ? ' (2x OT leave time for credited target $creditedLabel)'
              : ' (including ${_formatDuration(plannedOtMinutes)} planned OT)')
          : '';
      return TimeGuardResult(
        severity: TimeGuardSeverity.confirm,
        isEarlyTimeOut: true,
        title: 'Early Time-Out Confirmation',
        message:
            'Your current time ($nowLabel) is ${_formatDuration(diff.abs())} before your target Time-Out of $targetLabel$otText. Are you sure you want to record Time-Out now?',
        confirmLabel: 'Yes, Record Time-Out',
      );
    }

    if (diff > 120) {
      return TimeGuardResult(
        severity: TimeGuardSeverity.notice,
        title: 'Extended Shift Time-Out Notice',
        message:
            'You are clocking out ${_formatDuration(diff)} past your target Time-Out ($targetLabel). Proceed with recording Time-Out at $nowLabel?',
        confirmLabel: 'Proceed Time-Out',
      );
    }

    return TimeGuardResult.ok;
  }

  static String _formatDuration(int totalMinutes) {
    final hours = totalMinutes ~/ 60;
    final mins = totalMinutes % 60;
    if (hours > 0 && mins > 0) {
      return '${hours}h ${mins}m';
    }
    if (hours > 0) {
      return '$hours ${hours == 1 ? "hour" : "hours"}';
    }
    return '$mins ${mins == 1 ? "minute" : "minutes"}';
  }
}
