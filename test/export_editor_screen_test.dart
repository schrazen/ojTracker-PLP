import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ojt_tracker/domain/models/export_document.dart';
import 'package:ojt_tracker/ui/core/theme/app_theme.dart';
import 'package:ojt_tracker/ui/features/reports/export_editor_screen.dart';

const _attendance = ExportDocument(
  draftKey: 'compiled_attendance',
  kind: ExportReportKind.dailyAttendance,
  suggestedFileBaseName: 'OJT_Attendance',
  style: ExportStyle(),
  sheets: <ExportSheet>[
    ExportSheet(
      id: 's1',
      sheetTabLabel: 'Weeks 1-2',
      documentTitle: 'DAILY ATTENDANCE REPORT',
      familyName: 'Geronimo',
      givenName: 'Sarah',
      metadataFields: <ExportMetadataField>[
        ExportMetadataField(
          id: 'partner',
          label: 'Training Partner:',
          value: 'IBM',
        ),
        ExportMetadataField(
          id: 'department',
          label: 'Department Assigned:',
          value: 'MIS',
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
        ExportAttendanceRow(
          id: 'r2',
          dateText: 'Dec 2, 2026',
          timeInText: '8:00 AM',
          timeOutText: '12:00 PM',
          hoursText: '4.0',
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

const _progress = ExportDocument(
  draftKey: 'progress_week_1',
  kind: ExportReportKind.weeklyProgress,
  suggestedFileBaseName: 'OJT_Progress',
  style: ExportStyle(),
  sheets: <ExportSheet>[
    ExportSheet(
      id: 'w1',
      sheetTabLabel: 'Week 1',
      documentTitle: 'WEEKLY PROGRESS REPORT',
      tableHeaders: <String>['Date', 'Duties', 'Problems', 'Remarks'],
      progressRows: <ExportProgressRow>[
        ExportProgressRow(
          id: 'p1',
          dateText: 'December 1, 2026',
          duties: <String>['Setup workstation'],
          remarks: 'Finished',
        ),
      ],
    ),
  ],
);

class _Harness {
  ExportDocument? saved;
  ExportDocument? pdf;
  ExportDocument? word;
  ExportDocument? previewed;
  ExportTemplate? template;
  ExportTemplate? existingTemplate;

  ExportSheet get pdfSheet => pdf!.sheets.first;

  Future<void> open(
    WidgetTester tester,
    ExportDocument document, {
    bool allowMultiSheet = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ExportEditorScreen(
                  initialDocument: document,
                  buildAutoDocument: () => document,
                  buildBlankSheet: (label) => ExportSheet(
                    id: 'blank',
                    sheetTabLabel: label,
                    documentTitle: 'BLANK SHEET',
                  ),
                  onPreviewPdf: (doc) async => previewed = doc,
                  onSharePdf: (doc) async => pdf = doc,
                  onShareDocx: (doc) async => word = doc,
                  onSaveDraft: (doc) async => saved = doc,
                  onSaveTemplate: (value) async => template = value,
                  currentTemplate: () => existingTemplate,
                  allowMultiSheet: allowMultiSheet,
                ),
              ),
            ),
            child: const Text('open editor'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open editor'));
    await tester.pumpAndSettle();
  }
}

Finder _box(String id) => find.byKey(ValueKey<String>('box:$id'));

String _textIn(WidgetTester tester, String id) => tester
    .widget<EditableText>(
      find.descendant(of: _box(id), matching: find.byType(EditableText)),
    )
    .controller
    .text;

Future<void> _show(WidgetTester tester, Finder finder) async {
  final scrollable = find
      .descendant(
        of: find.byKey(const ValueKey<String>('export_page_scroll')),
        matching: find.byType(Scrollable),
      )
      .first;
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 200, scrollable: scrollable);
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

/// Taps a box and types in it, the way a user does on a phone.
Future<void> _type(WidgetTester tester, String id, String text) async {
  await _show(tester, _box(id));
  await tester.tap(_box(id));
  await tester.pumpAndSettle();
  expect(tester.testTextInput.isVisible, isTrue, reason: 'keyboard for $id');
  tester.testTextInput.enterText(text);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tapOnPage(WidgetTester tester, String label) async {
  await _show(tester, find.text(label));
  await _tap(tester, find.text(label));
}

Future<void> _exportPdf(WidgetTester tester) async {
  if (find.text('Done').evaluate().isNotEmpty) {
    await _tap(tester, find.text('Done'));
  }
  await _tap(tester, find.text('PDF'));
}

void main() {
  // The default test font is far wider than real text on a phone.
  setUpAll(() async {
    for (final family in <String>['PlusJakartaSans', 'sans-serif', 'serif']) {
      final loader = FontLoader(family);
      for (final weight in <String>['Regular', 'Bold']) {
        loader.addFont(
          File('assets/fonts/PlusJakartaSans-$weight.ttf')
              .readAsBytes()
              .then(ByteData.sublistView),
        );
      }
      await loader.load();
    }
  });

  testWidgets('every text is a box that is tapped and typed in directly',
      (tester) async {
    final h = _Harness();
    await h.open(tester, _attendance);

    expect(find.text('Customize Export'), findsOneWidget);
    expect(find.byType(TabBar), findsNothing);
    expect(
      find.byWidgetPredicate((w) => w is DropdownButtonFormField),
      findsNothing,
    );

    await _type(tester, 'title', 'MY OWN TITLE');
    await _type(tester, 'name:family', 'Santos');
    await _type(tester, 'field:partner:label', 'Company:');
    await _type(tester, 'field:partner:value', 'Acme Corp');
    await _type(tester, 'head:0', 'Day');
    await _type(tester, 'row:r1:in', '9:00 AM');
    await _type(tester, 'sign:sig1:name', 'Ana Reyes');
    await _type(tester, 'footer', 'Certified true and correct.');

    await _exportPdf(tester);
    final sheet = h.pdfSheet;
    expect(sheet.documentTitle, 'MY OWN TITLE');
    expect(sheet.familyName, 'Santos');
    expect(sheet.metadataFields.first.label, 'Company:');
    expect(sheet.metadataFields.first.value, 'Acme Corp');
    expect(sheet.tableHeaders.first, 'Day');
    expect(sheet.attendanceRows.first.timeInText, '9:00 AM');
    expect(sheet.signatories.first.name, 'Ana Reyes');
    expect(sheet.footerNote, 'Certified true and correct.');

    await _tap(tester, find.text('Word'));
    await _tap(tester, find.text('Preview'));
    expect(h.word, same(h.pdf));
    expect(h.previewed, same(h.pdf));
  });

  testWidgets('tapping the empty edge of a box still opens it for typing',
      (tester) async {
    final h = _Harness();
    await h.open(tester, _attendance);
    await _show(tester, _box('field:partner:value'));
    await tester.tapAt(
      tester.getTopLeft(_box('field:partner:value')) + const Offset(3, 3),
    );
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    expect(find.byTooltip('Delete line'), findsOneWidget);
  });

  testWidgets('a box stays open for typing while the keyboard slides in',
      (tester) async {
    final h = _Harness();
    await h.open(tester, _attendance);
    for (final id in <String>['name:family', 'row:r2:hours', 'sign:sig1:role']) {
      await _show(tester, _box(id));
      await _tap(tester, _box(id));
      for (final height in <double>[80, 200, 336]) {
        tester.view.viewInsets = FakeViewPadding(bottom: height);
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue, reason: id);
      // The box being typed in stays above the keyboard and the toolbar.
      expect(
        tester.getRect(_box(id)).bottom,
        lessThanOrEqualTo(tester.getRect(find.text('Done')).top),
        reason: id,
      );
      tester.testTextInput.enterText('typed $id');
      await tester.pumpAndSettle();
      expect(_textIn(tester, id), 'typed $id');
      await _tap(tester, find.text('Done'));
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
    }
    await _exportPdf(tester);
    expect(h.pdfSheet.familyName, 'typed name:family');
    expect(h.pdfSheet.attendanceRows.last.hoursText, 'typed row:r2:hours');
    expect(h.pdfSheet.signatories.single.roleLabel, 'typed sign:sig1:role');
  });

  testWidgets('the school header can be typed over', (tester) async {
    final h = _Harness();
    await h.open(tester, _attendance);
    await _tapOnPage(tester, 'Type my own header');
    await _type(tester, 'school:college', 'College of Engineering');
    await _exportPdf(tester);
    expect(h.pdf!.style.headerStyle, ExportHeaderStyle.customSchoolHeader);
    expect(h.pdfSheet.collegeName, 'College of Engineering');
  });

  testWidgets('lines, rows, and signatures can be added, moved, and deleted',
      (tester) async {
    final h = _Harness();
    await h.open(tester, _attendance);

    // A new line takes the cursor, so the user can type right away.
    await _tapOnPage(tester, 'Add line');
    expect(tester.testTextInput.isVisible, isTrue);
    tester.testTextInput.enterText('Shift:');
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('Move line up'));
    expect(find.byTooltip('Delete line'), findsOneWidget);

    await _show(tester, _box('row:r1:date'));
    await _tap(tester, _box('row:r1:date'));
    await _tap(tester, find.byTooltip('Add row below'));
    tester.testTextInput.enterText('Dec 1.5');
    await tester.pumpAndSettle();
    await _show(tester, _box('row:r2:date'));
    await _tap(tester, _box('row:r2:date'));
    await _tap(tester, find.byTooltip('Delete row'));
    expect(find.byTooltip('Delete row'), findsNothing);

    await _tapOnPage(tester, 'Add signature');
    tester.testTextInput.enterText('Noted by:');
    await tester.pumpAndSettle();

    await _exportPdf(tester);
    final sheet = h.pdfSheet;
    expect(
      sheet.metadataFields.map((e) => e.label),
      <String>['Training Partner:', 'Shift:', 'Department Assigned:'],
    );
    expect(
      sheet.attendanceRows.map((e) => e.dateText),
      <String>['Dec 1, 2026', 'Dec 1.5'],
    );
    expect(
      sheet.signatories.map((e) => e.heading),
      <String>['Signed by:', 'Noted by:'],
    );
  });

  testWidgets('moving a signature to another pair keeps it being edited',
      (tester) async {
    final h = _Harness();
    await h.open(
      tester,
      _attendance.copyWith(
        sheets: <ExportSheet>[
          _attendance.sheets.first.copyWith(
            signatories: const <ExportSignatory>[
              ExportSignatory(id: 'a', heading: 'A', roleLabel: 'First'),
              ExportSignatory(id: 'b', heading: 'B', roleLabel: 'Second'),
              ExportSignatory(id: 'c', heading: 'C', roleLabel: 'Third'),
            ],
          ),
        ],
      ),
    );
    await _show(tester, _box('sign:c:name'));
    await _tap(tester, _box('sign:c:name'));
    await _tap(tester, find.byTooltip('Move signature up'));
    tester.testTextInput.enterText('Carla');
    await tester.pumpAndSettle();
    await _exportPdf(tester);
    expect(h.pdfSheet.signatories.map((e) => e.id), <String>['a', 'c', 'b']);
    expect(h.pdfSheet.signatories[1].name, 'Carla');
  });

  testWidgets('total follows the rows until typed over, and can go back',
      (tester) async {
    final h = _Harness();
    await h.open(tester, _attendance);

    await _type(tester, 'row:r2:hours', '6.0');
    await _show(tester, _box('total:value'));
    expect(_textIn(tester, 'total:value'), '14.0');

    await _type(tester, 'total:value', '99');
    await _exportPdf(tester);
    expect(h.pdfSheet.effectiveTotalHoursText, '99');

    await _show(tester, _box('total:value'));
    await _tap(tester, _box('total:value'));
    await _tap(tester, find.text('Add up the hours for me'));
    expect(_textIn(tester, 'total:value'), '14.0');
  });

  testWidgets('duties are typed as a list, one per line', (tester) async {
    final h = _Harness();
    await h.open(tester, _progress);
    await _show(tester, _box('row:p1:duties'));
    expect(_textIn(tester, 'row:p1:duties'), '\u2022 Setup workstation');

    // Pressing Enter on a bulleted line starts the next bullet.
    await _type(
      tester,
      'row:p1:duties',
      '\u2022 Setup workstation\n',
    );
    expect(
      _textIn(tester, 'row:p1:duties'),
      '\u2022 Setup workstation\n\u2022 ',
    );
    tester.testTextInput.enterText(
      '\u2022 Setup workstation\n\u2022 Wrote tests',
    );
    await tester.pumpAndSettle();
    await _exportPdf(tester);
    final row = h.pdfSheet.progressRows.single;
    expect(row.duties, <String>['Setup workstation', 'Wrote tests']);
    expect(row.bulletDuties, isTrue);

    await _type(tester, 'row:p1:duties', 'No bullets here');
    await _exportPdf(tester);
    expect(h.pdfSheet.progressRows.single.duties, <String>['No bullets here']);
    expect(h.pdfSheet.progressRows.single.bulletDuties, isFalse);
  });

  testWidgets('undo takes back typing in one step, and a deleted row',
      (tester) async {
    final h = _Harness();
    await h.open(tester, _attendance);
    await _type(tester, 'title', 'A');
    tester.testTextInput.enterText('AB');
    await tester.pumpAndSettle();
    await _show(tester, _box('row:r1:date'));
    await _tap(tester, _box('row:r1:date'));
    await _tap(tester, find.byTooltip('Delete row'));
    expect(_box('row:r1:date'), findsNothing);

    await _tap(tester, find.byTooltip('Undo'));
    await _show(tester, _box('row:r1:date'));
    expect(_textIn(tester, 'row:r1:date'), 'Dec 1, 2026');
    await _tap(tester, find.byTooltip('Undo'));
    await _exportPdf(tester);
    expect(h.pdfSheet.documentTitle, 'DAILY ATTENDANCE REPORT');
    expect(h.pdfSheet.attendanceRows.length, 2);
  });

  testWidgets('sheets keep their own text when switching', (tester) async {
    final h = _Harness();
    await h.open(tester, _attendance, allowMultiSheet: true);
    await _tap(tester, find.byTooltip('Duplicate sheet'));
    expect(find.text('Weeks 1-2 (Copy)'), findsOneWidget);
    await _type(tester, 'title', 'SECOND SHEET');

    await _tap(tester, find.text('Done'));
    await _tap(tester, find.text('Weeks 1-2'));
    expect(_textIn(tester, 'title'), 'DAILY ATTENDANCE REPORT');
    await _tap(tester, find.text('Weeks 1-2 (Copy)'));
    expect(_textIn(tester, 'title'), 'SECOND SHEET');

    await tester.ensureVisible(find.text('+ Sheet'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('+ Sheet'));
    expect(_textIn(tester, 'title'), 'BLANK SHEET');
    await _tap(tester, find.byTooltip('Delete sheet'));
    await _exportPdf(tester);
    expect(
      h.pdf!.sheets.map((e) => e.documentTitle),
      <String>['DAILY ATTENDANCE REPORT', 'SECOND SHEET'],
    );
    expect(h.pdf!.sheets.map((e) => e.id).toSet().length, 2);
  });

  testWidgets('drafts with repeated ids are edited one box at a time',
      (tester) async {
    final h = _Harness();
    const row = ExportAttendanceRow(id: 'same', dateText: 'Dec 1');
    await h.open(
      tester,
      _attendance.copyWith(
        sheets: <ExportSheet>[
          _attendance.sheets.first
              .copyWith(attendanceRows: const <ExportAttendanceRow>[row, row]),
        ],
      ),
    );
    await _type(tester, 'row:same:date', 'Changed');
    await _exportPdf(tester);
    expect(
      h.pdfSheet.attendanceRows.map((e) => e.dateText),
      <String>['Changed', 'Dec 1'],
    );
  });

  testWidgets('leaving with unsaved changes asks first', (tester) async {
    final h = _Harness();
    await h.open(tester, _attendance);
    await _type(tester, 'title', 'KEEP ME');

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Save your changes?'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.byType(ExportEditorScreen), findsOneWidget);
    expect(_textIn(tester, 'title'), 'KEEP ME');

    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Save changes'));
    expect(h.saved!.sheets.first.documentTitle, 'KEEP ME');
    expect(find.byType(ExportEditorScreen), findsNothing);
  });

  testWidgets('discarding leaves without saving', (tester) async {
    final h = _Harness();
    await h.open(tester, _attendance);
    await _type(tester, 'title', 'THROW AWAY');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Discard'));
    expect(h.saved, isNull);
    expect(find.byType(ExportEditorScreen), findsNothing);
  });

  testWidgets('saved changes leave without a question', (tester) async {
    final h = _Harness();
    await h.open(tester, _attendance);
    await _type(tester, 'title', 'SAVED');
    await _tap(tester, find.text('Save'));
    expect(h.saved!.sheets.first.documentTitle, 'SAVED');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ExportEditorScreen), findsNothing);
  });

  testWidgets('page setup starts over and saves a template without losing the '
      'other report', (tester) async {
    final h = _Harness()
      ..existingTemplate =
          const ExportTemplate(customProgressTitle: 'MY PROGRESS TITLE');
    await h.open(tester, _attendance);
    await _type(tester, 'title', 'MY ATTENDANCE TITLE');
    await _tap(tester, find.byTooltip('Page setup'));
    final save = find.text('Save as Reusable Template');
    await tester.scrollUntilVisible(
      save,
      200,
      scrollable: find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await _tap(tester, save);
    expect(h.template!.customAttendanceTitle, 'MY ATTENDANCE TITLE');
    expect(h.template!.customProgressTitle, 'MY PROGRESS TITLE');

    await _tap(tester, find.byTooltip('Page setup'));
    await _tap(tester, find.text('Start over'));
    expect(_textIn(tester, 'title'), 'DAILY ATTENDANCE REPORT');
    await _tap(tester, find.byTooltip('Undo'));
    expect(_textIn(tester, 'title'), 'MY ATTENDANCE TITLE');
  });
}
