/// Converts list cells (duties, problems) between stored items and the plain
/// text shown in an editable box, where a bulleted line simply starts with "•".
class ExportListText {
  const ExportListText._();

  static const String bullet = '\u2022';

  /// Text shown for [items]. When [bulleted], every non-empty line gets a "•".
  static String compose(List<String> items, {required bool bulleted}) {
    return items
        .map(
          (item) => bulleted && item.trim().isNotEmpty && !hasBullet(item)
              ? '$bullet $item'
              : item,
        )
        .join('\n');
  }

  /// Reads edited [text] back into items.
  ///
  /// If every non-empty line is bulleted the markers are dropped and `bulleted`
  /// is true. A mix of bulleted and plain lines keeps its markers, so each line
  /// exports exactly the way it was typed.
  static ({List<String> items, bool bulleted}) parse(
    String text, {
    bool emptyDefault = true,
  }) {
    final lines = text.replaceAll('\r\n', '\n').split('\n');
    while (lines.isNotEmpty && stripBullet(lines.last).trim().isEmpty) {
      lines.removeLast();
    }
    final filled = lines.where((line) => line.trim().isNotEmpty);
    if (filled.isEmpty) {
      return (items: const <String>[], bulleted: emptyDefault);
    }
    final bulleted = filled.every(hasBullet);
    return (
      items: List<String>.unmodifiable(
        bulleted ? lines.map(stripBullet) : lines,
      ),
      bulleted: bulleted,
    );
  }

  static bool hasBullet(String line) => line.trimLeft().startsWith(bullet);

  static String stripBullet(String line) {
    final trimmed = line.trimLeft();
    if (!trimmed.startsWith(bullet)) return line;
    return trimmed.substring(bullet.length).trimLeft();
  }

  /// Non-empty lines ready to render, each with its own bullet flag.
  static List<({String text, bool bulleted})> renderLines(
    List<String> items, {
    required bool bulleted,
  }) {
    return <({String text, bool bulleted})>[
      for (final item in items)
        if (stripBullet(item).trim().isNotEmpty)
          (
            text: stripBullet(item).trim(),
            bulleted: bulleted || hasBullet(item),
          ),
    ];
  }
}
