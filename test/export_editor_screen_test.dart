import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ojt_tracker/domain/models/export_document.dart';
import 'package:ojt_tracker/ui/core/theme/app_theme.dart';
import 'package:ojt_tracker/ui/features/reports/export_editor_screen.dart';

void main() {
  testWidgets('ExportEditorScreen edits metadata, table, signatories, sheets, and triggers export callbacks',
      (WidgetTester tester) async {
    ExportDocument? savedDraftDoc;
    ExportDocument? sharedPdfDoc;
    ExportDocument? sharedDocxDoc;
    ExportDocument? previewedDoc;
    ExportTemplate? savedTemplate;

    const initialDoc = ExportDocument(
      draftKey: 'compiled_attendance',
      kind: ExportReportKind.dailyAttendance,
      suggestedFileBaseName: 'OJT_Attendance',
      style: ExportStyle(),
      sheets: <ExportSheet>[
        ExportSheet(
          id: 's1',
          sheetTabLabel: 'Weeks 1-2',
          documentTitle: 'ON-THE-JOB TRAINING DAILY ATTENDANCE REPORT',
          familyName: 'Geronimo',
          givenName: 'Sarah',
          metadataFields: <ExportMetadataField>[
            ExportMetadataField(
              id: 'f1',
              label: 'Training Partner:',
              value: 'IBM',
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
          ],
          signatories: <ExportSignatory>[
            ExportSignatory(
              id: 'sig1',
              heading: 'Signed by:',
              name: 'Juan Dela Cruz',
              roleLabel: 'Supervisor In-Charge',
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ExportEditorScreen(
          initialDocument: initialDoc,
          buildAutoDocument: () => initialDoc,
          buildBlankSheet: (label) => ExportSheet(
            id: 'blank_${DateTime.now().microsecondsSinceEpoch}',
            sheetTabLabel: label,
            documentTitle: 'BLANK SHEET',
            tableHeaders: const <String>['Date', 'Time-In', 'Time-Out', 'No. of Hrs Work'],
          ),
          onPreviewPdf: (doc) async => previewedDoc = doc,
          onSharePdf: (doc) async => sharedPdfDoc = doc,
          onShareDocx: (doc) async => sharedDocxDoc = doc,
          onSaveDraft: (doc) async => savedDraftDoc = doc,
          onSaveTemplate: (tpl) async => savedTemplate = tpl,
          allowMultiSheet: true,
        ),
      ),
    );

    expect(find.text('Customize Export'), findsOneWidget);
    expect(find.text('Header'), findsOneWidget);
    expect(find.text('Table'), findsOneWidget);
    expect(find.text('Signatures'), findsOneWidget);
    expect(find.text('Layout'), findsOneWidget);

    final verticalScrollable = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );

    // Add a custom metadata field on Header tab
    await tester.scrollUntilVisible(
      find.text('Add Field'),
      200,
      scrollable: verticalScrollable.first,
    );
    await tester.pump();
    await tester.tap(find.text('Add Field'));
    await tester.pumpAndSettle();

    // Add a second sheet via multi-sheet bar
    await tester.tap(find.text('+ Sheet'));
    await tester.pumpAndSettle();

    // Switch to Signatures tab and add a signatory
    await tester.tap(find.text('Signatures'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Add Signatory'),
      200,
      scrollable: verticalScrollable.first,
    );
    await tester.pump();
    await tester.tap(find.text('Add Signatory'));
    await tester.pumpAndSettle();

    // Switch to Layout tab and save template
    await tester.tap(find.text('Layout'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Save as Reusable Template'),
      200,
      scrollable: verticalScrollable.last,
    );
    await tester.pump();
    await tester.tap(find.text('Save as Reusable Template'));
    await tester.pumpAndSettle();
    expect(savedTemplate, isNotNull);

    // Save draft and trigger exports from bottom bar
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(savedDraftDoc, isNotNull);
    expect(savedDraftDoc!.sheets.length, 2);

    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    expect(previewedDoc, isNotNull);

    await tester.tap(find.text('PDF'));
    await tester.pumpAndSettle();
    expect(sharedPdfDoc, isNotNull);

    await tester.tap(find.text('Word'));
    await tester.pumpAndSettle();
    expect(sharedDocxDoc, isNotNull);
  });
}
