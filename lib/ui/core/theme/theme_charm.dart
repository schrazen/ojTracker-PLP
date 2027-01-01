import 'package:flutter/material.dart';

/// A tiny drawing made of square pixels. Each character in [rows] is one pixel:
/// `.` is empty, any other character is looked up in [colors].
@immutable
class PixelArt {
  const PixelArt({required this.rows, required this.colors});

  final List<String> rows;
  final Map<String, Color> colors;

  int get width => rows.first.length;
  int get height => rows.length;
}

/// The small extras that come with a charm theme: a [badge] shown beside the
/// app name, and a [catHat] worn by the loading cat.
///
/// The matching launcher icons are drawn in
/// `android/app/src/main/res/drawable-v26/ic_theme_*_foreground.xml`.
@immutable
class ThemeCharm {
  const ThemeCharm({
    required this.catColor,
    required this.badge,
    required this.catHat,
  });

  final Color catColor;
  final PixelArt badge;
  final PixelArt catHat;

  static const ThemeCharm lilyPond = ThemeCharm(
    catColor: Color(0xFF2F6133),
    badge: PixelArt(
      rows: <String>[
        '...GGGG.PP...',
        '.GGGGG.PPPP..',
        'GGGGGG.PYYP..',
        'GGGGGGG.PP.GG',
        'GGGGGGGGGGGGG',
        'GGGGGGGGGGGGG',
        '.GGGGGGGGGGG.',
        '...GGGGGGG...',
      ],
      colors: <String, Color>{
        'G': Color(0xFF5E9E5A),
        'P': Color(0xFFF4A9AE),
        'Y': Color(0xFFF7D46B),
      },
    ),
    catHat: PixelArt(
      rows: <String>[
        '..PPP..',
        '.PPYPP.',
        '..PPP..',
        'GGGGGGG',
        '.GGGGG.',
      ],
      colors: <String, Color>{
        'P': Color(0xFFF08C9B),
        'Y': Color(0xFFF7D46B),
        'G': Color(0xFF6FAE68),
      },
    ),
  );

  static const ThemeCharm inkLemon = ThemeCharm(
    catColor: Color(0xFF1E1E20),
    badge: PixelArt(
      rows: <String>[
        '....YYYY.',
        '...YYYY..',
        '..YYYY...',
        '.YYYYYYY.',
        '....YYY..',
        '...YYY...',
        '..YYY....',
        '..YY.....',
        '.YY......',
        '.Y.......',
      ],
      colors: <String, Color>{
        'Y': Color(0xFFF2C32E),
      },
    ),
    catHat: PixelArt(
      rows: <String>[
        '...YY',
        '..YY.',
        '.YYYY',
        '..YY.',
        '.YY..',
        '.Y...',
      ],
      colors: <String, Color>{
        'Y': Color(0xFFF2C32E),
      },
    ),
  );

  static const ThemeCharm plumMoon = ThemeCharm(
    catColor: Color(0xFFB99CE0),
    badge: PixelArt(
      rows: <String>[
        '...MMMM...',
        '..MMMM....',
        '.MMMM.....',
        'MMMM....P.',
        'MMMM...PPP',
        'MMMM....P.',
        'MMMMM.....',
        '.MMMMMMMM.',
        '..MMMMMM..',
        '...MMMM...',
      ],
      colors: <String, Color>{
        'M': Color(0xFFB99CE0),
        'P': Color(0xFFF08DB5),
      },
    ),
    catHat: PixelArt(
      rows: <String>[
        '.MMM.',
        'MM...',
        'MM...',
        'MMM.M',
        '.MMM.',
      ],
      colors: <String, Color>{
        'M': Color(0xFFF08DB5),
      },
    ),
  );

  static const ThemeCharm sakura = ThemeCharm(
    catColor: Color(0xFF99395D),
    badge: PixelArt(
      rows: <String>[
        '....WWW....',
        '...WWWWW...',
        '.WWWWWWWWW.',
        'WWWWYYYWWWW',
        'WWWYYYYYWWW',
        'WWWYYYYYWWW',
        'WWWWYYYWWWW',
        '.WWWWWWWWW.',
        '...WWWWW...',
        '....WWW....',
      ],
      colors: <String, Color>{
        'W': Color(0xFFF29DB8),
        'Y': Color(0xFFF7D46B),
      },
    ),
    catHat: PixelArt(
      rows: <String>[
        '.PPP.',
        'PPPPP',
        'PPYPP',
        'PPPPP',
        '.PPP.',
      ],
      colors: <String, Color>{
        'P': Color(0xFFF29DB8),
        'Y': Color(0xFFF7D46B),
      },
    ),
  );

  static const ThemeCharm softCloud = ThemeCharm(
    catColor: Color(0xFF2A5C85),
    badge: PixelArt(
      rows: <String>[
        '.....BBBB.....',
        '...BBBBBBBB...',
        '..BBBBBBBBBBB.',
        '.BBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        'BBBBBBBBBBBBBB',
        '.BBBBBBBBBBBB.',
      ],
      colors: <String, Color>{
        'B': Color(0xFF8CC4EA),
      },
    ),
    catHat: PixelArt(
      rows: <String>[
        '..BBB..',
        '.BBBBB.',
        'BBBBBBB',
        'BBBBBBB',
      ],
      colors: <String, Color>{
        'B': Color(0xFF8CC4EA),
      },
    ),
  );

  static const ThemeCharm honey = ThemeCharm(
    catColor: Color(0xFF6B4425),
    badge: PixelArt(
      rows: <String>[
        '....Y....',
        '....Y....',
        '...YYY...',
        '..YYYYY..',
        '.YYYYYYY.',
        '.YWYYYYY.',
        '.YWYYYYY.',
        '.YYWYYYY.',
        '..YYYYY..',
      ],
      colors: <String, Color>{
        'Y': Color(0xFFE0A030),
        'W': Color(0xFFFBE6A8),
      },
    ),
    catHat: PixelArt(
      rows: <String>[
        '..Y..',
        '.YYY.',
        'YYYYY',
        'YWYYY',
        '.YYY.',
      ],
      colors: <String, Color>{
        'Y': Color(0xFFE0A030),
        'W': Color(0xFFFBE6A8),
      },
    ),
  );

  static const ThemeCharm cherry = ThemeCharm(
    catColor: Color(0xFF33282A),
    badge: PixelArt(
      rows: <String>[
        '......GGG..',
        '.....GGG...',
        '....G.G....',
        '...G...G...',
        '..G....G...',
        '.RRR..RRR..',
        'RRRRRRRRRR.',
        'RWRRRRWRRR.',
        'RRRRRRRRRR.',
        '.RRR..RRR..',
      ],
      colors: <String, Color>{
        'R': Color(0xFFC6343F),
        'G': Color(0xFF6E9A58),
        'W': Color(0xFFF3B4B8),
      },
    ),
    catHat: PixelArt(
      rows: <String>[
        '...GG.',
        '..G.G.',
        '.G..G.',
        'RR..RR',
        'RR..RR',
      ],
      colors: <String, Color>{
        'R': Color(0xFFD2414B),
        'G': Color(0xFF6E9A58),
      },
    ),
  );

  static const ThemeCharm starlight = ThemeCharm(
    catColor: Color(0xFF564A94),
    badge: PixelArt(
      rows: <String>[
        '.....Y.....',
        '....YYY....',
        '....YYY....',
        'YYYYYYYYYYY',
        '.YYYYYYYYY.',
        '..YYYYYYY..',
        '..YYYYYYY..',
        '.YYYYYYYYY.',
        '.YYYY.YYYY.',
        '.YY.....YY.',
      ],
      colors: <String, Color>{
        'Y': Color(0xFFF3C64F),
      },
    ),
    catHat: PixelArt(
      rows: <String>[
        '...Y...',
        '..YYY..',
        'YYYYYYY',
        '.YYYYY.',
        '.YY.YY.',
      ],
      colors: <String, Color>{
        'Y': Color(0xFFF3C64F),
      },
    ),
  );
}
