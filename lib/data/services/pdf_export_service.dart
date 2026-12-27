import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../domain/models/attendance_entry.dart';
import '../../domain/models/export_document.dart';
import '../../domain/models/holiday_entry.dart';
import '../../domain/models/ojt_settings.dart';
import '../../domain/models/weekly_progress_entry.dart';
import '../../domain/services/export_document_builder.dart';
import '../../domain/services/week_organizer.dart';

/// Generates styled PDF reports from any [ExportDocument], including the
/// standard two-week Daily Attendance Report and Weekly Progress Report forms.
class PdfExportService {
  const PdfExportService();

  /// Normalizes smart punctuation and strips glyphs outside WinAnsi/Latin-1
  /// so built-in PDF Helvetica/Times fonts never corrupt or fail on Android
  /// keyboard characters or emojis.
  static String sanitizePdfText(String input) {
    if (input.isEmpty) return '';
    final normalized = input
        .replaceAll('\u2018', "'")
        .replaceAll('\u2019', "'")
        .replaceAll('\u201C', '"')
        .replaceAll('\u201D', '"')
        .replaceAll('\u2013', '-')
        .replaceAll('\u2014', '-')
        .replaceAll('\u2026', '...')
        .replaceAll('\u2022', '-')
        .replaceAll('\u20B1', 'PHP ')
        .replaceAll('\u2192', '->')
        .replaceAll('\u00A0', ' ');
    final buffer = StringBuffer();
    for (final rune in normalized.runes) {
      if (rune == 0x0A || rune == 0x0D || rune == 0x09) {
        buffer.writeCharCode(rune);
      } else if (rune >= 0x20 && rune <= 0xFF) {
        buffer.writeCharCode(rune);
      }
    }
    return buffer.toString();
  }

  /// Returns the [PdfPageFormat] corresponding to [preset], defaulting to
  /// Folio (8.5" x 13", i.e. 612 x 936 pt).
  static PdfPageFormat resolvePageFormat(PdfPagePreset preset) {
    final base = switch (preset) {
      PdfPagePreset.folio => const PdfPageFormat(
          8.5 * PdfPageFormat.inch,
          13.0 * PdfPageFormat.inch,
        ),
      PdfPagePreset.legal => PdfPageFormat.legal,
      PdfPagePreset.letter => PdfPageFormat.letter,
      PdfPagePreset.a4 => PdfPageFormat.a4,
    };
    return base.copyWith(
      marginLeft: 1.0 * PdfPageFormat.inch,
      marginRight: 1.0 * PdfPageFormat.inch,
      marginTop: 0.45 * PdfPageFormat.inch,
      marginBottom: 0.45 * PdfPageFormat.inch,
    );
  }

  /// Resolves the page format and custom margins described by [style].
  static PdfPageFormat resolvePageFormatFromStyle(ExportStyle style) {
    final horizontal =
        style.horizontalMarginInches.isFinite ? style.horizontalMarginInches : 1.0;
    final vertical =
        style.verticalMarginInches.isFinite ? style.verticalMarginInches : 0.45;
    return resolvePageFormat(style.pagePreset).copyWith(
      marginLeft: horizontal * PdfPageFormat.inch,
      marginRight: horizontal * PdfPageFormat.inch,
      marginTop: vertical * PdfPageFormat.inch,
      marginBottom: vertical * PdfPageFormat.inch,
    );
  }

  Future<Uint8List?> _tryLoadAssetOrFile(
    String? customPath,
    List<String> defaultAssetPaths,
  ) async {
    if (customPath != null && customPath.trim().isNotEmpty) {
      final file = File(customPath.trim());
      if (await file.exists()) {
        return file.readAsBytes();
      }
    }
    for (final assetPath in defaultAssetPaths) {
      try {
        final data = await rootBundle.load(assetPath);
        return data.buffer.asUint8List();
      } catch (_) {
        // Try next candidate asset path.
      }
    }
    return null;
  }

  Future<({
    Uint8List? leftBytes,
    Uint8List? rightBytes,
    Uint8List? headerBannerBytes,
  })> _loadHeaderAssets({
    required OjtSettings settings,
    Uint8List? leftLogoBytes,
    Uint8List? rightLogoBytes,
    Uint8List? combinedHeaderBytes,
    bool loadAssetLogos = true,
  }) async {
    final leftBytes = leftLogoBytes ??
        (loadAssetLogos
            ? await _tryLoadAssetOrFile(
                settings.leftLogoPath,
                const <String>[
                  'assets/logos/plplogo.png',
                  'assets/logos/plp_logo.png',
                ],
              )
            : null);
    final rightBytes = rightLogoBytes ??
        (loadAssetLogos
            ? await _tryLoadAssetOrFile(
                settings.rightLogoPath,
                const <String>['assets/logos/ccs_logo.png'],
              )
            : null);
    final headerBannerBytes = combinedHeaderBytes ??
        (loadAssetLogos
            ? await _tryLoadAssetOrFile(
                null,
                const <String>['assets/logos/plpandccsheader.png'],
              )
            : null);
    return (
      leftBytes: leftBytes,
      rightBytes: rightBytes,
      headerBannerBytes: headerBannerBytes,
    );
  }

  /// Renders any customized or auto-generated [ExportDocument] into PDF bytes.
  Future<Uint8List> buildPdfFromDocument({
    required ExportDocument document,
    required OjtSettings settings,
    Uint8List? leftLogoBytes,
    Uint8List? rightLogoBytes,
    Uint8List? combinedHeaderBytes,
    bool loadAssetLogos = true,
  }) async {
    final assets = await _loadHeaderAssets(
      settings: settings,
      leftLogoBytes: leftLogoBytes,
      rightLogoBytes: rightLogoBytes,
      combinedHeaderBytes: combinedHeaderBytes,
      loadAssetLogos: loadAssetLogos,
    );

    final style = document.style;
    final pageFormat = resolvePageFormatFromStyle(style);
    final fonts = _PdfFonts.forFamily(style.fontFamily);
    final pdf = pw.Document();
    final isDaily = document.kind == ExportReportKind.dailyAttendance;

    if (document.sheets.isEmpty) {
      pdf.addPage(
        pw.MultiPage(
          pageFormat: pageFormat,
          build: (context) => <pw.Widget>[pw.SizedBox()],
        ),
      );
      return pdf.save();
    }

    for (final sheet in document.sheets) {
      pdf.addPage(
        pw.MultiPage(
          pageFormat: pageFormat,
          header: style.headerStyle == ExportHeaderStyle.none
              ? null
              : (context) => pw.Padding(
                    padding: pw.EdgeInsets.only(bottom: isDaily ? 14 : 12),
                    child: _buildSheetHeader(
                      sheet: sheet,
                      style: style,
                      fonts: fonts,
                      leftLogoBytes: assets.leftBytes,
                      rightLogoBytes: assets.rightBytes,
                      combinedHeaderBytes: assets.headerBannerBytes,
                    ),
                  ),
          build: (context) => _buildSheetWidgets(
            document: document,
            sheet: sheet,
            style: style,
            fonts: fonts,
          ),
        ),
      );
    }

    return pdf.save();
  }

  /// Generates the 2-week Daily Attendance Report PDF with an explicit blank
  /// separator row between Week 1 and Week 2.
  Future<Uint8List> buildDailyAttendancePdf({
    required OjtSettings settings,
    required OjtTwoWeekPair pair,
    required Map<String, AttendanceEntry> attendanceMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
    DateTime? periodStartOverride,
    DateTime? periodEndOverride,
    Uint8List? leftLogoBytes,
    Uint8List? rightLogoBytes,
    Uint8List? combinedHeaderBytes,
    bool loadAssetLogos = true,
  }) async {
    final document = ExportDocumentBuilder.buildDailyAttendanceDocument(
      settings: settings,
      pair: pair,
      attendanceMap: attendanceMap,
      customHolidays: customHolidays,
      periodStartOverride: periodStartOverride,
      periodEndOverride: periodEndOverride,
    );
    return buildPdfFromDocument(
      document: document,
      settings: settings,
      leftLogoBytes: leftLogoBytes,
      rightLogoBytes: rightLogoBytes,
      combinedHeaderBytes: combinedHeaderBytes,
      loadAssetLogos: loadAssetLogos,
    );
  }

  /// Compiles all provided 2-week [pairs] into a single multi-section Daily
  /// Attendance PDF for end-of-OJT submission.
  Future<Uint8List> buildCompiledDailyAttendancePdf({
    required OjtSettings settings,
    required List<OjtTwoWeekPair> pairs,
    required Map<String, AttendanceEntry> attendanceMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
    Uint8List? leftLogoBytes,
    Uint8List? rightLogoBytes,
    Uint8List? combinedHeaderBytes,
    bool loadAssetLogos = true,
  }) async {
    final document = ExportDocumentBuilder.buildCompiledDailyAttendanceDocument(
      settings: settings,
      pairs: pairs,
      attendanceMap: attendanceMap,
      customHolidays: customHolidays,
    );
    return buildPdfFromDocument(
      document: document,
      settings: settings,
      leftLogoBytes: leftLogoBytes,
      rightLogoBytes: rightLogoBytes,
      combinedHeaderBytes: combinedHeaderBytes,
      loadAssetLogos: loadAssetLogos,
    );
  }

  /// Generates the 1-week OJT Weekly Progress Report PDF using `MultiPage`
  /// so the PLP CCS header banner repeats on overflow pages.
  Future<Uint8List> buildWeeklyProgressPdf({
    required OjtSettings settings,
    required OjtWeekRange week,
    required Map<String, WeeklyProgressEntry> progressMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
    DateTime? periodStartOverride,
    DateTime? periodEndOverride,
    Uint8List? leftLogoBytes,
    Uint8List? rightLogoBytes,
    Uint8List? combinedHeaderBytes,
    bool loadAssetLogos = true,
  }) async {
    final document = ExportDocumentBuilder.buildWeeklyProgressDocument(
      settings: settings,
      week: week,
      progressMap: progressMap,
      customHolidays: customHolidays,
      periodStartOverride: periodStartOverride,
      periodEndOverride: periodEndOverride,
    );
    return buildPdfFromDocument(
      document: document,
      settings: settings,
      leftLogoBytes: leftLogoBytes,
      rightLogoBytes: rightLogoBytes,
      combinedHeaderBytes: combinedHeaderBytes,
      loadAssetLogos: loadAssetLogos,
    );
  }

  /// Compiles all provided [weeks] into a single multi-section Weekly Progress
  /// PDF for end-of-OJT submission.
  Future<Uint8List> buildCompiledWeeklyProgressPdf({
    required OjtSettings settings,
    required List<OjtWeekRange> weeks,
    required Map<String, WeeklyProgressEntry> progressMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
    Uint8List? leftLogoBytes,
    Uint8List? rightLogoBytes,
    Uint8List? combinedHeaderBytes,
    bool loadAssetLogos = true,
  }) async {
    final document = ExportDocumentBuilder.buildCompiledWeeklyProgressDocument(
      settings: settings,
      weeks: weeks,
      progressMap: progressMap,
      customHolidays: customHolidays,
    );
    return buildPdfFromDocument(
      document: document,
      settings: settings,
      leftLogoBytes: leftLogoBytes,
      rightLogoBytes: rightLogoBytes,
      combinedHeaderBytes: combinedHeaderBytes,
      loadAssetLogos: loadAssetLogos,
    );
  }

  double _fs(double base, ExportStyle style) {
    final scale = style.fontScale;
    if (!scale.isFinite || scale <= 0) return base;
    return base * scale;
  }

  List<pw.Widget> _buildSheetWidgets({
    required ExportDocument document,
    required ExportSheet sheet,
    required ExportStyle style,
    required _PdfFonts fonts,
  }) {
    final isProgress = document.kind == ExportReportKind.weeklyProgress;
    final widgets = <pw.Widget>[];

    widgets.add(
      pw.Center(
        child: pw.Text(
          sanitizePdfText(sheet.documentTitle),
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(
            font: fonts.primaryBold,
            fontSize: _fs(isProgress ? 12.5 : 12, style),
          ),
        ),
      ),
    );
    widgets.add(pw.SizedBox(height: 14));

    if (style.showTraineeNameBlock) {
      widgets.add(
        _buildTraineeNameRow(sheet: sheet, style: style, fonts: fonts),
      );
      widgets.add(pw.SizedBox(height: 6));
    }

    for (final field in sheet.metadataFields) {
      widgets.add(
        _buildMetadataFieldRow(field: field, style: style, fonts: fonts),
      );
      widgets.add(pw.SizedBox(height: 6));
    }
    widgets.add(pw.SizedBox(height: 4));

    widgets.add(
      _buildReportTable(
        documentKind: document.kind,
        sheet: sheet,
        style: style,
        fonts: fonts,
      ),
    );

    if (!isProgress && style.showTotalHoursRow) {
      widgets.add(pw.SizedBox(height: 14));
      widgets.add(
        _buildTotalHoursRow(sheet: sheet, style: style, fonts: fonts),
      );
      widgets.add(pw.SizedBox(height: 22));
    } else {
      widgets.add(pw.SizedBox(height: isProgress ? 24 : 22));
    }

    if (style.showSignatures && sheet.signatories.isNotEmpty) {
      widgets.add(
        _buildSignatures(sheet: sheet, style: style, fonts: fonts),
      );
    }

    if (sheet.footerNote.trim().isNotEmpty) {
      widgets.add(pw.SizedBox(height: 14));
      widgets.add(
        pw.Text(
          sanitizePdfText(sheet.footerNote),
          style: pw.TextStyle(
            font: fonts.primary,
            fontSize: _fs(9, style),
          ),
        ),
      );
    }

    return widgets;
  }

  pw.Widget _buildSheetHeader({
    required ExportSheet sheet,
    required ExportStyle style,
    required _PdfFonts fonts,
    required Uint8List? leftLogoBytes,
    required Uint8List? rightLogoBytes,
    required Uint8List? combinedHeaderBytes,
  }) {
    switch (style.headerStyle) {
      case ExportHeaderStyle.none:
        return pw.SizedBox.shrink();
      case ExportHeaderStyle.officialBanner:
        if (leftLogoBytes != null &&
            leftLogoBytes.isNotEmpty &&
            combinedHeaderBytes != null &&
            combinedHeaderBytes.isNotEmpty) {
          return pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.center,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: <pw.Widget>[
              pw.SizedBox(
                width: 1.03 * PdfPageFormat.inch,
                height: 0.97 * PdfPageFormat.inch,
                child: pw.Image(
                  pw.MemoryImage(leftLogoBytes),
                  fit: pw.BoxFit.contain,
                ),
              ),
              pw.SizedBox(width: 0.12 * PdfPageFormat.inch),
              pw.SizedBox(
                width: 5.23 * PdfPageFormat.inch,
                height: 1.23 * PdfPageFormat.inch,
                child: pw.Image(
                  pw.MemoryImage(combinedHeaderBytes),
                  fit: pw.BoxFit.contain,
                ),
              ),
            ],
          );
        }
        return _buildCustomSchoolHeader(
          sheet: sheet,
          style: style,
          fonts: fonts,
          leftLogoBytes: leftLogoBytes,
          rightLogoBytes: rightLogoBytes,
        );
      case ExportHeaderStyle.customSchoolHeader:
        return _buildCustomSchoolHeader(
          sheet: sheet,
          style: style,
          fonts: fonts,
          leftLogoBytes: leftLogoBytes,
          rightLogoBytes: rightLogoBytes,
        );
      case ExportHeaderStyle.textOnlyHeader:
        return pw.Column(
          mainAxisSize: pw.MainAxisSize.min,
          children: <pw.Widget>[
            pw.Text(
              sanitizePdfText(sheet.institutionName),
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                font: fonts.primaryBold,
                fontSize: _fs(11, style),
              ),
            ),
            if (sheet.institutionAddress.trim().isNotEmpty) ...<pw.Widget>[
              pw.SizedBox(height: 2),
              pw.Text(
                sanitizePdfText(sheet.institutionAddress),
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  font: fonts.primary,
                  fontSize: _fs(9.5, style),
                ),
              ),
            ],
            if (sheet.collegeName.trim().isNotEmpty) ...<pw.Widget>[
              pw.SizedBox(height: 2),
              pw.Text(
                sanitizePdfText(sheet.collegeName),
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  font: fonts.primaryBold,
                  fontSize: _fs(9.5, style),
                ),
              ),
            ],
          ],
        );
    }
  }

  pw.Widget _buildCustomSchoolHeader({
    required ExportSheet sheet,
    required ExportStyle style,
    required _PdfFonts fonts,
    required Uint8List? leftLogoBytes,
    required Uint8List? rightLogoBytes,
  }) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: <pw.Widget>[
        _buildLogoBox(
          bytes: leftLogoBytes,
          fallbackText: 'PLP',
          bgColor: PdfColors.green800,
          style: style,
          fonts: fonts,
        ),
        pw.Expanded(
          child: pw.Column(
            mainAxisSize: pw.MainAxisSize.min,
            children: <pw.Widget>[
              pw.Text(
                sanitizePdfText(sheet.institutionName),
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  font: fonts.primaryBold,
                  fontSize: _fs(10.5, style),
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                sanitizePdfText(sheet.institutionAddress),
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  font: fonts.primary,
                  fontSize: _fs(9.5, style),
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                sanitizePdfText(sheet.collegeName),
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  font: fonts.primaryBold,
                  fontSize: _fs(9.5, style),
                ),
              ),
            ],
          ),
        ),
        _buildLogoBox(
          bytes: rightLogoBytes,
          fallbackText: 'CCS',
          bgColor: PdfColors.blueGrey700,
          style: style,
          fonts: fonts,
        ),
      ],
    );
  }

  pw.Widget _buildLogoBox({
    required Uint8List? bytes,
    required String fallbackText,
    required PdfColor bgColor,
    required ExportStyle style,
    required _PdfFonts fonts,
  }) {
    if (bytes != null && bytes.isNotEmpty) {
      return pw.SizedBox(
        width: 54,
        height: 54,
        child: pw.Image(
          pw.MemoryImage(bytes),
          fit: pw.BoxFit.contain,
        ),
      );
    }
    return pw.Container(
      width: 50,
      height: 50,
      alignment: pw.Alignment.center,
      decoration: pw.BoxDecoration(
        shape: pw.BoxShape.circle,
        border: pw.Border.all(color: bgColor, width: 1.5),
      ),
      child: pw.Text(
        fallbackText,
        style: pw.TextStyle(
          font: fonts.primaryBold,
          fontSize: _fs(11, style),
          color: bgColor,
        ),
      ),
    );
  }

  pw.Widget _buildTraineeNameRow({
    required ExportSheet sheet,
    required ExportStyle style,
    required _PdfFonts fonts,
  }) {
    final label = sanitizePdfText(sheet.traineeSectionLabel);
    if (style.singleLineTraineeName) {
      return pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: <pw.Widget>[
          pw.SizedBox(
            width: 165,
            child: pw.Text(
              label,
              style: pw.TextStyle(
                font: fonts.primaryBold,
                fontSize: _fs(10.5, style),
              ),
            ),
          ),
          pw.Expanded(
            child: pw.Container(
              padding: const pw.EdgeInsets.only(bottom: 2),
              decoration: const pw.BoxDecoration(
                border: pw.Border(
                  bottom: pw.BorderSide(color: PdfColors.black, width: 0.8),
                ),
              ),
              child: pw.Center(
                child: pw.Text(
                  sanitizePdfText(sheet.effectiveSingleLineName),
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(
                    font: fonts.secondaryBold,
                    fontSize: _fs(10.5, style),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: <pw.Widget>[
        pw.SizedBox(
          width: 165,
          child: pw.Text(
            label,
            style: pw.TextStyle(
              font: fonts.primaryBold,
              fontSize: _fs(10.5, style),
            ),
          ),
        ),
        pw.Expanded(
          child: pw.Column(
            children: <pw.Widget>[
              pw.Container(
                padding: const pw.EdgeInsets.only(bottom: 2),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(
                    bottom: pw.BorderSide(color: PdfColors.black, width: 0.8),
                  ),
                ),
                child: pw.Row(
                  children: <pw.Widget>[
                    _buildNameColumn(
                      value: sheet.familyName,
                      style: style,
                      fonts: fonts,
                    ),
                    _buildNameColumn(
                      value: sheet.givenName,
                      style: style,
                      fonts: fonts,
                    ),
                    _buildNameColumn(
                      value: sheet.middleName,
                      style: style,
                      fonts: fonts,
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Row(
                children: <pw.Widget>[
                  _buildNameSubLabel(
                    text: sheet.familySubLabel,
                    style: style,
                    fonts: fonts,
                  ),
                  _buildNameSubLabel(
                    text: sheet.givenSubLabel,
                    style: style,
                    fonts: fonts,
                  ),
                  _buildNameSubLabel(
                    text: sheet.middleSubLabel,
                    style: style,
                    fonts: fonts,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  pw.Widget _buildNameColumn({
    required String value,
    required ExportStyle style,
    required _PdfFonts fonts,
  }) {
    return pw.Expanded(
      child: pw.Center(
        child: pw.Text(
          sanitizePdfText(value),
          style: pw.TextStyle(
            font: fonts.secondaryBold,
            fontSize: _fs(10.5, style),
          ),
        ),
      ),
    );
  }

  pw.Widget _buildNameSubLabel({
    required String text,
    required ExportStyle style,
    required _PdfFonts fonts,
  }) {
    return pw.Expanded(
      child: pw.Center(
        child: pw.Text(
          sanitizePdfText(text),
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(
            font: fonts.primary,
            fontSize: _fs(8.5, style),
          ),
        ),
      ),
    );
  }

  pw.Widget _buildMetadataFieldRow({
    required ExportMetadataField field,
    required ExportStyle style,
    required _PdfFonts fonts,
  }) {
    final labelStyle = pw.TextStyle(
      font: fonts.primary,
      fontSize: _fs(10.5, style),
    );
    final valueStyle = pw.TextStyle(
      font: fonts.primary,
      fontSize: _fs(10.5, style),
    );

    if (field.isRange) {
      return pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: <pw.Widget>[
          pw.SizedBox(
            width: 165,
            child: pw.Text(
              sanitizePdfText(field.label),
              style: labelStyle,
            ),
          ),
          _buildUnderlinedValue(
            value: field.value,
            style: style,
            fonts: fonts,
            fontSize: 10,
          ),
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10),
            child: pw.Text(
              sanitizePdfText(field.rangeConnector),
              style: pw.TextStyle(
                font: fonts.primary,
                fontSize: _fs(10, style),
              ),
            ),
          ),
          _buildUnderlinedValue(
            value: field.endValue,
            style: style,
            fonts: fonts,
            fontSize: 10,
          ),
        ],
      );
    }

    if (field.isShortBox) {
      return pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: <pw.Widget>[
          pw.SizedBox(
            width: 165,
            child: pw.Text(
              sanitizePdfText(field.label),
              style: labelStyle,
            ),
          ),
          pw.Container(
            width: 120,
            padding: const pw.EdgeInsets.only(bottom: 2),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: PdfColors.black, width: 0.8),
              ),
            ),
            child: pw.Center(
              child: pw.Text(
                sanitizePdfText(field.value),
                style: valueStyle,
              ),
            ),
          ),
        ],
      );
    }

    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: <pw.Widget>[
        pw.SizedBox(
          width: 165,
          child: pw.Text(
            sanitizePdfText(field.label),
            style: labelStyle,
          ),
        ),
        _buildUnderlinedValue(
          value: field.value,
          style: style,
          fonts: fonts,
          fontSize: 10.5,
        ),
      ],
    );
  }

  pw.Widget _buildUnderlinedValue({
    required String value,
    required ExportStyle style,
    required _PdfFonts fonts,
    required double fontSize,
  }) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 2),
        decoration: const pw.BoxDecoration(
          border: pw.Border(
            bottom: pw.BorderSide(color: PdfColors.black, width: 0.8),
          ),
        ),
        child: pw.Center(
          child: pw.Text(
            sanitizePdfText(value),
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              font: fonts.primary,
              fontSize: _fs(fontSize, style),
            ),
          ),
        ),
      ),
    );
  }

  pw.Widget _buildReportTable({
    required ExportReportKind documentKind,
    required ExportSheet sheet,
    required ExportStyle style,
    required _PdfFonts fonts,
  }) {
    final isProgress = documentKind == ExportReportKind.weeklyProgress;
    final defaultHeaders = isProgress
        ? ExportDocumentBuilder.defaultProgressHeaders
        : ExportDocumentBuilder.defaultAttendanceHeaders;
    final headers =
        sheet.tableHeaders.isEmpty ? defaultHeaders : sheet.tableHeaders;
    final defaultWeights = isProgress
        ? ExportDocumentBuilder.defaultProgressColumnWeights
        : ExportDocumentBuilder.defaultAttendanceColumnWeights;
    final weights = _resolveColumnWeights(style.columnFlexWeights, defaultWeights);

    final columnWidths = <int, pw.TableColumnWidth>{
      for (var i = 0; i < 4; i++) i: pw.FlexColumnWidth(weights[i]),
    };
    final border = style.showTableBorders
        ? pw.TableBorder.all(color: PdfColors.black, width: 0.8)
        : null;

    final rows = <pw.TableRow>[
      _buildTableHeaderRow(
        headers: headers,
        verticalPadding: isProgress ? 6 : 5,
        style: style,
        fonts: fonts,
      ),
    ];

    if (isProgress) {
      for (final row in sheet.progressRows) {
        rows.add(_buildProgressRow(row, style: style, fonts: fonts));
      }
    } else {
      for (final row in sheet.attendanceRows) {
        rows.add(_buildAttendanceRow(row, style: style, fonts: fonts));
      }
    }

    return pw.Table(
      border: border,
      columnWidths: columnWidths,
      children: rows,
    );
  }

  List<double> _resolveColumnWeights(
    List<double> custom,
    List<double> fallback,
  ) {
    if (custom.length == 4 &&
        custom.every((weight) => weight.isFinite && weight > 0)) {
      return custom;
    }
    return fallback;
  }

  pw.TableRow _buildTableHeaderRow({
    required List<String> headers,
    required double verticalPadding,
    required ExportStyle style,
    required _PdfFonts fonts,
  }) {
    pw.Widget cell(int index) {
      final text = index < headers.length ? headers[index] : '';
      return pw.Padding(
        padding: pw.EdgeInsets.symmetric(
          vertical: verticalPadding,
          horizontal: 6,
        ),
        child: pw.Center(
          child: pw.Text(
            sanitizePdfText(text),
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              font: fonts.primaryBold,
              fontSize: _fs(10.5, style),
            ),
          ),
        ),
      );
    }

    return pw.TableRow(
      children: <pw.Widget>[
        cell(0),
        cell(1),
        cell(2),
        cell(3),
      ],
    );
  }

  pw.TableRow _buildAttendanceRow(
    ExportAttendanceRow row, {
    required ExportStyle style,
    required _PdfFonts fonts,
  }) {
    final height = style.rowDensity.attendanceRowHeight;
    if (row.isBlankSeparator) {
      return pw.TableRow(
        children: List<pw.Widget>.generate(
          4,
          (_) => pw.SizedBox(height: height),
        ),
      );
    }
    final textStyle = pw.TextStyle(
      font: fonts.secondary,
      fontSize: _fs(10, style),
    );

    pw.Widget cell(String text, pw.Alignment alignment) {
      return pw.Container(
        height: height,
        alignment: alignment,
        padding: const pw.EdgeInsets.symmetric(horizontal: 6),
        child: pw.Text(sanitizePdfText(text), style: textStyle),
      );
    }

    return pw.TableRow(
      children: <pw.Widget>[
        cell(row.dateText, pw.Alignment.centerLeft),
        cell(row.timeInText, pw.Alignment.center),
        cell(row.timeOutText, pw.Alignment.center),
        cell(row.hoursText, pw.Alignment.center),
      ],
    );
  }

  pw.TableRow _buildProgressRow(
    ExportProgressRow row, {
    required ExportStyle style,
    required _PdfFonts fonts,
  }) {
    final minHeight = style.rowDensity.progressRowMinHeight;
    final textStyle = pw.TextStyle(
      font: fonts.primary,
      fontSize: _fs(9.5, style),
    );

    pw.Widget cell(pw.Widget child, {pw.Alignment? alignment}) {
      return pw.Container(
        constraints: pw.BoxConstraints(minHeight: minHeight),
        alignment: alignment,
        padding: const pw.EdgeInsets.all(6),
        child: child,
      );
    }

    if (row.isBlankRow) {
      return pw.TableRow(
        verticalAlignment: pw.TableCellVerticalAlignment.middle,
        children: <pw.Widget>[
          cell(pw.Text('', textAlign: pw.TextAlign.center, style: textStyle),
              alignment: pw.Alignment.center),
          cell(pw.SizedBox()),
          cell(pw.SizedBox()),
          cell(pw.SizedBox()),
        ],
      );
    }

    return pw.TableRow(
      verticalAlignment: pw.TableCellVerticalAlignment.middle,
      children: <pw.Widget>[
        cell(
          pw.Text(
            sanitizePdfText(row.dateText),
            textAlign: pw.TextAlign.center,
            style: textStyle,
          ),
          alignment: pw.Alignment.center,
        ),
        cell(
          _buildProgressList(
            row.duties,
            bullet: row.bulletDuties,
            style: style,
            fonts: fonts,
          ),
        ),
        cell(
          _buildProgressList(
            row.problems,
            bullet: row.bulletProblems,
            style: style,
            fonts: fonts,
          ),
        ),
        cell(
          pw.Text(
            sanitizePdfText(row.remarks),
            style: textStyle,
          ),
        ),
      ],
    );
  }

  pw.Widget _buildProgressList(
    List<String> items, {
    required bool bullet,
    required ExportStyle style,
    required _PdfFonts fonts,
  }) {
    final cleaned = items
        .map((item) => sanitizePdfText(item).trim())
        .where((item) => item.isNotEmpty)
        .toList();
    if (cleaned.isEmpty) {
      return pw.SizedBox();
    }
    final itemStyle = pw.TextStyle(
      font: fonts.primary,
      fontSize: _fs(9.5, style),
    );

    if (!bullet) {
      return pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: cleaned
            .map(
              (item) => pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 3),
                child: pw.Text(item, style: itemStyle),
              ),
            )
            .toList(),
      );
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: cleaned.map((item) {
        return pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 3),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: <pw.Widget>[
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 4, right: 5),
                child: pw.Container(
                  width: 3.2,
                  height: 3.2,
                  decoration: const pw.BoxDecoration(
                    color: PdfColors.black,
                    shape: pw.BoxShape.circle,
                  ),
                ),
              ),
              pw.Expanded(
                child: pw.Text(item, style: itemStyle),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  pw.Widget _buildTotalHoursRow({
    required ExportSheet sheet,
    required ExportStyle style,
    required _PdfFonts fonts,
  }) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: <pw.Widget>[
        pw.Text(
          sanitizePdfText(sheet.totalHoursLabel),
          style: pw.TextStyle(
            font: fonts.primary,
            fontSize: _fs(10.5, style),
          ),
        ),
        pw.SizedBox(width: 12),
        pw.Container(
          width: 110,
          padding: const pw.EdgeInsets.only(bottom: 2),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: PdfColors.black, width: 0.9),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: <pw.Widget>[
              pw.SizedBox(width: 8),
              pw.Text(
                sanitizePdfText(sheet.effectiveTotalHoursText),
                style: pw.TextStyle(
                  font: fonts.secondaryBold,
                  fontSize: _fs(10.5, style),
                ),
              ),
              pw.Text(
                sanitizePdfText(sheet.totalHoursUnit),
                style: pw.TextStyle(
                  font: fonts.primary,
                  fontSize: _fs(10, style),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  pw.Widget _buildSignatures({
    required ExportSheet sheet,
    required ExportStyle style,
    required _PdfFonts fonts,
  }) {
    final signatories = sheet.signatories;
    if (signatories.isEmpty) {
      return pw.SizedBox();
    }
    final blocks = signatories
        .map((signatory) => _buildSignatoryBlock(
              signatory: signatory,
              style: style,
              fonts: fonts,
            ))
        .toList();

    if (blocks.length == 1) {
      return pw.Center(
        child: pw.SizedBox(width: 240, child: blocks.first),
      );
    }

    final rows = <pw.Widget>[];
    for (var i = 0; i < blocks.length; i += 2) {
      if (i > 0) {
        rows.add(pw.SizedBox(height: 18));
      }
      if (i + 1 < blocks.length) {
        rows.add(
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: <pw.Widget>[
              pw.Expanded(child: blocks[i]),
              pw.SizedBox(width: 24),
              pw.Expanded(child: blocks[i + 1]),
            ],
          ),
        );
      } else {
        rows.add(
          pw.Center(
            child: pw.SizedBox(width: 240, child: blocks[i]),
          ),
        );
      }
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: rows,
    );
  }

  pw.Widget _buildSignatoryBlock({
    required ExportSignatory signatory,
    required ExportStyle style,
    required _PdfFonts fonts,
  }) {
    final subLabel = sanitizePdfText(signatory.subLabel);
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: <pw.Widget>[
        pw.Text(
          sanitizePdfText(signatory.heading),
          style: pw.TextStyle(
            font: fonts.primary,
            fontSize: _fs(10.5, style),
          ),
        ),
        pw.SizedBox(height: 24),
        pw.Center(
          child: pw.Column(
            children: <pw.Widget>[
              pw.Container(
                width: 185,
                height: 18,
                alignment: pw.Alignment.bottomCenter,
                padding: const pw.EdgeInsets.only(bottom: 2),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(
                    bottom: pw.BorderSide(color: PdfColors.black, width: 0.9),
                  ),
                ),
                child: pw.Text(
                  sanitizePdfText(signatory.name),
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(
                    font: fonts.primaryBold,
                    fontSize: _fs(10, style),
                  ),
                ),
              ),
              pw.SizedBox(height: 3),
              pw.Text(
                sanitizePdfText(signatory.roleLabel),
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  font: fonts.primary,
                  fontSize: _fs(10, style),
                ),
              ),
              if (subLabel.trim().isNotEmpty)
                pw.Text(
                  subLabel,
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(
                    font: fonts.primary,
                    fontSize: _fs(8.5, style),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PdfFonts {
  const _PdfFonts({
    required this.primary,
    required this.primaryBold,
    required this.secondary,
    required this.secondaryBold,
  });

  final pw.Font primary;
  final pw.Font primaryBold;
  final pw.Font secondary;
  final pw.Font secondaryBold;

  factory _PdfFonts.forFamily(ExportFontFamily family) {
    switch (family) {
      case ExportFontFamily.classic:
        return _PdfFonts(
          primary: pw.Font.helvetica(),
          primaryBold: pw.Font.helveticaBold(),
          secondary: pw.Font.times(),
          secondaryBold: pw.Font.timesBold(),
        );
      case ExportFontFamily.sans:
        return _PdfFonts(
          primary: pw.Font.helvetica(),
          primaryBold: pw.Font.helveticaBold(),
          secondary: pw.Font.helvetica(),
          secondaryBold: pw.Font.helveticaBold(),
        );
      case ExportFontFamily.serif:
        return _PdfFonts(
          primary: pw.Font.times(),
          primaryBold: pw.Font.timesBold(),
          secondary: pw.Font.times(),
          secondaryBold: pw.Font.timesBold(),
        );
      case ExportFontFamily.mono:
        return _PdfFonts(
          primary: pw.Font.courier(),
          primaryBold: pw.Font.courierBold(),
          secondary: pw.Font.courier(),
          secondaryBold: pw.Font.courierBold(),
        );
    }
  }
}
