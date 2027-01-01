import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/theme_charm.dart';
import 'pixel_art_view.dart';

/// 29x30 1-bit pixel-art walking cat loader matching ojTracker's pixel-cat icon.
class PixelCatLoader extends StatefulWidget {
  const PixelCatLoader({
    super.key,
    this.size = 76,
    this.fps = 4,
    this.blinkEnabled = true,
    this.bodyColor,
    this.eyeColor,
  });

  static const int gridWidth = 29;
  static const int gridHeight = 30;

  static const List<List<String>> frames = <List<String>>[
    _frame0,
    _frame1,
    _frame2,
    _frame3,
  ];

  // Frame 0: Reference Pose (Stride A)
  static const List<String> _frame0 = <String>[
    '.............................',
    '......###....................',
    '......###....................',
    '......####...................',
    '......####...###.............',
    '......####..#####.....###....',
    '......####..#####....####....',
    '......#####.##############...',
    '......#####.##############...',
    '......#####.##############...',
    '......####################...',
    '.....#############E####E###..',
    '....##############E####E###..',
    '...###############E####E###..',
    '...########################..',
    '..########################...',
    '..########################...',
    '.########################....',
    '.#######################.....',
    '.########################....',
    '.#########################...',
    '##########################...',
    '###########################..',
    '############################.',
    '#####....########.....######.',
    '#####....########......#####.',
    '.###......######........###..',
    '..........#####..............',
    '..........#####..............',
    '...........###...............',
  ];

  // Frame 1: Passing A (1px bob up, tail sways left)
  static const List<String> _frame1 = <String>[
    '.....###.....................',
    '.....###.....................',
    '.....####....................',
    '......####...###.............',
    '......####..#####.....###....',
    '......####..#####....####....',
    '......#####.##############...',
    '......#####.##############...',
    '......#####.##############...',
    '......####################...',
    '.....#############E####E###..',
    '....##############E####E###..',
    '...###############E####E###..',
    '...########################..',
    '..########################...',
    '..########################...',
    '.########################....',
    '.#######################.....',
    '.########################....',
    '..#######################....',
    '..########################...',
    '...#######################...',
    '...######################....',
    '....#####..######..#####.....',
    '....#####...#####..#####.....',
    '.....###....#####...###......',
    '.............###.............',
    '.............................',
    '.............................',
    '.............................',
  ];

  // Frame 2: Opposite Stride (Stride B)
  static const List<String> _frame2 = <String>[
    '.............................',
    '......###....................',
    '......###....................',
    '......####...................',
    '......####...###.............',
    '......####..#####.....###....',
    '......####..#####....####....',
    '......#####.##############...',
    '......#####.##############...',
    '......#####.##############...',
    '......####################...',
    '.....#############E####E###..',
    '....##############E####E###..',
    '...###############E####E###..',
    '...########################..',
    '..########################...',
    '..########################...',
    '.########################....',
    '.#######################.....',
    '.########################....',
    '.########################....',
    '.#########################...',
    '..########################...',
    '..########################...',
    '..#####...#####.....######...',
    '..#####...#####......#####...',
    '..#####....###.......#####...',
    '...###................###....',
    '...###.......................',
    '.............................',
  ];

  // Frame 3: Passing B (1px bob up, tail sways right)
  static const List<String> _frame3 = <String>[
    '.......###...................',
    '.......###...................',
    '......####...................',
    '......####...###.............',
    '......####..#####.....###....',
    '......####..#####....####....',
    '......#####.##############...',
    '......#####.##############...',
    '......#####.##############...',
    '......####################...',
    '.....#############E####E###..',
    '....##############E####E###..',
    '...###############E####E###..',
    '...########################..',
    '..########################...',
    '..########################...',
    '.########################....',
    '.#######################.....',
    '.########################....',
    '..########################...',
    '..########################...',
    '..########################...',
    '...######################....',
    '...#####...######...#####....',
    '...#####...######...#####....',
    '....###.....####.....###.....',
    '......................###....',
    '.............................',
    '.............................',
    '.............................',
  ];

  final double size;
  final int fps;
  final bool blinkEnabled;
  final Color? bodyColor;
  final Color? eyeColor;

  @override
  State<PixelCatLoader> createState() => _PixelCatLoaderState();
}

class _PixelCatLoaderState extends State<PixelCatLoader> {
  Timer? _timer;
  int _frameIdx = 0;
  int _cycleCount = 0;
  bool _isBlinking = false;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant PixelCatLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fps != widget.fps) {
      _timer?.cancel();
      _startTimer();
    }
  }

  void _startTimer() {
    final safeFps = widget.fps < 1 ? 4 : widget.fps;
    final periodMs = (1000 / safeFps).round();
    _timer = Timer.periodic(Duration(milliseconds: periodMs), (_) {
      if (!mounted) return;
      setState(() {
        _frameIdx = (_frameIdx + 1) % PixelCatLoader.frames.length;
        if (_frameIdx == 0) {
          _cycleCount++;
        }
        _isBlinking = widget.blinkEnabled &&
            _frameIdx == 0 &&
            _cycleCount > 0 &&
            (_cycleCount % 4 == 0);
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final body = widget.bodyColor ?? p.charm?.catColor ?? p.primaryText;
    final eye = widget.eyeColor ?? p.background;

    return Semantics(
      label: 'Loading ojTracker',
      child: SizedBox(
        width: widget.size,
        height: widget.size * PixelCatLoader.gridHeight / PixelCatLoader.gridWidth,
        child: CustomPaint(
          painter: _PixelCatPainter(
            frame: PixelCatLoader.frames[_frameIdx],
            bodyColor: body,
            eyeColor: eye,
            isBlinking: _isBlinking,
            hat: p.charm?.catHat,
          ),
        ),
      ),
    );
  }
}

class _PixelCatPainter extends CustomPainter {
  const _PixelCatPainter({
    required this.frame,
    required this.bodyColor,
    required this.eyeColor,
    required this.isBlinking,
    this.hat,
  });

  final List<String> frame;
  final Color bodyColor;
  final Color eyeColor;
  final bool isBlinking;
  final PixelArt? hat;

  /// Middle column between the cat's ears.
  static const int _hatCenterColumn = 19;

  /// The eyes start this many rows below the top of the head.
  static const int _eyeRowsBelowHeadTop = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final cellW = size.width / PixelCatLoader.gridWidth;
    final cellH = size.height / PixelCatLoader.gridHeight;

    final bodyPaint = Paint()
      ..color = bodyColor
      ..isAntiAlias = false;
    final eyePaint = Paint()
      ..color = eyeColor
      ..isAntiAlias = false;

    for (int y = 0; y < PixelCatLoader.gridHeight; y++) {
      final row = frame[y];
      final top = (y * cellH).floorToDouble();
      final bottom = ((y + 1) * cellH).ceilToDouble();

      int x = 0;
      while (x < PixelCatLoader.gridWidth) {
        final ch = row[x];
        if (ch == '.') {
          x++;
          continue;
        }
        final isEye = ch == 'E' && !isBlinking;
        int run = 1;
        while (x + run < PixelCatLoader.gridWidth) {
          final next = row[x + run];
          if (next == '.') break;
          final nextIsEye = next == 'E' && !isBlinking;
          if (nextIsEye != isEye) break;
          run++;
        }

        final left = (x * cellW).floorToDouble();
        final right = ((x + run) * cellW).ceilToDouble();
        canvas.drawRect(
          Rect.fromLTRB(left, top, right, bottom),
          isEye ? eyePaint : bodyPaint,
        );
        x += run;
      }
    }

    final hat = this.hat;
    if (hat == null) return;
    final headTop =
        frame.indexWhere((row) => row.contains('E')) - _eyeRowsBelowHeadTop;
    paintPixelArt(
      canvas,
      hat,
      cell: Size(cellW, cellH),
      column: _hatCenterColumn - hat.width ~/ 2,
      row: headTop - hat.height,
    );
  }

  @override
  bool shouldRepaint(covariant _PixelCatPainter oldDelegate) {
    return oldDelegate.frame != frame ||
        oldDelegate.bodyColor != bodyColor ||
        oldDelegate.eyeColor != eyeColor ||
        oldDelegate.isBlinking != isBlinking ||
        oldDelegate.hat != hat;
  }
}

/// Calm minimalist startup loading screen featuring the walking pixel cat
/// and "ojTracker" wordmark.
class AppStartupSplash extends StatefulWidget {
  const AppStartupSplash({super.key});

  @override
  State<AppStartupSplash> createState() => _AppStartupSplashState();
}

class _AppStartupSplashState extends State<AppStartupSplash> {
  Timer? _dotsTimer;
  int _dotCount = 1;

  @override
  void initState() {
    super.initState();
    _dotsTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      setState(() => _dotCount = (_dotCount + 1) % 4);
    });
  }

  @override
  void dispose() {
    _dotsTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dots = '.' * _dotCount;

    return Scaffold(
      backgroundColor: p.background,
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const PixelCatLoader(
                size: 84,
                fps: 4,
                blinkEnabled: true,
              ),
              const SizedBox(height: 18),
              Text(
                'ojTracker',
                style: TextStyle(
                  fontFamily: 'PlusJakartaSans',
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: p.primaryText,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    'Loading',
                    style: TextStyle(
                      fontFamily: 'PlusJakartaSans',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.4,
                      color: p.textSecondary,
                    ),
                  ),
                  SizedBox(
                    width: 18,
                    child: Text(
                      dots,
                      style: TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: p.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
