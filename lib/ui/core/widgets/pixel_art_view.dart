import 'package:flutter/material.dart';

import '../theme/theme_charm.dart';

/// Draws [art] with its top-left pixel at ([column], [row]) of a grid whose
/// squares are [cell] in size.
void paintPixelArt(
  Canvas canvas,
  PixelArt art, {
  required Size cell,
  int column = 0,
  int row = 0,
}) {
  final paint = Paint()..isAntiAlias = false;
  for (int y = 0; y < art.height; y++) {
    for (int x = 0; x < art.width; x++) {
      final color = art.colors[art.rows[y][x]];
      if (color == null) continue;
      canvas.drawRect(
        Rect.fromLTRB(
          ((column + x) * cell.width).floorToDouble(),
          ((row + y) * cell.height).floorToDouble(),
          ((column + x + 1) * cell.width).ceilToDouble(),
          ((row + y + 1) * cell.height).ceilToDouble(),
        ),
        paint..color = color,
      );
    }
  }
}

/// A decorative [PixelArt] drawing, [height] tall. Hidden from screen readers.
class PixelArtView extends StatelessWidget {
  const PixelArtView(this.art, {super.key, required this.height});

  final PixelArt art;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size(height * art.width / art.height, height),
        painter: _PixelArtPainter(art),
      ),
    );
  }
}

class _PixelArtPainter extends CustomPainter {
  const _PixelArtPainter(this.art);

  final PixelArt art;

  @override
  void paint(Canvas canvas, Size size) {
    // Scaling a whole-number grid keeps every pixel the same size.
    canvas.scale(size.width / art.width, size.height / art.height);
    paintPixelArt(canvas, art, cell: const Size(1, 1));
  }

  @override
  bool shouldRepaint(covariant _PixelArtPainter oldDelegate) =>
      oldDelegate.art != art;
}
