import 'package:intl/intl.dart';

import '../models/attendance_entry.dart';
import '../models/export_document.dart';
import '../models/holiday_entry.dart';
import '../models/ojt_settings.dart';
import '../models/weekly_progress_entry.dart';
import 'hours_calculator.dart';
import 'ph_holiday_calendar.dart';
import 'week_organizer.dart';

/// Builds editable [ExportDocument] snapshots from tracked OJT logs, settings,
/// and any saved [ExportTemplate] defaults.
class ExportDocumentBuilder {
  const ExportDocumentBuilder._();

  static const List<String> defaultAttendanceHeaders = <String>[
    'Date',
    'Time-In',
    'Time-Out',
    'No. of Hrs Work',
  ];

  static const List<String> defaultProgressHeaders = <String>[
    'Date',
    'Duties',
    'Problem\nEncountered',
    'Remarks',
  ];

  static const List<double> defaultAttendanceColumnWeights = <double>[
    2.1,
    1.5,
    1.5,
    1.5,
  ];

  static const List<double> defaultProgressColumnWeights = <double>[
    1.25,
    1.9,
    2.0,
    2.35,
  ];

  static final DateFormat _shortDateFmt = DateFormat('MMM d, yyyy');
  static final DateFormat _longDateFmt = DateFormat('MMMM d, yyyy');

  static const String _defaultAttendanceTitle =
      'ON-THE-JOB TRAINING DAILY ATTENDANCE REPORT';
  static const String _defaultProgressTitle = 'OJT WEEKLY PROGRESS REPORT';
  static const String _defaultTraineeLabel = 'Name of Student Trainee:';
  static const String _defaultFamilySubLabel = 'Family Name';
  static const String _defaultGivenSubLabel = 'Given Name';
  static const String _defaultMiddleSubLabel = 'Middle Name';
  static const String _defaultAttendancePartnerLabel = 'Training Partner:';
  static const String _defaultProgressPartnerLabel =
      'Host Training Establishment:';
  static const String _defaultPeriodLabel = 'Training Period Covered:';
  static const String _defaultDepartmentLabel = 'Department Assigned:';
  static const String _defaultAttendanceWeekLabel = 'Week Number:';
  static const String _defaultProgressWeekLabel = 'Week # :';
  static const String _defaultTotalHoursLabel = 'Total No. of Hours Rendered:';
  static const String _defaultTotalHoursUnit = 'hrs.';
  static const String _defaultProgressSubLabel =
      '(Signature over printed name)';

  /// Sums parseable numeric hours values across non-blank [rows].
  static double parseHoursSum(List<ExportAttendanceRow> rows) {
    var sum = 0.0;
    for (final row in rows) {
      if (row.isBlankSeparator) continue;
      final value = double.tryParse(row.hoursText.trim());
      if (value != null && value.isFinite) {
        sum += value;
      }
    }
    return sum;
  }

  /// Resolves the effective default [ExportStyle] from [settings] and its saved template.
  static ExportStyle resolveDefaultStyle(OjtSettings settings) {
    final override = settings.exportTemplate?.styleOverride;
    if (override != null) {
      return override.copyWith(
        trimTrailingBlankRows:
            override.trimTrailingBlankRows || settings.removeExtraPdfRows,
      );
    }
    return ExportStyle(
      pagePreset: settings.pagePreset,
      headerStyle: settings.useOfficialHeaderBanner
          ? ExportHeaderStyle.officialBanner
          : ExportHeaderStyle.customSchoolHeader,
      trimTrailingBlankRows: settings.removeExtraPdfRows,
    );
  }

  /// Builds a brand-new blank sheet for adding custom pages to a report.
  static ExportSheet buildBlankSheet({
    required ExportReportKind kind,
    required OjtSettings settings,
    String? tabLabel,
    String? id,
  }) {
    final template = settings.exportTemplate;
    final isAttendance = kind == ExportReportKind.dailyAttendance;
    final sheetId = id != null && id.trim().isNotEmpty
        ? id
        : 'blank_${kind.name}_${DateTime.now().microsecondsSinceEpoch}';
    final resolvedTabLabel = tabLabel != null && tabLabel.trim().isNotEmpty
        ? tabLabel
        : (isAttendance ? 'New Attendance' : 'New Progress');
    final headers = isAttendance
        ? _resolveHeaders(
            template?.customAttendanceHeaders,
            defaultAttendanceHeaders,
          )
        : _resolveHeaders(
            template?.customProgressHeaders,
            defaultProgressHeaders,
          );
    final metadataFields = isAttendance
        ? _buildAttendanceMetadataFields(
            settings: settings,
            template: template,
            periodStartText: '',
            periodEndText: '',
            weekValue: '',
          )
        : _buildProgressMetadataFields(
            settings: settings,
            template: template,
            periodStartText: '',
            periodEndText: '',
            weekValue: '',
          );
    final signatories = isAttendance
        ? _buildAttendanceSignatories(settings, template)
        : _buildProgressSignatories(settings, template);

    return ExportSheet(
      id: sheetId,
      sheetTabLabel: resolvedTabLabel,
      documentTitle: isAttendance
          ? _resolveText(
              template?.customAttendanceTitle,
              _defaultAttendanceTitle,
            )
          : _resolveText(
              template?.customProgressTitle,
              _defaultProgressTitle,
            ),
      institutionName: settings.institutionName,
      institutionAddress: settings.institutionAddress,
      collegeName: settings.collegeName,
      traineeSectionLabel: _resolveText(
        template?.customTraineeLabel,
        _defaultTraineeLabel,
      ),
      familyName: settings.familyName,
      givenName: settings.givenName,
      middleName: settings.middleName,
      familySubLabel: _resolveText(
        template?.customFamilySubLabel,
        _defaultFamilySubLabel,
      ),
      givenSubLabel: _resolveText(
        template?.customGivenSubLabel,
        _defaultGivenSubLabel,
      ),
      middleSubLabel: _resolveText(
        template?.customMiddleSubLabel,
        _defaultMiddleSubLabel,
      ),
      metadataFields: metadataFields,
      tableHeaders: headers,
      attendanceRows: isAttendance
          ? <ExportAttendanceRow>[
              ExportAttendanceRow(id: '${sheetId}_row_1'),
            ]
          : const <ExportAttendanceRow>[],
      progressRows: isAttendance
          ? const <ExportProgressRow>[]
          : <ExportProgressRow>[
              ExportProgressRow(id: '${sheetId}_row_1'),
            ],
      totalHoursLabel: _resolveText(
        template?.customTotalHoursLabel,
        _defaultTotalHoursLabel,
      ),
      totalHoursUnit: _resolveText(
        template?.customTotalHoursUnit,
        _defaultTotalHoursUnit,
      ),
      signatories: signatories,
      footerNote: _resolveFooterNote(template),
    );
  }

  /// Builds a 2-week Daily Attendance [ExportDocument].
  static ExportDocument buildDailyAttendanceDocument({
    required OjtSettings settings,
    required OjtTwoWeekPair pair,
    required Map<String, AttendanceEntry> attendanceMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
    DateTime? periodStartOverride,
    DateTime? periodEndOverride,
    String? draftKey,
    String? suggestedFileBaseName,
  }) {
    final style = resolveDefaultStyle(settings);
    final sheet = _buildDailyAttendanceSheet(
      settings: settings,
      style: style,
      template: settings.exportTemplate,
      pair: pair,
      attendanceMap: attendanceMap,
      customHolidays: customHolidays,
      periodStartOverride: periodStartOverride,
      periodEndOverride: periodEndOverride,
      sheetId: 'attendance_pair_${pair.pairIndex}',
    );
    return ExportDocument(
      draftKey: draftKey ?? 'attendance_pair_${pair.pairIndex}',
      kind: ExportReportKind.dailyAttendance,
      suggestedFileBaseName: suggestedFileBaseName ??
          'OJT_Daily_Attendance_Weeks_${pair.week1.weekNumber}-${pair.week2.weekNumber}',
      style: style,
      sheets: List<ExportSheet>.unmodifiable(<ExportSheet>[sheet]),
    );
  }

  /// Builds a multi-sheet compiled Daily Attendance [ExportDocument].
  static ExportDocument buildCompiledDailyAttendanceDocument({
    required OjtSettings settings,
    required List<OjtTwoWeekPair> pairs,
    required Map<String, AttendanceEntry> attendanceMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
    String draftKey = 'compiled_attendance',
    String suggestedFileBaseName = 'OJT_Daily_Attendance_Compilation_All_Weeks',
  }) {
    final style = resolveDefaultStyle(settings);
    final template = settings.exportTemplate;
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
    final usedIds = <String>{};
    final sheets = <ExportSheet>[];
    for (final pair in effectivePairs) {
      final sheetId = _uniqueSheetId(
        'attendance_pair_${pair.pairIndex}',
        usedIds,
      );
      sheets.add(
        _buildDailyAttendanceSheet(
          settings: settings,
          style: style,
          template: template,
          pair: pair,
          attendanceMap: attendanceMap,
          customHolidays: customHolidays,
          sheetId: sheetId,
        ),
      );
    }
    return ExportDocument(
      draftKey: draftKey,
      kind: ExportReportKind.dailyAttendance,
      suggestedFileBaseName: suggestedFileBaseName,
      style: style,
      sheets: List<ExportSheet>.unmodifiable(sheets),
    );
  }

  /// Builds a 1-week Weekly Progress [ExportDocument].
  static ExportDocument buildWeeklyProgressDocument({
    required OjtSettings settings,
    required OjtWeekRange week,
    required Map<String, WeeklyProgressEntry> progressMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
    DateTime? periodStartOverride,
    DateTime? periodEndOverride,
    String? draftKey,
    String? suggestedFileBaseName,
  }) {
    final style = resolveDefaultStyle(settings);
    final sheet = _buildWeeklyProgressSheet(
      settings: settings,
      style: style,
      template: settings.exportTemplate,
      week: week,
      progressMap: progressMap,
      customHolidays: customHolidays,
      periodStartOverride: periodStartOverride,
      periodEndOverride: periodEndOverride,
      sheetId: 'progress_week_${week.weekNumber}',
    );
    return ExportDocument(
      draftKey: draftKey ?? 'progress_week_${week.weekNumber}',
      kind: ExportReportKind.weeklyProgress,
      suggestedFileBaseName:
          suggestedFileBaseName ?? 'OJT_Weekly_Progress_Week_${week.weekNumber}',
      style: style,
      sheets: List<ExportSheet>.unmodifiable(<ExportSheet>[sheet]),
    );
  }

  /// Builds a multi-sheet compiled Weekly Progress [ExportDocument].
  static ExportDocument buildCompiledWeeklyProgressDocument({
    required OjtSettings settings,
    required List<OjtWeekRange> weeks,
    required Map<String, WeeklyProgressEntry> progressMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
    String draftKey = 'compiled_progress',
    String suggestedFileBaseName = 'OJT_Weekly_Progress_Compilation_All_Weeks',
  }) {
    final style = resolveDefaultStyle(settings);
    final template = settings.exportTemplate;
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
    final usedIds = <String>{};
    final sheets = <ExportSheet>[];
    for (final week in effectiveWeeks) {
      final sheetId = _uniqueSheetId(
        'progress_week_${week.weekNumber}',
        usedIds,
      );
      sheets.add(
        _buildWeeklyProgressSheet(
          settings: settings,
          style: style,
          template: template,
          week: week,
          progressMap: progressMap,
          customHolidays: customHolidays,
          sheetId: sheetId,
        ),
      );
    }
    return ExportDocument(
      draftKey: draftKey,
      kind: ExportReportKind.weeklyProgress,
      suggestedFileBaseName: suggestedFileBaseName,
      style: style,
      sheets: List<ExportSheet>.unmodifiable(sheets),
    );
  }

  static ExportSheet _buildDailyAttendanceSheet({
    required OjtSettings settings,
    required ExportStyle style,
    required ExportTemplate? template,
    required OjtTwoWeekPair pair,
    required Map<String, AttendanceEntry> attendanceMap,
    required Map<String, HolidayEntry> customHolidays,
    required String sheetId,
    DateTime? periodStartOverride,
    DateTime? periodEndOverride,
  }) {
    final rawStart = periodStartOverride ?? pair.periodStart;
    final rawEnd = periodEndOverride ?? pair.periodEnd;
    final periodStart = DateTime(rawStart.year, rawStart.month, rawStart.day);
    final rawEndNorm = DateTime(rawEnd.year, rawEnd.month, rawEnd.day);
    final periodEnd =
        rawEndNorm.isBefore(periodStart) ? periodStart : rawEndNorm;

    final hasDateOverride =
        periodStartOverride != null || periodEndOverride != null;
    final loggedDateKeys = attendanceMap.entries
        .where((e) => e.value.hasLoggedActivity)
        .map((e) => e.key)
        .toSet();
    final List<DateTime> rawWeek1Dates;
    final List<DateTime> rawWeek2Dates;
    if (hasDateOverride) {
      final groups = WeekOrganizer.splitRangeIntoTwoWeekGroups(
        start: periodStart,
        end: periodEnd,
        settings: settings,
        loggedDateKeys: loggedDateKeys,
        customHolidays: customHolidays,
      );
      rawWeek1Dates = groups.$1;
      rawWeek2Dates = groups.$2;
    } else {
      rawWeek1Dates = pair.week1.dates;
      rawWeek2Dates = pair.week2.dates;
    }

    final week1Dates = settings.exportLoggedDaysOnly
        ? rawWeek1Dates
            .where(
              (d) =>
                  attendanceMap[PhHolidayCalendar.toDateKey(d)]
                      ?.hasLoggedActivity ==
                  true,
            )
            .toList(growable: false)
        : rawWeek1Dates;
    final week2Dates = settings.exportLoggedDaysOnly
        ? rawWeek2Dates
            .where(
              (d) =>
                  attendanceMap[PhHolidayCalendar.toDateKey(d)]
                      ?.hasLoggedActivity ==
                  true,
            )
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

    final rows = <ExportAttendanceRow>[];

    void appendWeekRows(List<DateTime> dates) {
      for (final day in dates) {
        final key = PhHolidayCalendar.toDateKey(day);
        final entry = attendanceMap[key];
        final dateText = _shortDateFmt.format(day);
        var timeInText = '';
        var timeOutText = '';
        var hoursText = '';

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

        rows.add(
          ExportAttendanceRow(
            id: 'attendance_$key',
            dateText: dateText,
            timeInText: timeInText,
            timeOutText: timeOutText,
            hoursText: hoursText,
          ),
        );
      }
    }

    appendWeekRows(week1Dates);
    if (style.showWeekSeparator &&
        week1Dates.isNotEmpty &&
        week2Dates.isNotEmpty) {
      rows.add(
        ExportAttendanceRow(
          id: 'week_separator_${pair.pairIndex}',
          isBlankSeparator: true,
        ),
      );
    }
    appendWeekRows(week2Dates);

    final minDataRows =
        style.pagePreset == PdfPagePreset.letter ? 16 : 20;
    if (style.trimTrailingBlankRows) {
      if (rows.isEmpty) {
        rows.add(const ExportAttendanceRow(id: 'blank_row_0'));
      }
    } else {
      while (rows.length < minDataRows) {
        rows.add(ExportAttendanceRow(id: 'blank_row_${rows.length}'));
      }
    }

    return ExportSheet(
      id: sheetId,
      sheetTabLabel: pair.weekNumberLabel,
      documentTitle: _resolveText(
        template?.customAttendanceTitle,
        _defaultAttendanceTitle,
      ),
      institutionName: settings.institutionName,
      institutionAddress: settings.institutionAddress,
      collegeName: settings.collegeName,
      traineeSectionLabel: _resolveText(
        template?.customTraineeLabel,
        _defaultTraineeLabel,
      ),
      familyName: settings.familyName,
      givenName: settings.givenName,
      middleName: settings.middleName,
      familySubLabel: _resolveText(
        template?.customFamilySubLabel,
        _defaultFamilySubLabel,
      ),
      givenSubLabel: _resolveText(
        template?.customGivenSubLabel,
        _defaultGivenSubLabel,
      ),
      middleSubLabel: _resolveText(
        template?.customMiddleSubLabel,
        _defaultMiddleSubLabel,
      ),
      metadataFields: _buildAttendanceMetadataFields(
        settings: settings,
        template: template,
        periodStartText: _longDateFmt.format(effectivePeriodStart),
        periodEndText: _longDateFmt.format(effectivePeriodEnd),
        weekValue: pair.weekNumberLabel,
      ),
      tableHeaders: _resolveHeaders(
        template?.customAttendanceHeaders,
        defaultAttendanceHeaders,
      ),
      attendanceRows: List<ExportAttendanceRow>.unmodifiable(rows),
      progressRows: const <ExportProgressRow>[],
      totalHoursLabel: _resolveText(
        template?.customTotalHoursLabel,
        _defaultTotalHoursLabel,
      ),
      totalHoursUnit: _resolveText(
        template?.customTotalHoursUnit,
        _defaultTotalHoursUnit,
      ),
      signatories: _buildAttendanceSignatories(settings, template),
      footerNote: _resolveFooterNote(template),
    );
  }

  static ExportSheet _buildWeeklyProgressSheet({
    required OjtSettings settings,
    required ExportStyle style,
    required ExportTemplate? template,
    required OjtWeekRange week,
    required Map<String, WeeklyProgressEntry> progressMap,
    required Map<String, HolidayEntry> customHolidays,
    required String sheetId,
    DateTime? periodStartOverride,
    DateTime? periodEndOverride,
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

    final rows = <ExportProgressRow>[];
    for (final day in activeDates) {
      final key = PhHolidayCalendar.toDateKey(day);
      final entry = progressMap[key];
      rows.add(
        ExportProgressRow(
          id: 'progress_$key',
          dateText: _longDateFmt.format(day),
          duties: List<String>.unmodifiable(
            entry?.duties ?? const <String>[],
          ),
          problems: List<String>.unmodifiable(
            entry?.problemsEncountered ?? const <String>[],
          ),
          remarks: entry?.remarks ?? '',
        ),
      );
    }

    const minDataRows = 5;
    void addBlankProgressRow() {
      rows.add(
        ExportProgressRow(
          id: 'blank_progress_${rows.length}',
          isBlankRow: true,
        ),
      );
    }

    if (style.trimTrailingBlankRows) {
      if (rows.isEmpty) {
        addBlankProgressRow();
      }
    } else {
      while (rows.length < minDataRows) {
        addBlankProgressRow();
      }
    }

    return ExportSheet(
      id: sheetId,
      sheetTabLabel: 'Week ${week.weekNumber}',
      documentTitle: _resolveText(
        template?.customProgressTitle,
        _defaultProgressTitle,
      ),
      institutionName: settings.institutionName,
      institutionAddress: settings.institutionAddress,
      collegeName: settings.collegeName,
      traineeSectionLabel: _resolveText(
        template?.customTraineeLabel,
        _defaultTraineeLabel,
      ),
      familyName: settings.familyName,
      givenName: settings.givenName,
      middleName: settings.middleName,
      familySubLabel: _resolveText(
        template?.customFamilySubLabel,
        _defaultFamilySubLabel,
      ),
      givenSubLabel: _resolveText(
        template?.customGivenSubLabel,
        _defaultGivenSubLabel,
      ),
      middleSubLabel: _resolveText(
        template?.customMiddleSubLabel,
        _defaultMiddleSubLabel,
      ),
      metadataFields: _buildProgressMetadataFields(
        settings: settings,
        template: template,
        periodStartText: _longDateFmt.format(effectivePeriodStart),
        periodEndText: _longDateFmt.format(effectivePeriodEnd),
        weekValue: '${week.weekNumber}',
      ),
      tableHeaders: _resolveHeaders(
        template?.customProgressHeaders,
        defaultProgressHeaders,
      ),
      attendanceRows: const <ExportAttendanceRow>[],
      progressRows: List<ExportProgressRow>.unmodifiable(rows),
      totalHoursLabel: _resolveText(
        template?.customTotalHoursLabel,
        _defaultTotalHoursLabel,
      ),
      totalHoursUnit: _resolveText(
        template?.customTotalHoursUnit,
        _defaultTotalHoursUnit,
      ),
      signatories: _buildProgressSignatories(settings, template),
      footerNote: _resolveFooterNote(template),
    );
  }

  static List<ExportMetadataField> _buildAttendanceMetadataFields({
    required OjtSettings settings,
    required ExportTemplate? template,
    required String periodStartText,
    required String periodEndText,
    required String weekValue,
  }) {
    final extra = template?.extraMetadataFields ?? const <ExportMetadataField>[];
    return _applyCustomFields(
      custom: template?.customAttendanceFields,
      extra: extra,
      builtIn: <ExportMetadataField>[
        ExportMetadataField(
          id: 'partner',
          label: _resolveText(
            template?.customPartnerLabelAttendance,
            _defaultAttendancePartnerLabel,
          ),
          value: settings.trainingPartner,
        ),
        ExportMetadataField(
          id: 'period',
          label: _resolveText(
            template?.customPeriodLabel,
            _defaultPeriodLabel,
          ),
          value: periodStartText,
          isRange: true,
          rangeConnector: 'To',
          endValue: periodEndText,
        ),
        ExportMetadataField(
          id: 'department',
          label: _resolveText(
            template?.customDepartmentLabel,
            _defaultDepartmentLabel,
          ),
          value: settings.departmentAssigned,
        ),
        ExportMetadataField(
          id: 'week',
          label: _resolveText(
            template?.customWeekLabelAttendance,
            _defaultAttendanceWeekLabel,
          ),
          value: weekValue,
        ),
      ],
    );
  }

  static List<ExportMetadataField> _buildProgressMetadataFields({
    required OjtSettings settings,
    required ExportTemplate? template,
    required String periodStartText,
    required String periodEndText,
    required String weekValue,
  }) {
    final extra = template?.extraMetadataFields ?? const <ExportMetadataField>[];
    return _applyCustomFields(
      custom: template?.customProgressFields,
      extra: extra,
      builtIn: <ExportMetadataField>[
        ExportMetadataField(
          id: 'partner',
          label: _resolveText(
            template?.customPartnerLabelProgress,
            _defaultProgressPartnerLabel,
          ),
          value: settings.trainingPartner,
        ),
        ExportMetadataField(
          id: 'period',
          label: _resolveText(
            template?.customPeriodLabel,
            _defaultPeriodLabel,
          ),
          value: periodStartText,
          isRange: true,
          rangeConnector: 'To',
          endValue: periodEndText,
        ),
        ExportMetadataField(
          id: 'department',
          label: _resolveText(
            template?.customDepartmentLabel,
            _defaultDepartmentLabel,
          ),
          value: settings.departmentAssigned,
        ),
        ExportMetadataField(
          id: 'week',
          label: _resolveText(
            template?.customWeekLabelProgress,
            _defaultProgressWeekLabel,
          ),
          value: weekValue,
        ),
      ],
    );
  }

  /// Uses the template's own list of lines when it has one, filling built-in
  /// lines with the values just computed for this report.
  static List<ExportMetadataField> _applyCustomFields({
    required List<ExportMetadataField>? custom,
    required List<ExportMetadataField> builtIn,
    required List<ExportMetadataField> extra,
  }) {
    if (custom == null) {
      return List<ExportMetadataField>.unmodifiable(
        <ExportMetadataField>[...builtIn, ...extra],
      );
    }
    final computed = <String, ExportMetadataField>{
      for (final field in builtIn) field.id: field,
    };
    return List<ExportMetadataField>.unmodifiable(
      custom.map((field) {
        final source = computed[field.id];
        if (source == null) return field;
        return field.copyWith(value: source.value, endValue: source.endValue);
      }),
    );
  }

  static List<ExportSignatory> _buildAttendanceSignatories(
    OjtSettings settings,
    ExportTemplate? template,
  ) {
    final custom = template?.customAttendanceSignatories;
    if (custom != null && custom.isNotEmpty) {
      return List<ExportSignatory>.unmodifiable(custom);
    }
    return List<ExportSignatory>.unmodifiable(<ExportSignatory>[
      ExportSignatory(
        id: 'supervisor',
        heading: 'Signed by:',
        name: settings.supervisorName.trim(),
        roleLabel: 'Supervisor In-Charge',
      ),
      ExportSignatory(
        id: 'coordinator',
        heading: 'Checked/Verified by:',
        name: settings.coordinatorName.trim(),
        roleLabel: 'OJT Coordinator',
      ),
    ]);
  }

  static List<ExportSignatory> _buildProgressSignatories(
    OjtSettings settings,
    ExportTemplate? template,
  ) {
    final custom = template?.customProgressSignatories;
    if (custom != null && custom.isNotEmpty) {
      return List<ExportSignatory>.unmodifiable(custom);
    }
    return List<ExportSignatory>.unmodifiable(<ExportSignatory>[
      ExportSignatory(
        id: 'supervisor',
        heading: 'Signed by:',
        name: settings.supervisorName.trim(),
        roleLabel: 'Immediate Superior',
        subLabel: _defaultProgressSubLabel,
      ),
      ExportSignatory(
        id: 'coordinator',
        heading: 'Checked/Verified by:',
        name: settings.coordinatorName.trim(),
        roleLabel: 'OJT Coordinator',
        subLabel: _defaultProgressSubLabel,
      ),
    ]);
  }

  static String _resolveText(String? custom, String fallback) {
    if (custom != null && custom.trim().isNotEmpty) return custom;
    return fallback;
  }

  static List<String> _resolveHeaders(
    List<String>? custom,
    List<String> fallback,
  ) {
    if (custom != null && custom.isNotEmpty) {
      return List<String>.unmodifiable(custom);
    }
    return fallback;
  }

  static String _resolveFooterNote(ExportTemplate? template) {
    final note = template?.defaultFooterNote;
    if (note != null && note.trim().isNotEmpty) return note;
    return '';
  }

  static String _uniqueSheetId(String base, Set<String> used) {
    if (used.add(base)) return base;
    var suffix = 2;
    while (!used.add('${base}_$suffix')) {
      suffix++;
    }
    return '${base}_$suffix';
  }
}
