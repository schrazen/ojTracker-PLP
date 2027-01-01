import 'package:flutter_test/flutter_test.dart';
import 'package:ojt_tracker/domain/models/attendance_entry.dart';
import 'package:ojt_tracker/domain/models/export_document.dart';
import 'package:ojt_tracker/domain/models/ojt_settings.dart';
import 'package:ojt_tracker/domain/models/weekly_progress_entry.dart';
import 'package:ojt_tracker/domain/services/export_document_builder.dart';
import 'package:ojt_tracker/domain/services/week_organizer.dart';

void main() {
  const baseSettings = OjtSettings(
    familyName: 'Geronimo',
    givenName: 'Sarah',
    middleName: 'A.',
    trainingPartner: 'IBM Philippines',
    departmentAssigned: 'MIS Dept',
    supervisorName: 'Juan Dela Cruz',
    coordinatorName: 'Maria Santos',
    ojtStartDate: '2026-12-01',
    workDays: <int>[1, 2, 3, 4, 5, 6],
  );

  group('ExportDocumentBuilder', () {
    test('parseHoursSum parses numeric rows and ignores blank/non-numeric rows', () {
      final sum = ExportDocumentBuilder.parseHoursSum(const <ExportAttendanceRow>[
        ExportAttendanceRow(id: '1', hoursText: '8.0'),
        ExportAttendanceRow(id: 'sep', isBlankSeparator: true, hoursText: '99'),
        ExportAttendanceRow(id: '2', hoursText: '7.5'),
        ExportAttendanceRow(id: '3', hoursText: '-'),
        ExportAttendanceRow(id: '4', hoursText: ''),
        ExportAttendanceRow(id: '5', hoursText: '2'),
      ]);
      expect(sum, closeTo(17.5, 0.001));
    });

    test('buildDailyAttendanceDocument preserves Week 1/2 separator, padding, trimming, and shift snapshots', () {
      final attendance = <String, AttendanceEntry>{
        '2026-12-01': const AttendanceEntry(
          dateKey: '2026-12-01',
          timeInMinutes: 480,
          timeOutMinutes: 1020,
          shiftStartMinutes: 480,
          shiftEndMinutes: 1020,
        ),
        '2026-12-09': const AttendanceEntry(
          dateKey: '2026-12-09',
          timeInMinutes: 480,
          timeOutMinutes: 1020,
          shiftStartMinutes: 480,
          shiftEndMinutes: 1020,
        ),
      };
      final settings = baseSettings.copyWith(
        shiftStartMinutes: 540,
        shiftEndMinutes: 1110,
        overtimeRule: OvertimeRule.capAtRegular,
        exportLoggedDaysOnly: true,
        removeExtraPdfRows: false,
      );
      final pair = WeekOrganizer.buildTwoWeekPair(
        1,
        settings,
        attendanceMap: attendance,
      );

      final paddedDoc = ExportDocumentBuilder.buildDailyAttendanceDocument(
        settings: settings,
        pair: pair,
        attendanceMap: attendance,
      );
      expect(paddedDoc.kind, ExportReportKind.dailyAttendance);
      expect(paddedDoc.sheets.length, 1);
      final sheet = paddedDoc.sheets.first;
      expect(sheet.documentTitle, 'ON-THE-JOB TRAINING DAILY ATTENDANCE REPORT');
      expect(sheet.tableHeaders, ExportDocumentBuilder.defaultAttendanceHeaders);
      expect(sheet.attendanceRows.length, 20);
      expect(sheet.attendanceRows[0].dateText, 'Dec 1, 2026');
      expect(sheet.attendanceRows[0].hoursText, '8.0');
      expect(sheet.attendanceRows[1].isBlankSeparator, isTrue);
      expect(sheet.attendanceRows[2].dateText, 'Dec 9, 2026');
      expect(sheet.effectiveTotalHoursText, '16.0');
      expect(sheet.signatories.length, 2);

      final trimmedDoc = ExportDocumentBuilder.buildDailyAttendanceDocument(
        settings: settings.copyWith(removeExtraPdfRows: true),
        pair: pair,
        attendanceMap: attendance,
      );
      // 2 data rows + 1 week separator = 3 rows
      expect(trimmedDoc.sheets.first.attendanceRows.length, 3);
      expect(trimmedDoc.sheets.first.attendanceRows[1].isBlankSeparator, isTrue);
    });

    test('buildWeeklyProgressDocument builds duties/problems/remarks and respects removeExtraPdfRows', () {
      final week = WeekOrganizer.buildWeek(1, baseSettings);
      final progress = <String, WeeklyProgressEntry>{
        '2026-12-03': const WeeklyProgressEntry(
          dateKey: '2026-12-03',
          duties: <String>['Task A', 'Task B'],
          problemsEncountered: <String>['Network timeout'],
          remarks: 'Resolved',
        ),
      };

      final padded = ExportDocumentBuilder.buildWeeklyProgressDocument(
        settings: baseSettings.copyWith(removeExtraPdfRows: false),
        week: week,
        progressMap: progress,
      );
      expect(padded.kind, ExportReportKind.weeklyProgress);
      expect(padded.sheets.first.progressRows.length, 5);
      expect(padded.sheets.first.progressRows.first.dateText, 'December 3, 2026');
      expect(padded.sheets.first.progressRows.first.duties, <String>['Task A', 'Task B']);
      expect(padded.sheets.first.signatories.first.roleLabel, 'Immediate Superior');
      expect(padded.sheets.first.signatories.first.subLabel, '(Signature over printed name)');

      final trimmed = ExportDocumentBuilder.buildWeeklyProgressDocument(
        settings: baseSettings.copyWith(removeExtraPdfRows: true),
        week: week,
        progressMap: progress,
      );
      expect(trimmed.sheets.first.progressRows.length, 1);
    });

    test('applies ExportTemplate defaults and supports compiled multi-sheet + buildBlankSheet', () {
      const template = ExportTemplate(
        styleOverride: ExportStyle(
          pagePreset: PdfPagePreset.a4,
          fontFamily: ExportFontFamily.sans,
          showWeekSeparator: false,
        ),
        customAttendanceTitle: 'COMPANY DTR SHEET',
        customAttendanceHeaders: <String>['Date', 'Clock In', 'Clock Out', 'Hrs'],
        customTotalHoursLabel: 'Total Credited:',
        customTotalHoursUnit: 'h',
        extraMetadataFields: <ExportMetadataField>[
          ExportMetadataField(id: 'sid', label: 'Student ID:', value: '2023-00123'),
        ],
        customAttendanceSignatories: <ExportSignatory>[
          ExportSignatory(
            id: 'prep',
            heading: 'Prepared by:',
            name: 'Sarah Geronimo',
            roleLabel: 'Trainee',
          ),
        ],
        defaultFooterNote: 'Confidential HR copy.',
      );

      final customSettings = baseSettings.copyWith(
        exportTemplate: template,
        removeExtraPdfRows: true,
      );
      final pairs = <OjtTwoWeekPair>[
        WeekOrganizer.buildTwoWeekPair(1, customSettings),
        WeekOrganizer.buildTwoWeekPair(2, customSettings),
      ];

      final compiled = ExportDocumentBuilder.buildCompiledDailyAttendanceDocument(
        settings: customSettings,
        pairs: pairs,
        attendanceMap: const <String, AttendanceEntry>{},
      );
      expect(compiled.sheets.length, 2);
      expect(compiled.style.pagePreset, PdfPagePreset.a4);
      expect(compiled.style.fontFamily, ExportFontFamily.sans);
      final first = compiled.sheets.first;
      expect(first.documentTitle, 'COMPANY DTR SHEET');
      expect(first.tableHeaders, <String>['Date', 'Clock In', 'Clock Out', 'Hrs']);
      expect(first.totalHoursLabel, 'Total Credited:');
      expect(first.totalHoursUnit, 'h');
      expect(first.metadataFields.any((f) => f.label == 'Student ID:' && f.value == '2023-00123'), isTrue);
      expect(first.signatories.length, 1);
      expect(first.signatories.first.heading, 'Prepared by:');
      expect(first.footerNote, 'Confidential HR copy.');

      final blank = ExportDocumentBuilder.buildBlankSheet(
        kind: ExportReportKind.weeklyProgress,
        settings: customSettings,
        tabLabel: 'Extra Week',
      );
      expect(blank.sheetTabLabel, 'Extra Week');
      expect(blank.progressRows, isNotEmpty);
    });

    test('a saved template keeps added, renamed, removed, and reordered lines', () {
      final pair = WeekOrganizer.buildTwoWeekPair(1, baseSettings);
      ExportDocument build(OjtSettings settings) =>
          ExportDocumentBuilder.buildDailyAttendanceDocument(
            settings: settings,
            pair: pair,
            attendanceMap: const <String, AttendanceEntry>{},
          );

      final document = build(baseSettings);
      final sheet = document.sheets.first;
      ExportMetadataField line(String id) =>
          sheet.metadataFields.firstWhere((e) => e.id == id);
      final edited = document.copyWith(
        sheets: <ExportSheet>[
          sheet.copyWith(
            metadataFields: <ExportMetadataField>[
              line('period'),
              const ExportMetadataField(
                id: 'shift',
                label: 'Shift:',
                value: 'Morning',
              ),
              line('partner').copyWith(label: 'Company:'),
            ],
          ),
        ],
      );
      final template = ExportTemplate.fromMap(
        edited
            .extractTemplate(
              existing: const ExportTemplate(
                customProgressTitle: 'KEEP THIS',
                extraMetadataFields: <ExportMetadataField>[
                  ExportMetadataField(
                    id: 'shift',
                    label: 'Shift:',
                    value: 'Old value',
                  ),
                ],
              ),
            )
            .toMap(),
      );
      expect(template.customProgressTitle, 'KEEP THIS');

      // Built-in lines still follow the settings; the rest stay as typed.
      final next = build(
        baseSettings.copyWith(
          exportTemplate: template,
          trainingPartner: 'New Partner',
        ),
      ).sheets.first.metadataFields;
      expect(
        next.map((e) => e.label),
        <String>[line('period').label, 'Shift:', 'Company:'],
      );
      expect(next[0].value, line('period').value);
      expect(next[1].value, 'Morning');
      expect(next[2].value, 'New Partner');
    });
  });
}
