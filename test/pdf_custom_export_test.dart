import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ojt_tracker/data/services/pdf_export_service.dart';
import 'package:ojt_tracker/domain/models/export_document.dart';
import 'package:ojt_tracker/domain/models/ojt_settings.dart';

String _extractPdfText(List<int> bytes) {
  final raw = latin1.decode(bytes);
  final chunks = <String>[];
  var decodedAny = false;
  final streamPattern = RegExp(r'stream\r?\n');
  for (final match in streamPattern.allMatches(raw)) {
    final end = raw.indexOf('endstream', match.end);
    if (end < 0) continue;
    final compressed = latin1.encode(raw.substring(match.end, end));
    try {
      final decompressed = ZLibDecoder().convert(compressed);
      final text = latin1.decode(decompressed, allowInvalid: true);
      if (text.contains('Tj') || text.contains('TJ')) {
        chunks.add(text);
        decodedAny = true;
      }
    } catch (_) {}
  }
  if (!decodedAny) {
    chunks.add(raw);
  }
  final out = StringBuffer();
  final literalPattern = RegExp(r'\(((?:\\.|[^\\()])*)\)');
  for (final chunk in chunks) {
    for (final literal in literalPattern.allMatches(chunk)) {
      out.writeln(literal.group(1));
    }
  }
  return out.toString();
}

void main() {
  const service = PdfExportService();
  const settings = OjtSettings(
    familyName: 'Geronimo',
    givenName: 'Sarah',
    middleName: 'A.',
  );

  test('resolvePageFormat supports A4 and resolvePageFormatFromStyle honors custom margins', () {
    final a4 = PdfExportService.resolvePageFormat(PdfPagePreset.a4);
    expect(a4.width, closeTo(595.28, 1.0));
    expect(a4.height, closeTo(841.89, 1.0));

    final custom = PdfExportService.resolvePageFormatFromStyle(
      const ExportStyle(
        pagePreset: PdfPagePreset.a4,
        horizontalMarginInches: 0.5,
        verticalMarginInches: 0.75,
      ),
    );
    expect(custom.marginLeft, closeTo(36.0, 0.1));
    expect(custom.marginRight, closeTo(36.0, 0.1));
    expect(custom.marginTop, closeTo(54.0, 0.1));
    expect(custom.marginBottom, closeTo(54.0, 0.1));
  });

  test('buildPdfFromDocument renders custom title, extra fields, edited cells, manual total, 3 signatories, and footer note', () async {
    const doc = ExportDocument(
      draftKey: 'attendance_pair_1',
      kind: ExportReportKind.dailyAttendance,
      suggestedFileBaseName: 'Custom_Attendance',
      style: ExportStyle(
        pagePreset: PdfPagePreset.a4,
        horizontalMarginInches: 0.75,
        verticalMarginInches: 0.5,
        headerStyle: ExportHeaderStyle.none,
        fontFamily: ExportFontFamily.serif,
        fontScale: 1.05,
        singleLineTraineeName: true,
      ),
      sheets: <ExportSheet>[
        ExportSheet(
          id: 's1',
          sheetTabLabel: 'Sheet 1',
          documentTitle: 'SPECIAL CUSTOM DTR FORM',
          singleLineNameValue: 'Sarah A. Geronimo',
          metadataFields: <ExportMetadataField>[
            ExportMetadataField(
              id: 'm1',
              label: 'Student ID:',
              value: 'PLP-2026-9999',
            ),
            ExportMetadataField(
              id: 'm2',
              label: 'Period:',
              value: 'Dec 1, 2026',
              isRange: true,
              rangeConnector: 'until',
              endValue: 'Dec 15, 2026',
            ),
          ],
          tableHeaders: <String>['Work Date', 'Clock In', 'Clock Out', 'Credited'],
          attendanceRows: <ExportAttendanceRow>[
            ExportAttendanceRow(
              id: 'r1',
              dateText: 'Dec 1, 2026',
              timeInText: '08:00 AM',
              timeOutText: '05:00 PM',
              hoursText: '8.0',
            ),
            ExportAttendanceRow(id: 'sep', isBlankSeparator: true),
            ExportAttendanceRow(
              id: 'r2',
              dateText: 'Dec 8, 2026',
              timeInText: 'WFH',
              timeOutText: 'WFH',
              hoursText: '8.0',
            ),
          ],
          totalHoursLabel: 'Grand Total:',
          totalHoursUnit: 'hours',
          autoCalculateTotalHours: false,
          totalHoursOverride: '99.5',
          signatories: <ExportSignatory>[
            ExportSignatory(
              id: 'sig1',
              heading: 'Prepared by:',
              name: 'Sarah Geronimo',
              roleLabel: 'Trainee',
            ),
            ExportSignatory(
              id: 'sig2',
              heading: 'Approved by:',
              name: 'Juan Dela Cruz',
              roleLabel: 'Department Head',
            ),
            ExportSignatory(
              id: 'sig3',
              heading: 'Noted by:',
              name: 'Dr. Dean Santos',
              roleLabel: 'College Dean',
            ),
          ],
          footerNote: 'Certified accurate by HR.',
        ),
      ],
    );

    final bytes = await service.buildPdfFromDocument(
      document: doc,
      settings: settings,
      loadAssetLogos: false,
    );

    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    final text = _extractPdfText(bytes).replaceAll(RegExp(r'\s+'), ' ');
    expect(text, contains('SPECIAL CUSTOM DTR FORM'));
    expect(text, contains('Sarah A. Geronimo'));
    expect(text, contains('Student ID:'));
    expect(text, contains('PLP-2026-9999'));
    expect(text, contains('Work Date'));
    expect(text, contains('WFH'));
    expect(text, contains('Grand Total:'));
    expect(text, contains('99.5'));
    expect(text, contains('Dr. Dean Santos'));
    expect(text, contains('College Dean'));
    expect(text, contains('Certified accurate by HR.'));
  });
}
