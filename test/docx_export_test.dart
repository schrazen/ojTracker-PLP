import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ojt_tracker/data/services/docx_export_service.dart';
import 'package:ojt_tracker/data/services/simple_zip_encoder.dart';
import 'package:ojt_tracker/domain/models/export_document.dart';
import 'package:ojt_tracker/domain/models/ojt_settings.dart';

void main() {
  const service = DocxExportService();
  const settings = OjtSettings(
    familyName: 'Geronimo',
    givenName: 'Sarah',
    middleName: 'A.',
    trainingPartner: 'IBM Philippines',
    departmentAssigned: 'MIS Dept',
    supervisorName: 'Juan Dela Cruz',
    coordinatorName: 'Maria Santos',
  );

  ExportDocument sheetsWith(List<ExportSheet> sheets) => ExportDocument(
        draftKey: 'd',
        kind: ExportReportKind.weeklyProgress,
        suggestedFileBaseName: 'd',
        style: const ExportStyle(
          headerStyle: ExportHeaderStyle.customSchoolHeader,
        ),
        sheets: sheets,
      );

  group('DocxExportService', () {
    test('sanitizeXmlText escapes XML entities and strips control characters', () {
      expect(
        DocxExportService.sanitizeXmlText('A & B <C> "D" \'E\'\x00\x0B'),
        'A &amp; B &lt;C&gt; &quot;D&quot; &apos;E&apos;',
      );
    });

    test('readPngDimensions reads dimensions from bundled PLP logo assets', () async {
      final logoBytes = await File('assets/logos/plplogo.png').readAsBytes();
      final headerBytes =
          await File('assets/logos/plpandccsheader.png').readAsBytes();

      final logoDims = DocxExportService.readPngDimensions(logoBytes);
      final headerDims = DocxExportService.readPngDimensions(headerBytes);
      expect(logoDims, isNotNull);
      expect(logoDims!.width, greaterThan(50));
      expect(logoDims.height, greaterThan(50));
      expect(headerDims, isNotNull);
      expect(headerDims!.width, greaterThan(headerDims.height));
    });

    test('buildDocxFromDocument generates valid OOXML archive for Attendance with custom fields, logos, and Folio twips', () async {
      final logoBytes = await File('assets/logos/plplogo.png').readAsBytes();
      final headerBytes =
          await File('assets/logos/plpandccsheader.png').readAsBytes();

      const doc = ExportDocument(
        draftKey: 'attendance_pair_1',
        kind: ExportReportKind.dailyAttendance,
        suggestedFileBaseName: 'Daily_Attendance',
        style: ExportStyle(
          pagePreset: PdfPagePreset.folio,
          horizontalMarginInches: 1.0,
          verticalMarginInches: 0.45,
          headerStyle: ExportHeaderStyle.officialBanner,
        ),
        sheets: <ExportSheet>[
          ExportSheet(
            id: 's1',
            sheetTabLabel: 'Weeks 1-2',
            documentTitle: 'CUSTOM OJT ATTENDANCE & LOG',
            familyName: 'Geronimo',
            givenName: 'Sarah',
            middleName: 'A.',
            metadataFields: <ExportMetadataField>[
              ExportMetadataField(
                id: 'f1',
                label: 'Training Partner:',
                value: 'IBM & Co.',
              ),
              ExportMetadataField(
                id: 'f2',
                label: 'Training Period Covered:',
                value: 'December 1, 2026',
                isRange: true,
                endValue: 'December 12, 2026',
              ),
            ],
            tableHeaders: <String>['Date', 'Time-In', 'Time-Out', 'No. of Hrs Work'],
            attendanceRows: <ExportAttendanceRow>[
              ExportAttendanceRow(
                id: 'r1',
                dateText: 'Dec 1, 2026',
                timeInText: '8:00 AM',
                timeOutText: '5:00 PM',
                hoursText: '8.0',
              ),
              ExportAttendanceRow(id: 'sep', isBlankSeparator: true),
            ],
            autoCalculateTotalHours: false,
            totalHoursOverride: '88.5',
            signatories: <ExportSignatory>[
              ExportSignatory(
                id: 'sig1',
                heading: 'Signed by:',
                name: 'Juan Dela Cruz',
                roleLabel: 'Supervisor In-Charge',
              ),
              ExportSignatory(
                id: 'sig2',
                heading: 'Noted by:',
                name: 'Maria Santos',
                roleLabel: 'OJT Coordinator',
              ),
              ExportSignatory(
                id: 'sig3',
                heading: 'Prepared by:',
                name: 'Sarah Geronimo',
                roleLabel: 'Student Trainee',
              ),
            ],
            footerNote: 'Verified for payroll & academic credit.',
          ),
        ],
      );

      final docxBytes = await service.buildDocxFromDocument(
        document: doc,
        settings: settings,
        leftLogoBytes: logoBytes,
        combinedHeaderBytes: headerBytes,
        loadAssetLogos: false,
      );

      final entries = SimpleZipReader.extractEntries(docxBytes);
      expect(entries.keys, contains('[Content_Types].xml'));
      expect(entries.keys, contains('_rels/.rels'));
      expect(entries.keys, contains('word/document.xml'));
      expect(entries.keys, contains('word/_rels/document.xml.rels'));
      expect(entries.keys, contains('word/styles.xml'));
      expect(entries.keys, contains('word/header1.xml'));
      expect(entries.keys, contains('word/_rels/header1.xml.rels'));
      expect(entries.keys, contains('word/media/left_logo.png'));
      expect(entries.keys, contains('word/media/header_banner.png'));

      final documentXml = utf8.decode(entries['word/document.xml']!);
      expect(documentXml, contains('w:w="12240"'));
      expect(documentXml, contains('w:h="18720"'));
      expect(documentXml, contains('CUSTOM OJT ATTENDANCE &amp; LOG'));
      expect(documentXml, contains('IBM &amp; Co.'));
      expect(documentXml, contains('Dec 1, 2026'));
      expect(documentXml, contains('88.5'));
      expect(documentXml, contains('Student Trainee'));
      expect(documentXml, contains('Verified for payroll &amp; academic credit.'));
      expect(documentXml, contains('<w:tblHeader/>'));
    });

    test('buildDocxFromDocument renders multi-sheet Weekly Progress with page breaks and bullets', () async {
      const doc = ExportDocument(
        draftKey: 'compiled_progress',
        kind: ExportReportKind.weeklyProgress,
        suggestedFileBaseName: 'Weekly_Progress_All',
        style: ExportStyle(
          pagePreset: PdfPagePreset.a4,
          headerStyle: ExportHeaderStyle.textOnlyHeader,
        ),
        sheets: <ExportSheet>[
          ExportSheet(
            id: 'w1',
            sheetTabLabel: 'Week 1',
            documentTitle: 'OJT WEEKLY PROGRESS REPORT',
            tableHeaders: <String>['Date', 'Duties', 'Problem\nEncountered', 'Remarks'],
            progressRows: <ExportProgressRow>[
              ExportProgressRow(
                id: 'p1',
                dateText: 'December 1, 2026',
                duties: <String>['Setup dev workstation', 'Reviewed docs'],
                problems: <String>['Proxy blocked git'],
                remarks: 'Resolved with IT',
              ),
            ],
          ),
          ExportSheet(
            id: 'w2',
            sheetTabLabel: 'Week 2',
            documentTitle: 'OJT WEEKLY PROGRESS REPORT',
            tableHeaders: <String>['Date', 'Duties', 'Problem\nEncountered', 'Remarks'],
            progressRows: <ExportProgressRow>[
              ExportProgressRow(
                id: 'p2',
                dateText: 'December 8, 2026',
                duties: <String>['Implemented API endpoint'],
                problems: <String>[],
                remarks: 'Merged PR',
              ),
            ],
          ),
        ],
      );

      final docxBytes = await service.buildDocxFromDocument(
        document: doc,
        settings: settings,
        loadAssetLogos: false,
      );

      final entries = SimpleZipReader.extractEntries(docxBytes);
      final documentXml = utf8.decode(entries['word/document.xml']!);
      expect(documentXml, contains('w:w="11906"'));
      expect(documentXml, contains('w:h="16838"'));
      expect(documentXml, contains('Setup dev workstation'));
      expect(documentXml, contains('Implemented API endpoint'));
      // Each sheet is its own section, starting on a new page.
      expect('<w:sectPr>'.allMatches(documentXml).length, 2);
      expect(documentXml, contains('<w:type w:val="nextPage"/>'));
      // Bullets are real Word lists, not typed characters.
      expect(entries.keys, contains('word/numbering.xml'));
      expect(
        utf8.decode(entries['word/styles.xml']!),
        contains('<w:numPr>'),
      );
      expect('<w:pStyle w:val="OjtTableList"/>'.allMatches(documentXml).length, 4);
      expect(documentXml, isNot(contains('\u2022')));
    });

    test('opens as a modern document instead of compatibility mode', () async {
      final entries = SimpleZipReader.extractEntries(
        await service.buildDocxFromDocument(
          document: sheetsWith(const <ExportSheet>[
            ExportSheet(id: 'a', sheetTabLabel: 'A', documentTitle: 'A'),
          ]),
          settings: settings,
          loadAssetLogos: false,
        ),
      );
      final settingsXml = utf8.decode(entries['word/settings.xml']!);
      expect(settingsXml, contains('compatibilityMode'));
      expect(settingsXml, contains('w:val="15"'));
      expect(
        utf8.decode(entries['[Content_Types].xml']!),
        allOf(contains('/word/settings.xml'), contains('/word/numbering.xml')),
      );
    });

    test('each sheet keeps the school header typed on it', () async {
      final entries = SimpleZipReader.extractEntries(
        await service.buildDocxFromDocument(
          document: sheetsWith(const <ExportSheet>[
            ExportSheet(
              id: 'a',
              sheetTabLabel: 'A',
              documentTitle: 'A',
              collegeName: 'First College',
            ),
            ExportSheet(
              id: 'b',
              sheetTabLabel: 'B',
              documentTitle: 'B',
              collegeName: 'Second College',
            ),
          ]),
          settings: settings,
          loadAssetLogos: false,
        ),
      );
      final first = utf8.decode(entries['word/header1.xml']!);
      final second = utf8.decode(entries['word/header2.xml']!);
      expect(first, contains('First College'));
      expect(first, isNot(contains('Second College')));
      expect(second, contains('Second College'));
    });

    test('mixed list lines and a blank signature still print', () async {
      final entries = SimpleZipReader.extractEntries(
        await service.buildDocxFromDocument(
          document: sheetsWith(const <ExportSheet>[
            ExportSheet(
              id: 'a',
              sheetTabLabel: 'A',
              documentTitle: 'A',
              tableHeaders: <String>['Date', 'Duties', 'Problems', 'Remarks'],
              progressRows: <ExportProgressRow>[
                ExportProgressRow(
                  id: 'p',
                  dateText: 'December 1, 2026',
                  bulletDuties: false,
                  duties: <String>['Morning:', '\u2022 Setup'],
                ),
              ],
              signatories: <ExportSignatory>[
                ExportSignatory(
                  id: 's',
                  heading: 'Signed by:',
                  roleLabel: 'Supervisor',
                ),
              ],
            ),
          ]),
          settings: settings,
          loadAssetLogos: false,
        ),
      );
      final xml = utf8.decode(entries['word/document.xml']!);
      expect('<w:pStyle w:val="OjtTableList"/>'.allMatches(xml).length, 1);
      expect(xml, contains('Morning:'));
      expect(xml, contains('Supervisor'));
    });

    test('a JPEG logo is stored as a JPEG with its real proportions', () async {
      final jpeg = await File('assets/app-icon.jpg').readAsBytes();
      final size = DocxExportService.readJpegDimensions(jpeg);
      expect(size, isNotNull);
      expect(size!.width, greaterThan(0));
      final entries = SimpleZipReader.extractEntries(
        await service.buildDocxFromDocument(
          document: sheetsWith(const <ExportSheet>[
            ExportSheet(id: 'a', sheetTabLabel: 'A', documentTitle: 'A'),
          ]),
          settings: settings,
          leftLogoBytes: jpeg,
          loadAssetLogos: false,
        ),
      );
      expect(entries.keys, contains('word/media/left_logo.jpg'));
      expect(entries.keys, isNot(contains('word/media/left_logo.png')));
    });
  });
}
