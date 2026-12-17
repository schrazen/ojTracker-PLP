import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The kind of block produced by [parseReleaseNotes].
enum ReleaseNoteBlockType {
  /// Markdown heading (`#`, `##`, ...).
  heading,

  /// Regular paragraph text.
  paragraph,

  /// Unordered list item (`-`, `*`, or `+`).
  bullet,

  /// Ordered list item (`1.`, `2.`, ...).
  numbered,

  /// Horizontal divider (`---`, `***`, `___`).
  rule,

  /// Fenced code block (```` ``` ````).
  codeBlock,
}

/// A styled inline segment inside a [ReleaseNoteBlock].
@immutable
class ReleaseNoteInline {
  const ReleaseNoteInline(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.code = false,
    this.strikethrough = false,
    this.link = false,
  });

  /// Visible text of this segment (Markdown syntax already removed).
  final String text;

  final bool bold;
  final bool italic;
  final bool code;
  final bool strikethrough;
  final bool link;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ReleaseNoteInline &&
            other.text == text &&
            other.bold == bold &&
            other.italic == italic &&
            other.code == code &&
            other.strikethrough == strikethrough &&
            other.link == link;
  }

  @override
  int get hashCode =>
      Object.hash(text, bold, italic, code, strikethrough, link);

  @override
  String toString() => 'ReleaseNoteInline($text)';
}

/// A single rendered block of release notes parsed from Markdown.
@immutable
class ReleaseNoteBlock {
  const ReleaseNoteBlock({
    required this.type,
    required this.text,
    this.level = 0,
    this.indent = 0,
    this.number,
    this.inlines = const <ReleaseNoteInline>[],
  });

  /// Visual kind of this block.
  final ReleaseNoteBlockType type;

  /// Plain text content with Markdown/HTML markup removed.
  final String text;

  /// Heading level (1-6) for [ReleaseNoteBlockType.heading], otherwise `0`.
  final int level;

  /// Nesting depth for list items (`0` = top level).
  final int indent;

  /// 1-based order number for [ReleaseNoteBlockType.numbered] items.
  final int? number;

  /// Parsed inline formatting covering [text].
  final List<ReleaseNoteInline> inlines;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ReleaseNoteBlock &&
            other.type == type &&
            other.text == text &&
            other.level == level &&
            other.indent == indent &&
            other.number == number &&
            listEquals(other.inlines, inlines);
  }

  @override
  int get hashCode =>
      Object.hash(type, text, level, indent, number, Object.hashAll(inlines));

  @override
  String toString() => 'ReleaseNoteBlock(${type.name}, $text)';
}

final RegExp _headingPattern = RegExp(r'^(#{1,6})\s+(.*)$');
final RegExp _rulePattern =
    RegExp(r'^(?:-\s*){3,}$|^(?:\*\s*){3,}$|^(?:_\s*){3,}$');
final RegExp _bulletPattern = RegExp(r'^([ \t]*)[-*+]\s+(.*)$');
final RegExp _orderedPattern = RegExp(r'^([ \t]*)(\d+)[.)]\s+(.*)$');
final RegExp _linkPattern = RegExp(r'^!?\[([^\]]*)\]\(([^)]*)\)');
final RegExp _htmlCommentPattern = RegExp(r'<!--[\s\S]*?-->');
final RegExp _autolinkPattern =
    RegExp(r'<((?:https?://|mailto:)[^>\s]+)>', caseSensitive: false);
final RegExp _brPattern = RegExp(r'<br\s*/?>', caseSensitive: false);
final RegExp _blockTagPattern = RegExp(
  r'</?(?:p|div|li|ul|ol|h[1-6]|tr|table|blockquote)\b[^>]*>',
  caseSensitive: false,
);
final RegExp _anyTagPattern = RegExp(r'<[^>]+>');
final RegExp _wordCharPattern = RegExp(r'[A-Za-z0-9]');
const String _escapableChars = r'\`*_{}[]()#+-.!~|>';

/// Parses raw GitHub Release Notes Markdown into renderable [ReleaseNoteBlock]s.
///
/// Strips HTML comments and common HTML tags, converts headings, paragraphs,
/// bullet/ordered lists, horizontal rules, and fenced code blocks into blocks,
/// and parses inline bold, italic, code, links, and strikethrough spans.
List<ReleaseNoteBlock> parseReleaseNotes(String markdown) {
  final cleaned = _stripHtml(markdown);
  final normalized = cleaned.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final lines = normalized.split('\n');

  final blocks = <ReleaseNoteBlock>[];
  final paragraphLines = <String>[];
  final codeLines = <String>[];
  var inCodeFence = false;

  void flushParagraph() {
    if (paragraphLines.isEmpty) return;
    final raw = _joinParagraphLines(paragraphLines);
    paragraphLines.clear();
    if (raw.isEmpty) return;
    final inlines = _parseInlines(raw);
    final plain = _plainText(inlines).trim();
    if (plain.isEmpty && inlines.isEmpty) return;
    blocks.add(
      ReleaseNoteBlock(
        type: ReleaseNoteBlockType.paragraph,
        text: plain,
        inlines: inlines,
      ),
    );
  }

  void flushCodeBlock() {
    if (codeLines.isEmpty) return;
    final raw = codeLines.join('\n');
    codeLines.clear();
    blocks.add(
      ReleaseNoteBlock(
        type: ReleaseNoteBlockType.codeBlock,
        text: raw,
        inlines: <ReleaseNoteInline>[ReleaseNoteInline(raw, code: true)],
      ),
    );
  }

  for (final line in lines) {
    final trimmed = line.trim();

    if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
      flushParagraph();
      if (inCodeFence) {
        flushCodeBlock();
        inCodeFence = false;
      } else {
        inCodeFence = true;
        codeLines.clear();
      }
      continue;
    }

    if (inCodeFence) {
      codeLines.add(line);
      continue;
    }

    if (trimmed.isEmpty) {
      flushParagraph();
      continue;
    }

    final headingMatch = _headingPattern.firstMatch(trimmed);
    if (headingMatch != null) {
      flushParagraph();
      final level = headingMatch.group(1)!.length;
      final headingRaw = headingMatch
          .group(2)!
          .replaceFirst(RegExp(r'\s+#+\s*$'), '')
          .trim();
      final inlines = _parseInlines(headingRaw);
      blocks.add(
        ReleaseNoteBlock(
          type: ReleaseNoteBlockType.heading,
          text: _plainText(inlines).trim(),
          level: level,
          inlines: inlines,
        ),
      );
      continue;
    }

    if (_rulePattern.hasMatch(trimmed)) {
      flushParagraph();
      blocks.add(
        const ReleaseNoteBlock(
          type: ReleaseNoteBlockType.rule,
          text: '',
        ),
      );
      continue;
    }

    final bulletMatch = _bulletPattern.firstMatch(line);
    if (bulletMatch != null) {
      flushParagraph();
      final indent = _indentDepth(bulletMatch.group(1)!);
      final inlines = _parseInlines(bulletMatch.group(2)!.trim());
      blocks.add(
        ReleaseNoteBlock(
          type: ReleaseNoteBlockType.bullet,
          text: _plainText(inlines).trim(),
          indent: indent,
          inlines: inlines,
        ),
      );
      continue;
    }

    final orderedMatch = _orderedPattern.firstMatch(line);
    if (orderedMatch != null) {
      flushParagraph();
      final indent = _indentDepth(orderedMatch.group(1)!);
      final number = int.tryParse(orderedMatch.group(2)!) ?? 1;
      final inlines = _parseInlines(orderedMatch.group(3)!.trim());
      blocks.add(
        ReleaseNoteBlock(
          type: ReleaseNoteBlockType.numbered,
          text: _plainText(inlines).trim(),
          indent: indent,
          number: number,
          inlines: inlines,
        ),
      );
      continue;
    }

    paragraphLines.add(line);
  }

  if (inCodeFence) {
    flushCodeBlock();
  }
  flushParagraph();

  return blocks;
}

String _stripHtml(String input) {
  var s = input.replaceAll(_htmlCommentPattern, '');
  s = s.replaceAllMapped(_autolinkPattern, (m) => m.group(1)!);
  s = s.replaceAll(_brPattern, '\n');
  s = s.replaceAll(_blockTagPattern, '\n');
  s = s.replaceAll(_anyTagPattern, '');
  return s
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'");
}

String _joinParagraphLines(List<String> rawLines) {
  final parts = <String>[];
  for (var i = 0; i < rawLines.length; i++) {
    var line = rawLines[i];
    var hardBreak = false;
    if (line.endsWith('\\')) {
      hardBreak = true;
      line = line.substring(0, line.length - 1);
    } else if (line.endsWith('  ')) {
      hardBreak = true;
    }
    line = line.trim();
    if (i < rawLines.length - 1 && hardBreak) {
      parts.add('$line\n');
    } else {
      parts.add(line);
    }
  }
  final buffer = StringBuffer();
  for (var i = 0; i < parts.length; i++) {
    if (i == 0) {
      buffer.write(parts[i]);
    } else if (parts[i - 1].endsWith('\n')) {
      buffer.write(parts[i]);
    } else {
      buffer.write(' ');
      buffer.write(parts[i]);
    }
  }
  return buffer.toString().trim();
}

int _indentDepth(String prefix) {
  var spaces = 0;
  for (final unit in prefix.codeUnits) {
    spaces += unit == 0x09 ? 4 : 1;
  }
  final depth = spaces ~/ 2;
  return depth > 4 ? 4 : depth;
}

String _plainText(List<ReleaseNoteInline> inlines) =>
    inlines.map((s) => s.text).join();

bool _hasValidOpening(
  String input,
  int index,
  String delimiter, {
  required bool isUnderscore,
}) {
  final contentStart = index + delimiter.length;
  if (contentStart >= input.length) return false;
  if (input[contentStart].trim().isEmpty) return false;
  if (isUnderscore && index > 0 && _wordCharPattern.hasMatch(input[index - 1])) {
    return false;
  }
  final closingIndex = input.indexOf(delimiter, contentStart);
  if (closingIndex <= contentStart) return false;
  if (input[closingIndex - 1].trim().isEmpty) return false;
  if (isUnderscore && closingIndex + delimiter.length < input.length) {
    if (_wordCharPattern.hasMatch(input[closingIndex + delimiter.length])) {
      return false;
    }
  }
  return true;
}

List<ReleaseNoteInline> _parseInlines(String input) {
  final spans = <ReleaseNoteInline>[];
  final buffer = StringBuffer();
  var bold = false;
  var italic = false;
  var strikethrough = false;

  void flush() {
    if (buffer.isEmpty) return;
    spans.add(
      ReleaseNoteInline(
        buffer.toString(),
        bold: bold,
        italic: italic,
        strikethrough: strikethrough,
      ),
    );
    buffer.clear();
  }

  var i = 0;
  while (i < input.length) {
    final ch = input[i];

    // Backslash escapes.
    if (ch == '\\' && i + 1 < input.length) {
      final next = input[i + 1];
      if (_escapableChars.contains(next)) {
        buffer.write(next);
        i += 2;
        continue;
      }
    }

    // Inline code.
    if (ch == '`') {
      final end = input.indexOf('`', i + 1);
      if (end != -1) {
        final codeText = input.substring(i + 1, end);
        if (codeText.isNotEmpty) {
          flush();
          spans.add(
            ReleaseNoteInline(
              codeText,
              bold: bold,
              italic: italic,
              code: true,
              strikethrough: strikethrough,
            ),
          );
        }
        i = end + 1;
        continue;
      }
      buffer.write(ch);
      i += 1;
      continue;
    }

    // Links and images: `[label](url)` / `![alt](url)` -> `label` / `alt`.
    if (ch == '[' ||
        (ch == '!' && i + 1 < input.length && input[i + 1] == '[')) {
      final match = _linkPattern.firstMatch(input.substring(i));
      if (match != null) {
        final label = match.group(1)!.trim();
        final isImage = ch == '!';
        if (label.isNotEmpty) {
          flush();
          spans.add(
            ReleaseNoteInline(
              label,
              bold: bold,
              italic: italic,
              strikethrough: strikethrough,
              link: !isImage,
            ),
          );
        }
        i += match.end;
        continue;
      }
    }

    // Strikethrough: `~~text~~`.
    if (ch == '~' && i + 1 < input.length && input[i + 1] == '~') {
      if (strikethrough ||
          _hasValidOpening(input, i, '~~', isUnderscore: false)) {
        flush();
        strikethrough = !strikethrough;
        i += 2;
        continue;
      }
    }

    // Bold: `**text**` / `__text__`.
    if (ch == '*') {
      if (i + 1 < input.length && input[i + 1] == '*') {
        if (bold || _hasValidOpening(input, i, '**', isUnderscore: false)) {
          flush();
          bold = !bold;
          i += 2;
          continue;
        }
      } else if (italic ||
          _hasValidOpening(input, i, '*', isUnderscore: false)) {
        flush();
        italic = !italic;
        i += 1;
        continue;
      }
    }

    // Bold / italic with underscores (word-boundary aware).
    if (ch == '_') {
      if (i + 1 < input.length && input[i + 1] == '_') {
        if (bold || _hasValidOpening(input, i, '__', isUnderscore: true)) {
          flush();
          bold = !bold;
          i += 2;
          continue;
        }
      } else if (italic ||
          _hasValidOpening(input, i, '_', isUnderscore: true)) {
        flush();
        italic = !italic;
        i += 1;
        continue;
      }
    }

    buffer.write(ch);
    i += 1;
  }

  flush();
  return spans;
}

/// Zero-dependency widget that renders GitHub Release Notes Markdown using
/// native Flutter text spans in `PlusJakartaSans`.
class ReleaseNotesView extends StatelessWidget {
  const ReleaseNotesView({
    super.key,
    required this.markdown,
    this.baseStyle,
  });

  /// Raw Markdown body from a GitHub release.
  final String markdown;

  /// Optional base text style; defaults to the compact dialog note style.
  final TextStyle? baseStyle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final blocks = parseReleaseNotes(markdown);
    if (blocks.isEmpty) {
      return const SizedBox.shrink();
    }

    final base = baseStyle ??
        TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 12,
          height: 1.45,
          color: p.textSecondary,
        );

    final children = <Widget>[];
    for (var i = 0; i < blocks.length; i++) {
      children.add(
        _buildBlock(blocks[i], base: base, palette: p, isFirst: i == 0),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  Widget _buildBlock(
    ReleaseNoteBlock block, {
    required TextStyle base,
    required AppPalette palette,
    required bool isFirst,
  }) {
    switch (block.type) {
      case ReleaseNoteBlockType.rule:
        return Padding(
          padding: EdgeInsets.only(top: isFirst ? 0 : 8, bottom: 2),
          child: Container(
            height: 1,
            color: palette.border,
          ),
        );
      case ReleaseNoteBlockType.heading:
        final headingStyle = _headingStyle(block.level, palette);
        return Padding(
          padding: EdgeInsets.only(
            top: isFirst ? 0 : (block.level <= 2 ? 10 : 7),
            bottom: 1,
          ),
          child: Text.rich(
            TextSpan(
              style: headingStyle,
              children: _buildInlineSpans(
                block.inlines,
                headingStyle,
                palette,
                isHeading: true,
              ),
            ),
          ),
        );
      case ReleaseNoteBlockType.paragraph:
        return Padding(
          padding: EdgeInsets.only(top: isFirst ? 0 : 4),
          child: Text.rich(
            TextSpan(
              style: base,
              children: _buildInlineSpans(block.inlines, base, palette),
            ),
          ),
        );
      case ReleaseNoteBlockType.bullet:
      case ReleaseNoteBlockType.numbered:
        return _buildListBlock(
          block,
          base: base,
          palette: palette,
          isFirst: isFirst,
        );
      case ReleaseNoteBlockType.codeBlock:
        return Padding(
          padding: EdgeInsets.only(top: isFirst ? 0 : 6),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: palette.surfaceSecondary,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border),
            ),
            child: Text(
              block.text,
              style: base.copyWith(
                color: palette.primaryText,
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
          ),
        );
    }
  }

  TextStyle _headingStyle(int level, AppPalette palette) {
    final double fontSize;
    if (level <= 1) {
      fontSize = 16;
    } else if (level == 2) {
      fontSize = 14;
    } else if (level == 3) {
      fontSize = 13;
    } else {
      fontSize = 12.5;
    }
    return TextStyle(
      fontFamily: 'PlusJakartaSans',
      fontSize: fontSize,
      fontWeight: level <= 2 ? FontWeight.w800 : FontWeight.w700,
      height: 1.35,
      letterSpacing: level <= 2 ? -0.2 : 0,
      color: palette.primaryText,
    );
  }

  Widget _buildListBlock(
    ReleaseNoteBlock block, {
    required TextStyle base,
    required AppPalette palette,
    required bool isFirst,
  }) {
    final isOrdered = block.type == ReleaseNoteBlockType.numbered;
    final marker = isOrdered ? '${block.number ?? 1}.' : '•';
    final markerStyle = base.copyWith(
      color: palette.primaryText,
      fontWeight: FontWeight.w700,
    );
    return Padding(
      padding: EdgeInsets.only(
        top: isFirst ? 0 : 3,
        left: block.indent * 16.0,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: isOrdered ? 24 : 16,
            child: Text(marker, style: markerStyle),
          ),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: base,
                children: _buildInlineSpans(block.inlines, base, palette),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<InlineSpan> _buildInlineSpans(
    List<ReleaseNoteInline> inlines,
    TextStyle base,
    AppPalette palette, {
    bool isHeading = false,
  }) {
    final spans = <InlineSpan>[];
    for (final inline in inlines) {
      var style = base;
      if (inline.bold) {
        style = style.copyWith(
          fontWeight:
              isHeading ? (style.fontWeight ?? FontWeight.w800) : FontWeight.w700,
          color: palette.primaryText,
        );
      }
      if (inline.italic) {
        style = style.copyWith(fontStyle: FontStyle.italic);
      }
      if (inline.code) {
        style = style.copyWith(
          color: palette.accentDark,
          backgroundColor: palette.surfaceSecondary,
          fontWeight: FontWeight.w600,
        );
      }
      if (inline.link) {
        style = style.copyWith(
          color: palette.accentDark,
          decoration: TextDecoration.underline,
          decorationColor: palette.accentDark,
        );
      }
      if (inline.strikethrough) {
        style = style.copyWith(
          decoration: TextDecoration.lineThrough,
          decorationColor: style.color ?? palette.textSecondary,
        );
      }
      spans.add(TextSpan(text: inline.text, style: style));
    }
    return spans;
  }
}
