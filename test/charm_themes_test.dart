import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ojt_tracker/data/repositories/ojt_repository.dart';
import 'package:ojt_tracker/data/services/notification_service.dart';
import 'package:ojt_tracker/domain/models/attendance_entry.dart';
import 'package:ojt_tracker/domain/models/export_document.dart';
import 'package:ojt_tracker/domain/models/holiday_entry.dart';
import 'package:ojt_tracker/domain/models/ojt_settings.dart';
import 'package:ojt_tracker/domain/models/weekly_progress_entry.dart';
import 'package:ojt_tracker/main.dart';
import 'package:ojt_tracker/ui/core/theme/app_theme.dart';
import 'package:ojt_tracker/ui/core/theme/theme_charm.dart';
import 'package:ojt_tracker/ui/core/widgets/pixel_art_view.dart';
import 'package:ojt_tracker/ui/core/widgets/pixel_cat_loader.dart';
import 'package:ojt_tracker/ui/view_models/ojt_view_model.dart';

class _MemoryRepository extends OjtRepository {
  OjtSettings settings = const OjtSettings();

  @override
  Future<OjtSettings> loadSettings() async => settings;

  @override
  Future<void> saveSettings(OjtSettings value) async => settings = value;

  @override
  Future<Map<String, AttendanceEntry>> loadAllAttendance() async =>
      <String, AttendanceEntry>{};

  @override
  Future<Map<String, WeeklyProgressEntry>> loadAllProgress() async =>
      <String, WeeklyProgressEntry>{};

  @override
  Future<Map<String, HolidayEntry>> loadCustomHolidays() async =>
      <String, HolidayEntry>{};

  @override
  Future<Map<String, SavedExportDraft>> loadAllExportDrafts() async =>
      <String, SavedExportDraft>{};
}

final List<AppThemePreset> _charms =
    AppThemePreset.values.where((t) => t.isCharm).toList();

double _contrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

Future<OjtViewModel> _pumpApp(WidgetTester tester, {AppThemePreset? theme}) async {
  final vm = OjtViewModel(
    repository: _MemoryRepository(),
    notificationService: NotificationService.disabled(),
  );
  await vm.initialize();
  if (theme != null) {
    await vm.updateSettings(vm.settings.copyWith(themePreset: theme));
  }
  await tester.pumpWidget(OjtTrackerApp(viewModel: vm));
  await tester.pump(const Duration(milliseconds: 300));
  return vm;
}

void main() {
  test('there are six classic themes and eight charm themes', () {
    expect(_charms, hasLength(8));
    expect(AppThemePreset.values, hasLength(14));
    for (final theme in AppThemePreset.values) {
      final palette = AppPalette.forPreset(theme);
      expect(palette.charm != null, theme.isCharm, reason: theme.name);
      expect(palette.brightness == Brightness.dark, theme.isDark,
          reason: theme.name);
      expect(AppThemePreset.fromStorage(theme.name), theme);
    }
  });

  for (final theme in _charms) {
    test('${theme.label} text is readable', () {
      final p = AppPalette.forPreset(theme);
      final pairs = <String, (Color, Color, double)>{
        'text': (p.primaryText, p.background, 4.5),
        'button': (p.onAccent, p.accent, 4.5),
        'pill': (p.onPrimaryPill, p.primaryText, 4.5),
        'link on card': (p.accentDark, p.surfaceSecondary, 4.5),
        'link on highlight': (p.accentDark, p.lightAccent, 4.5),
        'secondary text': (p.textSecondary, p.lightAccent, 4.5),
        'tertiary text': (p.textTertiary, p.background, 4.5),
        'goal text': (p.goalCardText, p.goalCardBg, 4.5),
        'goal small text': (p.goalCardMuted, p.goalCardBg, 4.5),
        'goal bar': (p.goalCardAccent, p.goalCardBg, 3),
        'loading cat': (p.charm!.catColor, p.background, 3),
      };
      pairs.forEach((name, pair) {
        expect(_contrast(pair.$1, pair.$2), greaterThanOrEqualTo(pair.$3),
            reason: name);
      });
    });

    test('${theme.label} pixel art is well formed', () {
      final charm = AppPalette.forPreset(theme).charm!;
      for (final PixelArt art in <PixelArt>[charm.badge, charm.catHat]) {
        for (final row in art.rows) {
          expect(row.length, art.width);
          expect(
            row.split('').where((c) => c != '.' && !art.colors.containsKey(c)),
            isEmpty,
          );
        }
      }
      for (final frame in PixelCatLoader.frames) {
        final headTop = frame.indexWhere((row) => row.contains('E')) - 4;
        expect(headTop - charm.catHat.height, greaterThanOrEqualTo(0));
      }
    });
  }

  test('every charm theme has its own launcher icon, and only one icon is on',
      () {
    const main = 'android/app/src/main';
    final manifest = File('$main/AndroidManifest.xml').readAsStringSync();
    final activity = File(
      '$main/kotlin/com/personal/ojt/ojt_tracker/OjtActivity.kt',
    ).readAsStringSync();
    for (final theme in _charms) {
      final name = theme.name;
      final alias = 'Theme${name[0].toUpperCase()}${name.substring(1)}';
      final icon = 'ic_theme_${name.replaceAllMapped(
        RegExp('[A-Z]'),
        (m) => '_${m[0]!.toLowerCase()}',
      )}';
      expect(manifest, contains('android:name=".$alias"'));
      expect(manifest, contains('android:icon="@mipmap/$icon"'));
      expect(activity, contains('"$name" to "$alias"'));
      expect(File('$main/res/mipmap-anydpi-v26/$icon.xml').existsSync(), isTrue);
      expect(
        File('$main/res/drawable-v26/${icon}_foreground.xml').existsSync(),
        isTrue,
      );
    }
    final aliases = RegExp('<activity-alias[^>]*>').allMatches(manifest);
    expect(aliases, hasLength(9));
    final on = aliases
        .map((m) => m[0]!)
        .where((a) => a.contains('android:enabled="true"'));
    expect(on.single, contains('android:name=".MainActivity"'));
  });

  for (final width in <double>[320, 390]) {
    testWidgets('More themes is folded until tapped, at $width wide',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 1400);
      addTearDown(tester.view.reset);
      final vm = await _pumpApp(tester);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      expect(find.text('Sage & Cream'), findsOneWidget);
      expect(find.text('More themes'), findsOneWidget);
      expect(find.text('Plum Moon'), findsNothing);

      await tester.tap(find.text('More themes'));
      await tester.pumpAndSettle();
      for (final theme in _charms) {
        expect(find.text(theme.label), findsOneWidget);
      }

      for (final theme in _charms) {
        await tester.tap(find.text(theme.label));
        await tester.pumpAndSettle();
        expect(vm.settings.themePreset, theme);
        expect(find.text('Using ${theme.label}'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }

      await tester.tap(find.text('More themes'));
      await tester.pumpAndSettle();
      expect(find.text('Starlight'), findsNothing);
      expect(find.text('Using Starlight'), findsOneWidget);
    });
  }

  testWidgets('Home shows the badge only for charm themes', (tester) async {
    final vm = await _pumpApp(tester);
    expect(find.byType(PixelArtView), findsNothing);
    await vm.updateSettings(
      vm.settings.copyWith(themePreset: AppThemePreset.cherry),
    );
    await tester.pump(); // Starts the theme fade.
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(PixelArtView), findsOneWidget);
  });

  testWidgets('the app icon follows the theme, but never over open work',
      (tester) async {
    const channel = MethodChannel('com.personal.ojt.ojt_tracker/platform');
    final sent = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
        (call) async {
      if (call.method != 'applyAppIcon') return null;
      sent.add((call.arguments as Map)['theme'] as String);
      return true;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));

    void leaveAndReturn() {
      for (final state in <AppLifecycleState>[
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
    }

    final vm = await _pumpApp(tester, theme: AppThemePreset.plumMoon);
    expect(sent, isEmpty);
    leaveAndReturn();
    expect(sent, <String>['plumMoon']);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
    await tester.pumpAndSettle();
    leaveAndReturn();
    expect(sent, hasLength(1));
    navigator.pop();
    await tester.pumpAndSettle();

    await vm.updateSettings(
      vm.settings.copyWith(themePreset: AppThemePreset.warmStone),
    );
    await tester.pump();
    leaveAndReturn();
    expect(sent, <String>['plumMoon', 'default']);
  });
}
