import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../domain/models/attendance_entry.dart';
import '../../../domain/services/hours_calculator.dart';
import '../../../domain/services/ph_holiday_calendar.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/minimal_components.dart';
import '../../view_models/ojt_view_model.dart';
import 'attendance_editor_sheet.dart';

/// 2-week Daily Attendance Report viewer/editor mirroring the blank separator
/// row between Week 1 and Week 2 in the PLP attendance form.
class AttendanceView extends StatefulWidget {
  const AttendanceView({super.key, required this.viewModel});

  final OjtViewModel viewModel;

  @override
  State<AttendanceView> createState() => _AttendanceViewState();
}

class _AttendanceViewState extends State<AttendanceView> {
  late int _selectedPairIndex;
  String? _lastStartDate;

  @override
  void initState() {
    super.initState();
    _syncToCurrentStart();
  }

  void _syncToCurrentStart() {
    _lastStartDate = widget.viewModel.settings.ojtStartDate;
    final maxPairs = widget.viewModel.maxSelectablePair;
    final target = (widget.viewModel.currentWeekNumber() + 1) ~/ 2;
    _selectedPairIndex = target.clamp(1, maxPairs);
  }

  Future<void> _handleRefresh() async {
    await widget.viewModel.refresh();
    if (mounted) {
      setState(() => _syncToCurrentStart());
    }
  }

  Future<void> _pickAndAddEntry(BuildContext context) async {
    final initial = widget.viewModel
        .buildTwoWeekPair(_selectedPairIndex)
        .week1
        .effectiveStart;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && context.mounted) {
      await showAttendanceEditorSheet(
        context: context,
        viewModel: widget.viewModel,
        date: picked,
        detectedHoliday: widget.viewModel.lookupHoliday(picked),
      );
      if (mounted) {
        final targetWeek = widget.viewModel.currentWeekNumber(picked);
        final targetPair = (targetWeek + 1) ~/ 2;
        final maxPairs = widget.viewModel.maxSelectablePair;
        setState(() {
          _selectedPairIndex = targetPair.clamp(1, maxPairs);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final currentStart = widget.viewModel.settings.ojtStartDate;
    if (_lastStartDate != currentStart) {
      _syncToCurrentStart();
    }
    final maxPairs = widget.viewModel.maxSelectablePair;
    if (_selectedPairIndex > maxPairs) _selectedPairIndex = maxPairs;
    final pair = widget.viewModel.buildTwoWeekPair(_selectedPairIndex);
    final pairTotal = widget.viewModel.sumPairHours(pair);

    return SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          MinimalDropdownHeader<int>(
            topLabel: '2-WEEK ATTENDANCE',
            value: _selectedPairIndex,
            items: List<DropdownMenuItem<int>>.generate(
              maxPairs,
              (i) {
                final idx = i + 1;
                final w1 = (idx - 1) * 2 + 1;
                final w2 = w1 + 1;
                return DropdownMenuItem<int>(
                  value: idx,
                  child: Text(
                    'Weeks $w1-$w2',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              },
            ),
            onChanged: (val) {
              if (val != null) {
                setState(() => _selectedPairIndex = val);
              }
            },
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: p.primaryText,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                '${HoursCalculator.formatDecimalHours(pairTotal)} hrs',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'PlusJakartaSans',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: p.onPrimaryPill,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _selectedPairIndex > 1
                        ? () => setState(() => _selectedPairIndex--)
                        : null,
                    icon: const Icon(Icons.chevron_left_rounded, size: 18),
                    label: const Text(
                      'Previous',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _selectedPairIndex < maxPairs
                        ? () => setState(() => _selectedPairIndex++)
                        : null,
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            'Next',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        SizedBox(width: 6),
                        Icon(Icons.chevron_right_rounded, size: 18),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickAndAddEntry(context),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text(
                      'Add Entry',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                  onPressed: _handleRefresh,
                  child: const Icon(Icons.refresh_rounded, size: 18),
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: p.accentDark,
              backgroundColor: p.background,
              onRefresh: _handleRefresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
              children: <Widget>[
                _WeekSectionHeader(
                  title: 'Week ${pair.week1.weekNumber}',
                  rangeText:
                      '${DateFormat('MMM d').format(pair.week1.effectiveStart)} – ${DateFormat('MMM d, yyyy').format(pair.week1.effectiveEnd)}',
                ),
                if (pair.week1.dates.isEmpty &&
                    pair.week1.exemptedHolidayDates.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: MinimalCard(
                      padding: const EdgeInsets.all(16),
                      borderRadius: 20,
                      child: Text(
                        'No duty days scheduled for Week ${pair.week1.weekNumber}. Tap "Add Entry" to log a day manually.',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 12,
                          color: p.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ...pair.week1.dates.map(
                  (d) => _AttendanceDayCard(
                    date: d,
                    viewModel: widget.viewModel,
                  ),
                ),
                ...pair.week1.exemptedHolidayDates.map(
                  (d) => _ExemptedHolidayRow(
                    date: d,
                    viewModel: widget.viewModel,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: p.border),
                    color: p.surfaceSecondary,
                  ),
                  child: Text(
                    'BLANK SEPARATOR ROW IN PDF',
                    style: TextStyle(
                      fontFamily: 'PlusJakartaSans',
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: p.textTertiary,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _WeekSectionHeader(
                  title: 'Week ${pair.week2.weekNumber}',
                  rangeText:
                      '${DateFormat('MMM d').format(pair.week2.effectiveStart)} – ${DateFormat('MMM d, yyyy').format(pair.week2.effectiveEnd)}',
                ),
                if (pair.week2.dates.isEmpty &&
                    pair.week2.exemptedHolidayDates.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: MinimalCard(
                      padding: const EdgeInsets.all(16),
                      borderRadius: 20,
                      child: Text(
                        'No duty days scheduled for Week ${pair.week2.weekNumber}. Tap "Add Entry" to log a day manually.',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 12,
                          color: p.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ...pair.week2.dates.map(
                  (d) => _AttendanceDayCard(
                    date: d,
                    viewModel: widget.viewModel,
                  ),
                ),
                ...pair.week2.exemptedHolidayDates.map(
                  (d) => _ExemptedHolidayRow(
                    date: d,
                    viewModel: widget.viewModel,
                  ),
                ),
              ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekSectionHeader extends StatelessWidget {
  const _WeekSectionHeader({
    required this.title,
    required this.rangeText,
  });

  final String title;
  final String rangeText;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          MinimalCardLabel(title, color: p.textSecondary),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              rangeText,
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
        ],
      ),
    );
  }
}

class _AttendanceDayCard extends StatelessWidget {
  const _AttendanceDayCard({
    required this.date,
    required this.viewModel,
  });

  final DateTime date;
  final OjtViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final key = PhHolidayCalendar.toDateKey(date);
    final entry = viewModel.attendanceMap[key];
    final holiday = viewModel.lookupHoliday(date);
    final hours = entry != null ? viewModel.computeHours(entry) : null;

    String subtitle;
    if (entry == null) {
      subtitle =
          holiday != null ? 'Holiday: ${holiday.name}' : 'Tap to log time';
    } else if (entry.status != AttendanceStatus.present) {
      subtitle = holiday != null && entry.status == AttendanceStatus.holiday
          ? 'Holiday — ${holiday.name}'
          : entry.status.label;
    } else {
      final inText = entry.timeInMinutes != null
          ? HoursCalculator.formatTimeWithPeriod(entry.timeInMinutes)
          : '--';
      final outText = entry.timeOutMinutes != null
          ? HoursCalculator.formatTimeWithPeriod(entry.timeOutMinutes)
          : '--';
      subtitle = '$inText – $outText';
    }

    final isLoggedPresent = entry != null &&
        entry.status == AttendanceStatus.present &&
        hours != null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: MinimalCard(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        borderRadius: 24,
        onTap: () => showAttendanceEditorSheet(
          context: context,
          viewModel: viewModel,
          date: date,
          detectedHoliday: holiday,
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isLoggedPresent
                    ? p.accent
                    : (holiday != null ? p.textSecondary : p.border),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    DateFormat('EEE, MMM d, yyyy').format(date),
                    style: TextStyle(
                      fontFamily: 'PlusJakartaSans',
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: p.primaryText,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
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
            const SizedBox(width: 12),
            Text(
              HoursCalculator.formatDecimalHours(hours),
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: hours != null ? p.primaryText : p.textTertiary,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExemptedHolidayRow extends StatelessWidget {
  const _ExemptedHolidayRow({
    required this.date,
    required this.viewModel,
  });

  final DateTime date;
  final OjtViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final holiday = viewModel.lookupHoliday(date);
    final label = holiday != null
        ? 'Exempted Holiday: ${DateFormat('MMM d').format(date)} — ${holiday.name}'
        : 'Exempted Holiday: ${DateFormat('MMM d, yyyy').format(date)}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: p.surfaceSecondary,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: p.border),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'PlusJakartaSans',
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: p.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: 10),
            GestureDetector(
              onTap: () => showAttendanceEditorSheet(
                context: context,
                viewModel: viewModel,
                date: date,
                detectedHoliday: holiday,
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
                  'Log / Include',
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
      ),
    );
  }
}
