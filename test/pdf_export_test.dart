import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ojt_tracker/data/services/pdf_export_service.dart';
import 'package:ojt_tracker/domain/models/attendance_entry.dart';
import 'package:ojt_tracker/domain/models/ojt_settings.dart';
import 'package:ojt_tracker/domain/models/weekly_progress_entry.dart';
import 'package:ojt_tracker/domain/services/week_organizer.dart';

/// Extracts visible PDF text strings by inflating FlateDecode content streams.
String _extractPdfText(List<int> bytes) {
  final raw = latin1.decode(bytes);
  final chunks = <String>[];
  var decodedAny = false;
  final streamPattern = RegExp(r'stream\r?\n');
  for (final match in streamPattern.allMatches(raw)) {
    final end = raw.indexOf('endstream', match.end);
    if (end < 0) continue;
    final compressed = latin1.encode(raw.substring(match.end, end));
    try {
      final decompressed = ZLibDecoder().convert(compressed);
      final text = latin1.decode(decompressed, allowInvalid: true);
      if (text.contains('Tj') || text.contains('TJ')) {
        chunks.add(text);
        decodedAny = true;
      }
    } catch (_) {
      // Ignore non-Flate or binary substreams.
    }
  }
  if (!decodedAny) {
    chunks.add(raw);
  }
  final out = StringBuffer();
  final literalPattern = RegExp(r'\(((?:\\.|[^\\()])*)\)');
  for (final chunk in chunks) {
    for (final literal in literalPattern.allMatches(chunk)) {
      out.writeln(literal.group(1));
    }
  }
  return out.toString();
}

void main() {
  const service = PdfExportService();
  const settings = OjtSettings(
    familyName: 'Geronimo',
    givenName: 'Sarah',
    middleName: '',
    trainingPartner: 'IBM Philippines',
    departmentAssigned: 'MIS Dept',
    supervisorName: 'Juan Dela Cruz',
    coordinatorName: 'Maria Santos',
    ojtStartDate: '2026-12-01',
    workDays: <int>[1, 2, 3, 4, 5, 6],
  );

  test('Folio page format is 612 x 936 pt (8.5 x 13 inches) with 1 in margins',
      () {
    final fmt = PdfExportService.resolvePageFormat(PdfPagePreset.folio);
    expect(fmt.width, 612.0);
    expect(fmt.height, 936.0);
    expect(fmt.marginLeft, 72.0);
    expect(fmt.marginRight, 72.0);
  });

  test('Daily Attendance PDF generates valid Folio PDF bytes', () async {
    final attendance = <String, AttendanceEntry>{
      '2026-12-01': const AttendanceEntry(
        dateKey: '2026-12-01',
        timeInMinutes: 480,
        timeOutMinutes: 1035,
      ),
      '2026-12-08': const AttendanceEntry(
        dateKey: '2026-12-08',
        status: AttendanceStatus.holiday,
      ),
    };
    final pair = WeekOrganizer.buildTwoWeekPair(
      1,
      settings,
      attendanceMap: attendance,
    );

    final bytes = await service.buildDailyAttendancePdf(
      settings: settings,
      pair: pair,
      attendanceMap: attendance,
      loadAssetLogos: false,
    );

    expect(bytes.length, greaterThan(1000));
    final header = ascii.decode(bytes.sublist(0, 5));
    expect(header, '%PDF-');
    final rawAscii = latin1.decode(bytes);
    expect(rawAscii, contains('/MediaBox[0 0 612 936]'));
  });

  test('Weekly Progress PDF generates valid Folio MultiPage PDF bytes', () async {
    final week = WeekOrganizer.buildWeek(1, settings);
    final progress = <String, WeeklyProgressEntry>{
      '2026-12-03': const WeeklyProgressEntry(
        dateKey: '2026-12-03',
        duties: <String>[
          'Retrieved host name and IP address of remote computers',
          'Monitored tickets',
        ],
        problemsEncountered: <String>[
          'Some campaigns block certain desktop applications',
        ],
        remarks: 'Done. Remember CMD network commands.',
      ),
    };

    final bytes = await service.buildWeeklyProgressPdf(
      settings: settings,
      week: week,
      progressMap: progress,
      loadAssetLogos: false,
    );

    expect(bytes.length, greaterThan(1000));
    final header = ascii.decode(bytes.sublist(0, 5));
    expect(header, '%PDF-');
    final rawAscii = latin1.decode(bytes);
    expect(rawAscii, contains('/MediaBox[0 0 612 936]'));
  });

  test('Folio PDFs embed real plplogo.png and plpandccsheader.png assets',
      () async {
    final logoBytes = await File('assets/logos/plplogo.png').readAsBytes();
    final headerBytes =
        await File('assets/logos/plpandccsheader.png').readAsBytes();

    final attendance = <String, AttendanceEntry>{
      '2026-12-01': const AttendanceEntry(
        dateKey: '2026-12-01',
        timeInMinutes: 480,
        timeOutMinutes: 1035,
      ),
    };
    final pair = WeekOrganizer.buildTwoWeekPair(
      1,
      settings,
      attendanceMap: attendance,
    );
    final dailyPdf = await service.buildDailyAttendancePdf(
      settings: settings,
      pair: pair,
      attendanceMap: attendance,
      leftLogoBytes: logoBytes,
      combinedHeaderBytes: headerBytes,
      loadAssetLogos: false,
    );

    expect(ascii.decode(dailyPdf.sublist(0, 5)), '%PDF-');
    expect(latin1.decode(dailyPdf), contains('/MediaBox[0 0 612 936]'));
    expect(dailyPdf.length, greaterThan(50000));

    final week = WeekOrganizer.buildWeek(1, settings);
    final progressPdf = await service.buildWeeklyProgressPdf(
      settings: settings,
      week: week,
      progressMap: const <String, WeeklyProgressEntry>{},
      leftLogoBytes: logoBytes,
      combinedHeaderBytes: headerBytes,
      loadAssetLogos: false,
    );

    expect(ascii.decode(progressPdf.sublist(0, 5)), '%PDF-');
    expect(latin1.decode(progressPdf), contains('/MediaBox[0 0 612 936]'));
    expect(progressPdf.length, greaterThan(50000));
  });

  test('Custom periodStartOverride and periodEndOverride generate valid PDFs',
      () async {
    final pair = WeekOrganizer.buildTwoWeekPair(1, settings);
    final customStart = DateTime(2026, 12, 2);
    final customEnd = DateTime(2026, 12, 10);

    final dailyBytes = await service.buildDailyAttendancePdf(
      settings: settings,
      pair: pair,
      attendanceMap: const <String, AttendanceEntry>{},
      periodStartOverride: customStart,
      periodEndOverride: customEnd,
      loadAssetLogos: false,
    );
    expect(ascii.decode(dailyBytes.sublist(0, 5)), '%PDF-');

    final week = WeekOrganizer.buildWeek(1, settings);
    final progressBytes = await service.buildWeeklyProgressPdf(
      settings: settings,
      week: week,
      progressMap: const <String, WeeklyProgressEntry>{},
      periodStartOverride: DateTime(2026, 12, 2),
      periodEndOverride: DateTime(2026, 12, 4),
      loadAssetLogos: false,
    );
    expect(ascii.decode(progressBytes.sublist(0, 5)), '%PDF-');
  });

  test('exportLoggedDaysOnly supports partial and empty weeks cleanly',
      () async {
    final partialAttendance = <String, AttendanceEntry>{
      '2026-12-09': const AttendanceEntry(
        dateKey: '2026-12-09',
        timeInMinutes: 480,
        timeOutMinutes: 1020,
      ),
    };
    final partialProgress = <String, WeeklyProgressEntry>{
      '2026-12-09': const WeeklyProgressEntry(
        dateKey: '2026-12-09',
        duties: <String>['Orientation and system setup'],
      ),
    };
    final pair = WeekOrganizer.buildTwoWeekPair(
      2,
      settings,
      attendanceMap: partialAttendance,
    );
    final week = WeekOrganizer.buildWeek(2, settings);

    for (final loggedOnly in <bool>[true, false]) {
      final exportSettings = settings.copyWith(exportLoggedDaysOnly: loggedOnly);
      final dailyPartial = await service.buildDailyAttendancePdf(
        settings: exportSettings,
        pair: pair,
        attendanceMap: partialAttendance,
        loadAssetLogos: false,
      );
      expect(ascii.decode(dailyPartial.sublist(0, 5)), '%PDF-');

      final dailyEmpty = await service.buildDailyAttendancePdf(
        settings: exportSettings,
        pair: pair,
        attendanceMap: const <String, AttendanceEntry>{},
        loadAssetLogos: false,
      );
      expect(ascii.decode(dailyEmpty.sublist(0, 5)), '%PDF-');

      final progPartial = await service.buildWeeklyProgressPdf(
        settings: exportSettings,
        week: week,
        progressMap: partialProgress,
        loadAssetLogos: false,
      );
      expect(ascii.decode(progPartial.sublist(0, 5)), '%PDF-');

      final progEmpty = await service.buildWeeklyProgressPdf(
        settings: exportSettings,
        week: week,
        progressMap: const <String, WeeklyProgressEntry>{},
        loadAssetLogos: false,
      );
      expect(ascii.decode(progEmpty.sublist(0, 5)), '%PDF-');
    }
  });

  test('Daily Attendance MultiPage handles 30+ days and Unicode sanitization',
      () async {
    expect(
      PdfExportService.sanitizePdfText(
        'Peña — “Checked” ₱500 • done… → 🚀',
      ),
      'Peña - "Checked" PHP 500 - done... -> ',
    );

    final manyAttendance = <String, AttendanceEntry>{};
    for (int i = 0; i < 30; i++) {
      final dt = DateTime(2026, 12, 1 + i);
      final key =
          '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
      manyAttendance[key] = const AttendanceEntry(
        dateKey: '',
        timeInMinutes: 480,
        timeOutMinutes: 1020,
      ).copyWith(dateKey: key);
    }

    final unicodeSettings = settings.copyWith(
      familyName: 'Peña',
      trainingPartner: 'Acme — “Pasig” Branch 🚀',
      pagePreset: PdfPagePreset.letter,
      exportLoggedDaysOnly: false,
    );
    final pair = WeekOrganizer.buildTwoWeekPair(
      1,
      unicodeSettings,
      attendanceMap: manyAttendance,
    );
    final bytes = await service.buildDailyAttendancePdf(
      settings: unicodeSettings,
      pair: pair,
      attendanceMap: manyAttendance,
      periodStartOverride: DateTime(2026, 12, 1),
      periodEndOverride: DateTime(2026, 12, 30),
      loadAssetLogos: false,
    );
    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    expect(bytes.length, greaterThan(1500));
  });

  test(
      'removeExtraPdfRows trims trailing blanks while keeping Week 1/Week 2 rows',
      () async {
    final attendance = <String, AttendanceEntry>{
      '2026-12-01': const AttendanceEntry(
        dateKey: '2026-12-01',
        timeInMinutes: 480,
        timeOutMinutes: 1020,
      ),
      '2026-12-09': const AttendanceEntry(
        dateKey: '2026-12-09',
        timeInMinutes: 480,
        timeOutMinutes: 1020,
      ),
    };
    final baseSettings = settings.copyWith(exportLoggedDaysOnly: false);
    final pair = WeekOrganizer.buildTwoWeekPair(
      1,
      baseSettings,
      attendanceMap: attendance,
    );

    final paddedBytes = await service.buildDailyAttendancePdf(
      settings: baseSettings.copyWith(removeExtraPdfRows: false),
      pair: pair,
      attendanceMap: attendance,
      loadAssetLogos: false,
    );
    final trimmedBytes = await service.buildDailyAttendancePdf(
      settings: baseSettings.copyWith(removeExtraPdfRows: true),
      pair: pair,
      attendanceMap: attendance,
      loadAssetLogos: false,
    );

    expect(ascii.decode(paddedBytes.sublist(0, 5)), '%PDF-');
    expect(ascii.decode(trimmedBytes.sublist(0, 5)), '%PDF-');
    expect(paddedBytes.length, greaterThan(trimmedBytes.length));

    final trimmedText =
        _extractPdfText(trimmedBytes).replaceAll(RegExp(r'\s+'), ' ');
    expect(trimmedText, contains('Dec 1, 2026'));
    expect(trimmedText, contains('Dec 9, 2026'));
    expect(
      trimmedText.indexOf('Dec 1, 2026'),
      lessThan(trimmedText.indexOf('Dec 9, 2026')),
    );

    final week = WeekOrganizer.buildWeek(1, settings);
    final progress = <String, WeeklyProgressEntry>{
      '2026-12-03': const WeeklyProgressEntry(
        dateKey: '2026-12-03',
        duties: <String>['Configured workstation'],
      ),
    };
    final paddedProgress = await service.buildWeeklyProgressPdf(
      settings: settings.copyWith(removeExtraPdfRows: false),
      week: week,
      progressMap: progress,
      loadAssetLogos: false,
    );
    final trimmedProgress = await service.buildWeeklyProgressPdf(
      settings: settings.copyWith(removeExtraPdfRows: true),
      week: week,
      progressMap: progress,
      loadAssetLogos: false,
    );
    expect(ascii.decode(paddedProgress.sublist(0, 5)), '%PDF-');
    expect(ascii.decode(trimmedProgress.sublist(0, 5)), '%PDF-');
    expect(paddedProgress.length, greaterThan(trimmedProgress.length));
    expect(
      _extractPdfText(trimmedProgress).replaceAll(RegExp(r'\s+'), ' '),
      contains('December 3, 2026'),
    );
  });

  test('Daily Attendance PDF respects per-entry shift snapshots', () async {
    final changedSettings = settings.copyWith(
      shiftStartMinutes: 540, // 9:00 AM
      shiftEndMinutes: 1110, // 6:30 PM
      overtimeRule: OvertimeRule.capAtRegular,
      exportLoggedDaysOnly: true,
      removeExtraPdfRows: true,
    );
    final attendance = <String, AttendanceEntry>{
      '2026-12-01': const AttendanceEntry(
        dateKey: '2026-12-01',
        timeInMinutes: 480,
        timeOutMinutes: 1020,
        shiftStartMinutes: 480,
        shiftEndMinutes: 1020,
      ),
    };
    final pair = WeekOrganizer.buildTwoWeekPair(
      1,
      changedSettings,
      attendanceMap: attendance,
    );
    final bytes = await service.buildDailyAttendancePdf(
      settings: changedSettings,
      pair: pair,
      attendanceMap: attendance,
      loadAssetLogos: false,
    );

    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    final text = _extractPdfText(bytes);
    expect(text, contains('8.0'));
    expect(text, isNot(contains('7.0')));
  });
}
