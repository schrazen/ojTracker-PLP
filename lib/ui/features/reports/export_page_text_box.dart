import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../domain/services/export_list_text.dart';
import '../../core/theme/app_theme.dart';

/// Ink colors for the on-screen page, which stays white in every app theme.
class ExportPaper {
  const ExportPaper._();

  static const Color sheet = Color(0xFFFFFFFF);
  static const Color ink = Color(0xFF111111);
  static const Color line = Color(0xFF222222);
  static const Color faint = Color(0xFF8A94A0);
  static const Color outline = Color(0xFFC3CBD4);
}

/// A piece of text on the page that the user taps and types into directly.
class ExportPageTextBox extends StatefulWidget {
  const ExportPageTextBox({
    super.key,
    required this.value,
    required this.label,
    required this.onChanged,
    required this.onFocusChanged,
    required this.style,
    this.revision = 0,
    this.textAlign = TextAlign.left,
    this.hint,
    this.multiline = false,
    this.bulletedList = false,
    this.outlined = true,
    this.underlined = false,
    this.alignTop = false,
    this.minHeight = 32,
    this.requestFocus = false,
  });

  final String value;

  /// Spoken by screen readers, since the page shows no field labels.
  final String label;
  final ValueChanged<String> onChanged;
  final ValueChanged<bool> onFocusChanged;
  final TextStyle style;

  /// Bumped when text changes from outside (undo, reset) so a box that is
  /// being edited also picks up the new text.
  final int revision;
  final TextAlign textAlign;
  final String? hint;

  /// Whether Enter adds a line. Otherwise Enter jumps to the next box.
  final bool multiline;

  /// Whether Enter continues a "•" list.
  final bool bulletedList;

  /// Dashed outline marking editable text; table cells use grid lines instead.
  final bool outlined;

  /// Solid rule under the text, as printed on the form.
  final bool underlined;

  /// Keeps text at the top of a tall box instead of centering it.
  final bool alignTop;
  final double minHeight;
  final bool requestFocus;

  @override
  State<ExportPageTextBox> createState() => _ExportPageTextBoxState();
}

class _ExportPageTextBoxState extends State<ExportPageTextBox> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.value);
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocus);
    if (widget.requestFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  @override
  void didUpdateWidget(covariant ExportPageTextBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    final replaced = widget.revision != oldWidget.revision;
    if ((replaced || !_focusNode.hasFocus) &&
        widget.value != _controller.text) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_handleFocus)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocus() {
    setState(() {});
    widget.onFocusChanged(_focusNode.hasFocus);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final focused = _focusNode.hasFocus;
    return GestureDetector(
      // The whole box is the tap target, not just the line of text in it.
      behavior: HitTestBehavior.opaque,
      onTap: _focusNode.requestFocus,
      child: CustomPaint(
        foregroundPainter: _BoxPainter(
          dashed: widget.outlined && !focused,
          underlined: widget.underlined,
          focusColor: focused ? p.accentDark : null,
        ),
        child: Container(
          constraints: BoxConstraints(minHeight: widget.minHeight),
          alignment: Alignment(
            switch (widget.textAlign) {
              TextAlign.center => 0,
              TextAlign.right => 1,
              _ => -1,
            },
            widget.alignTop ? -1 : 0,
          ),
          // Never null: adding or removing the color layer would rebuild the
          // text field and close the keyboard that the tap just opened.
          color: p.accent.withValues(alpha: focused ? 0.10 : 0),
          padding: EdgeInsets.symmetric(
            horizontal: widget.outlined ? 4 : 2.5,
            vertical: 4,
          ),
          child: Semantics(
            label: widget.label,
            child: TextField(
              controller: _controller,
              focusNode: _focusNode,
              onChanged: widget.onChanged,
              style: widget.style,
              textAlign: widget.textAlign,
              minLines: 1,
              maxLines: null,
              keyboardType: widget.multiline
                  ? TextInputType.multiline
                  : TextInputType.text,
              textInputAction: widget.multiline
                  ? TextInputAction.newline
                  : TextInputAction.next,
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: widget.bulletedList
                  ? const <TextInputFormatter>[BulletContinuationFormatter()]
                  : null,
              cursorColor: p.accentDark,
              scrollPadding: const EdgeInsets.fromLTRB(20, 60, 20, 90),
              decoration: InputDecoration(
                isCollapsed: true,
                // The app theme pads its form fields; text here sits on the page.
                contentPadding: EdgeInsets.zero,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: widget.hint,
                hintMaxLines: 1,
                hintStyle: widget.style.copyWith(
                  color: ExportPaper.faint,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Starts the next line with "•" when Enter is pressed on a bulleted line, and
/// ends the list when Enter is pressed on an empty bullet.
class BulletContinuationFormatter extends TextInputFormatter {
  const BulletContinuationFormatter();

  static const String _marker = '${ExportListText.bullet} ';

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final caret = newValue.selection.baseOffset;
    final insertedNewline = newValue.selection.isCollapsed &&
        caret > 0 &&
        newValue.text.length == oldValue.text.length + 1 &&
        newValue.text[caret - 1] == '\n';
    if (!insertedNewline) return newValue;

    final text = newValue.text;
    final lineStart = caret < 2 ? 0 : text.lastIndexOf('\n', caret - 2) + 1;
    final line = text.substring(lineStart, caret - 1);
    if (!ExportListText.hasBullet(line)) return newValue;

    if (ExportListText.stripBullet(line).trim().isEmpty) {
      return TextEditingValue(
        text: text.replaceRange(lineStart, caret, ''),
        selection: TextSelection.collapsed(offset: lineStart),
      );
    }
    return TextEditingValue(
      text: text.replaceRange(caret, caret, _marker),
      selection: TextSelection.collapsed(offset: caret + _marker.length),
    );
  }
}

class _BoxPainter extends CustomPainter {
  const _BoxPainter({
    required this.dashed,
    required this.underlined,
    required this.focusColor,
  });

  final bool dashed;
  final bool underlined;
  final Color? focusColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    if (dashed) {
      final paint = Paint()
        ..color = ExportPaper.outline
        ..strokeWidth = 1;
      const dash = 4.0;
      const gap = 3.0;
      for (var x = 0.0; x < size.width; x += dash + gap) {
        final end = (x + dash).clamp(0.0, size.width);
        canvas.drawLine(Offset(x, 0.5), Offset(end, 0.5), paint);
        canvas.drawLine(
          Offset(x, size.height - 0.5),
          Offset(end, size.height - 0.5),
          paint,
        );
      }
      for (var y = 0.0; y < size.height; y += dash + gap) {
        final end = (y + dash).clamp(0.0, size.height);
        canvas.drawLine(Offset(0.5, y), Offset(0.5, end), paint);
        canvas.drawLine(
          Offset(size.width - 0.5, y),
          Offset(size.width - 0.5, end),
          paint,
        );
      }
    }
    if (underlined) {
      canvas.drawLine(
        Offset(0, size.height - 0.5),
        Offset(size.width, size.height - 0.5),
        Paint()
          ..color = ExportPaper.line
          ..strokeWidth = 1,
      );
    }
    final focus = focusColor;
    if (focus != null) {
      canvas.drawRect(
        rect.deflate(0.75),
        Paint()
          ..color = focus
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BoxPainter oldDelegate) =>
      oldDelegate.dashed != dashed ||
      oldDelegate.underlined != underlined ||
      oldDelegate.focusColor != focusColor;
}
