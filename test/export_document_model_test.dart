import 'package:flutter_test/flutter_test.dart';
import 'package:ojt_tracker/domain/models/export_document.dart';
import 'package:ojt_tracker/domain/models/ojt_settings.dart';

void main() {
  group('ExportDocument models & serialization', () {
    test('enum labels, metrics, and fromStorage helpers work with fallback', () {
      expect(ExportHeaderStyle.officialBanner.label, isNotEmpty);
      expect(
        ExportHeaderStyle.fromStorage('textOnlyHeader'),
        ExportHeaderStyle.textOnlyHeader,
      );
      expect(
        ExportHeaderStyle.fromStorage('unknown'),
        ExportHeaderStyle.officialBanner,
      );

      expect(ExportFontFamily.serif.label, isNotEmpty);
      expect(ExportFontFamily.fromStorage('mono'), ExportFontFamily.mono);
      expect(ExportFontFamily.fromStorage(null), ExportFontFamily.classic);

      expect(ExportRowDensity.compact.attendanceRowHeight, lessThan(ExportRowDensity.standard.attendanceRowHeight));
      expect(ExportRowDensity.spacious.attendanceRowHeight, greaterThan(ExportRowDensity.standard.attendanceRowHeight));
      expect(ExportRowDensity.compact.progressRowMinHeight, lessThan(ExportRowDensity.spacious.progressRowMinHeight));
      expect(ExportRowDensity.fromStorage('spacious'), ExportRowDensity.spacious);
      expect(ExportRowDensity.fromStorage('bad'), ExportRowDensity.standard);
    });

    test('ExportStyle copyWith and map round-trip clamp invalid bounds', () {
      const style = ExportStyle(
        pagePreset: PdfPagePreset.a4,
        horizontalMarginInches: 0.75,
        verticalMarginInches: 0.5,
        headerStyle: ExportHeaderStyle.customSchoolHeader,
        fontFamily: ExportFontFamily.serif,
        fontScale: 1.15,
        rowDensity: ExportRowDensity.spacious,
        showTableBorders: false,
        showWeekSeparator: false,
        trimTrailingBlankRows: true,
        columnFlexWeights: <double>[2.5, 1.4, 1.4, 1.3],
        showTraineeNameBlock: false,
        singleLineTraineeName: true,
        showTotalHoursRow: false,
        showSignatures: false,
      );

      final roundTripped = ExportStyle.fromMap(style.toMap());
      expect(roundTripped.pagePreset, PdfPagePreset.a4);
      expect(roundTripped.horizontalMarginInches, 0.75);
      expect(roundTripped.verticalMarginInches, 0.5);
      expect(roundTripped.headerStyle, ExportHeaderStyle.customSchoolHeader);
      expect(roundTripped.fontFamily, ExportFontFamily.serif);
      expect(roundTripped.fontScale, 1.15);
      expect(roundTripped.rowDensity, ExportRowDensity.spacious);
      expect(roundTripped.showTableBorders, isFalse);
      expect(roundTripped.showWeekSeparator, isFalse);
      expect(roundTripped.trimTrailingBlankRows, isTrue);
      expect(roundTripped.columnFlexWeights, <double>[2.5, 1.4, 1.4, 1.3]);
      expect(roundTripped.showTraineeNameBlock, isFalse);
      expect(roundTripped.singleLineTraineeName, isTrue);
      expect(roundTripped.showTotalHoursRow, isFalse);
      expect(roundTripped.showSignatures, isFalse);

      final clamped = ExportStyle.fromMap(const <String, Object?>{
        'horizontalMarginInches': 9.0,
        'verticalMarginInches': 0.01,
        'fontScale': 5.0,
      });
      expect(clamped.horizontalMarginInches, lessThanOrEqualTo(2.0));
      expect(clamped.verticalMarginInches, greaterThanOrEqualTo(0.25));
      expect(clamped.fontScale, lessThanOrEqualTo(1.35));

      final copied = style.copyWith(fontFamily: ExportFontFamily.mono);
      expect(copied.fontFamily, ExportFontFamily.mono);
      expect(copied.pagePreset, PdfPagePreset.a4);
    });

    test('ExportSheet computes auto total hours, manual override, and single-line name', () {
      const sheet = ExportSheet(
        id: 'sheet_1',
        sheetTabLabel: 'Weeks 1-2',
        documentTitle: 'CUSTOM ATTENDANCE',
        familyName: 'Dela Cruz',
        givenName: 'Juan',
        middleName: 'Santos',
        attendanceRows: <ExportAttendanceRow>[
          ExportAttendanceRow(
            id: 'r1',
            dateText: 'Dec 1, 2026',
            timeInText: '8:00 AM',
            timeOutText: '5:00 PM',
            hoursText: '8.0',
          ),
          ExportAttendanceRow(id: 'sep', isBlankSeparator: true),
          ExportAttendanceRow(
            id: 'r2',
            dateText: 'Dec 2, 2026',
            timeInText: '8:00 AM',
            timeOutText: '6:30 PM',
            hoursText: '9.5',
          ),
          ExportAttendanceRow(
            id: 'r3',
            dateText: 'Dec 3, 2026',
            timeInText: 'Holiday',
            timeOutText: 'Holiday',
            hoursText: '-',
          ),
        ],
      );

      expect(sheet.effectiveTotalHoursText, '17.5');
      expect(sheet.effectiveSingleLineName, 'Dela Cruz, Juan Santos');

      final overridden = sheet.copyWith(
        autoCalculateTotalHours: false,
        totalHoursOverride: '20.0 (Adjusted)',
        singleLineNameValue: 'Juan S. Dela Cruz',
      );
      expect(overridden.effectiveTotalHoursText, '20.0 (Adjusted)');
      expect(overridden.effectiveSingleLineName, 'Juan S. Dela Cruz');
    });

    test('ExportDocument JSON round-trip and extractTemplate preserve edits', () {
      const doc = ExportDocument(
        draftKey: 'attendance_pair_1',
        kind: ExportReportKind.dailyAttendance,
        suggestedFileBaseName: 'Custom_Report',
        style: ExportStyle(
          fontFamily: ExportFontFamily.sans,
          fontScale: 1.1,
          headerStyle: ExportHeaderStyle.textOnlyHeader,
        ),
        sheets: <ExportSheet>[
          ExportSheet(
            id: 's1',
            sheetTabLabel: 'Weeks 1-2',
            documentTitle: 'MY CUSTOM OJT LOG',
            familyName: 'Reyes',
            givenName: 'Ana',
            middleName: 'M.',
            metadataFields: <ExportMetadataField>[
              ExportMetadataField(
                id: 'f1',
                label: 'Company:',
                value: 'Acme Corp',
              ),
              ExportMetadataField(
                id: 'f2',
                label: 'Covered:',
                value: 'Dec 1, 2026',
                isRange: true,
                rangeConnector: 'to',
                endValue: 'Dec 12, 2026',
              ),
            ],
            tableHeaders: <String>['Day', 'In', 'Out', 'Total'],
            attendanceRows: <ExportAttendanceRow>[
              ExportAttendanceRow(
                id: 'a1',
                dateText: 'Dec 1, 2026',
                timeInText: '8:00 AM',
                timeOutText: '5:00 PM',
                hoursText: '8.0',
              ),
            ],
            totalHoursLabel: 'Grand Total:',
            totalHoursUnit: 'hours',
            signatories: <ExportSignatory>[
              ExportSignatory(
                id: 'sig1',
                heading: 'Prepared by:',
                name: 'Ana Reyes',
                roleLabel: 'Student Trainee',
                subLabel: '(Signature)',
              ),
            ],
            footerNote: 'Certified true and correct.',
          ),
        ],
      );

      final decoded = ExportDocument.fromJson(doc.toJson());
      expect(decoded.draftKey, 'attendance_pair_1');
      expect(decoded.kind, ExportReportKind.dailyAttendance);
      expect(decoded.style.fontFamily, ExportFontFamily.sans);
      expect(decoded.sheets.length, 1);
      expect(decoded.sheets.first.documentTitle, 'MY CUSTOM OJT LOG');
      expect(decoded.sheets.first.metadataFields.length, 2);
      expect(decoded.sheets.first.metadataFields[1].isRange, isTrue);
      expect(decoded.sheets.first.tableHeaders, <String>['Day', 'In', 'Out', 'Total']);
      expect(decoded.sheets.first.signatories.first.heading, 'Prepared by:');
      expect(decoded.sheets.first.footerNote, 'Certified true and correct.');

      final template = decoded.extractTemplate();
      expect(template.hasCustomizations, isTrue);
      expect(template.styleOverride?.fontFamily, ExportFontFamily.sans);
      expect(template.customAttendanceTitle, 'MY CUSTOM OJT LOG');
      expect(template.customAttendanceHeaders, <String>['Day', 'In', 'Out', 'Total']);
      expect(template.customTotalHoursLabel, 'Grand Total:');
      expect(template.customTotalHoursUnit, 'hours');
      expect(template.customAttendanceSignatories?.length, 1);
      expect(template.defaultFooterNote, 'Certified true and correct.');
    });

    test('SavedExportDraft and OjtSettings.exportTemplate + PdfPagePreset.a4 round-trip cleanly', () {
      expect(PdfPagePreset.a4.label, contains('A4'));
      expect(PdfPagePreset.fromStorage('a4'), PdfPagePreset.a4);

      final draft = SavedExportDraft(
        draftKey: 'progress_week_2',
        reportType: 'weeklyProgress',
        title: 'Week 2 Progress',
        updatedAt: DateTime.utc(2026, 12, 27, 4, 0),
        payloadJson: '{"ok":true}',
      );
      final draftRoundTrip = SavedExportDraft.fromMap(draft.toMap());
      expect(draftRoundTrip.draftKey, 'progress_week_2');
      expect(draftRoundTrip.reportType, 'weeklyProgress');
      expect(draftRoundTrip.title, 'Week 2 Progress');
      expect(draftRoundTrip.payloadJson, '{"ok":true}');

      const template = ExportTemplate(
        styleOverride: ExportStyle(pagePreset: PdfPagePreset.a4),
        customAttendanceTitle: 'CUSTOM TITLE',
        defaultFooterNote: 'Footer note',
      );
      final settings = const OjtSettings().copyWith(
        pagePreset: PdfPagePreset.a4,
        exportTemplate: template,
      );
      final restored = OjtSettings.fromJson(settings.toJson());
      expect(restored.pagePreset, PdfPagePreset.a4);
      expect(restored.exportTemplate, isNotNull);
      expect(restored.exportTemplate!.customAttendanceTitle, 'CUSTOM TITLE');
      expect(restored.exportTemplate!.styleOverride?.pagePreset, PdfPagePreset.a4);

      final cleared = restored.copyWith(clearExportTemplate: true);
      expect(cleared.exportTemplate, isNull);

      // Backward compatibility: legacy JSON without exportTemplate key
      final legacy = OjtSettings.fromMap(const <String, Object?>{
        'familyName': 'Legacy',
      });
      expect(legacy.familyName, 'Legacy');
      expect(legacy.exportTemplate, isNull);
    });
  });
}
