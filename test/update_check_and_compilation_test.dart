import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ojt_tracker/data/services/pdf_export_service.dart';
import 'package:ojt_tracker/data/services/update_check_service.dart';
import 'package:ojt_tracker/domain/models/attendance_entry.dart';
import 'package:ojt_tracker/domain/models/ojt_settings.dart';
import 'package:ojt_tracker/domain/models/weekly_progress_entry.dart';
import 'package:ojt_tracker/domain/services/week_organizer.dart';
import 'package:ojt_tracker/ui/core/widgets/release_notes_view.dart';

void main() {
  group('UpdateCheckService', () {
    test('normalizes and compares semantic versions accurately', () {
      expect(UpdateCheckService.normalizeVersion('v1.2.0+4'), '1.2.0');
      expect(UpdateCheckService.compareVersions('1.2.0', '1.1.0'), 1);
      expect(UpdateCheckService.compareVersions('1.10.0', '1.2.0'), 1);
      expect(UpdateCheckService.compareVersions('v1.2.0+4', '1.2.0'), 0);
      expect(UpdateCheckService.compareVersions('1.2.0', '2.0.0'), -1);
      expect(UpdateCheckService.formatFileSize(26829271), '25.6 MB');
    });

    test('parses GitHub Releases JSON with APK asset and without APK asset', () {
      expect(
        UpdateCheckService.latestReleaseApiUrl,
        'https://api.github.com/repos/schrazen/ojTracker-PLP/releases/latest',
      );
      final withApk = UpdateCheckService.parseGithubReleaseJson(
        jsonEncode(<String, Object?>{
          'tag_name': 'v1.3.0',
          'name': 'ojTracker v1.3.0',
          'body': '- Added Check for Updates',
          'html_url':
              'https://github.com/schrazen/ojTracker-PLP/releases/tag/v1.3.0',
          'published_at': '2026-12-12T04:00:00Z',
          'assets': <Map<String, Object?>>[
            <String, Object?>{
              'name': 'checksums.txt',
              'browser_download_url':
                  'https://github.com/schrazen/ojTracker-PLP/releases/download/v1.3.0/checksums.txt',
              'size': 128,
            },
            <String, Object?>{
              'name': 'ojTracker-v1.3.0.apk',
              'browser_download_url':
                  'https://github.com/schrazen/ojTracker-PLP/releases/download/v1.3.0/ojTracker-v1.3.0.apk',
              'size': 26900000,
            },
          ],
        }),
      );
      expect(withApk.tagName, 'v1.3.0');
      expect(withApk.version, '1.3.0');
      expect(
        withApk.apkDownloadUrl,
        'https://github.com/schrazen/ojTracker-PLP/releases/download/v1.3.0/ojTracker-v1.3.0.apk',
      );
      expect(withApk.apkSizeBytes, 26900000);

      final withoutApk = UpdateCheckService.parseGithubReleaseJson(
        jsonEncode(<String, Object?>{
          'tag_name': 'v1.2.1',
          'html_url':
              'https://github.com/schrazen/ojTracker-PLP/releases/tag/v1.2.1',
          'assets': <Object?>[],
        }),
      );
      expect(withoutApk.apkDownloadUrl, isNull);
      expect(withoutApk.releaseName, 'v1.2.1');
    });

    test('throws UpdateCheckException on malformed or incomplete release JSON',
        () {
      expect(
        () => UpdateCheckService.parseGithubReleaseJson('invalid json'),
        throwsA(isA<UpdateCheckException>()),
      );
      expect(
        () => UpdateCheckService.parseGithubReleaseJson('{"name": "empty"}'),
        throwsA(isA<UpdateCheckException>()),
      );
    });

    test('fallbackAppVersion stays synced with pubspec version', () {
      expect(UpdateCheckService.fallbackAppVersion, '1.3.0');
    });

    test('parseReleaseNotes strips raw GitHub Markdown and HTML comments', () {
      const markdown = '''
<!-- hidden release metadata -->
## What's New

**Bold note** with *italic* and `code` and [docs](https://example.com/docs).

- Fixed **hours** in `calculator`
- Added Windows support
1. First step
2. Second step

---
''';
      final blocks = parseReleaseNotes(markdown);

      expect(blocks, isNotEmpty);
      expect(blocks.first.type, ReleaseNoteBlockType.heading);
      expect(blocks.first.level, 2);
      expect(blocks.first.text, "What's New");
      expect(
        blocks.any((b) => b.text.contains('hidden release metadata')),
        isFalse,
      );

      final paragraph = blocks[1];
      expect(paragraph.type, ReleaseNoteBlockType.paragraph);
      expect(
        paragraph.text,
        'Bold note with italic and code and docs.',
      );
      expect(
        paragraph.inlines.any((i) => i.text == 'Bold note' && i.bold),
        isTrue,
      );
      expect(
        paragraph.inlines.any((i) => i.text == 'italic' && i.italic),
        isTrue,
      );
      expect(
        paragraph.inlines.any((i) => i.text == 'code' && i.code),
        isTrue,
      );
      expect(
        paragraph.inlines.any((i) => i.text == 'docs' && i.link),
        isTrue,
      );
      // Raw markdown syntax must not leak into rendered text.
      expect(paragraph.text, isNot(contains('**')));
      expect(paragraph.text, isNot(contains('`')));
      expect(paragraph.text, isNot(contains('](')));

      final bullets = blocks
          .where((b) => b.type == ReleaseNoteBlockType.bullet)
          .toList();
      expect(bullets, hasLength(2));
      expect(bullets.first.text, 'Fixed hours in calculator');
      expect(
        bullets.first.inlines.any((i) => i.text == 'hours' && i.bold),
        isTrue,
      );
      expect(
        bullets.first.inlines.any((i) => i.text == 'calculator' && i.code),
        isTrue,
      );
      expect(bullets.last.text, 'Added Windows support');

      final numbered = blocks
          .where((b) => b.type == ReleaseNoteBlockType.numbered)
          .toList();
      expect(numbered.map((b) => b.number).toList(), <int>[1, 2]);
      expect(
        numbered.map((b) => b.text).toList(),
        <String>['First step', 'Second step'],
      );
      expect(blocks.last.type, ReleaseNoteBlockType.rule);
    });
  });

  group('PdfExportService full OJT compilation', () {
    const settings = OjtSettings(
      givenName: 'Juan',
      familyName: 'Dela Cruz',
      ojtStartDate: '2026-12-07',
      workDays: <int>[1, 2, 3, 4, 5],
      useOfficialHeaderBanner: false,
    );
    const service = PdfExportService();

    test('compiles multi-pair Daily Attendance PDF cleanly including empty fallback',
        () async {
      final pairs = <OjtTwoWeekPair>[
        WeekOrganizer.buildTwoWeekPair(1, settings),
        WeekOrganizer.buildTwoWeekPair(2, settings),
        WeekOrganizer.buildTwoWeekPair(3, settings),
      ];
      final attendanceMap = <String, AttendanceEntry>{
        '2026-12-07': const AttendanceEntry(
          dateKey: '2026-12-07',
          status: AttendanceStatus.present,
          timeInMinutes: 480,
          timeOutMinutes: 1020,
        ),
        '2026-12-21': const AttendanceEntry(
          dateKey: '2026-12-21',
          status: AttendanceStatus.present,
          manualHoursOverride: 8.0,
        ),
        '2027-01-04': const AttendanceEntry(
          dateKey: '2027-01-04',
          status: AttendanceStatus.present,
          manualHoursOverride: 8.0,
        ),
      };

      final Uint8List compiledBytes =
          await service.buildCompiledDailyAttendancePdf(
        settings: settings,
        pairs: pairs,
        attendanceMap: attendanceMap,
        loadAssetLogos: false,
      );
      expect(ascii.decode(compiledBytes.take(5).toList()), '%PDF-');
      expect(compiledBytes.length, greaterThan(2000));

      final emptyFallback = await service.buildCompiledDailyAttendancePdf(
        settings: settings,
        pairs: const <OjtTwoWeekPair>[],
        attendanceMap: const <String, AttendanceEntry>{},
        loadAssetLogos: false,
      );
      expect(ascii.decode(emptyFallback.take(5).toList()), '%PDF-');
    });

    test('compiles multi-week Weekly Progress PDF cleanly including empty fallback',
        () async {
      final weeks = <OjtWeekRange>[
        WeekOrganizer.buildWeek(1, settings),
        WeekOrganizer.buildWeek(2, settings),
        WeekOrganizer.buildWeek(3, settings),
      ];
      final progressMap = <String, WeeklyProgressEntry>{
        '2026-12-07': const WeeklyProgressEntry(
          dateKey: '2026-12-07',
          duties: <String>['Installed dev tools'],
        ),
        '2026-12-14': const WeeklyProgressEntry(
          dateKey: '2026-12-14',
          duties: <String>['Built REST endpoint'],
        ),
        '2026-12-21': const WeeklyProgressEntry(
          dateKey: '2026-12-21',
          duties: <String>['Wrote unit tests'],
        ),
      };

      final Uint8List compiledBytes =
          await service.buildCompiledWeeklyProgressPdf(
        settings: settings,
        weeks: weeks,
        progressMap: progressMap,
        loadAssetLogos: false,
      );
      expect(ascii.decode(compiledBytes.take(5).toList()), '%PDF-');
      expect(compiledBytes.length, greaterThan(2000));

      final emptyFallback = await service.buildCompiledWeeklyProgressPdf(
        settings: settings,
        weeks: const <OjtWeekRange>[],
        progressMap: const <String, WeeklyProgressEntry>{},
        loadAssetLogos: false,
      );
      expect(ascii.decode(emptyFallback.take(5).toList()), '%PDF-');
    });
  });
}
