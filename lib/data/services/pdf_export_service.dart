import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../domain/models/attendance_entry.dart';
import '../../domain/models/holiday_entry.dart';
import '../../domain/models/ojt_settings.dart';
import '../../domain/models/weekly_progress_entry.dart';
import '../../domain/services/hours_calculator.dart';
import '../../domain/services/ph_holiday_calendar.dart';
import '../../domain/services/week_organizer.dart';

/// Generates Folio (8.5" x 13"), Legal, or Letter PDFs matching the
/// Pamantasan ng Lungsod ng Pasig (CCS) OJT Daily Attendance Report and
/// OJT Weekly Progress Report forms.
class PdfExportService {
  const PdfExportService();

  static final DateFormat _shortDateFmt = DateFormat('MMM d, yyyy');
  static final DateFormat _longDateFmt = DateFormat('MMMM d, yyyy');

  /// Normalizes smart punctuation and strips glyphs outside WinAnsi/Latin-1
  /// so built-in PDF Helvetica/Times fonts never corrupt or fail on Android
  /// keyboard characters or emojis.
  static String sanitizePdfText(String input) {
    if (input.isEmpty) return '';
    final normalized = input
        .replaceAll('\u2018', "'")
        .replaceAll('\u2019', "'")
        .replaceAll('\u201C', '"')
        .replaceAll('\u201D', '"')
        .replaceAll('\u2013', '-')
        .replaceAll('\u2014', '-')
        .replaceAll('\u2026', '...')
        .replaceAll('\u2022', '-')
        .replaceAll('\u20B1', 'PHP ')
        .replaceAll('\u2192', '->')
        .replaceAll('\u00A0', ' ');
    final buffer = StringBuffer();
    for (final rune in normalized.runes) {
      if (rune == 0x0A || rune == 0x0D || rune == 0x09) {
        buffer.writeCharCode(rune);
      } else if (rune >= 0x20 && rune <= 0xFF) {
        buffer.writeCharCode(rune);
      }
    }
    return buffer.toString();
  }

  /// Returns the [PdfPageFormat] corresponding to [preset], defaulting to
  /// Folio (8.5" x 13", i.e. 612 x 936 pt).
  static PdfPageFormat resolvePageFormat(PdfPagePreset preset) {
    final base = switch (preset) {
      PdfPagePreset.folio => const PdfPageFormat(
          8.5 * PdfPageFormat.inch,
          13.0 * PdfPageFormat.inch,
        ),
      PdfPagePreset.legal => PdfPageFormat.legal,
      PdfPagePreset.letter => PdfPageFormat.letter,
    };
    return base.copyWith(
      marginLeft: 1.0 * PdfPageFormat.inch,
      marginRight: 1.0 * PdfPageFormat.inch,
      marginTop: 0.45 * PdfPageFormat.inch,
      marginBottom: 0.45 * PdfPageFormat.inch,
    );
  }

  Future<Uint8List?> _tryLoadAssetOrFile(
    String? customPath,
    List<String> defaultAssetPaths,
  ) async {
    if (customPath != null && customPath.trim().isNotEmpty) {
      final file = File(customPath.trim());
      if (await file.exists()) {
        return file.readAsBytes();
      }
    }
    for (final assetPath in defaultAssetPaths) {
      try {
        final data = await rootBundle.load(assetPath);
        return data.buffer.asUint8List();
      } catch (_) {
        // Try next candidate asset path.
      }
    }
    return null;
  }

  Future<({
    Uint8List? leftBytes,
    Uint8List? rightBytes,
    Uint8List? headerBannerBytes,
  })> _loadHeaderAssets({
    required OjtSettings settings,
    Uint8List? leftLogoBytes,
    Uint8List? rightLogoBytes,
    Uint8List? combinedHeaderBytes,
    bool loadAssetLogos = true,
  }) async {
    final leftBytes = leftLogoBytes ??
        (loadAssetLogos
            ? await _tryLoadAssetOrFile(
                settings.leftLogoPath,
                const <String>[
                  'assets/logos/plplogo.png',
                  'assets/logos/plp_logo.png',
                ],
              )
            : null);
    final rightBytes = rightLogoBytes ??
        (loadAssetLogos
            ? await _tryLoadAssetOrFile(
                settings.rightLogoPath,
                const <String>['assets/logos/ccs_logo.png'],
              )
            : null);
    final headerBannerBytes = combinedHeaderBytes ??
        (loadAssetLogos
            ? await _tryLoadAssetOrFile(
                null,
                const <String>['assets/logos/plpandccsheader.png'],
              )
            : null);
    return (
      leftBytes: leftBytes,
      rightBytes: rightBytes,
      headerBannerBytes: headerBannerBytes,
    );
  }

  /// Generates the 2-week Daily Attendance Report PDF with an explicit blank
  /// separator row between Week 1 and Week 2.
  Future<Uint8List> buildDailyAttendancePdf({
    required OjtSettings settings,
    required OjtTwoWeekPair pair,
    required Map<String, AttendanceEntry> attendanceMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
    DateTime? periodStartOverride,
    DateTime? periodEndOverride,
    Uint8List? leftLogoBytes,
    Uint8List? rightLogoBytes,
    Uint8List? combinedHeaderBytes,
    bool loadAssetLogos = true,
  }) async {
    final assets = await _loadHeaderAssets(
      settings: settings,
      leftLogoBytes: leftLogoBytes,
      rightLogoBytes: rightLogoBytes,
      combinedHeaderBytes: combinedHeaderBytes,
      loadAssetLogos: loadAssetLogos,
    );

    final doc = pw.Document();
    final pageFormat = resolvePageFormat(settings.pagePreset);

    _appendDailyAttendancePage(
      doc: doc,
      pageFormat: pageFormat,
      settings: settings,
      pair: pair,
      attendanceMap: attendanceMap,
      customHolidays: customHolidays,
      periodStartOverride: periodStartOverride,
      periodEndOverride: periodEndOverride,
      leftBytes: assets.leftBytes,
      rightBytes: assets.rightBytes,
      headerBannerBytes: assets.headerBannerBytes,
    );

    return doc.save();
  }

  /// Compiles all provided 2-week [pairs] into a single multi-section Daily
  /// Attendance PDF for end-of-OJT submission.
  Future<Uint8List> buildCompiledDailyAttendancePdf({
    required OjtSettings settings,
    required List<OjtTwoWeekPair> pairs,
    required Map<String, AttendanceEntry> attendanceMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
    Uint8List? leftLogoBytes,
    Uint8List? rightLogoBytes,
    Uint8List? combinedHeaderBytes,
    bool loadAssetLogos = true,
  }) async {
    final assets = await _loadHeaderAssets(
      settings: settings,
      leftLogoBytes: leftLogoBytes,
      rightLogoBytes: rightLogoBytes,
      combinedHeaderBytes: combinedHeaderBytes,
      loadAssetLogos: loadAssetLogos,
    );

    final doc = pw.Document();
    final pageFormat = resolvePageFormat(settings.pagePreset);
    final effectivePairs = pairs.isNotEmpty
        ? pairs
        : <OjtTwoWeekPair>[
            WeekOrganizer.buildTwoWeekPair(
              1,
              settings,
              attendanceMap: attendanceMap,
              customHolidays: customHolidays,
            ),
          ];

    for (final pair in effectivePairs) {
      _appendDailyAttendancePage(
        doc: doc,
        pageFormat: pageFormat,
        settings: settings,
        pair: pair,
        attendanceMap: attendanceMap,
        customHolidays: customHolidays,
        leftBytes: assets.leftBytes,
        rightBytes: assets.rightBytes,
        headerBannerBytes: assets.headerBannerBytes,
      );
    }

    return doc.save();
  }

  void _appendDailyAttendancePage({
    required pw.Document doc,
    required PdfPageFormat pageFormat,
    required OjtSettings settings,
    required OjtTwoWeekPair pair,
    required Map<String, AttendanceEntry> attendanceMap,
    required Map<String, HolidayEntry> customHolidays,
    DateTime? periodStartOverride,
    DateTime? periodEndOverride,
    Uint8List? leftBytes,
    Uint8List? rightBytes,
    Uint8List? headerBannerBytes,
  }) {
    final rawStart = periodStartOverride ?? pair.periodStart;
    final rawEnd = periodEndOverride ?? pair.periodEnd;
    final periodStart = DateTime(rawStart.year, rawStart.month, rawStart.day);
    final rawEndNorm = DateTime(rawEnd.year, rawEnd.month, rawEnd.day);
    final periodEnd =
        rawEndNorm.isBefore(periodStart) ? periodStart : rawEndNorm;

    final hasDateOverride =
        periodStartOverride != null || periodEndOverride != null;
    final (List<DateTime> rawWeek1Dates, List<DateTime> rawWeek2Dates) =
        hasDateOverride
            ? WeekOrganizer.splitRangeIntoTwoWeekGroups(
                start: periodStart,
                end: periodEnd,
                settings: settings,
                loggedDateKeys: attendanceMap.entries
                    .where((e) => e.value.hasLoggedActivity)
                    .map((e) => e.key)
                    .toSet(),
                customHolidays: customHolidays,
              )
            : (pair.week1.dates, pair.week2.dates);

    final week1Dates = settings.exportLoggedDaysOnly
        ? rawWeek1Dates
            .where((d) =>
                attendanceMap[PhHolidayCalendar.toDateKey(d)]
                    ?.hasLoggedActivity ==
                true)
            .toList(growable: false)
        : rawWeek1Dates;
    final week2Dates = settings.exportLoggedDaysOnly
        ? rawWeek2Dates
            .where((d) =>
                attendanceMap[PhHolidayCalendar.toDateKey(d)]
                    ?.hasLoggedActivity ==
                true)
            .toList(growable: false)
        : rawWeek2Dates;

    DateTime effectivePeriodStart = periodStart;
    DateTime effectivePeriodEnd = periodEnd;
    if (!hasDateOverride && settings.exportLoggedDaysOnly) {
      final combined = <DateTime>[...week1Dates, ...week2Dates]
        ..sort((a, b) => a.compareTo(b));
      if (combined.isNotEmpty) {
        effectivePeriodStart = combined.first;
        effectivePeriodEnd = combined.last;
      }
    }

    final tableRows = <pw.TableRow>[
      _attendanceHeaderRow(),
    ];

    double totalHours = 0.0;

    void appendWeekRows(List<DateTime> dates) {
      for (final day in dates) {
        final key = PhHolidayCalendar.toDateKey(day);
        final entry = attendanceMap[key];
        final dateText = _shortDateFmt.format(day);

        String timeInText = '';
        String timeOutText = '';
        String hoursText = '';

        if (entry != null) {
          switch (entry.status) {
            case AttendanceStatus.present:
              timeInText = entry.timeInMinutes != null
                  ? HoursCalculator.formatTimeWithPeriod(entry.timeInMinutes)
                  : '';
              timeOutText = entry.timeOutMinutes != null
                  ? HoursCalculator.formatTimeWithPeriod(entry.timeOutMinutes)
                  : '';
              final hrs = HoursCalculator.computeDecimalHours(entry, settings);
              if (hrs != null) {
                totalHours += hrs;
                hoursText = HoursCalculator.formatDecimalHours(hrs);
              }
              break;
            case AttendanceStatus.holiday:
              timeInText = 'Holiday';
              timeOutText = 'Holiday';
              hoursText = '-';
              break;
            case AttendanceStatus.absent:
              timeInText = 'Absent';
              timeOutText = 'Absent';
              hoursText = '-';
              break;
            case AttendanceStatus.restDay:
              timeInText = 'Rest Day';
              timeOutText = 'Rest Day';
              hoursText = '-';
              break;
          }
        }

        tableRows.add(
          _attendanceDataRow(
            dateText: dateText,
            timeInText: timeInText,
            timeOutText: timeOutText,
            hoursText: hoursText,
          ),
        );
      }
    }

    appendWeekRows(week1Dates);

    if (week1Dates.isNotEmpty && week2Dates.isNotEmpty) {
      // Required single blank separator row between Week 1 and Week 2.
      tableRows.add(_attendanceBlankRow());
    }

    appendWeekRows(week2Dates);

    // Pad with blank bordered rows to preserve the full-form layout proportions,
    // unless the user opted to remove unused trailing rows. Keep a single blank
    // row when there are no data rows at all.
    final minDataRows = settings.pagePreset == PdfPagePreset.letter ? 16 : 20;
    if (settings.removeExtraPdfRows) {
      if (tableRows.length == 1) {
        tableRows.add(_attendanceBlankRow());
      }
    } else {
      while (tableRows.length - 1 < minDataRows) {
        tableRows.add(_attendanceBlankRow());
      }
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: pageFormat,
        header: (context) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 14),
          child: _buildInstitutionHeader(
            settings: settings,
            leftLogoBytes: leftBytes,
            rightLogoBytes: rightBytes,
            combinedHeaderBytes: headerBannerBytes,
          ),
        ),
        build: (context) => <pw.Widget>[
          pw.Center(
            child: pw.Text(
              'ON-THE-JOB TRAINING DAILY ATTENDANCE REPORT',
              style: pw.TextStyle(
                font: pw.Font.helveticaBold(),
                fontSize: 12,
              ),
            ),
          ),
          pw.SizedBox(height: 14),
          _buildTraineeNameRow(settings),
          pw.SizedBox(height: 6),
          _buildSingleFieldRow(
            label: 'Training Partner:',
            value: sanitizePdfText(settings.trainingPartner),
          ),
          pw.SizedBox(height: 6),
          _buildPeriodCoveredRow(
            startText: _longDateFmt.format(effectivePeriodStart),
            endText: _longDateFmt.format(effectivePeriodEnd),
          ),
          pw.SizedBox(height: 6),
          _buildSingleFieldRow(
            label: 'Department Assigned:',
            value: sanitizePdfText(settings.departmentAssigned),
          ),
          pw.SizedBox(height: 6),
          _buildWeekNumberRow(
            label: 'Week Number:',
            value: pair.weekNumberLabel,
          ),
          pw.SizedBox(height: 10),
          pw.Table(
            border: pw.TableBorder.all(
              color: PdfColors.black,
              width: 0.8,
            ),
            columnWidths: const <int, pw.TableColumnWidth>{
              0: pw.FlexColumnWidth(2.1),
              1: pw.FlexColumnWidth(1.5),
              2: pw.FlexColumnWidth(1.5),
              3: pw.FlexColumnWidth(1.5),
            },
            children: tableRows,
          ),
          pw.SizedBox(height: 14),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: <pw.Widget>[
              pw.Text(
                'Total No. of Hours Rendered:',
                style: pw.TextStyle(
                  font: pw.Font.helvetica(),
                  fontSize: 10.5,
                ),
              ),
              pw.SizedBox(width: 12),
              pw.Container(
                width: 110,
                padding: const pw.EdgeInsets.only(bottom: 2),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(
                    bottom: pw.BorderSide(color: PdfColors.black, width: 0.9),
                  ),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: <pw.Widget>[
                    pw.SizedBox(width: 8),
                    pw.Text(
                      totalHours > 0
                          ? HoursCalculator.formatDecimalHours(totalHours)
                          : '',
                      style: pw.TextStyle(
                        font: pw.Font.timesBold(),
                        fontSize: 10.5,
                      ),
                    ),
                    pw.Text(
                      'hrs.',
                      style: pw.TextStyle(
                        font: pw.Font.helvetica(),
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 22),
          _buildSignatureBlock(
            leftPrimaryLabel: sanitizePdfText(settings.supervisorName.trim()),
            leftRoleLabel: 'Supervisor In-Charge',
            leftSubLabel: null,
            rightPrimaryLabel: sanitizePdfText(settings.coordinatorName.trim()),
            rightRoleLabel: 'OJT Coordinator',
            rightSubLabel: null,
          ),
        ],
      ),
    );
  }

  /// Generates the 1-week OJT Weekly Progress Report PDF using `MultiPage`
  /// so the PLP CCS header banner repeats on overflow pages.
  Future<Uint8List> buildWeeklyProgressPdf({
    required OjtSettings settings,
    required OjtWeekRange week,
    required Map<String, WeeklyProgressEntry> progressMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
    DateTime? periodStartOverride,
    DateTime? periodEndOverride,
    Uint8List? leftLogoBytes,
    Uint8List? rightLogoBytes,
    Uint8List? combinedHeaderBytes,
    bool loadAssetLogos = true,
  }) async {
    final assets = await _loadHeaderAssets(
      settings: settings,
      leftLogoBytes: leftLogoBytes,
      rightLogoBytes: rightLogoBytes,
      combinedHeaderBytes: combinedHeaderBytes,
      loadAssetLogos: loadAssetLogos,
    );

    final doc = pw.Document();
    final pageFormat = resolvePageFormat(settings.pagePreset);

    _appendWeeklyProgressPage(
      doc: doc,
      pageFormat: pageFormat,
      settings: settings,
      week: week,
      progressMap: progressMap,
      customHolidays: customHolidays,
      periodStartOverride: periodStartOverride,
      periodEndOverride: periodEndOverride,
      leftBytes: assets.leftBytes,
      rightBytes: assets.rightBytes,
      headerBannerBytes: assets.headerBannerBytes,
    );

    return doc.save();
  }

  /// Compiles all provided [weeks] into a single multi-section Weekly Progress
  /// PDF for end-of-OJT submission.
  Future<Uint8List> buildCompiledWeeklyProgressPdf({
    required OjtSettings settings,
    required List<OjtWeekRange> weeks,
    required Map<String, WeeklyProgressEntry> progressMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
    Uint8List? leftLogoBytes,
    Uint8List? rightLogoBytes,
    Uint8List? combinedHeaderBytes,
    bool loadAssetLogos = true,
  }) async {
    final assets = await _loadHeaderAssets(
      settings: settings,
      leftLogoBytes: leftLogoBytes,
      rightLogoBytes: rightLogoBytes,
      combinedHeaderBytes: combinedHeaderBytes,
      loadAssetLogos: loadAssetLogos,
    );

    final doc = pw.Document();
    final pageFormat = resolvePageFormat(settings.pagePreset);
    final effectiveWeeks = weeks.isNotEmpty
        ? weeks
        : <OjtWeekRange>[
            WeekOrganizer.buildWeek(
              1,
              settings,
              loggedDateKeys: progressMap.entries
                  .where((e) => !e.value.isEmpty)
                  .map((e) => e.key)
                  .toSet(),
              customHolidays: customHolidays,
            ),
          ];

    for (final week in effectiveWeeks) {
      _appendWeeklyProgressPage(
        doc: doc,
        pageFormat: pageFormat,
        settings: settings,
        week: week,
        progressMap: progressMap,
        customHolidays: customHolidays,
        leftBytes: assets.leftBytes,
        rightBytes: assets.rightBytes,
        headerBannerBytes: assets.headerBannerBytes,
      );
    }

    return doc.save();
  }

  void _appendWeeklyProgressPage({
    required pw.Document doc,
    required PdfPageFormat pageFormat,
    required OjtSettings settings,
    required OjtWeekRange week,
    required Map<String, WeeklyProgressEntry> progressMap,
    required Map<String, HolidayEntry> customHolidays,
    DateTime? periodStartOverride,
    DateTime? periodEndOverride,
    Uint8List? leftBytes,
    Uint8List? rightBytes,
    Uint8List? headerBannerBytes,
  }) {
    final rawStart = periodStartOverride ?? week.effectiveStart;
    final rawEnd = periodEndOverride ?? week.effectiveEnd;
    final periodStart = DateTime(rawStart.year, rawStart.month, rawStart.day);
    final rawEndNorm = DateTime(rawEnd.year, rawEnd.month, rawEnd.day);
    final periodEnd =
        rawEndNorm.isBefore(periodStart) ? periodStart : rawEndNorm;

    final hasDateOverride =
        periodStartOverride != null || periodEndOverride != null;
    final rawActiveDates = hasDateOverride
        ? WeekOrganizer.buildDatesInRange(
            start: periodStart,
            end: periodEnd,
            settings: settings,
            loggedDateKeys: progressMap.entries
                .where((e) => !e.value.isEmpty)
                .map((e) => e.key)
                .toSet(),
            customHolidays: customHolidays,
          )
        : week.dates;

    final activeDates = settings.exportLoggedDaysOnly
        ? rawActiveDates.where((d) {
            final entry = progressMap[PhHolidayCalendar.toDateKey(d)];
            return entry != null && !entry.isEmpty;
          }).toList(growable: false)
        : rawActiveDates;

    DateTime effectivePeriodStart = periodStart;
    DateTime effectivePeriodEnd = periodEnd;
    if (!hasDateOverride &&
        settings.exportLoggedDaysOnly &&
        activeDates.isNotEmpty) {
      effectivePeriodStart = activeDates.first;
      effectivePeriodEnd = activeDates.last;
    }

    final tableRows = <pw.TableRow>[
      _progressHeaderRow(),
    ];

    for (final day in activeDates) {
      final key = PhHolidayCalendar.toDateKey(day);
      final entry = progressMap[key];
      tableRows.add(
        _progressDataRow(
          dateText: _longDateFmt.format(day),
          duties: entry?.duties ?? const <String>[],
          problems: entry?.problemsEncountered ?? const <String>[],
          remarks: entry?.remarks ?? '',
        ),
      );
    }

    // Ensure at least 5 rows on an empty week when padding is enabled so the
    // blank form prints neatly. When removing extra rows, keep just one blank
    // row if there are no data rows at all.
    const minDataRows = 5;
    if (settings.removeExtraPdfRows) {
      if (tableRows.length == 1) {
        tableRows.add(
          _progressDataRow(
            dateText: '',
            duties: const <String>[],
            problems: const <String>[],
            remarks: '',
            minHeight: 72,
          ),
        );
      }
    } else {
      while (tableRows.length - 1 < minDataRows) {
        tableRows.add(
          _progressDataRow(
            dateText: '',
            duties: const <String>[],
            problems: const <String>[],
            remarks: '',
            minHeight: 72,
          ),
        );
      }
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: pageFormat,
        header: (context) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 12),
          child: _buildInstitutionHeader(
            settings: settings,
            leftLogoBytes: leftBytes,
            rightLogoBytes: rightBytes,
            combinedHeaderBytes: headerBannerBytes,
          ),
        ),
        build: (context) => <pw.Widget>[
          pw.Center(
            child: pw.Text(
              'OJT WEEKLY PROGRESS REPORT',
              style: pw.TextStyle(
                font: pw.Font.helveticaBold(),
                fontSize: 12.5,
              ),
            ),
          ),
          pw.SizedBox(height: 14),
          _buildTraineeNameRow(settings),
          pw.SizedBox(height: 6),
          _buildSingleFieldRow(
            label: 'Host Training Establishment:',
            value: sanitizePdfText(settings.trainingPartner),
          ),
          pw.SizedBox(height: 6),
          _buildPeriodCoveredRow(
            startText: _longDateFmt.format(effectivePeriodStart),
            endText: _longDateFmt.format(effectivePeriodEnd),
          ),
          pw.SizedBox(height: 6),
          _buildSingleFieldRow(
            label: 'Department Assigned:',
            value: sanitizePdfText(settings.departmentAssigned),
          ),
          pw.SizedBox(height: 6),
          _buildWeekNumberRow(
            label: 'Week # :',
            value: '${week.weekNumber}',
          ),
          pw.SizedBox(height: 10),
          pw.Table(
            border: pw.TableBorder.all(
              color: PdfColors.black,
              width: 0.8,
            ),
            columnWidths: const <int, pw.TableColumnWidth>{
              0: pw.FlexColumnWidth(1.25),
              1: pw.FlexColumnWidth(1.9),
              2: pw.FlexColumnWidth(2.0),
              3: pw.FlexColumnWidth(2.35),
            },
            children: tableRows,
          ),
          pw.SizedBox(height: 24),
          _buildSignatureBlock(
            leftPrimaryLabel: sanitizePdfText(settings.supervisorName.trim()),
            leftRoleLabel: 'Immediate Superior',
            leftSubLabel: '(Signature over printed name)',
            rightPrimaryLabel: sanitizePdfText(settings.coordinatorName.trim()),
            rightRoleLabel: 'OJT Coordinator',
            rightSubLabel: '(Signature over printed name)',
          ),
        ],
      ),
    );
  }

  pw.Widget _buildInstitutionHeader({
    required OjtSettings settings,
    required Uint8List? leftLogoBytes,
    required Uint8List? rightLogoBytes,
    Uint8List? combinedHeaderBytes,
  }) {
    if (settings.useOfficialHeaderBanner &&
        leftLogoBytes != null &&
        leftLogoBytes.isNotEmpty &&
        combinedHeaderBytes != null &&
        combinedHeaderBytes.isNotEmpty) {
      return pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.center,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: <pw.Widget>[
          pw.SizedBox(
            width: 1.03 * PdfPageFormat.inch,
            height: 0.97 * PdfPageFormat.inch,
            child: pw.Image(
              pw.MemoryImage(leftLogoBytes),
              fit: pw.BoxFit.contain,
            ),
          ),
          pw.SizedBox(width: 0.12 * PdfPageFormat.inch),
          pw.SizedBox(
            width: 5.23 * PdfPageFormat.inch,
            height: 1.23 * PdfPageFormat.inch,
            child: pw.Image(
              pw.MemoryImage(combinedHeaderBytes),
              fit: pw.BoxFit.contain,
            ),
          ),
        ],
      );
    }

    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: <pw.Widget>[
        _buildLogoBox(
          bytes: leftLogoBytes,
          fallbackText: 'PLP',
          bgColor: PdfColors.green800,
        ),
        pw.Expanded(
          child: pw.Column(
            mainAxisSize: pw.MainAxisSize.min,
            children: <pw.Widget>[
              pw.Text(
                sanitizePdfText(settings.institutionName),
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  font: pw.Font.helveticaBold(),
                  fontSize: 10.5,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                sanitizePdfText(settings.institutionAddress),
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  font: pw.Font.helvetica(),
                  fontSize: 9.5,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                sanitizePdfText(settings.collegeName),
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  font: pw.Font.helveticaBold(),
                  fontSize: 9.5,
                ),
              ),
            ],
          ),
        ),
        _buildLogoBox(
          bytes: rightLogoBytes,
          fallbackText: 'CCS',
          bgColor: PdfColors.blueGrey700,
        ),
      ],
    );
  }

  pw.Widget _buildLogoBox({
    required Uint8List? bytes,
    required String fallbackText,
    required PdfColor bgColor,
  }) {
    if (bytes != null && bytes.isNotEmpty) {
      return pw.SizedBox(
        width: 54,
        height: 54,
        child: pw.Image(
          pw.MemoryImage(bytes),
          fit: pw.BoxFit.contain,
        ),
      );
    }
    return pw.Container(
      width: 50,
      height: 50,
      alignment: pw.Alignment.center,
      decoration: pw.BoxDecoration(
        shape: pw.BoxShape.circle,
        border: pw.Border.all(color: bgColor, width: 1.5),
      ),
      child: pw.Text(
        fallbackText,
        style: pw.TextStyle(
          font: pw.Font.helveticaBold(),
          fontSize: 11,
          color: bgColor,
        ),
      ),
    );
  }

  pw.Widget _buildTraineeNameRow(OjtSettings settings) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: <pw.Widget>[
        pw.SizedBox(
          width: 165,
          child: pw.Text(
            'Name of Student Trainee:',
            style: pw.TextStyle(
              font: pw.Font.helveticaBold(),
              fontSize: 10.5,
            ),
          ),
        ),
        pw.Expanded(
          child: pw.Column(
            children: <pw.Widget>[
              pw.Container(
                padding: const pw.EdgeInsets.only(bottom: 2),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(
                    bottom: pw.BorderSide(color: PdfColors.black, width: 0.8),
                  ),
                ),
                child: pw.Row(
                  children: <pw.Widget>[
                    pw.Expanded(
                      child: pw.Center(
                        child: pw.Text(
                          sanitizePdfText(settings.familyName),
                          style: pw.TextStyle(
                            font: pw.Font.timesBold(),
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                    ),
                    pw.Expanded(
                      child: pw.Center(
                        child: pw.Text(
                          sanitizePdfText(settings.givenName),
                          style: pw.TextStyle(
                            font: pw.Font.timesBold(),
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                    ),
                    pw.Expanded(
                      child: pw.Center(
                        child: pw.Text(
                          sanitizePdfText(settings.middleName),
                          style: pw.TextStyle(
                            font: pw.Font.timesBold(),
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Row(
                children: <pw.Widget>[
                  pw.Expanded(
                    child: pw.Center(
                      child: pw.Text(
                        'Family Name',
                        style: pw.TextStyle(
                          font: pw.Font.helvetica(),
                          fontSize: 8.5,
                        ),
                      ),
                    ),
                  ),
                  pw.Expanded(
                    child: pw.Center(
                      child: pw.Text(
                        'Given Name',
                        style: pw.TextStyle(
                          font: pw.Font.helvetica(),
                          fontSize: 8.5,
                        ),
                      ),
                    ),
                  ),
                  pw.Expanded(
                    child: pw.Center(
                      child: pw.Text(
                        'Middle Name',
                        style: pw.TextStyle(
                          font: pw.Font.helvetica(),
                          fontSize: 8.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  pw.Widget _buildSingleFieldRow({
    required String label,
    required String value,
  }) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: <pw.Widget>[
        pw.SizedBox(
          width: 165,
          child: pw.Text(
            label,
            style: pw.TextStyle(
              font: pw.Font.helvetica(),
              fontSize: 10.5,
            ),
          ),
        ),
        pw.Expanded(
          child: pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 2),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: PdfColors.black, width: 0.8),
              ),
            ),
            child: pw.Center(
              child: pw.Text(
                value,
                style: pw.TextStyle(
                  font: pw.Font.helvetica(),
                  fontSize: 10.5,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  pw.Widget _buildPeriodCoveredRow({
    required String startText,
    required String endText,
  }) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: <pw.Widget>[
        pw.SizedBox(
          width: 165,
          child: pw.Text(
            'Training Period Covered:',
            style: pw.TextStyle(
              font: pw.Font.helvetica(),
              fontSize: 10.5,
            ),
          ),
        ),
        pw.Expanded(
          child: pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 2),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: PdfColors.black, width: 0.8),
              ),
            ),
            child: pw.Center(
              child: pw.Text(
                startText,
                style: pw.TextStyle(
                  font: pw.Font.helvetica(),
                  fontSize: 10,
                ),
              ),
            ),
          ),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 10),
          child: pw.Text(
            'To',
            style: pw.TextStyle(
              font: pw.Font.helvetica(),
              fontSize: 10,
            ),
          ),
        ),
        pw.Expanded(
          child: pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 2),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: PdfColors.black, width: 0.8),
              ),
            ),
            child: pw.Center(
              child: pw.Text(
                endText,
                style: pw.TextStyle(
                  font: pw.Font.helvetica(),
                  fontSize: 10,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  pw.Widget _buildWeekNumberRow({
    required String label,
    required String value,
  }) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: <pw.Widget>[
        pw.SizedBox(
          width: 165,
          child: pw.Text(
            label,
            style: pw.TextStyle(
              font: pw.Font.helvetica(),
              fontSize: 10.5,
            ),
          ),
        ),
        pw.Container(
          width: 120,
          padding: const pw.EdgeInsets.only(bottom: 2),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: PdfColors.black, width: 0.8),
            ),
          ),
          child: pw.Center(
            child: pw.Text(
              value,
              style: pw.TextStyle(
                font: pw.Font.helvetica(),
                fontSize: 10.5,
              ),
            ),
          ),
        ),
      ],
    );
  }

  pw.TableRow _attendanceHeaderRow() {
    pw.Widget cell(String text) {
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 6),
        child: pw.Center(
          child: pw.Text(
            text,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              font: pw.Font.helveticaBold(),
              fontSize: 10.5,
            ),
          ),
        ),
      );
    }

    return pw.TableRow(
      children: <pw.Widget>[
        cell('Date'),
        cell('Time-In'),
        cell('Time-Out'),
        cell('No. of Hrs Work'),
      ],
    );
  }

  pw.TableRow _attendanceDataRow({
    required String dateText,
    required String timeInText,
    required String timeOutText,
    required String hoursText,
  }) {
    final textStyle = pw.TextStyle(
      font: pw.Font.times(),
      fontSize: 10,
    );
    return pw.TableRow(
      children: <pw.Widget>[
        pw.Container(
          height: 18,
          alignment: pw.Alignment.centerLeft,
          padding: const pw.EdgeInsets.symmetric(horizontal: 6),
          child: pw.Text(dateText, style: textStyle),
        ),
        pw.Container(
          height: 18,
          alignment: pw.Alignment.center,
          padding: const pw.EdgeInsets.symmetric(horizontal: 6),
          child: pw.Text(timeInText, style: textStyle),
        ),
        pw.Container(
          height: 18,
          alignment: pw.Alignment.center,
          padding: const pw.EdgeInsets.symmetric(horizontal: 6),
          child: pw.Text(timeOutText, style: textStyle),
        ),
        pw.Container(
          height: 18,
          alignment: pw.Alignment.center,
          padding: const pw.EdgeInsets.symmetric(horizontal: 6),
          child: pw.Text(hoursText, style: textStyle),
        ),
      ],
    );
  }

  pw.TableRow _attendanceBlankRow() {
    return pw.TableRow(
      children: List<pw.Widget>.generate(
        4,
        (_) => pw.SizedBox(height: 18),
      ),
    );
  }

  pw.TableRow _progressHeaderRow() {
    pw.Widget cell(String text) {
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 6),
        child: pw.Center(
          child: pw.Text(
            text,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              font: pw.Font.helveticaBold(),
              fontSize: 10.5,
            ),
          ),
        ),
      );
    }

    return pw.TableRow(
      children: <pw.Widget>[
        cell('Date'),
        cell('Duties'),
        cell('Problem\nEncountered'),
        cell('Remarks'),
      ],
    );
  }

  pw.TableRow _progressDataRow({
    required String dateText,
    required List<String> duties,
    required List<String> problems,
    required String remarks,
    double minHeight = 54,
  }) {
    return pw.TableRow(
      verticalAlignment: pw.TableCellVerticalAlignment.middle,
      children: <pw.Widget>[
        pw.Container(
          constraints: pw.BoxConstraints(minHeight: minHeight),
          alignment: pw.Alignment.center,
          padding: const pw.EdgeInsets.all(6),
          child: pw.Text(
            dateText,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              font: pw.Font.helvetica(),
              fontSize: 9.5,
            ),
          ),
        ),
        pw.Container(
          constraints: pw.BoxConstraints(minHeight: minHeight),
          padding: const pw.EdgeInsets.all(6),
          child: _buildBulletList(duties),
        ),
        pw.Container(
          constraints: pw.BoxConstraints(minHeight: minHeight),
          padding: const pw.EdgeInsets.all(6),
          child: _buildBulletList(problems),
        ),
        pw.Container(
          constraints: pw.BoxConstraints(minHeight: minHeight),
          padding: const pw.EdgeInsets.all(6),
          child: pw.Text(
            sanitizePdfText(remarks),
            style: pw.TextStyle(
              font: pw.Font.helvetica(),
              fontSize: 9.5,
            ),
          ),
        ),
      ],
    );
  }

  /// Draws bullet points using vector circles so built-in Helvetica/Times
  /// never emit missing-glyph warnings for Unicode bullets.
  pw.Widget _buildBulletList(List<String> items) {
    final cleaned = items
        .map((e) => sanitizePdfText(e).trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (cleaned.isEmpty) {
      return pw.SizedBox();
    }
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: cleaned.map((item) {
        return pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 3),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: <pw.Widget>[
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 4, right: 5),
                child: pw.Container(
                  width: 3.2,
                  height: 3.2,
                  decoration: const pw.BoxDecoration(
                    color: PdfColors.black,
                    shape: pw.BoxShape.circle,
                  ),
                ),
              ),
              pw.Expanded(
                child: pw.Text(
                  item,
                  style: pw.TextStyle(
                    font: pw.Font.helvetica(),
                    fontSize: 9.5,
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  pw.Widget _buildSignatureBlock({
    required String leftPrimaryLabel,
    required String leftRoleLabel,
    required String? leftSubLabel,
    required String rightPrimaryLabel,
    required String rightRoleLabel,
    required String? rightSubLabel,
  }) {
    pw.Widget columnBlock({
      required String heading,
      required String primaryName,
      required String roleLabel,
      required String? subLabel,
    }) {
      return pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: <pw.Widget>[
            pw.Text(
              heading,
              style: pw.TextStyle(
                font: pw.Font.helvetica(),
                fontSize: 10.5,
              ),
            ),
            pw.SizedBox(height: 24),
            pw.Center(
              child: pw.Column(
                children: <pw.Widget>[
                  pw.Container(
                    width: 185,
                    height: 18,
                    alignment: pw.Alignment.bottomCenter,
                    padding: const pw.EdgeInsets.only(bottom: 2),
                    decoration: const pw.BoxDecoration(
                      border: pw.Border(
                        bottom:
                            pw.BorderSide(color: PdfColors.black, width: 0.9),
                      ),
                    ),
                    child: pw.Text(
                      primaryName,
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        font: pw.Font.helveticaBold(),
                        fontSize: 10,
                      ),
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    roleLabel,
                    style: pw.TextStyle(
                      font: pw.Font.helvetica(),
                      fontSize: 10,
                    ),
                  ),
                  if (subLabel != null)
                    pw.Text(
                      subLabel,
                      style: pw.TextStyle(
                        font: pw.Font.helvetica(),
                        fontSize: 8.5,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: <pw.Widget>[
        columnBlock(
          heading: 'Signed by:',
          primaryName: leftPrimaryLabel,
          roleLabel: leftRoleLabel,
          subLabel: leftSubLabel,
        ),
        pw.SizedBox(width: 24),
        columnBlock(
          heading: 'Checked/Verified by:',
          primaryName: rightPrimaryLabel,
          roleLabel: rightRoleLabel,
          subLabel: rightSubLabel,
        ),
      ],
    );
  }
}
