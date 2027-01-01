import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ojt_tracker/domain/services/export_list_text.dart';
import 'package:ojt_tracker/ui/features/reports/export_page_text_box.dart';

void main() {
  group('ExportListText', () {
    test('compose and parse round-trip bulleted and plain lists', () {
      const items = <String>['First', 'Second'];
      final bulleted = ExportListText.compose(items, bulleted: true);
      expect(bulleted, '\u2022 First\n\u2022 Second');
      expect(ExportListText.parse(bulleted).items, items);
      expect(ExportListText.parse(bulleted).bulleted, isTrue);

      final plain = ExportListText.compose(items, bulleted: false);
      expect(plain, 'First\nSecond');
      expect(ExportListText.parse(plain).items, items);
      expect(ExportListText.parse(plain).bulleted, isFalse);
    });

    test('mixed lines keep each line as typed', () {
      final parsed = ExportListText.parse('Morning:\n\u2022 Setup');
      expect(parsed.bulleted, isFalse);
      final lines = ExportListText.renderLines(
        parsed.items,
        bulleted: parsed.bulleted,
      );
      expect(lines.map((e) => e.text), <String>['Morning:', 'Setup']);
      expect(lines.map((e) => e.bulleted), <bool>[false, true]);
    });
  });

  group('BulletContinuationFormatter', () {
    const formatter = BulletContinuationFormatter();
    TextEditingValue at(String text, [int? caret]) => TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: caret ?? text.length),
        );

    test('Enter continues the list, and ends it on an empty bullet', () {
      final next = formatter.formatEditUpdate(
        at('\u2022 One'),
        at('\u2022 One\n'),
      );
      expect(next.text, '\u2022 One\n\u2022 ');
      expect(next.selection.baseOffset, next.text.length);

      final ended = formatter.formatEditUpdate(next, at('${next.text}\n'));
      expect(ended.text, '\u2022 One\n');
      expect(ended.selection.baseOffset, ended.text.length);
    });

    test('plain lines and ordinary typing are left alone', () {
      expect(formatter.formatEditUpdate(at('One'), at('One\n')).text, 'One\n');
      expect(
        formatter.formatEditUpdate(at('\u2022 On'), at('\u2022 One')).text,
        '\u2022 One',
      );
    });
  });
}
