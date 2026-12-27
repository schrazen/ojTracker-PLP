import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ojt_tracker/domain/models/export_document.dart';
import 'package:ojt_tracker/ui/core/theme/app_theme.dart';
import 'package:ojt_tracker/ui/features/reports/export_style_section.dart';

void main() {
  testWidgets('ExportStyleSection updates ExportStyle and triggers template/reset callbacks',
      (WidgetTester tester) async {
    ExportStyle currentStyle = const ExportStyle();
    var savedTemplate = false;
    var resetStyle = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return ExportStyleSection(
                kind: ExportReportKind.dailyAttendance,
                style: currentStyle,
                hasCustomTemplate: false,
                onChanged: (next) => setState(() => currentStyle = next),
                onSaveAsTemplate: () => savedTemplate = true,
                onResetStyle: () => resetStyle = true,
              );
            },
          ),
        ),
      ),
    );

    expect(find.text('PAGE & HEADER'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Spacious'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.tap(find.text('Spacious'));
    await tester.pump();
    expect(currentStyle.rowDensity, ExportRowDensity.spacious);

    await tester.scrollUntilVisible(
      find.text('Save as Reusable Template'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.tap(find.text('Save as Reusable Template'));
    await tester.pump();
    expect(savedTemplate, isTrue);

    await tester.scrollUntilVisible(
      find.text('Reset Style to Default'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.tap(find.text('Reset Style to Default'));
    await tester.pump();
    expect(resetStyle, isTrue);
  });
}
