import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../../data/services/pdf_export_service.dart';
import '../../../domain/services/ph_holiday_calendar.dart';
import '../../../domain/services/week_organizer.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/minimal_components.dart';
import '../../view_models/ojt_view_model.dart';

/// Dedicated Reports tab for generating and exporting Folio PDF forms.
class ReportsView extends StatefulWidget {
  const ReportsView({super.key, required this.viewModel});

  final OjtViewModel viewModel;

  @override
  State<ReportsView> createState() => _ReportsViewState();
}

class _ReportsViewState extends State<ReportsView> {
  late int _attendancePairIndex;
  late int _progressWeekNumber;
  String? _lastStartDate;
  bool _isExporting = false;

  DateTime? _attendanceStartOverride;
  DateTime? _attendanceEndOverride;
  DateTime? _progressStartOverride;
  DateTime? _progressEndOverride;

  @override
  void initState() {
    super.initState();
    _syncToCurrentStart();
  }

  void _syncToCurrentStart() {
    _lastStartDate = widget.viewModel.settings.ojtStartDate;
    final currentWeek = widget.viewModel.currentWeekNumber();
    final maxPairs = widget.viewModel.maxSelectablePair;
    final maxWeeks = widget.viewModel.maxSelectableWeek;
    _attendancePairIndex = ((currentWeek + 1) ~/ 2).clamp(1, maxPairs);
    _progressWeekNumber = currentWeek.clamp(1, maxWeeks);
    _attendanceStartOverride = null;
    _attendanceEndOverride = null;
    _progressStartOverride = null;
    _progressEndOverride = null;
  }

  Future<void> _handleRefresh() async {
    await widget.viewModel.refresh();
    if (mounted) {
      setState(() => _syncToCurrentStart());
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final settings = widget.viewModel.settings;
    if (_lastStartDate != settings.ojtStartDate) {
      _syncToCurrentStart();
    }
    final maxPairs = widget.viewModel.maxSelectablePair;
    if (_attendancePairIndex > maxPairs) _attendancePairIndex = maxPairs;
    final maxWeeks = widget.viewModel.maxSelectableWeek;
    if (_progressWeekNumber > maxWeeks) _progressWeekNumber = maxWeeks;

    final pair = widget.viewModel.buildTwoWeekPair(_attendancePairIndex);
    final week = widget.viewModel.buildWeek(_progressWeekNumber);

    final attStart = _attendanceStartOverride ?? pair.periodStart;
    final attEnd = _attendanceEndOverride ?? pair.periodEnd;
    final progStart = _progressStartOverride ?? week.effectiveStart;
    final progEnd = _progressEndOverride ?? week.effectiveEnd;
    final dateFmt = DateFormat('MMM d, yy');
    final fileDateFmt = DateFormat('yyyyMMdd');

    final loggedAttKeys = widget.viewModel.attendanceMap.entries
        .where((e) => e.value.hasLoggedActivity)
        .map((e) => e.key)
        .toSet();
    final attHasOverride =
        _attendanceStartOverride != null || _attendanceEndOverride != null;
    final rawAttDates = attHasOverride
        ? WeekOrganizer.buildDatesInRange(
            start: attStart,
            end: attEnd,
            settings: settings,
            loggedDateKeys: loggedAttKeys,
            customHolidays: widget.viewModel.customHolidays,
          )
        : <DateTime>[...pair.week1.dates, ...pair.week2.dates];
    final attDatesCount = settings.exportLoggedDaysOnly
        ? rawAttDates
            .where((d) => loggedAttKeys.contains(PhHolidayCalendar.toDateKey(d)))
            .length
        : rawAttDates.length;

    final loggedProgKeys = widget.viewModel.progressMap.entries
        .where((e) => !e.value.isEmpty)
        .map((e) => e.key)
        .toSet();
    final progHasOverride =
        _progressStartOverride != null || _progressEndOverride != null;
    final rawProgDates = progHasOverride
        ? WeekOrganizer.buildDatesInRange(
            start: progStart,
            end: progEnd,
            settings: settings,
            loggedDateKeys: loggedProgKeys,
            customHolidays: widget.viewModel.customHolidays,
          )
        : week.dates;
    final progDatesCount = settings.exportLoggedDaysOnly
        ? rawProgDates
            .where((d) => loggedProgKeys.contains(PhHolidayCalendar.toDateKey(d)))
            .length
        : rawProgDates.length;

    final holidayModeNote = settings.includeUnloggedHolidays
        ? 'All holidays included'
        : 'Holidays exempted unless logged';
    final compiledPairs = widget.viewModel.buildCompilationAttendancePairs();
    final compiledWeeks = widget.viewModel.buildCompilationProgressWeeks();

    return SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          MinimalPageHeader(
            topLabel: 'FOLIO PDF EXPORT',
            title: 'Reports',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  settings.pagePreset.name.toUpperCase(),
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                    color: pal.accentDark,
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: _handleRefresh,
                  child: Tooltip(
                    message: 'Refresh',
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: pal.surfaceSecondary,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: pal.border),
                      ),
                      child: Icon(
                        Icons.refresh_rounded,
                        size: 16,
                        color: pal.primaryText,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: pal.accentDark,
              backgroundColor: pal.background,
              onRefresh: _handleRefresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
                children: <Widget>[
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    decoration: BoxDecoration(
                      color: pal.surfaceSecondary,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: pal.border),
                    ),
                    child: Row(
                      children: <Widget>[
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: pal.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${settings.pagePreset.label} • ${settings.useOfficialHeaderBanner ? "Official PLP & CCS Header" : "Custom Header"}',
                            style: TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: pal.primaryText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                   MinimalCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    borderRadius: 20,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    'Logged Days Only',
                                    style: TextStyle(
                                      fontFamily: 'PlusJakartaSans',
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: pal.primaryText,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    settings.exportLoggedDaysOnly
                                        ? 'Only dates with saved input are printed'
                                        : 'Prints all scheduled workdays in range',
                                    style: TextStyle(
                                      fontFamily: 'PlusJakartaSans',
                                      fontSize: 12,
                                      color: pal.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            MinimalToggle(
                              value: settings.exportLoggedDaysOnly,
                              onChanged: (val) => widget.viewModel.updateSettings(
                                settings.copyWith(exportLoggedDaysOnly: val),
                              ),
                            ),
                          ],
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Divider(),
                        ),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    'Remove Unused Trailing Rows',
                                    style: TextStyle(
                                      fontFamily: 'PlusJakartaSans',
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: pal.primaryText,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    settings.removeExtraPdfRows
                                        ? 'Removes extra blank rows below entries (keeps week separator)'
                                        : 'Pads tables with blank rows to fill form layout',
                                    style: TextStyle(
                                      fontFamily: 'PlusJakartaSans',
                                      fontSize: 12,
                                      color: pal.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            MinimalToggle(
                              value: settings.removeExtraPdfRows,
                              onChanged: (val) => widget.viewModel.updateSettings(
                                settings.copyWith(removeExtraPdfRows: val),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                MinimalCard(
                  padding: const EdgeInsets.all(20),
                  borderRadius: 28,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          const Flexible(
                            child: MinimalCardLabel(
                              'DAILY ATTENDANCE REPORT (2 WEEKS)',
                            ),
                          ),
                          if (attHasOverride)
                            GestureDetector(
                              onTap: () => setState(() {
                                _attendanceStartOverride = null;
                                _attendanceEndOverride = null;
                              }),
                              child: Text(
                                'Reset to auto',
                                style: TextStyle(
                                  fontFamily: 'PlusJakartaSans',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: pal.accentDark,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        value: _attendancePairIndex,
                        isExpanded: true,
                        dropdownColor: pal.background,
                        iconEnabledColor: pal.primaryText,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: pal.primaryText,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Week Number',
                        ),
                        items:
                            List<DropdownMenuItem<int>>.generate(maxPairs, (i) {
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
                        }),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              _attendancePairIndex = val;
                              _attendanceStartOverride = null;
                              _attendanceEndOverride = null;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 12,
                                ),
                              ),
                              onPressed: () async {
                                final picked =
                                    await _pickDate(context, attStart);
                                if (picked != null) {
                                  setState(() {
                                    _attendanceStartOverride = picked;
                                    if (picked.isAfter(attEnd)) {
                                      _attendanceEndOverride = picked;
                                    }
                                  });
                                }
                              },
                              child: Text(
                                'From: ${dateFmt.format(attStart)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 12,
                                ),
                              ),
                              onPressed: () async {
                                final picked = await _pickDate(context, attEnd);
                                if (picked != null) {
                                  setState(() {
                                    _attendanceEndOverride = picked;
                                    if (picked.isBefore(attStart)) {
                                      _attendanceStartOverride = picked;
                                    }
                                  });
                                }
                              },
                              child: Text(
                                'To: ${dateFmt.format(attEnd)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        settings.exportLoggedDaysOnly
                            ? (attDatesCount == 0
                                ? 'No logged entries in this range yet'
                                : '$attDatesCount logged ${attDatesCount == 1 ? "day" : "days"} selected')
                            : '$attDatesCount scheduled ${attDatesCount == 1 ? "day" : "days"} • $holidayModeNote',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: pal.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _previewPdf(
                                title:
                                    'Daily_Attendance_${pair.weekNumberLabel}_${fileDateFmt.format(attStart)}_${fileDateFmt.format(attEnd)}.pdf',
                                buildBytes: () =>
                                    widget.viewModel.buildDailyAttendancePdf(
                                  pairIndex: _attendancePairIndex,
                                  periodStartOverride: _attendanceStartOverride,
                                  periodEndOverride: _attendanceEndOverride,
                                ),
                              ),
                              icon: const Icon(Icons.visibility_outlined,
                                  size: 18),
                              label: const Text(
                                'Preview',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => _sharePdf(
                                filename:
                                    'Daily_Attendance_${pair.weekNumberLabel}_${fileDateFmt.format(attStart)}_${fileDateFmt.format(attEnd)}.pdf',
                                buildBytes: () =>
                                    widget.viewModel.buildDailyAttendancePdf(
                                  pairIndex: _attendancePairIndex,
                                  periodStartOverride: _attendanceStartOverride,
                                  periodEndOverride: _attendanceEndOverride,
                                ),
                              ),
                              icon: const Icon(Icons.share_outlined, size: 18),
                              label: const Text(
                                'Export PDF',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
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
                  padding: const EdgeInsets.all(20),
                  borderRadius: 28,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          const Flexible(
                            child: MinimalCardLabel(
                              'WEEKLY PROGRESS REPORT (1 WEEK)',
                            ),
                          ),
                          if (progHasOverride)
                            GestureDetector(
                              onTap: () => setState(() {
                                _progressStartOverride = null;
                                _progressEndOverride = null;
                              }),
                              child: Text(
                                'Reset to auto',
                                style: TextStyle(
                                  fontFamily: 'PlusJakartaSans',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: pal.accentDark,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        value: _progressWeekNumber,
                        isExpanded: true,
                        dropdownColor: pal.background,
                        iconEnabledColor: pal.primaryText,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: pal.primaryText,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Week #',
                        ),
                        items:
                            List<DropdownMenuItem<int>>.generate(maxWeeks, (i) {
                          final w = i + 1;
                          return DropdownMenuItem<int>(
                            value: w,
                            child: Text(
                              'Week $w',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              _progressWeekNumber = val;
                              _progressStartOverride = null;
                              _progressEndOverride = null;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 12,
                                ),
                              ),
                              onPressed: () async {
                                final picked =
                                    await _pickDate(context, progStart);
                                if (picked != null) {
                                  setState(() {
                                    _progressStartOverride = picked;
                                    if (picked.isAfter(progEnd)) {
                                      _progressEndOverride = picked;
                                    }
                                  });
                                }
                              },
                              child: Text(
                                'From: ${dateFmt.format(progStart)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 12,
                                ),
                              ),
                              onPressed: () async {
                                final picked =
                                    await _pickDate(context, progEnd);
                                if (picked != null) {
                                  setState(() {
                                    _progressEndOverride = picked;
                                    if (picked.isBefore(progStart)) {
                                      _progressStartOverride = picked;
                                    }
                                  });
                                }
                              },
                              child: Text(
                                'To: ${dateFmt.format(progEnd)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        settings.exportLoggedDaysOnly
                            ? (progDatesCount == 0
                                ? 'No logged entries in this range yet'
                                : '$progDatesCount logged ${progDatesCount == 1 ? "day" : "days"} selected')
                            : '$progDatesCount scheduled ${progDatesCount == 1 ? "day" : "days"} • $holidayModeNote',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: pal.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _previewPdf(
                                title:
                                    'Weekly_Progress_Week_${week.weekNumber}_${fileDateFmt.format(progStart)}_${fileDateFmt.format(progEnd)}.pdf',
                                buildBytes: () =>
                                    widget.viewModel.buildWeeklyProgressPdf(
                                  weekNumber: _progressWeekNumber,
                                  periodStartOverride: _progressStartOverride,
                                  periodEndOverride: _progressEndOverride,
                                ),
                              ),
                              icon: const Icon(Icons.visibility_outlined,
                                  size: 18),
                              label: const Text(
                                'Preview',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => _sharePdf(
                                filename:
                                    'Weekly_Progress_Week_${week.weekNumber}_${fileDateFmt.format(progStart)}_${fileDateFmt.format(progEnd)}.pdf',
                                buildBytes: () =>
                                    widget.viewModel.buildWeeklyProgressPdf(
                                  weekNumber: _progressWeekNumber,
                                  periodStartOverride: _progressStartOverride,
                                  periodEndOverride: _progressEndOverride,
                                ),
                              ),
                              icon: const Icon(Icons.share_outlined, size: 18),
                              label: const Text(
                                'Export PDF',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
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
                  padding: const EdgeInsets.all(20),
                  borderRadius: 28,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const MinimalCardLabel('FULL OJT COMPILATION'),
                      const SizedBox(height: 8),
                      Text(
                        '${compiledPairs.length} attendance ${compiledPairs.length == 1 ? "sheet" : "sheets"} • ${compiledWeeks.length} progress ${compiledWeeks.length == 1 ? "sheet" : "sheets"}',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: pal.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'All Daily Attendance (Compiled PDF)',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: pal.primaryText,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _previewPdf(
                                title:
                                    'OJT_Daily_Attendance_Compilation_All_Weeks.pdf',
                                buildBytes: widget
                                    .viewModel.buildCompiledDailyAttendancePdf,
                              ),
                              icon: const Icon(
                                Icons.visibility_outlined,
                                size: 18,
                              ),
                              label: const Text(
                                'Preview',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => _sharePdf(
                                filename:
                                    'OJT_Daily_Attendance_Compilation_All_Weeks.pdf',
                                buildBytes: widget
                                    .viewModel.buildCompiledDailyAttendancePdf,
                              ),
                              icon: const Icon(Icons.share_outlined, size: 18),
                              label: const Text(
                                'Export PDF',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Divider(),
                      ),
                      Text(
                        'All Weekly Progress (Compiled PDF)',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: pal.primaryText,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _previewPdf(
                                title:
                                    'OJT_Weekly_Progress_Compilation_All_Weeks.pdf',
                                buildBytes: widget
                                    .viewModel.buildCompiledWeeklyProgressPdf,
                              ),
                              icon: const Icon(
                                Icons.visibility_outlined,
                                size: 18,
                              ),
                              label: const Text(
                                'Preview',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => _sharePdf(
                                filename:
                                    'OJT_Weekly_Progress_Compilation_All_Weeks.pdf',
                                buildBytes: widget
                                    .viewModel.buildCompiledWeeklyProgressPdf,
                              ),
                              icon: const Icon(Icons.share_outlined, size: 18),
                              label: const Text(
                                'Export PDF',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _WeekSectionHeader(
                  title: 'QUICK EXPORT',
                  rangeText: 'Clipboard Text Summary',
                ),
                MinimalCard(
                  padding: const EdgeInsets.all(16),
                  borderRadius: 20,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'OJT Progress Text Summary',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: pal.primaryText,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Copy a formatted plain-text summary of your hours, pacing, and completion stats to share via chat or notes.',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 12,
                          color: pal.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () {
                            final summary =
                                widget.viewModel.generateTextSummary();
                            Clipboard.setData(ClipboardData(text: summary));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('OJT Summary copied to clipboard!'),
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy_outlined, size: 18),
                          label: const Text('📋 Copy OJT Summary'),
                        ),
                      ),
                    ],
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

  Future<DateTime?> _pickDate(BuildContext context, DateTime initial) {
    return showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
  }

  Future<void> _previewPdf({
    required String title,
    required Future<Uint8List> Function() buildBytes,
  }) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final format = PdfExportService.resolvePageFormat(
        widget.viewModel.settings.pagePreset,
      );
      await Printing.layoutPdf(
        name: title,
        format: format,
        onLayout: (_) => buildBytes(),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to preview PDF: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  Future<void> _sharePdf({
    required String filename,
    required Future<Uint8List> Function() buildBytes,
  }) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final bytes = await buildBytes();
      final tempDir = await getTemporaryDirectory();
      final outFile = File(p.join(tempDir.path, filename));
      await outFile.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles(<XFile>[XFile(outFile.path)], text: filename);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to export PDF: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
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
