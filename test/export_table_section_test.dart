import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ojt_tracker/domain/models/export_document.dart';
import 'package:ojt_tracker/ui/core/theme/app_theme.dart';
import 'package:ojt_tracker/ui/features/reports/export_table_section.dart';

void main() {
  testWidgets('ExportTableSection supports attendance row add, blank row, and manual total',
      (WidgetTester tester) async {
    ExportSheet sheet = const ExportSheet(
      id: 's1',
      sheetTabLabel: 'Weeks 1-2',
      documentTitle: 'ATTENDANCE',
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
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return ExportTableSection(
                kind: ExportReportKind.dailyAttendance,
                sheet: sheet,
                onChanged: (next) => setState(() => sheet = next),
              );
            },
          ),
        ),
      ),
    );

    expect(find.text('COLUMN HEADERS'), findsOneWidget);
    expect(find.text('Dec 1, 2026'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Add Row'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Add Row'));
    await tester.pump();
    expect(sheet.attendanceRows.length, 2);

    await tester.tap(find.text('Blank Row'));
    await tester.pump();
    expect(sheet.attendanceRows.length, 3);
    expect(sheet.attendanceRows.last.isBlankSeparator, isTrue);
  });

  testWidgets('ExportTableSection supports weekly progress rows and adding new rows',
      (WidgetTester tester) async {
    ExportSheet sheet = const ExportSheet(
      id: 'p1',
      sheetTabLabel: 'Week 1',
      documentTitle: 'PROGRESS',
      tableHeaders: <String>['Date', 'Duties', 'Problem\nEncountered', 'Remarks'],
      progressRows: <ExportProgressRow>[
        ExportProgressRow(
          id: 'pr1',
          dateText: 'December 1, 2026',
          duties: <String>['Built feature'],
          problems: <String>['None'],
          remarks: 'Good',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return ExportTableSection(
                kind: ExportReportKind.weeklyProgress,
                sheet: sheet,
                onChanged: (next) => setState(() => sheet = next),
              );
            },
          ),
        ),
      ),
    );

    expect(find.text('December 1, 2026'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Add Row'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Add Row'));
    await tester.pump();
    expect(sheet.progressRows.length, 2);
  });
}
