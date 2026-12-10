import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../domain/models/attendance_entry.dart';
import '../../../domain/models/holiday_entry.dart';
import '../../../domain/services/hours_calculator.dart';
import '../../../domain/services/ph_holiday_calendar.dart';
import '../../../domain/services/time_guard_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/minimal_components.dart';
import '../../view_models/ojt_view_model.dart';
import '../attendance/attendance_editor_sheet.dart';

/// Home screen following the Minimalist Neutral + Muted Accent design spec.
class TodayView extends StatefulWidget {
  const TodayView({super.key, required this.viewModel});

  final OjtViewModel viewModel;

  @override
  State<TodayView> createState() => _TodayViewState();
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
    final guard = TimeGuardService.evaluateTimeIn(
      now: now,
      settings: widget.viewModel.settings,
      holiday: holiday,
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
  ) async {
    final guard = TimeGuardService.evaluateTimeOut(
      now: now,
      settings: widget.viewModel.settings,
      plannedOtMinutes: plannedOtMinutes,
    );
    if (guard.requiresPrompt) {
      final confirmed = await _showGuardDialog(context, guard);
      if (!confirmed) return;
    }
    await widget.viewModel.timeOutNow(now);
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
          nowMins < settings.shiftStartMinutes) {
        timeSummary =
            '$inStr – starts ${HoursCalculator.formatTimeWithPeriod(settings.shiftStartMinutes)}';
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

    final effectiveShiftEnd = settings.shiftEndMinutes + plannedOt;
    final otLabel = plannedOt > 0 ? ' (+${_formatOtShort(plannedOt)} OT)' : '';
    final shiftSummary = settings.useShiftClamping
        ? 'Shift ${HoursCalculator.formatTimeWithPeriod(settings.shiftStartMinutes)} – ${HoursCalculator.formatTimeWithPeriod(effectiveShiftEnd)}$otLabel'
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
                      onTap: () => widget.viewModel.markAsHoliday(
                        now,
                        note: holiday.name,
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
                ? () => _handleTimeOutTap(context, now, plannedOt)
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
                        plannedOt > 0
                            ? 'Target Out: ${HoursCalculator.formatTimeWithPeriod(effectiveShiftEnd)}'
                            : 'Regular ${HoursCalculator.formatTimeWithPeriod(settings.shiftEndMinutes)}',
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
                  children: const <MapEntry<int, String>>[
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
                  }).toList(),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        plannedOt > 0
                            ? 'Planned Today: +${_formatOtShort(plannedOt)}'
                            : 'No overtime planned today',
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
          Container(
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
              ],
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
