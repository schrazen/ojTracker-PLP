import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;

import '../../domain/models/attendance_entry.dart';
import '../../domain/models/export_document.dart';
import '../../domain/models/holiday_entry.dart';
import '../../domain/models/ojt_settings.dart';
import '../../domain/models/weekly_progress_entry.dart';
import '../../domain/services/export_document_builder.dart';
import '../../domain/services/week_organizer.dart';
import 'simple_zip_encoder.dart';

/// Generates fully editable Microsoft Word (`.docx`) OpenXML documents from
/// any [ExportDocument] with zero external dependencies.
class DocxExportService {
  const DocxExportService();

  static const String _xmlDeclaration =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
  static const String _wNs =
      'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
  static const String _rNs =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  static const String _wpNs =
      'http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing';
  static const String _aNs =
      'http://schemas.openxmlformats.org/drawingml/2006/main';
  static const String _picNs =
      'http://schemas.openxmlformats.org/drawingml/2006/picture';
  static const String _packageRelsNs =
      'http://schemas.openxmlformats.org/package/2006/relationships';

  /// Escapes XML special characters and removes illegal XML 1.0 control chars.
  static String sanitizeXmlText(String input) {
    if (input.isEmpty) return '';
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      final isValid = rune == 0x09 ||
          rune == 0x0A ||
          rune == 0x0D ||
          (rune >= 0x20 && rune <= 0xD7FF) ||
          (rune >= 0xE000 && rune <= 0xFFFD) ||
          (rune >= 0x10000 && rune <= 0x10FFFF);
      if (!isValid) continue;
      switch (rune) {
        case 0x26:
          buffer.write('&amp;');
          break;
        case 0x3C:
          buffer.write('&lt;');
          break;
        case 0x3E:
          buffer.write('&gt;');
          break;
        case 0x22:
          buffer.write('&quot;');
          break;
        case 0x27:
          buffer.write('&apos;');
          break;
        default:
          buffer.writeCharCode(rune);
          break;
      }
    }
    return buffer.toString();
  }

  /// Reads pixel `(width, height)` from a PNG file's IHDR header, or null if invalid.
  static ({int width, int height})? readPngDimensions(Uint8List bytes) {
    if (bytes.length < 24) return null;
    const signature = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
    for (var i = 0; i < signature.length; i++) {
      if (bytes[i] != signature[i]) return null;
    }
    final data = ByteData.sublistView(bytes);
    final width = data.getUint32(16, Endian.big);
    final height = data.getUint32(20, Endian.big);
    if (width == 0 || height == 0) return null;
    return (width: width, height: height);
  }

  /// Renders any customized or auto-generated [ExportDocument] into `.docx` bytes.
  Future<Uint8List> buildDocxFromDocument({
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
    final page = _pageSizeTwips(style.pagePreset);
    final leftMargin = _marginTwips(style.horizontalMarginInches, 1.0);
    final rightMargin = _marginTwips(style.horizontalMarginInches, 1.0);
    final topMargin = _marginTwips(style.verticalMarginInches, 0.45);
    final bottomMargin = _marginTwips(style.verticalMarginInches, 0.45);
    final contentWidth =
        (page.width - leftMargin - rightMargin).clamp(1440, page.width).toInt();

    final body = StringBuffer();
    for (var i = 0; i < document.sheets.length; i++) {
      if (i > 0) {
        body.write('<w:p><w:r><w:br w:type="page"/></w:r></w:p>');
      }
      body.write(
        _renderSheet(
          document: document,
          sheet: document.sheets[i],
          contentWidth: contentWidth,
        ),
      );
    }
    if (document.sheets.isEmpty) {
      body.write('<w:p/>');
    }

    final hasHeader = style.headerStyle != ExportHeaderStyle.none;
    final headerReference =
        hasHeader ? '<w:headerReference w:type="default" r:id="rIdHeader"/>' : '';
    final sectPr = '<w:sectPr>'
        '$headerReference'
        '<w:pgSz w:w="${page.width}" w:h="${page.height}"/>'
        '<w:pgMar w:top="$topMargin" w:right="$rightMargin" '
        'w:bottom="$bottomMargin" w:left="$leftMargin" '
        'w:header="720" w:footer="720" w:gutter="0"/>'
        '</w:sectPr>';
    final documentXml = '$_xmlDeclaration\n'
        '<w:document xmlns:w="$_wNs" xmlns:r="$_rNs">'
        '<w:body>$body$sectPr</w:body>'
        '</w:document>';

    final documentRelationships = StringBuffer()
      ..write(
        '<Relationship Id="rIdStyles" '
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" '
        'Target="styles.xml"/>',
      );
    if (hasHeader) {
      documentRelationships.write(
        '<Relationship Id="rIdHeader" '
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/header" '
        'Target="header1.xml"/>',
      );
    }
    final documentRelsXml = '$_xmlDeclaration\n'
        '<Relationships xmlns="$_packageRelsNs">'
        '$documentRelationships'
        '</Relationships>';

    final contentTypes = StringBuffer()
      ..write('$_xmlDeclaration\n')
      ..write('<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">')
      ..write(
        '<Default Extension="rels" '
        'ContentType="application/vnd.openxmlformats-package.relationships+xml"/>',
      )
      ..write('<Default Extension="xml" ContentType="application/xml"/>')
      ..write('<Default Extension="png" ContentType="image/png"/>')
      ..write(
        '<Override PartName="/word/document.xml" '
        'ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>',
      )
      ..write(
        '<Override PartName="/word/styles.xml" '
        'ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>',
      );
    if (hasHeader) {
      contentTypes.write(
        '<Override PartName="/word/header1.xml" '
        'ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"/>',
      );
    }
    contentTypes.write('</Types>');

    final rootRelsXml = '$_xmlDeclaration\n'
        '<Relationships xmlns="$_packageRelsNs">'
        '<Relationship Id="rId1" '
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" '
        'Target="word/document.xml"/>'
        '</Relationships>';

    final entries = <SimpleZipEntry>[
      SimpleZipEntry(
        name: '[Content_Types].xml',
        bytes: _utf8Bytes(contentTypes.toString()),
      ),
      SimpleZipEntry(name: '_rels/.rels', bytes: _utf8Bytes(rootRelsXml)),
      SimpleZipEntry(
        name: 'word/document.xml',
        bytes: _utf8Bytes(documentXml),
      ),
      SimpleZipEntry(
        name: 'word/_rels/document.xml.rels',
        bytes: _utf8Bytes(documentRelsXml),
      ),
      SimpleZipEntry(
        name: 'word/styles.xml',
        bytes: _utf8Bytes(_buildStylesXml(style)),
      ),
    ];

    if (hasHeader) {
      final header = _buildHeaderPart(
        style: style,
        settings: settings,
        sheet: document.sheets.isNotEmpty ? document.sheets.first : null,
        leftLogoBytes: assets.leftBytes,
        rightLogoBytes: assets.rightBytes,
        headerBannerBytes: assets.headerBannerBytes,
        contentWidth: contentWidth,
      );
      entries.add(
        SimpleZipEntry(
          name: 'word/header1.xml',
          bytes: _utf8Bytes(header.xml),
        ),
      );
      entries.add(
        SimpleZipEntry(
          name: 'word/_rels/header1.xml.rels',
          bytes: _utf8Bytes(header.relsXml),
        ),
      );
      entries.addAll(header.mediaEntries);
    }

    return SimpleZipEncoder.encode(entries);
  }

  Future<Uint8List> buildDailyAttendanceDocx({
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
  }) {
    final document = ExportDocumentBuilder.buildDailyAttendanceDocument(
      settings: settings,
      pair: pair,
      attendanceMap: attendanceMap,
      customHolidays: customHolidays,
      periodStartOverride: periodStartOverride,
      periodEndOverride: periodEndOverride,
    );
    return buildDocxFromDocument(
      document: document,
      settings: settings,
      leftLogoBytes: leftLogoBytes,
      rightLogoBytes: rightLogoBytes,
      combinedHeaderBytes: combinedHeaderBytes,
      loadAssetLogos: loadAssetLogos,
    );
  }

  Future<Uint8List> buildCompiledDailyAttendanceDocx({
    required OjtSettings settings,
    required List<OjtTwoWeekPair> pairs,
    required Map<String, AttendanceEntry> attendanceMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
    Uint8List? leftLogoBytes,
    Uint8List? rightLogoBytes,
    Uint8List? combinedHeaderBytes,
    bool loadAssetLogos = true,
  }) {
    final document = ExportDocumentBuilder.buildCompiledDailyAttendanceDocument(
      settings: settings,
      pairs: pairs,
      attendanceMap: attendanceMap,
      customHolidays: customHolidays,
    );
    return buildDocxFromDocument(
      document: document,
      settings: settings,
      leftLogoBytes: leftLogoBytes,
      rightLogoBytes: rightLogoBytes,
      combinedHeaderBytes: combinedHeaderBytes,
      loadAssetLogos: loadAssetLogos,
    );
  }

  Future<Uint8List> buildWeeklyProgressDocx({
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
  }) {
    final document = ExportDocumentBuilder.buildWeeklyProgressDocument(
      settings: settings,
      week: week,
      progressMap: progressMap,
      customHolidays: customHolidays,
      periodStartOverride: periodStartOverride,
      periodEndOverride: periodEndOverride,
    );
    return buildDocxFromDocument(
      document: document,
      settings: settings,
      leftLogoBytes: leftLogoBytes,
      rightLogoBytes: rightLogoBytes,
      combinedHeaderBytes: combinedHeaderBytes,
      loadAssetLogos: loadAssetLogos,
    );
  }

  Future<Uint8List> buildCompiledWeeklyProgressDocx({
    required OjtSettings settings,
    required List<OjtWeekRange> weeks,
    required Map<String, WeeklyProgressEntry> progressMap,
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
    Uint8List? leftLogoBytes,
    Uint8List? rightLogoBytes,
    Uint8List? combinedHeaderBytes,
    bool loadAssetLogos = true,
  }) {
    final document = ExportDocumentBuilder.buildCompiledWeeklyProgressDocument(
      settings: settings,
      weeks: weeks,
      progressMap: progressMap,
      customHolidays: customHolidays,
    );
    return buildDocxFromDocument(
      document: document,
      settings: settings,
      leftLogoBytes: leftLogoBytes,
      rightLogoBytes: rightLogoBytes,
      combinedHeaderBytes: combinedHeaderBytes,
      loadAssetLogos: loadAssetLogos,
    );
  }

  static Uint8List _utf8Bytes(String value) => Uint8List.fromList(utf8.encode(value));

  static Future<Uint8List?> _tryLoadAssetOrFile(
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

  static Future<({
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

  static ({int width, int height}) _pageSizeTwips(PdfPagePreset preset) {
    return switch (preset) {
      PdfPagePreset.folio => (width: 12240, height: 18720),
      PdfPagePreset.legal => (width: 12240, height: 20160),
      PdfPagePreset.letter => (width: 12240, height: 15840),
      PdfPagePreset.a4 => (width: 11906, height: 16838),
    };
  }

  static int _marginTwips(double inches, double fallbackInches) {
    final value = inches.isFinite ? inches : fallbackInches;
    final twips = (value * 1440).round();
    return twips < 0 ? 0 : twips;
  }

  static int _scaledHalfPoints(double basePt, double scale) {
    final effectiveScale = scale.isFinite ? scale : 1.0;
    final value = (basePt * effectiveScale * 2).round();
    if (value < 10) return 10;
    if (value > 144) return 144;
    return value;
  }

  static List<int> _proportionalWidths(int totalWidth, List<double> weights) {
    if (weights.isEmpty) return const <int>[];
    var totalWeight = 0.0;
    for (final weight in weights) {
      totalWeight += (weight.isFinite && weight > 0) ? weight : 1.0;
    }
    if (totalWeight <= 0) totalWeight = weights.length.toDouble();
    final widths = <int>[];
    var used = 0;
    for (var i = 0; i < weights.length; i++) {
      final weight = (weights[i].isFinite && weights[i] > 0) ? weights[i] : 1.0;
      int width;
      if (i == weights.length - 1) {
        width = totalWidth - used;
      } else {
        width = (totalWidth * (weight / totalWeight)).round();
      }
      if (width < 1) width = 1;
      widths.add(width);
      used += width;
    }
    return widths;
  }

  static String _buildStylesXml(ExportStyle style) {
    final bodyFont = switch (style.fontFamily) {
      ExportFontFamily.classic ||
      ExportFontFamily.serif =>
        'Times New Roman',
      ExportFontFamily.sans => 'Arial',
      ExportFontFamily.mono => 'Courier New',
    };
    final size = _scaledHalfPoints(10.5, style.fontScale);
    return '$_xmlDeclaration\n'
        '<w:styles xmlns:w="$_wNs">'
        '<w:docDefaults>'
        '<w:rPrDefault><w:rPr>'
        '<w:rFonts w:ascii="$bodyFont" w:hAnsi="$bodyFont" w:cs="$bodyFont"/>'
        '<w:sz w:val="$size"/><w:szCs w:val="$size"/>'
        '</w:rPr></w:rPrDefault>'
        '<w:pPrDefault><w:pPr>'
        '<w:spacing w:before="0" w:after="40" w:line="240" w:lineRule="auto"/>'
        '</w:pPr></w:pPrDefault>'
        '</w:docDefaults>'
        '<w:style w:type="paragraph" w:default="1" w:styleId="Normal">'
        '<w:name w:val="Normal"/>'
        '<w:qFormat/>'
        '</w:style>'
        '</w:styles>';
  }

  static String _renderSheet({
    required ExportDocument document,
    required ExportSheet sheet,
    required int contentWidth,
  }) {
    final style = document.style;
    final isAttendance = document.kind == ExportReportKind.dailyAttendance ||
        (sheet.attendanceRows.isNotEmpty && sheet.progressRows.isEmpty);
    final buffer = StringBuffer();

    buffer.write(
      _paragraph(
        runs: _runText(
          sheet.documentTitle,
          bold: true,
          fontSizeHalfPoints: _scaledHalfPoints(12, style.fontScale),
        ),
        alignment: 'center',
        spaceAfterTwips: 140,
      ),
    );

    buffer.write(
      _buildTraineeNameBlock(
        sheet: sheet,
        style: style,
        contentWidth: contentWidth,
      ),
    );

    for (final field in sheet.metadataFields) {
      buffer.write(
        _buildMetadataField(
          field: field,
          style: style,
          contentWidth: contentWidth,
        ),
      );
    }

    buffer.write(
      _buildReportTable(
        sheet: sheet,
        style: style,
        isAttendance: isAttendance,
        contentWidth: contentWidth,
      ),
    );

    if (style.showTotalHoursRow && isAttendance) {
      buffer.write(_buildTotalHoursRow(sheet: sheet, style: style));
    }

    if (style.showSignatures && sheet.signatories.isNotEmpty) {
      buffer.write(
        _buildSignatoryGrid(
          sheet: sheet,
          style: style,
          contentWidth: contentWidth,
        ),
      );
    }

    if (sheet.footerNote.trim().isNotEmpty) {
      buffer.write(
        _paragraph(
          runs: _runText(
            sheet.footerNote.trim(),
            italic: true,
            fontSizeHalfPoints: _scaledHalfPoints(9, style.fontScale),
          ),
          alignment: 'center',
          spaceBeforeTwips: 100,
        ),
      );
    }

    return buffer.toString();
  }

  static String _buildTraineeNameBlock({
    required ExportSheet sheet,
    required ExportStyle style,
    required int contentWidth,
  }) {
    if (!style.showTraineeNameBlock) return '';
    final scale = style.fontScale;
    final buffer = StringBuffer();

    if (style.singleLineTraineeName) {
      final name = sheet.effectiveSingleLineName;
      buffer.write(
        _paragraph(
          runs: '${_runText(
            sheet.traineeSectionLabel,
            bold: true,
            fontSizeHalfPoints: _scaledHalfPoints(10.5, scale),
          )}'
              '${_runText('  ', fontSizeHalfPoints: _scaledHalfPoints(10.5, scale))}'
              '${_runText(
            name.isEmpty ? ' ' : name,
            bold: true,
            underline: true,
            fontSizeHalfPoints: _scaledHalfPoints(10.5, scale),
          )}',
          spaceBeforeTwips: 40,
          spaceAfterTwips: 80,
        ),
      );
      return buffer.toString();
    }

    buffer.write(
      _paragraph(
        runs: _runText(
          sheet.traineeSectionLabel,
          bold: true,
          fontSizeHalfPoints: _scaledHalfPoints(10.5, scale),
        ),
        spaceBeforeTwips: 40,
      ),
    );

    final colWidth = (contentWidth / 3).round();
    final widths = <int>[colWidth, colWidth, contentWidth - colWidth * 2];
    final names = <String>[sheet.familyName, sheet.givenName, sheet.middleName];
    final subLabels = <String>[
      sheet.familySubLabel,
      sheet.givenSubLabel,
      sheet.middleSubLabel,
    ];

    final valueCells = StringBuffer();
    final subLabelCells = StringBuffer();
    for (var i = 0; i < 3; i++) {
      valueCells.write(
        _tableCell(
          widthTwips: widths[i],
          contentXml: _paragraph(
            runs: _runText(
              names[i],
              bold: true,
              fontSizeHalfPoints: _scaledHalfPoints(10.5, scale),
            ),
            alignment: 'center',
          ),
          bordersXml: '<w:tcBorders><w:bottom w:val="single" '
              'w:sz="6" w:space="0" w:color="000000"/></w:tcBorders>',
          verticalAlign: 'bottom',
        ),
      );
      subLabelCells.write(
        _tableCell(
          widthTwips: widths[i],
          contentXml: _paragraph(
            runs: _runText(
              subLabels[i],
              fontSizeHalfPoints: _scaledHalfPoints(8.5, scale),
            ),
            alignment: 'center',
          ),
        ),
      );
    }

    buffer.write(
      _table(
        contentWidth: contentWidth,
        widths: widths,
        rowsXml: '${_tableRow(cellsXml: valueCells.toString())}'
            '${_tableRow(cellsXml: subLabelCells.toString())}',
        showBorders: false,
      ),
    );
    buffer.write(_spacerParagraph());
    return buffer.toString();
  }

  static String _buildMetadataField({
    required ExportMetadataField field,
    required ExportStyle style,
    required int contentWidth,
  }) {
    final fontSize = _scaledHalfPoints(10.5, style.fontScale);
    final int labelWidth;
    if (contentWidth <= 2880) {
      labelWidth =
          (contentWidth * 0.36).round().clamp(1, contentWidth - 1).toInt();
    } else {
      labelWidth = (contentWidth * 0.36)
          .round()
          .clamp(1440, contentWidth - 1440)
          .toInt();
    }
    final underlineBorders = '<w:tcBorders><w:bottom w:val="single" '
        'w:sz="6" w:space="0" w:color="000000"/></w:tcBorders>';

    if (field.isShortBox) {
      final remaining = contentWidth - labelWidth;
      final boxWidth = remaining > 2160 ? 2160 : remaining;
      final fillerWidth = remaining - boxWidth;
      final cells = StringBuffer()
        ..write(
          _tableCell(
            widthTwips: labelWidth,
            contentXml: _paragraph(
              runs: _runText(field.label, fontSizeHalfPoints: fontSize),
            ),
            verticalAlign: 'center',
          ),
        )
        ..write(
          _tableCell(
            widthTwips: boxWidth,
            contentXml: _paragraph(
              runs: _runText(
                field.value.isEmpty ? ' ' : field.value,
                bold: true,
                fontSizeHalfPoints: fontSize,
              ),
              alignment: 'center',
            ),
            bordersXml: '<w:tcBorders>'
                '<w:top w:val="single" w:sz="6" w:space="0" w:color="000000"/>'
                '<w:left w:val="single" w:sz="6" w:space="0" w:color="000000"/>'
                '<w:bottom w:val="single" w:sz="6" w:space="0" w:color="000000"/>'
                '<w:right w:val="single" w:sz="6" w:space="0" w:color="000000"/>'
                '</w:tcBorders>',
            verticalAlign: 'center',
          ),
        );
      final widths = <int>[labelWidth, boxWidth];
      if (fillerWidth > 0) {
        cells.write(_tableCell(widthTwips: fillerWidth, contentXml: '<w:p/>'));
        widths.add(fillerWidth);
      }
      return '${_table(
        contentWidth: contentWidth,
        widths: widths,
        rowsXml: _tableRow(cellsXml: cells.toString()),
        showBorders: false,
      )}${_spacerParagraph()}';
    }

    if (field.isRange) {
      final remaining = contentWidth - labelWidth;
      final connectorWidth =
          (remaining * 0.12).round().clamp(360, 720).toInt();
      final valueWidth = ((remaining - connectorWidth) / 2).round();
      final endWidth = remaining - connectorWidth - valueWidth;
      final cells = StringBuffer()
        ..write(
          _tableCell(
            widthTwips: labelWidth,
            contentXml: _paragraph(
              runs: _runText(field.label, fontSizeHalfPoints: fontSize),
            ),
          ),
        )
        ..write(
          _tableCell(
            widthTwips: valueWidth,
            contentXml: _paragraph(
              runs: _runText(
                field.value.isEmpty ? ' ' : field.value,
                fontSizeHalfPoints: fontSize,
              ),
              alignment: 'center',
            ),
            bordersXml: underlineBorders,
          ),
        )
        ..write(
          _tableCell(
            widthTwips: connectorWidth,
            contentXml: _paragraph(
              runs: _runText(field.rangeConnector, fontSizeHalfPoints: fontSize),
              alignment: 'center',
            ),
          ),
        )
        ..write(
          _tableCell(
            widthTwips: endWidth,
            contentXml: _paragraph(
              runs: _runText(
                field.endValue.isEmpty ? ' ' : field.endValue,
                fontSizeHalfPoints: fontSize,
              ),
              alignment: 'center',
            ),
            bordersXml: underlineBorders,
          ),
        );
      return '${_table(
        contentWidth: contentWidth,
        widths: <int>[labelWidth, valueWidth, connectorWidth, endWidth],
        rowsXml: _tableRow(cellsXml: cells.toString()),
        showBorders: false,
      )}${_spacerParagraph()}';
    }

    final remaining = contentWidth - labelWidth;
    final cells = StringBuffer()
      ..write(
        _tableCell(
          widthTwips: labelWidth,
          contentXml: _paragraph(
            runs: _runText(field.label, fontSizeHalfPoints: fontSize),
          ),
        ),
      )
      ..write(
        _tableCell(
          widthTwips: remaining,
          contentXml: _paragraph(
            runs: _runText(
              field.value.isEmpty ? ' ' : field.value,
              fontSizeHalfPoints: fontSize,
            ),
            alignment: 'center',
          ),
          bordersXml: underlineBorders,
        ),
      );
    return '${_table(
      contentWidth: contentWidth,
      widths: <int>[labelWidth, remaining],
      rowsXml: _tableRow(cellsXml: cells.toString()),
      showBorders: false,
    )}${_spacerParagraph()}';
  }

  static String _buildReportTable({
    required ExportSheet sheet,
    required ExportStyle style,
    required bool isAttendance,
    required int contentWidth,
  }) {
    final defaultHeaders = isAttendance
        ? ExportDocumentBuilder.defaultAttendanceHeaders
        : ExportDocumentBuilder.defaultProgressHeaders;
    final defaultWeights = isAttendance
        ? ExportDocumentBuilder.defaultAttendanceColumnWeights
        : ExportDocumentBuilder.defaultProgressColumnWeights;
    final configuredHeaders =
        sheet.tableHeaders.isNotEmpty ? sheet.tableHeaders : defaultHeaders;
    final columnCount = configuredHeaders.length < 4 ? 4 : configuredHeaders.length;
    final headers = List<String>.generate(columnCount, (i) {
      if (i < configuredHeaders.length) return configuredHeaders[i];
      if (i < defaultHeaders.length) return defaultHeaders[i];
      return '';
    });

    final styleWeights = style.columnFlexWeights;
    final weights = List<double>.generate(columnCount, (i) {
      if (i < styleWeights.length &&
          styleWeights[i].isFinite &&
          styleWeights[i] > 0) {
        return styleWeights[i];
      }
      if (i < defaultWeights.length) return defaultWeights[i];
      return 1.0;
    });
    final widths = _proportionalWidths(contentWidth, weights);

    final headerCells = StringBuffer();
    for (var i = 0; i < columnCount; i++) {
      headerCells.write(
        _tableCell(
          widthTwips: widths[i],
          contentXml: _paragraph(
            runs: _runText(
              headers[i],
              bold: true,
              fontSizeHalfPoints: _scaledHalfPoints(10.5, style.fontScale),
            ),
            alignment: 'center',
          ),
          verticalAlign: 'center',
        ),
      );
    }
    final headerHeight =
        (style.rowDensity.attendanceRowHeight * 20).round().clamp(240, 1200).toInt();
    final rows = StringBuffer()
      ..write(
        _tableRow(
          cellsXml: headerCells.toString(),
          header: true,
          heightTwips: headerHeight,
        ),
      );

    if (isAttendance) {
      final rowHeight = (style.rowDensity.attendanceRowHeight * 20)
          .round()
          .clamp(240, 1600)
          .toInt();
      for (final row in sheet.attendanceRows) {
        final cells = StringBuffer();
        for (var i = 0; i < columnCount; i++) {
          var text = '';
          var alignment = 'left';
          if (!row.isBlankSeparator) {
            switch (i) {
              case 0:
                text = row.dateText;
                alignment = 'left';
                break;
              case 1:
                text = row.timeInText;
                alignment = 'center';
                break;
              case 2:
                text = row.timeOutText;
                alignment = 'center';
                break;
              case 3:
                text = row.hoursText;
                alignment = 'center';
                break;
            }
          }
          cells.write(
            _tableCell(
              widthTwips: widths[i],
              contentXml: _paragraph(
                runs: text.isEmpty
                    ? ''
                    : _runText(
                        text,
                        fontSizeHalfPoints: _scaledHalfPoints(10, style.fontScale),
                      ),
                alignment: alignment,
              ),
              verticalAlign: 'center',
            ),
          );
        }
        rows.write(_tableRow(cellsXml: cells.toString(), heightTwips: rowHeight));
      }
    } else {
      final rowHeight = (style.rowDensity.progressRowMinHeight * 20)
          .round()
          .clamp(400, 3000)
          .toInt();
      for (final row in sheet.progressRows) {
        final cells = StringBuffer();
        for (var i = 0; i < columnCount; i++) {
          String contentXml;
          if (row.isBlankRow) {
            contentXml = '<w:p/>';
          } else {
            switch (i) {
              case 0:
                contentXml = _paragraph(
                  runs: row.dateText.isEmpty
                      ? ''
                      : _runText(
                          row.dateText,
                          fontSizeHalfPoints:
                              _scaledHalfPoints(9.5, style.fontScale),
                        ),
                  alignment: 'center',
                );
                break;
              case 1:
                contentXml = _buildStringListParagraphs(
                  row.duties,
                  bullet: row.bulletDuties,
                  style: style,
                );
                break;
              case 2:
                contentXml = _buildStringListParagraphs(
                  row.problems,
                  bullet: row.bulletProblems,
                  style: style,
                );
                break;
              case 3:
                contentXml = _paragraph(
                  runs: row.remarks.isEmpty
                      ? ''
                      : _runText(
                          row.remarks,
                          fontSizeHalfPoints:
                              _scaledHalfPoints(9.5, style.fontScale),
                        ),
                );
                break;
              default:
                contentXml = '<w:p/>';
                break;
            }
          }
          cells.write(
            _tableCell(
              widthTwips: widths[i],
              contentXml: contentXml,
              verticalAlign: i == 0 ? 'center' : 'top',
            ),
          );
        }
        rows.write(_tableRow(cellsXml: cells.toString(), heightTwips: rowHeight));
      }
    }

    return '${_table(
      contentWidth: contentWidth,
      widths: widths,
      rowsXml: rows.toString(),
      showBorders: style.showTableBorders,
    )}${_spacerParagraph()}';
  }

  static String _buildStringListParagraphs(
    List<String> items, {
    required bool bullet,
    required ExportStyle style,
  }) {
    final cleaned = items
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
    if (cleaned.isEmpty) return '<w:p/>';
    final buffer = StringBuffer();
    final fontSize = _scaledHalfPoints(9.5, style.fontScale);
    for (final item in cleaned) {
      final text = bullet ? '\u2022 $item' : item;
      buffer.write(
        _paragraph(
          runs: _runText(text, fontSizeHalfPoints: fontSize),
          spaceAfterTwips: 30,
        ),
      );
    }
    return buffer.toString();
  }

  static String _buildTotalHoursRow({
    required ExportSheet sheet,
    required ExportStyle style,
  }) {
    final labelRun = _runText(
      sheet.totalHoursLabel,
      fontSizeHalfPoints: _scaledHalfPoints(10.5, style.fontScale),
    );
    final gapRun = _runText(
      '  ',
      fontSizeHalfPoints: _scaledHalfPoints(10.5, style.fontScale),
    );
    final value = sheet.effectiveTotalHoursText;
    final valueRun = _runText(
      value.isEmpty ? ' ' : value,
      bold: true,
      underline: true,
      fontSizeHalfPoints: _scaledHalfPoints(10.5, style.fontScale),
    );
    final unit = sheet.totalHoursUnit.trim();
    final unitRun = unit.isEmpty
        ? ''
        : _runText(
            ' $unit',
            fontSizeHalfPoints: _scaledHalfPoints(10, style.fontScale),
          );
    return _paragraph(
      runs: '$labelRun$gapRun$valueRun$unitRun',
      spaceBeforeTwips: 100,
      spaceAfterTwips: 140,
    );
  }

  static String _buildSignatoryGrid({
    required ExportSheet sheet,
    required ExportStyle style,
    required int contentWidth,
  }) {
    final signatories = sheet.signatories;
    if (signatories.isEmpty) return '';
    final count = signatories.length;
    final baseWidth = contentWidth ~/ count;
    final widths = List<int>.generate(
      count,
      (i) => i == count - 1 ? contentWidth - baseWidth * (count - 1) : baseWidth,
    );
    final scale = style.fontScale;
    final cells = StringBuffer();
    for (var i = 0; i < count; i++) {
      final sig = signatories[i];
      final paragraphs = StringBuffer()
        ..write(
          _paragraph(
            runs: _runText(
              sig.heading,
              fontSizeHalfPoints: _scaledHalfPoints(10.5, scale),
            ),
          ),
        )
        ..write(_paragraph(runs: '', spaceBeforeTwips: 420))
        ..write(
          _paragraph(
            runs: _runText(
              sig.name.isEmpty ? ' ' : sig.name,
              bold: true,
              underline: true,
              fontSizeHalfPoints: _scaledHalfPoints(10, scale),
            ),
            alignment: 'center',
            spaceAfterTwips: 30,
          ),
        )
        ..write(
          _paragraph(
            runs: _runText(
              sig.roleLabel,
              fontSizeHalfPoints: _scaledHalfPoints(10, scale),
            ),
            alignment: 'center',
            spaceAfterTwips: sig.subLabel.trim().isEmpty ? 0 : 20,
          ),
        );
      if (sig.subLabel.trim().isNotEmpty) {
        paragraphs.write(
          _paragraph(
            runs: _runText(
              sig.subLabel,
              fontSizeHalfPoints: _scaledHalfPoints(8.5, scale),
            ),
            alignment: 'center',
          ),
        );
      }
      cells.write(
        _tableCell(
          widthTwips: widths[i],
          contentXml: paragraphs.toString(),
          verticalAlign: 'top',
        ),
      );
    }
    return _table(
      contentWidth: contentWidth,
      widths: widths,
      rowsXml: _tableRow(cellsXml: cells.toString()),
      showBorders: false,
    );
  }

  static ({
    String xml,
    String relsXml,
    List<SimpleZipEntry> mediaEntries,
  }) _buildHeaderPart({
    required ExportStyle style,
    required OjtSettings settings,
    required ExportSheet? sheet,
    required Uint8List? leftLogoBytes,
    required Uint8List? rightLogoBytes,
    required Uint8List? headerBannerBytes,
    required int contentWidth,
  }) {
    final allowBanner = style.headerStyle == ExportHeaderStyle.officialBanner;
    final allowLogos = style.headerStyle == ExportHeaderStyle.officialBanner ||
        style.headerStyle == ExportHeaderStyle.customSchoolHeader;
    final left = allowLogos
        ? _prepareHeaderImage(
            drawingId: 1,
            relId: 'rIdLeftLogo',
            mediaFileName: 'left_logo.png',
            bytes: leftLogoBytes,
            displayName: 'Left Logo',
            maxWidthInches: 1.03,
            maxHeightInches: 0.97,
          )
        : null;
    final banner = allowBanner
        ? _prepareHeaderImage(
            drawingId: 2,
            relId: 'rIdHeaderBanner',
            mediaFileName: 'header_banner.png',
            bytes: headerBannerBytes,
            displayName: 'Header Banner',
            maxWidthInches: 5.23,
            maxHeightInches: 1.23,
          )
        : null;
    final right = allowLogos
        ? _prepareHeaderImage(
            drawingId: 3,
            relId: 'rIdRightLogo',
            mediaFileName: 'right_logo.png',
            bytes: rightLogoBytes,
            displayName: 'Right Logo',
            maxWidthInches: 0.85,
            maxHeightInches: 0.85,
          )
        : null;

    final rels = <String>[];
    final mediaEntries = <SimpleZipEntry>[];
    for (final prepared in <({
      String runXml,
      String relationshipXml,
      SimpleZipEntry mediaEntry,
    })?>[left, banner, right]) {
      if (prepared != null) {
        rels.add(prepared.relationshipXml);
        mediaEntries.add(prepared.mediaEntry);
      }
    }

    final institutionName = sheet?.institutionName ?? settings.institutionName;
    final institutionAddress =
        sheet?.institutionAddress ?? settings.institutionAddress;
    final collegeName = sheet?.collegeName ?? settings.collegeName;
    final scale = style.fontScale;

    String institutionParagraphs() {
      final buffer = StringBuffer()
        ..write(
          _paragraph(
            runs: _runText(
              institutionName,
              bold: true,
              fontSizeHalfPoints: _scaledHalfPoints(11, scale),
            ),
            alignment: 'center',
            spaceAfterTwips: 20,
          ),
        )
        ..write(
          _paragraph(
            runs: _runText(
              institutionAddress,
              fontSizeHalfPoints: _scaledHalfPoints(9.5, scale),
            ),
            alignment: 'center',
            spaceAfterTwips: 20,
          ),
        )
        ..write(
          _paragraph(
            runs: _runText(
              collegeName,
              bold: true,
              fontSizeHalfPoints: _scaledHalfPoints(9.5, scale),
            ),
            alignment: 'center',
            spaceAfterTwips: 40,
          ),
        );
      return buffer.toString();
    }

    final content = StringBuffer();
    switch (style.headerStyle) {
      case ExportHeaderStyle.officialBanner:
        final drawingRuns = <String>[
          if (left != null) left.runXml,
          if (banner != null) banner.runXml,
          if (right != null) right.runXml,
        ];
        if (drawingRuns.isNotEmpty) {
          content.write(
            _paragraph(
              runs: drawingRuns.join(
                _runText('  ', fontSizeHalfPoints: _scaledHalfPoints(9, scale)),
              ),
              alignment: 'center',
              spaceAfterTwips: 40,
            ),
          );
          if (banner == null) {
            content.write(institutionParagraphs());
          }
        } else {
          content.write(institutionParagraphs());
        }
        break;
      case ExportHeaderStyle.customSchoolHeader:
        final leftRun = left?.runXml;
        final rightRun = right?.runXml;
        if (leftRun != null || rightRun != null) {
          final sideWidth =
              (contentWidth * 0.16).round().clamp(900, 1800).toInt();
          final middleWidth = contentWidth - sideWidth * 2;
          final cells = StringBuffer()
            ..write(
              _tableCell(
                widthTwips: sideWidth,
                contentXml: leftRun != null
                    ? _paragraph(runs: leftRun, alignment: 'center')
                    : '<w:p/>',
                verticalAlign: 'center',
              ),
            )
            ..write(
              _tableCell(
                widthTwips: middleWidth,
                contentXml: institutionParagraphs(),
                verticalAlign: 'center',
              ),
            )
            ..write(
              _tableCell(
                widthTwips: sideWidth,
                contentXml: rightRun != null
                    ? _paragraph(runs: rightRun, alignment: 'center')
                    : '<w:p/>',
                verticalAlign: 'center',
              ),
            );
          content.write(
            _table(
              contentWidth: contentWidth,
              widths: <int>[sideWidth, middleWidth, sideWidth],
              rowsXml: _tableRow(cellsXml: cells.toString()),
              showBorders: false,
            ),
          );
        } else {
          content.write(institutionParagraphs());
        }
        break;
      case ExportHeaderStyle.textOnlyHeader:
        content.write(institutionParagraphs());
        break;
      case ExportHeaderStyle.none:
        break;
    }

    final headerXml = '$_xmlDeclaration\n'
        '<w:hdr xmlns:w="$_wNs" xmlns:r="$_rNs" '
        'xmlns:wp="$_wpNs" xmlns:a="$_aNs" xmlns:pic="$_picNs">'
        '$content'
        '</w:hdr>';
    final relsXml = '$_xmlDeclaration\n'
        '<Relationships xmlns="$_packageRelsNs">'
        '${rels.join()}'
        '</Relationships>';
    return (xml: headerXml, relsXml: relsXml, mediaEntries: mediaEntries);
  }

  static ({
    String runXml,
    String relationshipXml,
    SimpleZipEntry mediaEntry,
  })? _prepareHeaderImage({
    required int drawingId,
    required String relId,
    required String mediaFileName,
    required Uint8List? bytes,
    required String displayName,
    required double maxWidthInches,
    required double maxHeightInches,
  }) {
    if (bytes == null || bytes.isEmpty) return null;
    final dims = readPngDimensions(bytes);
    final pixW = (dims?.width ?? 1).toDouble();
    final pixH = (dims?.height ?? 1).toDouble();
    const emuPerInch = 914400.0;
    final maxW = maxWidthInches * emuPerInch;
    final maxH = maxHeightInches * emuPerInch;
    final aspect = pixW > 0 && pixH > 0 ? pixW / pixH : 1.0;
    var cx = maxW;
    var cy = cx / aspect;
    if (cy > maxH) {
      cy = maxH;
      cx = cy * aspect;
    }
    final cxEmu = cx.round() < 1 ? 1 : cx.round();
    final cyEmu = cy.round() < 1 ? 1 : cy.round();
    final escapedDisplayName = sanitizeXmlText(displayName);
    final runXml = '<w:r><w:drawing>'
        '<wp:inline distT="0" distB="0" distL="0" distR="0">'
        '<wp:extent cx="$cxEmu" cy="$cyEmu"/>'
        '<wp:effectExtent l="0" t="0" r="0" b="0"/>'
        '<wp:docPr id="$drawingId" name="$escapedDisplayName"/>'
        '<wp:cNvGraphicFramePr><a:graphicFrameLocks noChangeAspect="1"/>'
        '</wp:cNvGraphicFramePr>'
        '<a:graphic>'
        '<a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
        '<pic:pic>'
        '<pic:nvPicPr><pic:cNvPr id="$drawingId" name="$mediaFileName"/>'
        '<pic:cNvPicPr/></pic:nvPicPr>'
        '<pic:blipFill><a:blip r:embed="$relId"/>'
        '<a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
        '<pic:spPr><a:xfrm><a:off x="0" y="0"/>'
        '<a:ext cx="$cxEmu" cy="$cyEmu"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr>'
        '</pic:pic>'
        '</a:graphicData>'
        '</a:graphic>'
        '</wp:inline></w:drawing></w:r>';
    final relationshipXml = '<Relationship Id="$relId" '
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" '
        'Target="media/$mediaFileName"/>';
    final mediaEntry = SimpleZipEntry(
      name: 'word/media/$mediaFileName',
      bytes: Uint8List.fromList(bytes),
      compress: false,
    );
    return (
      runXml: runXml,
      relationshipXml: relationshipXml,
      mediaEntry: mediaEntry,
    );
  }

  static String _table({
    required int contentWidth,
    required List<int> widths,
    required String rowsXml,
    required bool showBorders,
  }) {
    final grid = StringBuffer();
    for (final width in widths) {
      grid.write('<w:gridCol w:w="$width"/>');
    }
    return '<w:tbl>'
        '<w:tblPr>'
        '<w:tblW w:w="$contentWidth" w:type="dxa"/>'
        '${_tableBorders(showBorders)}'
        '<w:tblLayout w:type="fixed"/>'
        '<w:tblCellMar>'
        '<w:top w:w="0" w:type="dxa"/>'
        '<w:left w:w="80" w:type="dxa"/>'
        '<w:bottom w:w="0" w:type="dxa"/>'
        '<w:right w:w="80" w:type="dxa"/>'
        '</w:tblCellMar>'
        '</w:tblPr>'
        '<w:tblGrid>$grid</w:tblGrid>'
        '$rowsXml'
        '</w:tbl>';
  }

  static String _tableBorders(bool show) {
    if (show) {
      return '<w:tblBorders>'
          '<w:top w:val="single" w:sz="4" w:space="0" w:color="000000"/>'
          '<w:left w:val="single" w:sz="4" w:space="0" w:color="000000"/>'
          '<w:bottom w:val="single" w:sz="4" w:space="0" w:color="000000"/>'
          '<w:right w:val="single" w:sz="4" w:space="0" w:color="000000"/>'
          '<w:insideH w:val="single" w:sz="4" w:space="0" w:color="000000"/>'
          '<w:insideV w:val="single" w:sz="4" w:space="0" w:color="000000"/>'
          '</w:tblBorders>';
    }
    return '<w:tblBorders>'
        '<w:top w:val="nil"/>'
        '<w:left w:val="nil"/>'
        '<w:bottom w:val="nil"/>'
        '<w:right w:val="nil"/>'
        '<w:insideH w:val="nil"/>'
        '<w:insideV w:val="nil"/>'
        '</w:tblBorders>';
  }

  static String _tableRow({
    required String cellsXml,
    bool header = false,
    int? heightTwips,
  }) {
    final trPr = StringBuffer();
    if (heightTwips != null) {
      trPr.write('<w:trHeight w:val="$heightTwips" w:hRule="atLeast"/>');
    }
    if (header) {
      trPr.write('<w:tblHeader/>');
    }
    final trPrXml = trPr.isEmpty ? '' : '<w:trPr>$trPr</w:trPr>';
    return '<w:tr>$trPrXml$cellsXml</w:tr>';
  }

  static String _tableCell({
    required int widthTwips,
    required String contentXml,
    String? bordersXml,
    String? verticalAlign,
  }) {
    final tcPr = StringBuffer()
      ..write('<w:tcW w:w="$widthTwips" w:type="dxa"/>');
    if (bordersXml != null) tcPr.write(bordersXml);
    if (verticalAlign != null) {
      tcPr.write('<w:vAlign w:val="$verticalAlign"/>');
    }
    final content = contentXml.isEmpty ? '<w:p/>' : contentXml;
    return '<w:tc><w:tcPr>$tcPr</w:tcPr>$content</w:tc>';
  }

  static String _paragraph({
    required String runs,
    String alignment = 'left',
    int? spaceBeforeTwips,
    int? spaceAfterTwips,
    int? lineTwips,
    String lineRule = 'auto',
  }) {
    final pPr = StringBuffer();
    if (spaceBeforeTwips != null ||
        spaceAfterTwips != null ||
        lineTwips != null) {
      pPr.write('<w:spacing');
      if (spaceBeforeTwips != null) {
        pPr.write(' w:before="$spaceBeforeTwips"');
      }
      if (spaceAfterTwips != null) {
        pPr.write(' w:after="$spaceAfterTwips"');
      }
      if (lineTwips != null) {
        pPr.write(' w:line="$lineTwips" w:lineRule="$lineRule"');
      }
      pPr.write('/>');
    }
    if (alignment.isNotEmpty) {
      pPr.write('<w:jc w:val="$alignment"/>');
    }
    final pPrXml = pPr.isEmpty ? '' : '<w:pPr>$pPr</w:pPr>';
    return '<w:p>$pPrXml$runs</w:p>';
  }

  static String _spacerParagraph() {
    return '<w:p><w:pPr>'
        '<w:spacing w:before="0" w:after="0" w:line="20" w:lineRule="exact"/>'
        '<w:rPr><w:sz w:val="2"/><w:szCs w:val="2"/></w:rPr>'
        '</w:pPr></w:p>';
  }

  static String _runText(
    String text, {
    bool bold = false,
    bool italic = false,
    bool underline = false,
    int? fontSizeHalfPoints,
  }) {
    final rPr = StringBuffer();
    if (bold) rPr.write('<w:b/><w:bCs/>');
    if (italic) rPr.write('<w:i/><w:iCs/>');
    if (fontSizeHalfPoints != null) {
      rPr.write(
        '<w:sz w:val="$fontSizeHalfPoints"/>'
        '<w:szCs w:val="$fontSizeHalfPoints"/>',
      );
    }
    if (underline) rPr.write('<w:u w:val="single"/>');
    final rPrXml = rPr.isEmpty ? '' : '<w:rPr>$rPr</w:rPr>';
    final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = normalized.split('\n');
    final content = StringBuffer();
    for (var i = 0; i < lines.length; i++) {
      if (i > 0) content.write('<w:br/>');
      content.write(
        '<w:t xml:space="preserve">${sanitizeXmlText(lines[i])}</w:t>',
      );
    }
    return '<w:r>$rPrXml$content</w:r>';
  }
}
