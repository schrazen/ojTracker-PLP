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
import '../../domain/services/export_list_text.dart';
import '../../domain/services/week_organizer.dart';
import 'simple_zip_encoder.dart';

/// Generates fully editable Microsoft Word (`.docx`) OpenXML documents from
/// any [ExportDocument] with zero external dependencies.
///
/// The output mirrors [PdfExportService]'s layout. All formatting lives in named
/// Word styles, lists are real Word lists, and every sheet is its own section
/// with its own header, so the file stays easy to edit in Word or Google Docs.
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

  /// Reads pixel `(width, height)` from a JPEG's start-of-frame marker, or null
  /// if [bytes] is not a readable JPEG.
  static ({int width, int height})? readJpegDimensions(Uint8List bytes) {
    if (bytes.length < 4 || bytes[0] != 0xFF || bytes[1] != 0xD8) return null;
    var offset = 2;
    while (offset + 9 < bytes.length) {
      if (bytes[offset] != 0xFF) return null;
      final marker = bytes[offset + 1];
      if (marker == 0xFF) {
        offset += 1;
        continue;
      }
      // Standalone markers carry no length.
      if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD8)) {
        offset += 2;
        continue;
      }
      if (marker == 0xD9 || marker == 0xDA) return null;
      final isStartOfFrame = marker >= 0xC0 &&
          marker <= 0xCF &&
          marker != 0xC4 &&
          marker != 0xC8 &&
          marker != 0xCC;
      if (isStartOfFrame) {
        final height = (bytes[offset + 5] << 8) | bytes[offset + 6];
        final width = (bytes[offset + 7] << 8) | bytes[offset + 8];
        if (width == 0 || height == 0) return null;
        return (width: width, height: height);
      }
      final length = (bytes[offset + 2] << 8) | bytes[offset + 3];
      if (length < 2) return null;
      offset += 2 + length;
    }
    return null;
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
    final sideMargin = _marginTwips(style.horizontalMarginInches, 1.0);
    final edgeMargin = _marginTwips(style.verticalMarginInches, 0.45);
    final contentWidth =
        (page.width - sideMargin * 2).clamp(1440, page.width).toInt();

    final headers = _HeaderParts();
    final hasHeader = style.headerStyle != ExportHeaderStyle.none;

    String sectionXml(ExportSheet? sheet) {
      final reference = hasHeader
          ? headers.referenceFor(
              _buildHeader(
                style: style,
                settings: settings,
                sheet: sheet,
                leftLogo: _HeaderImage.tryRead('left_logo', assets.leftBytes),
                rightLogo:
                    _HeaderImage.tryRead('right_logo', assets.rightBytes),
                banner: _HeaderImage.tryRead(
                  'header_banner',
                  assets.headerBannerBytes,
                ),
                contentWidth: contentWidth,
              ),
            )
          : '';
      return '<w:sectPr>'
          '$reference'
          '<w:type w:val="nextPage"/>'
          '<w:pgSz w:w="${page.width}" w:h="${page.height}"/>'
          '<w:pgMar w:top="$edgeMargin" w:right="$sideMargin" '
          'w:bottom="$edgeMargin" w:left="$sideMargin" '
          'w:header="$edgeMargin" w:footer="$edgeMargin" w:gutter="0"/>'
          '</w:sectPr>';
    }

    final body = StringBuffer();
    for (var i = 0; i < document.sheets.length; i++) {
      final sheet = document.sheets[i];
      body.write(
        _renderSheet(
          document: document,
          sheet: sheet,
          contentWidth: contentWidth,
        ),
      );
      // Word requires a paragraph after a table, and a section's settings live
      // in its last paragraph; the final section's settings close the body.
      final isLast = i == document.sheets.length - 1;
      body.write(_gap(1, sectionXml: isLast ? null : sectionXml(sheet)));
    }
    if (document.sheets.isEmpty) body.write('<w:p/>');
    body.write(
      sectionXml(document.sheets.isEmpty ? null : document.sheets.last),
    );

    final documentXml = '$_xmlDeclaration\n'
        '<w:document xmlns:w="$_wNs" xmlns:r="$_rNs">'
        '<w:body>$body</w:body>'
        '</w:document>';

    const officeRels =
        'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
    const wordTypes =
        'application/vnd.openxmlformats-officedocument.wordprocessingml';
    final documentRelsXml = '$_xmlDeclaration\n'
        '<Relationships xmlns="$_packageRelsNs">'
        '<Relationship Id="rIdStyles" Type="$officeRels/styles" Target="styles.xml"/>'
        '<Relationship Id="rIdNumbering" Type="$officeRels/numbering" Target="numbering.xml"/>'
        '<Relationship Id="rIdSettings" Type="$officeRels/settings" Target="settings.xml"/>'
        '${headers.documentRelationships(officeRels)}'
        '</Relationships>';

    final contentTypesXml = '$_xmlDeclaration\n'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Default Extension="png" ContentType="image/png"/>'
        '<Default Extension="jpg" ContentType="image/jpeg"/>'
        '<Override PartName="/word/document.xml" ContentType="$wordTypes.document.main+xml"/>'
        '<Override PartName="/word/styles.xml" ContentType="$wordTypes.styles+xml"/>'
        '<Override PartName="/word/numbering.xml" ContentType="$wordTypes.numbering+xml"/>'
        '<Override PartName="/word/settings.xml" ContentType="$wordTypes.settings+xml"/>'
        '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>'
        '${headers.contentTypes(wordTypes)}'
        '</Types>';

    final rootRelsXml = '$_xmlDeclaration\n'
        '<Relationships xmlns="$_packageRelsNs">'
        '<Relationship Id="rId1" Type="$officeRels/officeDocument" Target="word/document.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>'
        '</Relationships>';

    final title = document.sheets.isEmpty
        ? document.suggestedFileBaseName
        : document.sheets.first.documentTitle;
    final coreXml = '$_xmlDeclaration\n'
        '<cp:coreProperties '
        'xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" '
        'xmlns:dc="http://purl.org/dc/elements/1.1/">'
        '<dc:title>${sanitizeXmlText(title.replaceAll('\n', ' '))}</dc:title>'
        '</cp:coreProperties>';

    return SimpleZipEncoder.encode(<SimpleZipEntry>[
      _xmlEntry('[Content_Types].xml', contentTypesXml),
      _xmlEntry('_rels/.rels', rootRelsXml),
      _xmlEntry('docProps/core.xml', coreXml),
      _xmlEntry('word/document.xml', documentXml),
      _xmlEntry('word/_rels/document.xml.rels', documentRelsXml),
      _xmlEntry(
        'word/styles.xml',
        _buildStylesXml(
          style,
          isProgress: document.kind == ExportReportKind.weeklyProgress,
        ),
      ),
      _xmlEntry('word/numbering.xml', _buildNumberingXml()),
      _xmlEntry('word/settings.xml', _buildSettingsXml()),
      ...headers.entries(),
    ]);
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

  static SimpleZipEntry _xmlEntry(String name, String xml) => SimpleZipEntry(
        name: name,
        bytes: Uint8List.fromList(utf8.encode(xml)),
      );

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

  static Future<
      ({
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

  // ---------------------------------------------------------------------------
  // Document-wide parts
  // ---------------------------------------------------------------------------

  /// Named styles mirroring the PDF's fonts and sizes. Changing one in Word
  /// (for example "OJT Table Text") restyles every matching line at once.
  static String _buildStylesXml(ExportStyle style, {required bool isProgress}) {
    final (primary, secondary) = switch (style.fontFamily) {
      ExportFontFamily.classic => ('Arial', 'Times New Roman'),
      ExportFontFamily.sans => ('Arial', 'Arial'),
      ExportFontFamily.serif => ('Times New Roman', 'Times New Roman'),
      ExportFontFamily.mono => ('Courier New', 'Courier New'),
    };

    String fonts(String name) =>
        '<w:rFonts w:ascii="$name" w:hAnsi="$name" w:eastAsia="$name" w:cs="$name"/>';
    String size(double points) {
      final value = _scaledHalfPoints(points, style.fontScale);
      return '<w:sz w:val="$value"/><w:szCs w:val="$value"/>';
    }

    String paragraphStyle(
      String id,
      String name, {
      String basedOn = 'Normal',
      String pPr = '',
      String? font,
      bool bold = false,
      double? points,
    }) {
      final rPr = '${font == null ? '' : fonts(font)}'
          '${bold ? '<w:b/><w:bCs/>' : ''}'
          '${points == null ? '' : size(points)}';
      return '<w:style w:type="paragraph" w:customStyle="1" w:styleId="$id">'
          '<w:name w:val="$name"/>'
          '<w:basedOn w:val="$basedOn"/>'
          '<w:qFormat/>'
          '${pPr.isEmpty ? '' : '<w:pPr>$pPr</w:pPr>'}'
          '${rPr.isEmpty ? '' : '<w:rPr>$rPr</w:rPr>'}'
          '</w:style>';
    }

    const centered = '<w:jc w:val="center"/>';
    return '$_xmlDeclaration\n'
        '<w:styles xmlns:w="$_wNs">'
        '<w:docDefaults>'
        '<w:rPrDefault><w:rPr>${fonts(primary)}${size(10.5)}'
        '<w:lang w:val="en-US"/></w:rPr></w:rPrDefault>'
        '<w:pPrDefault><w:pPr>'
        '<w:spacing w:before="0" w:after="0" w:line="240" w:lineRule="auto"/>'
        '</w:pPr></w:pPrDefault>'
        '</w:docDefaults>'
        '<w:style w:type="paragraph" w:default="1" w:styleId="Normal">'
        '<w:name w:val="Normal"/><w:qFormat/></w:style>'
        '<w:style w:type="table" w:default="1" w:styleId="TableNormal">'
        '<w:name w:val="Normal Table"/><w:uiPriority w:val="99"/>'
        '<w:semiHidden/><w:unhideWhenUsed/>'
        '<w:tblPr><w:tblInd w:w="0" w:type="dxa"/><w:tblCellMar>'
        '<w:top w:w="0" w:type="dxa"/><w:left w:w="0" w:type="dxa"/>'
        '<w:bottom w:w="0" w:type="dxa"/><w:right w:w="0" w:type="dxa"/>'
        '</w:tblCellMar></w:tblPr></w:style>'
        '${paragraphStyle('OjtSchoolName', 'OJT School Name', pPr: '<w:spacing w:after="40"/>$centered', bold: true, points: 10.5)}'
        '${paragraphStyle('OjtSchoolLine', 'OJT School Line', pPr: '<w:spacing w:after="40"/>$centered', points: 9.5)}'
        '${paragraphStyle('OjtSchoolCollege', 'OJT School College', basedOn: 'OjtSchoolLine', bold: true)}'
        '${paragraphStyle('OjtTitle', 'OJT Title', pPr: '<w:keepNext/><w:spacing w:after="200"/>$centered<w:outlineLvl w:val="0"/>', bold: true, points: isProgress ? 12.5 : 12)}'
        '${paragraphStyle('OjtLabel', 'OJT Label', pPr: '<w:spacing w:before="80" w:after="30"/>')}'
        '${paragraphStyle('OjtLabelStrong', 'OJT Label Strong', basedOn: 'OjtLabel', bold: true)}'
        '${paragraphStyle('OjtValue', 'OJT Value', basedOn: 'OjtLabel', pPr: centered)}'
        '${paragraphStyle('OjtTraineeName', 'OJT Trainee Name', basedOn: 'OjtValue', font: secondary, bold: true)}'
        '${paragraphStyle('OjtCaption', 'OJT Caption', pPr: '<w:spacing w:before="20"/>$centered', points: 8.5)}'
        '${paragraphStyle('OjtTableHead', 'OJT Table Head', pPr: '<w:keepNext/><w:spacing w:before="80" w:after="80"/>$centered', bold: true)}'
        '${paragraphStyle('OjtTableText', 'OJT Table Text', font: isProgress ? primary : secondary, points: isProgress ? 9.5 : 10)}'
        '${paragraphStyle('OjtTableCentered', 'OJT Table Centered', basedOn: 'OjtTableText', pPr: centered)}'
        '${paragraphStyle('OjtTableList', 'OJT Table List', basedOn: 'OjtTableText', pPr: '<w:numPr><w:ilvl w:val="0"/><w:numId w:val="1"/></w:numPr><w:spacing w:after="40"/><w:ind w:left="180" w:hanging="180"/>')}'
        '${paragraphStyle('OjtTotal', 'OJT Total', basedOn: 'OjtTraineeName')}'
        '${paragraphStyle('OjtTotalUnit', 'OJT Total Unit', basedOn: 'OjtLabel', pPr: '<w:jc w:val="right"/>', points: 10)}'
        '${paragraphStyle('OjtSignHeading', 'OJT Sign Heading', pPr: '<w:keepNext/><w:spacing w:after="480"/>')}'
        '${paragraphStyle('OjtSignName', 'OJT Sign Name', pPr: '<w:keepNext/><w:pBdr><w:bottom w:val="single" w:sz="6" w:space="2" w:color="000000"/></w:pBdr>$centered', bold: true, points: 10)}'
        '${paragraphStyle('OjtSignRole', 'OJT Sign Role', pPr: '<w:keepLines/><w:spacing w:before="60"/>$centered', points: 10)}'
        '${paragraphStyle('OjtFooterNote', 'OJT Footer Note', pPr: '<w:spacing w:before="280"/>', points: 9)}'
        '</w:styles>';
  }

  static String _buildNumberingXml() => '$_xmlDeclaration\n'
      '<w:numbering xmlns:w="$_wNs">'
      '<w:abstractNum w:abstractNumId="0">'
      '<w:multiLevelType w:val="hybridMultilevel"/>'
      '<w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="bullet"/>'
      '<w:lvlText w:val="${ExportListText.bullet}"/><w:lvlJc w:val="left"/>'
      '<w:pPr><w:ind w:left="180" w:hanging="180"/></w:pPr></w:lvl>'
      '</w:abstractNum>'
      '<w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>'
      '</w:numbering>';

  /// Declares the current Word format; without this Word falls back to
  /// "Compatibility Mode" and disables newer layout and editing features.
  static String _buildSettingsXml() => '$_xmlDeclaration\n'
      '<w:settings xmlns:w="$_wNs">'
      '<w:zoom w:percent="100"/>'
      '<w:defaultTabStop w:val="720"/>'
      '<w:compat>'
      '<w:compatSetting w:name="compatibilityMode" '
      'w:uri="http://schemas.microsoft.com/office/word" w:val="15"/>'
      '</w:compat>'
      '</w:settings>';

  // ---------------------------------------------------------------------------
  // Sheet body
  // ---------------------------------------------------------------------------

  static String _renderSheet({
    required ExportDocument document,
    required ExportSheet sheet,
    required int contentWidth,
  }) {
    final style = document.style;
    final isAttendance = document.kind == ExportReportKind.dailyAttendance;
    final buffer = StringBuffer()
      ..write(_paragraph('OjtTitle', sheet.documentTitle));

    final infoRows = <String>[];
    final infoGrid = _Grid(contentWidth);
    final labelWidth = (contentWidth * 0.3526).round();
    if (style.showTraineeNameBlock) {
      infoRows.addAll(_traineeRows(sheet, style, infoGrid, labelWidth));
    }
    for (final field in sheet.metadataFields) {
      infoRows.add(_fieldRow(field, infoGrid, labelWidth));
    }
    if (infoRows.isNotEmpty) {
      buffer
        ..write(infoGrid.table(infoRows))
        ..write(_gap(9));
    }

    buffer.write(
      _buildReportTable(
        sheet: sheet,
        style: style,
        isAttendance: isAttendance,
        contentWidth: contentWidth,
      ),
    );

    final hasTotal = style.showTotalHoursRow && isAttendance;
    if (hasTotal) {
      buffer
        ..write(_gap(9))
        ..write(_totalHoursTable(sheet, style, contentWidth));
    }
    if (style.showSignatures && sheet.signatories.isNotEmpty) {
      buffer
        ..write(_gap(hasTotal ? 20 : 22))
        ..write(_signatureTable(sheet.signatories, contentWidth));
    }
    if (sheet.footerNote.trim().isNotEmpty) {
      buffer.write(_paragraph('OjtFooterNote', sheet.footerNote.trim()));
    }
    return buffer.toString();
  }

  static List<String> _traineeRows(
    ExportSheet sheet,
    ExportStyle style,
    _Grid grid,
    int labelWidth,
  ) {
    final valueWidth = grid.width - labelWidth;
    final label = _Cell(
      labelWidth,
      _paragraph('OjtLabelStrong', sheet.traineeSectionLabel),
    );
    if (style.singleLineTraineeName) {
      return <String>[
        grid.row(<_Cell>[
          label,
          _Cell(
            valueWidth,
            _paragraph('OjtTraineeName', sheet.effectiveSingleLineName),
            underlined: true,
          ),
        ]),
      ];
    }
    final third = valueWidth ~/ 3;
    final widths = <int>[third, third, valueWidth - third * 2];
    final names = <String>[sheet.familyName, sheet.givenName, sheet.middleName];
    final captions = <String>[
      sheet.familySubLabel,
      sheet.givenSubLabel,
      sheet.middleSubLabel,
    ];
    return <String>[
      grid.row(<_Cell>[
        label,
        for (var i = 0; i < 3; i++)
          _Cell(
            widths[i],
            _paragraph('OjtTraineeName', names[i]),
            underlined: true,
          ),
      ]),
      grid.row(<_Cell>[
        _Cell(labelWidth, _paragraph('OjtCaption', '')),
        for (var i = 0; i < 3; i++)
          _Cell(widths[i], _paragraph('OjtCaption', captions[i])),
      ]),
    ];
  }

  static String _fieldRow(
    ExportMetadataField field,
    _Grid grid,
    int labelWidth,
  ) {
    final valueWidth = grid.width - labelWidth;
    final label = _Cell(labelWidth, _paragraph('OjtLabel', field.label));
    _Cell value(int width, String text) =>
        _Cell(width, _paragraph('OjtValue', text), underlined: true);

    if (field.isRange) {
      final connectorWidth = (valueWidth * 0.11).round();
      final startWidth = (valueWidth - connectorWidth) ~/ 2;
      return grid.row(<_Cell>[
        label,
        value(startWidth, field.value),
        _Cell(connectorWidth, _paragraph('OjtValue', field.rangeConnector)),
        value(valueWidth - connectorWidth - startWidth, field.endValue),
      ]);
    }
    const shortWidth = 2400;
    if (field.isShortBox && valueWidth > shortWidth) {
      return grid.row(<_Cell>[
        label,
        value(shortWidth, field.value),
        _Cell(valueWidth - shortWidth, _paragraph('OjtLabel', '')),
      ]);
    }
    return grid.row(<_Cell>[label, value(valueWidth, field.value)]);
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
    final headers =
        sheet.tableHeaders.isNotEmpty ? sheet.tableHeaders : defaultHeaders;
    final custom = style.columnFlexWeights;
    final weights =
        custom.length == 4 && custom.every((w) => w.isFinite && w > 0)
            ? custom
            : defaultWeights;
    final widths = _proportionalWidths(contentWidth, weights);
    final grid = _Grid(contentWidth);

    String tableRow(
      List<String> cells, {
      required double minHeight,
      bool header = false,
    }) {
      return grid.row(
        <_Cell>[
          for (var i = 0; i < 4; i++)
            _Cell(
              widths[i],
              cells[i],
              verticalAlign:
                  isAttendance || header || i == 0 ? 'center' : 'top',
            ),
        ],
        minHeightTwips: (minHeight * 20).round(),
        header: header,
      );
    }

    final rows = <String>[
      tableRow(
        <String>[
          for (var i = 0; i < 4; i++)
            _paragraph('OjtTableHead', i < headers.length ? headers[i] : ''),
        ],
        minHeight: style.rowDensity.attendanceRowHeight,
        header: true,
      ),
    ];
    if (isAttendance) {
      for (final row in sheet.attendanceRows) {
        final blank = row.isBlankSeparator;
        rows.add(
          tableRow(
            <String>[
              _paragraph('OjtTableText', blank ? '' : row.dateText),
              _paragraph('OjtTableCentered', blank ? '' : row.timeInText),
              _paragraph('OjtTableCentered', blank ? '' : row.timeOutText),
              _paragraph('OjtTableCentered', blank ? '' : row.hoursText),
            ],
            minHeight: style.rowDensity.attendanceRowHeight,
          ),
        );
      }
    } else {
      for (final row in sheet.progressRows) {
        final blank = row.isBlankRow;
        rows.add(
          tableRow(
            <String>[
              _paragraph('OjtTableCentered', blank ? '' : row.dateText),
              _listParagraphs(blank ? const <String>[] : row.duties,
                  bulleted: row.bulletDuties),
              _listParagraphs(blank ? const <String>[] : row.problems,
                  bulleted: row.bulletProblems),
              _paragraph('OjtTableText', blank ? '' : row.remarks),
            ],
            minHeight: style.rowDensity.progressRowMinHeight,
          ),
        );
      }
    }
    return grid.table(
      rows,
      bordered: style.showTableBorders,
      cellPadding: (
        horizontal: 120,
        vertical: isAttendance ? 0 : 80,
      ),
    );
  }

  static String _listParagraphs(List<String> items, {required bool bulleted}) {
    final lines = ExportListText.renderLines(items, bulleted: bulleted);
    if (lines.isEmpty) return _paragraph('OjtTableText', '');
    return <String>[
      for (final line in lines)
        _paragraph(line.bulleted ? 'OjtTableList' : 'OjtTableText', line.text),
    ].join();
  }

  static String _totalHoursTable(
    ExportSheet sheet,
    ExportStyle style,
    int contentWidth,
  ) {
    const valueWidth = 1400;
    const unitWidth = 800;
    // Word has no "fit to text" cell in a fixed table, so size the label cell
    // from its length; a longer label simply wraps.
    final estimated =
        (sheet.totalHoursLabel.length * 0.53 * 10.5 * 20 * style.fontScale)
                .round() +
            240;
    final maxLabel = contentWidth - valueWidth - unitWidth;
    final labelWidth =
        maxLabel <= 1440 ? maxLabel : estimated.clamp(1440, maxLabel).toInt();
    final grid = _Grid(labelWidth + valueWidth + unitWidth);
    return grid.table(<String>[
      grid.row(<_Cell>[
        _Cell(labelWidth, _paragraph('OjtLabel', sheet.totalHoursLabel)),
        _Cell(
          valueWidth,
          _paragraph('OjtTotal', sheet.effectiveTotalHoursText),
          underlined: true,
        ),
        _Cell(
          unitWidth,
          _paragraph('OjtTotalUnit', sheet.totalHoursUnit),
          underlined: true,
        ),
      ]),
    ]);
  }

  /// Signature blocks two per row like the PDF, with a lone last one centered.
  static String _signatureTable(
    List<ExportSignatory> signatories,
    int contentWidth,
  ) {
    const gapWidth = 480;
    final grid = _Grid(contentWidth);

    String block(ExportSignatory item, int width, {required bool first}) {
      const lineWidth = 3700;
      final inset = width > lineWidth ? (width - lineWidth) ~/ 2 : 0;
      final indent = '<w:ind w:left="$inset" w:right="$inset"/>';
      return <String>[
        _paragraph(
          'OjtSignHeading',
          item.heading,
          pPr: first ? '' : '<w:spacing w:before="360" w:after="480"/>',
        ),
        _paragraph('OjtSignName', item.name, pPr: indent),
        _paragraph('OjtSignRole', item.roleLabel),
        if (item.subLabel.trim().isNotEmpty)
          _paragraph('OjtCaption', item.subLabel),
      ].join();
    }

    final rows = <String>[];
    for (var i = 0; i < signatories.length; i += 2) {
      final first = i == 0;
      if (i + 1 < signatories.length) {
        final half = (contentWidth - gapWidth) ~/ 2;
        final rest = contentWidth - gapWidth - half;
        rows.add(
          grid.row(<_Cell>[
            _Cell(half, block(signatories[i], half, first: first)),
            _Cell(gapWidth, _paragraph('Normal', '')),
            _Cell(rest, block(signatories[i + 1], rest, first: first)),
          ]),
        );
      } else {
        final width = contentWidth < 4800 ? contentWidth : 4800;
        final side = (contentWidth - width) ~/ 2;
        final cell = _Cell(width, block(signatories[i], width, first: first));
        rows.add(
          grid.row(
            side == 0
                ? <_Cell>[cell]
                : <_Cell>[
                    _Cell(side, _paragraph('Normal', '')),
                    cell,
                    _Cell(
                      contentWidth - side - width,
                      _paragraph('Normal', ''),
                    ),
                  ],
          ),
        );
      }
    }
    return grid.table(rows);
  }

  // ---------------------------------------------------------------------------
  // Page header
  // ---------------------------------------------------------------------------

  static ({String xml, String relsXml, List<_HeaderImage> images})
      _buildHeader({
    required ExportStyle style,
    required OjtSettings settings,
    required ExportSheet? sheet,
    required _HeaderImage? leftLogo,
    required _HeaderImage? rightLogo,
    required _HeaderImage? banner,
    required int contentWidth,
  }) {
    final address = sheet?.institutionAddress ?? settings.institutionAddress;
    final college = sheet?.collegeName ?? settings.collegeName;
    final schoolText = <String>[
      _paragraph(
        'OjtSchoolName',
        sheet?.institutionName ?? settings.institutionName,
      ),
      if (address.trim().isNotEmpty) _paragraph('OjtSchoolLine', address),
      if (college.trim().isNotEmpty) _paragraph('OjtSchoolCollege', college),
    ].join();

    final images = <_HeaderImage>[];
    final String content;
    if (style.headerStyle == ExportHeaderStyle.officialBanner &&
        leftLogo != null &&
        banner != null) {
      images.addAll(<_HeaderImage>[leftLogo, banner]);
      // 1.03" logo + 5.23" banner, scaled down together on narrow pages.
      final fit = (contentWidth / 1440 / 6.4).clamp(0.1, 1.0).toDouble();
      content = '<w:p><w:pPr><w:jc w:val="center"/></w:pPr>'
          '${leftLogo.runXml(1, maxWidth: 1.03 * fit, maxHeight: 0.97 * fit)}'
          '<w:r><w:t xml:space="preserve"> </w:t></w:r>'
          '${banner.runXml(2, maxWidth: 5.23 * fit, maxHeight: 1.23 * fit)}'
          '</w:p>';
    } else if (style.headerStyle != ExportHeaderStyle.textOnlyHeader &&
        (leftLogo != null || rightLogo != null)) {
      const sideWidth = 1200;
      String logoCell(_HeaderImage? image, int id) {
        if (image == null) return _paragraph('OjtSchoolLine', '');
        images.add(image);
        return '<w:p><w:pPr><w:jc w:val="center"/></w:pPr>'
            '${image.runXml(id, maxWidth: 0.75, maxHeight: 0.75)}</w:p>';
      }

      final grid = _Grid(contentWidth);
      content = grid.table(<String>[
        grid.row(<_Cell>[
          _Cell(sideWidth, logoCell(leftLogo, 1), verticalAlign: 'center'),
          _Cell(contentWidth - sideWidth * 2, schoolText,
              verticalAlign: 'center'),
          _Cell(sideWidth, logoCell(rightLogo, 2), verticalAlign: 'center'),
        ]),
      ]);
    } else {
      content = schoolText;
    }

    final relationships = images
        .map(
          (image) => '<Relationship Id="${image.relationshipId}" '
              'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" '
              'Target="media/${image.fileName}"/>',
        )
        .join();
    return (
      xml: '$_xmlDeclaration\n'
          '<w:hdr xmlns:w="$_wNs" xmlns:r="$_rNs" '
          'xmlns:wp="$_wpNs" xmlns:a="$_aNs" xmlns:pic="$_picNs">'
          '$content${_gap(13)}'
          '</w:hdr>',
      relsXml: '$_xmlDeclaration\n'
          '<Relationships xmlns="$_packageRelsNs">$relationships</Relationships>',
      images: images,
    );
  }

  // ---------------------------------------------------------------------------
  // XML helpers
  // ---------------------------------------------------------------------------

  /// A styled paragraph. [pPr] holds overrides in OOXML schema order.
  static String _paragraph(String styleId, String text, {String pPr = ''}) {
    final styleXml = styleId == 'Normal' ? '' : '<w:pStyle w:val="$styleId"/>';
    final lines =
        text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
    final run = text.isEmpty
        ? ''
        : '<w:r>${lines.map((line) => '<w:t xml:space="preserve">${sanitizeXmlText(line)}</w:t>').join('<w:br/>')}</w:r>';
    final properties = '$styleXml$pPr';
    return '<w:p>'
        '${properties.isEmpty ? '' : '<w:pPr>$properties</w:pPr>'}'
        '$run</w:p>';
  }

  /// An empty paragraph exactly [points] tall, used between tables (Word merges
  /// tables that touch) and to carry a section break.
  static String _gap(int points, {String? sectionXml}) => '<w:p><w:pPr>'
      '<w:spacing w:line="${points * 20}" w:lineRule="exact"/>'
      '<w:rPr><w:sz w:val="2"/><w:szCs w:val="2"/></w:rPr>'
      '${sectionXml ?? ''}'
      '</w:pPr></w:p>';
}

class _Cell {
  const _Cell(
    this.width,
    this.contentXml, {
    this.underlined = false,
    this.verticalAlign = 'bottom',
  });

  final int width;
  final String contentXml;
  final bool underlined;
  final String verticalAlign;
}

/// Builds one Word table whose rows may split their width differently: column
/// edges are collected from every row, and cells span the columns they cover.
class _Grid {
  _Grid(this.width);

  final int width;
  final Set<int> _edges = <int>{};
  final List<List<_Cell>> _rows = <List<_Cell>>[];
  final List<String> _rowProperties = <String>[];

  /// Registers a row and returns a token to pass to [table] in display order.
  String row(List<_Cell> cells, {int? minHeightTwips, bool header = false}) {
    var edge = 0;
    for (final cell in cells) {
      edge += cell.width;
      _edges.add(edge);
    }
    _rows.add(cells);
    _rowProperties.add(
      '<w:trPr><w:cantSplit/>'
      '${minHeightTwips == null ? '' : '<w:trHeight w:val="$minHeightTwips" w:hRule="atLeast"/>'}'
      '${header ? '<w:tblHeader/>' : ''}</w:trPr>',
    );
    return '${_rows.length - 1}';
  }

  String table(
    List<String> rowTokens, {
    bool bordered = false,
    ({int horizontal, int vertical}) cellPadding = (horizontal: 0, vertical: 0),
  }) {
    final edges = _edges.toList()..sort();
    final gridColumns = StringBuffer();
    var previous = 0;
    for (final edge in edges) {
      gridColumns.write('<w:gridCol w:w="${edge - previous}"/>');
      previous = edge;
    }

    final rowsXml = StringBuffer();
    for (final token in rowTokens) {
      final index = int.parse(token);
      rowsXml.write('<w:tr>${_rowProperties[index]}');
      var start = 0;
      for (final cell in _rows[index]) {
        final end = start + cell.width;
        final span = edges.where((e) => e > start && e <= end).length;
        rowsXml.write(
          '<w:tc><w:tcPr><w:tcW w:w="${cell.width}" w:type="dxa"/>'
          '${span > 1 ? '<w:gridSpan w:val="$span"/>' : ''}'
          '${cell.underlined ? '<w:tcBorders><w:bottom w:val="single" w:sz="6" w:space="0" w:color="000000"/></w:tcBorders>' : ''}'
          '<w:vAlign w:val="${cell.verticalAlign}"/></w:tcPr>'
          '${cell.contentXml}</w:tc>',
        );
        start = end;
      }
      rowsXml.write('</w:tr>');
    }

    final borders = bordered
        ? '<w:tblBorders>${<String>[
            'top',
            'left',
            'bottom',
            'right',
            'insideH',
            'insideV',
          ].map((side) => '<w:$side w:val="single" w:sz="6" w:space="0" w:color="000000"/>').join()}</w:tblBorders>'
        : '';
    final (:horizontal, :vertical) = cellPadding;
    return '<w:tbl><w:tblPr>'
        '<w:tblW w:w="$width" w:type="dxa"/>'
        '$borders'
        '<w:tblLayout w:type="fixed"/>'
        '<w:tblCellMar>'
        '<w:top w:w="$vertical" w:type="dxa"/>'
        '<w:left w:w="$horizontal" w:type="dxa"/>'
        '<w:bottom w:w="$vertical" w:type="dxa"/>'
        '<w:right w:w="$horizontal" w:type="dxa"/>'
        '</w:tblCellMar></w:tblPr>'
        '<w:tblGrid>$gridColumns</w:tblGrid>'
        '$rowsXml</w:tbl>';
  }
}

/// A header picture with its real format, so JPEG logos are not mislabeled as
/// PNG (which Word shows as a broken image) or stretched.
class _HeaderImage {
  const _HeaderImage._({
    required this.name,
    required this.extension,
    required this.bytes,
    required this.aspect,
  });

  final String name;
  final String extension;
  final Uint8List bytes;
  final double aspect;

  String get fileName => '$name.$extension';
  String get relationshipId => 'rId_$name';

  /// Null when there are no bytes or the format is one Word cannot embed.
  static _HeaderImage? tryRead(String name, Uint8List? bytes) {
    if (bytes == null || bytes.isEmpty) return null;
    final png = DocxExportService.readPngDimensions(bytes);
    final size = png ?? DocxExportService.readJpegDimensions(bytes);
    if (size == null) return null;
    return _HeaderImage._(
      name: name,
      extension: png != null ? 'png' : 'jpg',
      bytes: bytes,
      aspect: size.width / size.height,
    );
  }

  String runXml(
    int id, {
    required double maxWidth,
    required double maxHeight,
  }) {
    var width = maxWidth;
    var height = width / aspect;
    if (height > maxHeight) {
      height = maxHeight;
      width = height * aspect;
    }
    final cx = (width * 914400).round();
    final cy = (height * 914400).round();
    return '<w:r><w:drawing>'
        '<wp:inline distT="0" distB="0" distL="0" distR="0">'
        '<wp:extent cx="$cx" cy="$cy"/>'
        '<wp:effectExtent l="0" t="0" r="0" b="0"/>'
        '<wp:docPr id="$id" name="$name"/>'
        '<wp:cNvGraphicFramePr><a:graphicFrameLocks noChangeAspect="1"/>'
        '</wp:cNvGraphicFramePr>'
        '<a:graphic>'
        '<a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
        '<pic:pic>'
        '<pic:nvPicPr><pic:cNvPr id="$id" name="$fileName"/>'
        '<pic:cNvPicPr/></pic:nvPicPr>'
        '<pic:blipFill><a:blip r:embed="$relationshipId"/>'
        '<a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
        '<pic:spPr><a:xfrm><a:off x="0" y="0"/>'
        '<a:ext cx="$cx" cy="$cy"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr>'
        '</pic:pic></a:graphicData></a:graphic>'
        '</wp:inline></w:drawing></w:r>';
  }
}

/// Collects header parts for all sections, reusing one part when sheets share
/// the same header and storing each picture once.
class _HeaderParts {
  final List<({String xml, String relsXml})> _parts =
      <({String xml, String relsXml})>[];
  final Map<String, _HeaderImage> _images = <String, _HeaderImage>{};

  String referenceFor(
    ({String xml, String relsXml, List<_HeaderImage> images}) header,
  ) {
    for (final image in header.images) {
      _images[image.fileName] = image;
    }
    var index = _parts.indexWhere((part) => part.xml == header.xml);
    if (index < 0) {
      _parts.add((xml: header.xml, relsXml: header.relsXml));
      index = _parts.length - 1;
    }
    return '<w:headerReference w:type="default" r:id="rIdHeader${index + 1}"/>';
  }

  String documentRelationships(String relsBase) => <String>[
        for (var i = 1; i <= _parts.length; i++)
          '<Relationship Id="rIdHeader$i" Type="$relsBase/header" Target="header$i.xml"/>',
      ].join();

  String contentTypes(String typesBase) => <String>[
        for (var i = 1; i <= _parts.length; i++)
          '<Override PartName="/word/header$i.xml" ContentType="$typesBase.header+xml"/>',
      ].join();

  List<SimpleZipEntry> entries() => <SimpleZipEntry>[
        for (var i = 0; i < _parts.length; i++) ...<SimpleZipEntry>[
          DocxExportService._xmlEntry('word/header${i + 1}.xml', _parts[i].xml),
          DocxExportService._xmlEntry(
            'word/_rels/header${i + 1}.xml.rels',
            _parts[i].relsXml,
          ),
        ],
        for (final image in _images.values)
          SimpleZipEntry(
            name: 'word/media/${image.fileName}',
            bytes: image.bytes,
            compress: false,
          ),
      ];
}
