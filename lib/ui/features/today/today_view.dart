import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../domain/models/attendance_entry.dart';
import '../../../domain/models/holiday_entry.dart';
import '../../../domain/services/hours_calculator.dart';
import '../../../domain/services/ojt_forecast_service.dart';
import '../../../domain/services/ph_holiday_calendar.dart';
import '../../../domain/services/time_guard_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/minimal_components.dart';
import '../../core/widgets/pixel_art_view.dart';
import '../../view_models/ojt_view_model.dart';
import '../attendance/attendance_editor_sheet.dart';

/// Home screen following the Minimalist Neutral + Muted Accent design spec.
class TodayView extends StatefulWidget {
  const TodayView({
    super.key,
    required this.viewModel,
    this.onOpenProgressForDate,
  });

  final OjtViewModel viewModel;
  final ValueChanged<DateTime>? onOpenProgressForDate;

  @override
  State<TodayView> createState() => _TodayViewState();
}

enum _TimeOutChoice {
  creditedTarget,
  actualTime,
  cancel,
}

class _TodayViewState extends State<TodayView> {
  late DateTime _now;
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  Future<void> _handleTimeInTap(
    BuildContext context,
    DateTime now,
    HolidayEntry? holiday,
  ) async {
    final todayKey = PhHolidayCalendar.toDateKey(now);
    final todayEntry = widget.viewModel.attendanceMap[todayKey];
    final guard = TimeGuardService.evaluateTimeIn(
      now: now,
      settings: widget.viewModel.settings,
      holiday: holiday,
      entry: todayEntry,
    );
    if (guard.requiresPrompt) {
      final confirmed = await _showGuardDialog(context, guard);
      if (!confirmed) return;
    }
    await widget.viewModel.timeInNow(now);
  }

  Future<void> _handleTimeOutTap(
    BuildContext context,
    DateTime now,
    int plannedOtMinutes,
    bool isDoubleOt,
  ) async {
    final settings = widget.viewModel.settings;
    final todayKey = PhHolidayCalendar.toDateKey(now);
    final todayEntry = widget.viewModel.attendanceMap[todayKey];
    final guard = TimeGuardService.evaluateTimeOut(
      now: now,
      settings: settings,
      plannedOtMinutes: plannedOtMinutes,
      isDoubleOt: isDoubleOt,
      entry: todayEntry,
    );
    final nowMins = now.hour * 60 + now.minute;
    final creditedMins = HoursCalculator.computeCreditedTimeOutMinutes(
      nowMinutes: nowMins,
      settings: settings,
      plannedOtMinutes: plannedOtMinutes,
      shiftEndMinutesOverride: todayEntry?.shiftEndMinutes,
    );

    int? overrideMins;
    bool usedCreditedOut = false;

    if (guard.requiresPrompt && guard.isEarlyTimeOut && plannedOtMinutes > 0) {
      final baseEntry = widget.viewModel.attendanceMap[todayKey] ??
          AttendanceEntry(
            dateKey: todayKey,
            status: AttendanceStatus.present,
            timeInMinutes: nowMins,
          );
      final creditedHrs = widget.viewModel.computeHours(
        baseEntry.copyWith(
          status: AttendanceStatus.present,
          timeOutMinutes: creditedMins,
        ),
      );
      final actualHrs = widget.viewModel.computeHours(
        baseEntry.copyWith(
          status: AttendanceStatus.present,
          timeOutMinutes: nowMins,
        ),
      );
      final choice = await _showEarlyTimeOutOptionsDialog(
        context: context,
        guard: guard,
        creditedMinutes: creditedMins,
        actualMinutes: nowMins,
        creditedHours: creditedHrs,
        actualHours: actualHrs,
      );
      if (choice == _TimeOutChoice.cancel) return;
      if (choice == _TimeOutChoice.creditedTarget) {
        overrideMins = creditedMins;
        usedCreditedOut = true;
      } else {
        overrideMins = nowMins;
      }
    } else if (guard.requiresPrompt) {
      final confirmed = await _showGuardDialog(context, guard);
      if (!confirmed) return;
      if (isDoubleOt && plannedOtMinutes > 0) {
        overrideMins = creditedMins;
        usedCreditedOut = true;
      }
    } else if (isDoubleOt && plannedOtMinutes > 0) {
      overrideMins = creditedMins;
      usedCreditedOut = true;
    }

    await widget.viewModel.timeOutNow(now, overrideMins);
    if (!context.mounted) return;
    final updated = widget.viewModel.attendanceMap[todayKey];
    final loggedMins = updated?.timeOutMinutes ?? (overrideMins ?? nowMins);
    final hrs = updated != null ? widget.viewModel.computeHours(updated) : null;
    final hrsText = hrs != null
        ? ' (${HoursCalculator.formatDecimalHours(hrs)} hrs)'
        : '';
    final snackText = usedCreditedOut && loggedMins != nowMins
        ? 'Clocked out at ${HoursCalculator.formatTimeWithPeriod(nowMins)} · Logged ${HoursCalculator.formatTimeWithPeriod(loggedMins)}$hrsText'
        : 'Clocked out$hrsText';
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(snackText),
        action: widget.onOpenProgressForDate != null
            ? SnackBarAction(
                label: 'Log Duties',
                onPressed: () => widget.onOpenProgressForDate!(now),
              )
            : null,
      ),
    );
  }

  Future<_TimeOutChoice> _showEarlyTimeOutOptionsDialog({
    required BuildContext context,
    required TimeGuardResult guard,
    required int creditedMinutes,
    required int actualMinutes,
    required double? creditedHours,
    required double? actualHours,
  }) async {
    final creditedHrsSuffix = creditedHours != null
        ? ' · ${HoursCalculator.formatDecimalHours(creditedHours)} hrs'
        : '';
    final actualHrsSuffix = actualHours != null
        ? ' · ${HoursCalculator.formatDecimalHours(actualHours)} hrs'
        : '';

    final choice = await showDialog<_TimeOutChoice>(
      context: context,
      builder: (ctx) {
        final p = ctx.palette;
        return AlertDialog(
          title: Row(
            children: <Widget>[
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: p.accentDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  guard.title,
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: p.primaryText,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                guard.message,
                style: TextStyle(
                  fontFamily: 'PlusJakartaSans',
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  height: 1.45,
                  color: p.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () =>
                    Navigator.pop(ctx, _TimeOutChoice.creditedTarget),
                child: Text(
                  'Log Target Out (${HoursCalculator.formatTimeWithPeriod(creditedMinutes)}$creditedHrsSuffix)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => Navigator.pop(ctx, _TimeOutChoice.actualTime),
                child: Text(
                  'Log Actual (${HoursCalculator.formatTimeWithPeriod(actualMinutes)}$actualHrsSuffix)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(ctx, _TimeOutChoice.cancel),
              child: const Text('Cancel'),
            ),
          ],
        );
      },
    );
    return choice ?? _TimeOutChoice.cancel;
  }

  Future<bool> _showGuardDialog(
    BuildContext context,
    TimeGuardResult guard,
  ) async {
    final isConfirm = guard.severity == TimeGuardSeverity.confirm;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final p = ctx.palette;
        return AlertDialog(
          title: Row(
            children: <Widget>[
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isConfirm ? p.primaryText : p.accentDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  guard.title,
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: p.primaryText,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            guard.message,
            style: TextStyle(
              fontFamily: 'PlusJakartaSans',
              fontSize: 13,
              fontWeight: FontWeight.w500,
              height: 1.45,
              color: p.textSecondary,
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: isConfirm
                  ? FilledButton.styleFrom(
                      backgroundColor: p.primaryText,
                      foregroundColor: p.onPrimaryPill,
                    )
                  : null,
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(guard.confirmLabel),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }

  Future<void> _handleMarkHolidayTap(
    BuildContext context,
    DateTime now,
    HolidayEntry holiday,
    AttendanceEntry? entry,
  ) async {
    final hasLoggedHours = entry != null &&
        (entry.timeInMinutes != null ||
            entry.timeOutMinutes != null ||
            entry.manualHoursOverride != null);
    if (hasLoggedHours) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) {
          final p = ctx.palette;
          final details = <String>[
            if (entry.timeInMinutes != null)
              'Time-In ${HoursCalculator.formatTimeWithPeriod(entry.timeInMinutes)}',
            if (entry.timeOutMinutes != null)
              'Time-Out ${HoursCalculator.formatTimeWithPeriod(entry.timeOutMinutes)}',
            if (entry.manualHoursOverride != null)
              'Manual Hours ${entry.manualHoursOverride!.toStringAsFixed(1)}',
          ].join(' • ');
          return AlertDialog(
            title: Text(
              'Mark as Holiday?',
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: p.primaryText,
              ),
            ),
            content: Text(
              'Today already has logged activity ($details). Marking today as ${holiday.name} will replace the logged status.',
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 13,
                fontWeight: FontWeight.w500,
                height: 1.45,
                color: p.textSecondary,
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: p.primaryText,
                  foregroundColor: p.onPrimaryPill,
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Mark Holiday'),
              ),
            ],
          );
        },
      );
      if (confirmed != true) return;
    }
    await widget.viewModel.markAsHoliday(now, note: holiday.name);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final now = _now;
    final todayKey = PhHolidayCalendar.toDateKey(now);
    final entry = widget.viewModel.attendanceMap[todayKey];
    final holiday = widget.viewModel.lookupHoliday(now);
    final settings = widget.viewModel.settings;
    final weekNum = widget.viewModel.currentWeekNumber(now);
    final currentWeek = widget.viewModel.buildWeek(weekNum);
    final plannedOt = widget.viewModel.effectivePlannedOtForDate(now);
    final isDoubleOt =
        widget.viewModel.isDoubleOtForDate(now) && plannedOt > 0;
    final effectiveShiftStart =
        entry?.shiftStartMinutes ?? settings.shiftStartMinutes;
    final effectiveShiftEndBase =
        entry?.shiftEndMinutes ?? settings.shiftEndMinutes;
    final hasCustomShift = effectiveShiftStart != settings.shiftStartMinutes ||
        effectiveShiftEndBase != settings.shiftEndMinutes;

    final hasTimeIn = entry?.status == AttendanceStatus.present &&
        entry?.timeInMinutes != null;
    final hasTimeOut = entry?.status == AttendanceStatus.present &&
        entry?.timeOutMinutes != null;
    final isNonWorkingStatus =
        entry != null && entry.status != AttendanceStatus.present;

    final canTimeIn = !hasTimeIn && !isNonWorkingStatus;
    final canTimeOut = hasTimeIn && !hasTimeOut;

    final isLiveOnDuty = hasTimeIn && !hasTimeOut;
    final todayHours = entry != null
        ? (isLiveOnDuty
            ? HoursCalculator.computeLiveDecimalHours(entry, now, settings)
            : widget.viewModel.computeHours(entry))
        : null;
    final todayHoursText = todayHours != null
        ? HoursCalculator.formatDecimalHours(todayHours)
        : (isNonWorkingStatus ? '-' : '0.0');

    String statusText;
    if (entry == null) {
      statusText = holiday != null ? 'Holiday' : 'Ready';
    } else if (entry.status != AttendanceStatus.present) {
      statusText = entry.status.label;
    } else if (hasTimeOut) {
      statusText = 'Logged';
    } else if (hasTimeIn) {
      statusText = 'On Duty';
    } else {
      statusText = 'Ready';
    }

    String timeSummary;
    if (entry == null) {
      timeSummary = 'No logs yet';
    } else if (entry.status != AttendanceStatus.present) {
      timeSummary = holiday != null && entry.status == AttendanceStatus.holiday
          ? holiday.name
          : entry.status.label;
    } else if (isLiveOnDuty) {
      final inStr = HoursCalculator.formatTimeWithPeriod(entry.timeInMinutes);
      final liveMins =
          HoursCalculator.computeLiveElapsedMinutes(entry, now, settings);
      final nowMins = now.hour * 60 + now.minute;
      if (liveMins > 0) {
        timeSummary = '$inStr – now (${_formatOtShort(liveMins)})';
      } else if (settings.useShiftClamping &&
          nowMins < effectiveShiftStart) {
        timeSummary =
            '$inStr – starts ${HoursCalculator.formatTimeWithPeriod(effectiveShiftStart)}';
      } else {
        timeSummary = '$inStr – now';
      }
    } else {
      final inStr = HoursCalculator.formatTimeWithPeriod(entry.timeInMinutes);
      final outStr = HoursCalculator.formatTimeWithPeriod(entry.timeOutMinutes);
      timeSummary = '$inStr – $outStr';
    }

    double thisWeekHours = 0.0;
    for (final day in currentWeek.dates) {
      final dayEntry =
          widget.viewModel.attendanceMap[PhHolidayCalendar.toDateKey(day)];
      if (dayEntry != null) {
        final hrs = widget.viewModel.computeHours(dayEntry);
        if (hrs != null) thisWeekHours += hrs;
      }
    }

    final totalRendered = widget.viewModel.totalRenderedHours;
    final targetHours =
        settings.requiredTotalHours > 0 ? settings.requiredTotalHours : 486.0;
    final remainingHours = (targetHours - totalRendered).clamp(0.0, targetHours);
    final progressRatio = (totalRendered / targetHours).clamp(0.0, 1.0);
    final forecast = OjtForecastService.calculate(
      settings: settings,
      attendanceMap: widget.viewModel.attendanceMap,
      customHolidays: widget.viewModel.customHolidays,
      now: now,
    );

    final clockMain = DateFormat('hh:mm').format(now);
    final clockPeriod = DateFormat('a').format(now);
    final weekRangeLabel =
        '${DateFormat('MMM d').format(currentWeek.effectiveStart)} – ${DateFormat('MMM d').format(currentWeek.effectiveEnd)}';

    final isWorkday = settings.workDays.contains(now.weekday);
    final isExcluded = settings.excludedDates.contains(todayKey);
    final dayTypeLabel = holiday != null
        ? 'Holiday'
        : (isExcluded
            ? 'Skipped Day'
            : (isWorkday ? 'Workday' : 'Rest Day'));

    final physicalShiftEnd = HoursCalculator.physicalTargetOutMinutes(
      settings: settings,
      plannedOtMinutes: plannedOt,
      isDoubleOt: isDoubleOt,
      shiftEndMinutesOverride: entry?.shiftEndMinutes,
    );
    final effectiveShiftEnd = effectiveShiftEndBase + plannedOt;
    final otLabel = plannedOt > 0
        ? (isDoubleOt
            ? ' (+${_formatOtShort(plannedOt)} 2× OT)'
            : ' (+${_formatOtShort(plannedOt)} OT)')
        : '';
    final shiftSummary = settings.useShiftClamping
        ? 'Shift ${HoursCalculator.formatTimeWithPeriod(effectiveShiftStart)} – ${HoursCalculator.formatTimeWithPeriod(effectiveShiftEnd)}$otLabel'
        : 'Exact Elapsed Time$otLabel';
    final lunchSummary =
        settings.deductLunchBreak ? 'Lunch -1 hr' : 'Lunch Included';

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: p.accentDark,
        backgroundColor: p.background,
        onRefresh: widget.viewModel.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                if (p.charm != null) ...<Widget>[
                  PixelArtView(p.charm!.badge, height: 20),
                  const SizedBox(width: 9),
                ],
                Expanded(
                  child: Text(
                    'ojTracker',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'PlusJakartaSans',
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: p.primaryText,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: p.surfaceSecondary,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: p.border),
                      ),
                      child: Text(
                        'WEEK $weekNum',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                          color: p.accentDark,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: widget.viewModel.refresh,
                      child: Tooltip(
                        message: 'Refresh',
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: p.surfaceSecondary,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: p.border),
                          ),
                          child: Icon(
                            Icons.refresh_rounded,
                            size: 16,
                            color: p.primaryText,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          const SizedBox(height: 16),
          MinimalCard(
            padding: const EdgeInsets.all(20),
            borderRadius: 28,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        DateFormat('EEEE, MMM d, yyyy')
                            .format(now)
                            .toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                          color: p.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: p.surfaceSecondary,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: p.border),
                      ),
                      child: Text(
                        dayTypeLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: p.primaryText,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: <Widget>[
                      Text(
                        clockMain,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 44,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.9,
                          height: 1.05,
                          color: p.primaryText,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        clockPeriod,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                const Divider(),
                const SizedBox(height: 10),
                Text(
                  '$shiftSummary • $lunchSummary',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: p.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    if (hasCustomShift) ...<Widget>[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: p.lightAccent,
                          borderRadius: BorderRadius.circular(9999),
                          border: Border.all(color: p.border),
                        ),
                        child: Text(
                          'Custom Shift',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: p.accentDark,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    const Spacer(),
                    GestureDetector(
                      onTap: () => showAttendanceEditorSheet(
                        context: context,
                        viewModel: widget.viewModel,
                        date: now,
                        detectedHoliday: holiday,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: p.surfaceSecondary,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: p.border),
                        ),
                        child: Text(
                          'Edit Time / Shift',
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: p.accentDark,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (holiday != null) ...<Widget>[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: p.surfaceSecondary,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: p.border),
              ),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: p.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${holiday.isSpecial ? "Special" : "Regular"} Holiday: ${holiday.name}',
                      style: TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: p.primaryText,
                      ),
                    ),
                  ),
                  if (entry?.status != AttendanceStatus.holiday) ...<Widget>[
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () => _handleMarkHolidayTap(
                        context,
                        now,
                        holiday,
                        entry,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: p.background,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: p.border),
                        ),
                        child: Text(
                          'Mark Holiday',
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: p.accentDark,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          MinimalActionButton(
            label: hasTimeIn ? 'Timed In' : 'Time In',
            icon: Icons.login_rounded,
            isPrimaryActive: canTimeIn,
            onTap: canTimeIn
                ? () => _handleTimeInTap(context, now, holiday)
                : null,
          ),
          const SizedBox(height: 12),
          MinimalActionButton(
            label: hasTimeOut ? 'Timed Out' : 'Time Out',
            icon: Icons.logout_rounded,
            isPrimaryActive: canTimeOut,
            onTap: canTimeOut
                ? () => _handleTimeOutTap(
                      context,
                      now,
                      plannedOt,
                      isDoubleOt,
                    )
                : null,
          ),
          const SizedBox(height: 12),
          PressableScale(
            onTap: () => showAttendanceEditorSheet(
              context: context,
              viewModel: widget.viewModel,
              date: now,
              detectedHoliday: holiday,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: p.surfaceSecondary,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: p.border, width: 1),
              ),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: p.lightAccent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.edit_calendar_outlined,
                      size: 18,
                      color: p.primaryText,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Adjust Times or Day Status',
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: p.primaryText,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Edit Time-In/Out, Holiday, or Absent',
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: p.textSecondary,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(
                child: MinimalCard(
                  padding: const EdgeInsets.all(20),
                  borderRadius: 28,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const MinimalCardLabel("TODAY'S HOURS"),
                      const SizedBox(height: 10),
                      Text(
                        todayHoursText,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: p.primaryText,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        timeSummary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: MinimalCard(
                  padding: const EdgeInsets.all(20),
                  borderRadius: 28,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const MinimalCardLabel('STATUS'),
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: p.accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              statusText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'PlusJakartaSans',
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: p.primaryText,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        dayTypeLabel,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          MinimalCard(
            padding: const EdgeInsets.all(20),
            borderRadius: 28,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    const MinimalCardLabel('OVERTIME (OT) TARGET'),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        isDoubleOt
                            ? 'Leave ${HoursCalculator.formatTimeWithPeriod(physicalShiftEnd)} → ${HoursCalculator.formatTimeWithPeriod(effectiveShiftEnd)}'
                            : (plannedOt > 0
                                ? 'Target Out: ${HoursCalculator.formatTimeWithPeriod(effectiveShiftEnd)}'
                                : 'Regular ${HoursCalculator.formatTimeWithPeriod(effectiveShiftEndBase)}'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: p.accentDark,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    ...const <MapEntry<int, String>>[
                      MapEntry(0, 'Off'),
                      MapEntry(60, '+1h'),
                      MapEntry(120, '+2h'),
                      MapEntry(180, '+3h'),
                      MapEntry(240, '+4h'),
                    ].map((opt) {
                      final selected = plannedOt == opt.key;
                      return GestureDetector(
                        onTap: () => widget.viewModel.setTodayPlannedOt(
                          opt.key,
                          now,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color:
                                selected ? p.primaryText : p.surfaceSecondary,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: selected ? p.primaryText : p.border,
                            ),
                          ),
                          child: Text(
                            opt.value,
                            style: TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color:
                                  selected ? p.onPrimaryPill : p.textSecondary,
                            ),
                          ),
                        ),
                      );
                    }),
                    GestureDetector(
                      onTap: () => widget.viewModel.setTodayDoubleOt(
                        !isDoubleOt,
                        now,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isDoubleOt ? p.accentDark : p.lightAccent,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDoubleOt ? p.accentDark : p.border,
                          ),
                        ),
                        child: Text(
                          '2× OT',
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isDoubleOt ? p.onPrimaryPill : p.accentDark,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        isDoubleOt
                            ? '2× OT active · Leave ${_formatOtShort(plannedOt ~/ 2)} after shift'
                            : (plannedOt > 0
                                ? 'Planned Today: +${_formatOtShort(plannedOt)}'
                                : 'No overtime planned today'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: p.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        _SmallStepButton(
                          label: '-30m',
                          onTap: plannedOt >= 30
                              ? () => widget.viewModel.setTodayPlannedOt(
                                    plannedOt - 30,
                                    now,
                                  )
                              : null,
                        ),
                        const SizedBox(width: 6),
                        _SmallStepButton(
                          label: '+30m',
                          onTap: () => widget.viewModel.setTodayPlannedOt(
                            plannedOt + 30,
                            now,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          PressableScale(
            onTap: () => _openForecastSheet(context, now),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: p.goalCardBg,
                borderRadius: BorderRadius.circular(32),
                border: Border.all(color: p.goalCardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      MinimalCardLabel(
                        'OJT HOURS GOAL',
                        color: p.goalCardMuted,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          weekRangeLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: p.goalCardMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: <Widget>[
                        Text(
                          HoursCalculator.formatDecimalHours(totalRendered),
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            color: p.goalCardText,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '/ ${targetHours.toStringAsFixed(0)} hrs',
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: p.goalCardMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(9999),
                    child: Container(
                      height: 12,
                      width: double.infinity,
                      color: p.goalCardTrack,
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: progressRatio,
                        child: Container(
                          height: 12,
                          decoration: BoxDecoration(
                            color: p.goalCardAccent,
                            borderRadius: BorderRadius.circular(9999),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    height: 1,
                    color: p.goalCardDivider,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          'This Week: ${HoursCalculator.formatDecimalHours(thisWeekHours)} hrs',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: p.goalCardMuted,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Remaining: ${HoursCalculator.formatDecimalHours(remainingHours)} hrs',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: p.goalCardMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: p.goalCardTrack,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            _buildGoalForecastLine(forecast),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: p.goalCardText,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: p.goalCardMuted,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          MinimalCard(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            borderRadius: 24,
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Lunch Break Deduction (1 hr)',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: p.primaryText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        settings.deductLunchBreak
                            ? 'Subtracted on shifts >= 5 hours'
                            : 'Included in daily rendered hours',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                MinimalToggle(
                  value: settings.deductLunchBreak,
                  onChanged: (val) => widget.viewModel.updateSettings(
                    settings.copyWith(deductLunchBreak: val),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  static String _buildGoalForecastLine(OjtForecastResult forecast) {
    final fmt = DateFormat('MMM d, yyyy');
    switch (forecast.status) {
      case OjtForecastStatus.completed:
        return 'Goal reached · ${HoursCalculator.formatDecimalHours(forecast.completedHours)} hrs completed';
      case OjtForecastStatus.ahead:
        final dateStr = fmt.format(forecast.estimatedFinishDate!);
        final days = forecast.workdaysAheadOfTarget;
        return 'Est. finish: $dateStr · ${days}d ahead';
      case OjtForecastStatus.onTrack:
        final dateStr = fmt.format(forecast.estimatedFinishDate!);
        return 'Est. finish: $dateStr · On track';
      case OjtForecastStatus.behind:
        final dateStr = fmt.format(forecast.estimatedFinishDate!);
        return 'Est. finish: $dateStr · ${HoursCalculator.formatDecimalHours(forecast.shortfallHours)}h behind';
      case OjtForecastStatus.openSchedule:
        final dateStr = fmt.format(forecast.estimatedFinishDate!);
        return 'Est. finish: $dateStr · ${forecast.workdaysNeeded} duty days';
      case OjtForecastStatus.unachievable:
        return 'Adjust workdays or shift rules to forecast';
    }
  }

  static String _forecastHeadlineDate(OjtForecastResult forecast) {
    if (forecast.status == OjtForecastStatus.completed) {
      return 'Completed';
    }
    if (forecast.estimatedFinishDate == null) {
      return 'Unavailable';
    }
    return DateFormat('EEE, MMM d, yyyy').format(forecast.estimatedFinishDate!);
  }

  static String _forecastGuidanceText(OjtForecastResult forecast) {
    final fmt = DateFormat('MMM d, yyyy');
    switch (forecast.status) {
      case OjtForecastStatus.completed:
        return 'You have met or exceeded your ${forecast.requiredHours.toStringAsFixed(0)}-hour OJT requirement.';
      case OjtForecastStatus.ahead:
        final target = fmt.format(forecast.targetEndDate!);
        final days = forecast.workdaysAheadOfTarget;
        return 'Finishing $days duty ${days == 1 ? "day" : "days"} ahead of your $target target.';
      case OjtForecastStatus.onTrack:
        final target = fmt.format(forecast.targetEndDate!);
        return 'Right on pace to finish by your $target target.';
      case OjtForecastStatus.behind:
        final target = fmt.format(forecast.targetEndDate!);
        final extraDays = forecast.extraOneHourOtDaysNeeded;
        if (extraDays != null && extraDays > 0) {
          return 'Short by ${HoursCalculator.formatDecimalHours(forecast.shortfallHours)} hrs for $target. Add +1h OT on $extraDays ${extraDays == 1 ? "day" : "days"} to catch up.';
        }
        return 'Projected past your $target target end date.';
      case OjtForecastStatus.openSchedule:
        return '${forecast.workdaysNeeded} remaining duty ${forecast.workdaysNeeded == 1 ? "day" : "days"} based on your active schedule.';
      case OjtForecastStatus.unachievable:
        return 'Enable at least one active workday and valid shift duration to compute your finish date.';
    }
  }

  Future<void> _openForecastSheet(BuildContext context, DateTime now) async {
    final palette = context.palette;
    final currentSettings = widget.viewModel.settings;
    int simulatedOtMinutes = currentSettings.defaultPlannedOtMinutes;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: palette.background,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final p = ctx.palette;
            final settings = widget.viewModel.settings;
            final simForecast = OjtForecastService.calculate(
              settings: settings,
              attendanceMap: widget.viewModel.attendanceMap,
              customHolidays: widget.viewModel.customHolidays,
              now: now,
              dailyOtMinutesOverride: simulatedOtMinutes,
            );
            final simLabel = simulatedOtMinutes == 0
                ? 'Regular shift'
                : '+${_formatOtShort(simulatedOtMinutes)} OT';

            return Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const MinimalSheetHandle(),
                    const SizedBox(height: 16),
                    const MinimalCardLabel('OJT FORECAST'),
                    const SizedBox(height: 6),
                    Text(
                      'Completion Planner',
                      style: TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        color: p.primaryText,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: p.surfaceSecondary,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: p.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          MinimalCardLabel(
                            'ESTIMATED COMPLETION',
                            color: p.textSecondary,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _forecastHeadlineDate(simForecast),
                            style: TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: p.primaryText,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _forecastGuidanceText(simForecast),
                            style: TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              fontSize: 13,
                              height: 1.45,
                              color: p.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    _ForecastMetricRow(
                      label: 'Remaining Hours',
                      value:
                          '${HoursCalculator.formatDecimalHours(simForecast.remainingHours)} hrs',
                    ),
                    _ForecastMetricRow(
                      label: 'Duty Days Needed',
                      value: '${simForecast.workdaysNeeded} days',
                    ),
                    _ForecastMetricRow(
                      label: 'Daily Rate ($simLabel)',
                      value:
                          '${HoursCalculator.formatDecimalHours(simForecast.effectiveDailyHours)} hrs/day',
                    ),
                    _ForecastMetricRow(
                      label: 'Holidays Skipped',
                      value: '${simForecast.holidaysSkipped}',
                    ),
                    if (simForecast.targetEndDate != null)
                      _ForecastMetricRow(
                        label: 'Target End Date',
                        value: DateFormat('MMM d, yyyy')
                            .format(simForecast.targetEndDate!),
                      ),
                    if (simForecast.isOtCappedByRule &&
                        simulatedOtMinutes > 0) ...<Widget>[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: p.lightAccent,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: p.border),
                        ),
                        child: Text(
                          'Overtime rule is currently "Cap at shift end", so simulated OT does not add hours.',
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: p.accentDark,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    MinimalCardLabel(
                      'WHAT-IF DAILY OT',
                      color: p.textSecondary,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <int>[0, 60, 120, 180].map((otMins) {
                        final selected = simulatedOtMinutes == otMins;
                        final label = otMins == 0
                            ? 'Regular'
                            : '+${otMins ~/ 60}h OT';
                        return GestureDetector(
                          onTap: () => setSheetState(
                            () => simulatedOtMinutes = otMins,
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? p.primaryText
                                  : p.surfaceSecondary,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: selected ? p.primaryText : p.border,
                              ),
                            ),
                            child: Text(
                              label,
                              style: TextStyle(
                                fontFamily: 'PlusJakartaSans',
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: selected
                                    ? p.onPrimaryPill
                                    : p.textSecondary,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    if (simulatedOtMinutes !=
                        settings.defaultPlannedOtMinutes) ...<Widget>[
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: () async {
                          await widget.viewModel.updateSettings(
                            settings.copyWith(
                              defaultPlannedOtMinutes: simulatedOtMinutes,
                            ),
                          );
                          if (!ctx.mounted) return;
                          Navigator.pop(ctx);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  simulatedOtMinutes == 0
                                      ? 'Default daily OT set to Regular shift.'
                                      : 'Default daily OT set to +${_formatOtShort(simulatedOtMinutes)}.',
                                ),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: Text(
                          simulatedOtMinutes == 0
                              ? 'Apply Regular Shift as Default'
                              : 'Apply +${_formatOtShort(simulatedOtMinutes)} as Default Daily OT',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  static String _formatOtShort(int otMinutes) {
    final hours = otMinutes ~/ 60;
    final mins = otMinutes % 60;
    if (hours > 0 && mins > 0) return '${hours}h ${mins}m';
    if (hours > 0) return '${hours}h';
    return '${mins}m';
  }
}

class _SmallStepButton extends StatelessWidget {
  const _SmallStepButton({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: enabled ? p.surfaceSecondary : p.lightAccent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'PlusJakartaSans',
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: enabled ? p.primaryText : p.textTertiary,
          ),
        ),
      ),
    );
  }
}

class _ForecastMetricRow extends StatelessWidget {
  const _ForecastMetricRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 13,
                color: p.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'PlusJakartaSans',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: p.primaryText,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
