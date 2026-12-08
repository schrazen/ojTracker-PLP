import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../../data/services/pdf_export_service.dart';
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

  DateTime? _attendanceStartOverride;
  DateTime? _attendanceEndOverride;
  DateTime? _progressStartOverride;
  DateTime? _progressEndOverride;

  @override
  void initState() {
    super.initState();
    final currentWeek = widget.viewModel.currentWeekNumber();
    _attendancePairIndex = (currentWeek + 1) ~/ 2;
    _progressWeekNumber = currentWeek;
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final settings = widget.viewModel.settings;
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
    final dateFmt = DateFormat('MMM d, yyyy');
    final fileDateFmt = DateFormat('yyyyMMdd');

    final attHasOverride =
        _attendanceStartOverride != null || _attendanceEndOverride != null;
    final attDatesCount = attHasOverride
        ? WeekOrganizer.buildDatesInRange(
            start: attStart,
            end: attEnd,
            settings: settings,
            loggedDateKeys: widget.viewModel.attendanceMap.keys.toSet(),
            customHolidays: widget.viewModel.customHolidays,
          ).length
        : (pair.week1.dates.length + pair.week2.dates.length);

    final progHasOverride =
        _progressStartOverride != null || _progressEndOverride != null;
    final progDatesCount = progHasOverride
        ? WeekOrganizer.buildDatesInRange(
            start: progStart,
            end: progEnd,
            settings: settings,
            loggedDateKeys: widget.viewModel.progressMap.keys.toSet(),
            customHolidays: widget.viewModel.customHolidays,
          ).length
        : week.dates.length;

    final holidayModeNote = settings.includeUnloggedHolidays
        ? 'All holidays included'
        : 'Holidays exempted unless logged';

    return SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          MinimalPageHeader(
            topLabel: 'FOLIO PDF EXPORT',
            title: 'Reports',
            trailing: Text(
              settings.pagePreset.name.toUpperCase(),
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
                color: pal.accentDark,
              ),
            ),
          ),
          Expanded(
            child: ListView(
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
                        dropdownColor: pal.background,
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
                            child: Text('Weeks $w1-$w2'),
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
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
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
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '$attDatesCount working ${attDatesCount == 1 ? "day" : "days"} • $holidayModeNote',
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
                              label: const Text('Preview'),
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
                              label: const Text('Export PDF'),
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
                        dropdownColor: pal.background,
                        decoration: const InputDecoration(
                          labelText: 'Week #',
                        ),
                        items:
                            List<DropdownMenuItem<int>>.generate(maxWeeks, (i) {
                          final w = i + 1;
                          return DropdownMenuItem<int>(
                            value: w,
                            child: Text('Week $w'),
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
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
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
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '$progDatesCount working ${progDatesCount == 1 ? "day" : "days"} • $holidayModeNote',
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
                              label: const Text('Preview'),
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
                              label: const Text('Export PDF'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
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
    final format = PdfExportService.resolvePageFormat(
      widget.viewModel.settings.pagePreset,
    );
    await Printing.layoutPdf(
      name: title,
      format: format,
      onLayout: (_) => buildBytes(),
    );
  }

  Future<void> _sharePdf({
    required String filename,
    required Future<Uint8List> Function() buildBytes,
  }) async {
    final bytes = await buildBytes();
    final tempDir = await getTemporaryDirectory();
    final outFile = File(p.join(tempDir.path, filename));
    await outFile.writeAsBytes(bytes, flush: true);
    await Share.shareXFiles(<XFile>[XFile(outFile.path)], text: filename);
  }
}
