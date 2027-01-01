import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../domain/models/export_document.dart';
import '../../../domain/models/ojt_settings.dart';
import '../../../domain/services/export_document_builder.dart';
import '../../../domain/services/export_list_text.dart';
import '../../core/theme/app_theme.dart';
import 'export_page_text_box.dart';

/// What a focused text box belongs to, so the toolbar can offer row actions.
enum ExportPageItem { text, field, row, signatory, total }

/// The text box being edited, plus the list item it belongs to (if any).
class ExportPageFocus {
  const ExportPageFocus(this.boxId, this.item, [this.itemId]);

  final String boxId;
  final ExportPageItem item;
  final String? itemId;
}

/// The report drawn as a page whose every text is a box to tap and type in.
///
/// Text is enlarged to a readable size on phones instead of being shrunk to
/// true page scale, so lines can wrap differently from the exported file.
class ExportPageEditor extends StatelessWidget {
  const ExportPageEditor({
    super.key,
    required this.kind,
    required this.style,
    required this.sheet,
    required this.revision,
    required this.onChanged,
    required this.onHeaderStyleChanged,
    required this.onFocusChanged,
    required this.onAddField,
    required this.onAddRow,
    required this.onAddSignatory,
    this.pendingFocusBoxId,
  });

  final ExportReportKind kind;
  final ExportStyle style;
  final ExportSheet sheet;
  final int revision;

  /// Called with the edited sheet and the id of the box that was typed in.
  final void Function(ExportSheet sheet, String boxId) onChanged;
  final ValueChanged<ExportHeaderStyle> onHeaderStyleChanged;
  final void Function(ExportPageFocus focus, bool focused) onFocusChanged;
  final VoidCallback onAddField;
  final VoidCallback onAddRow;
  final VoidCallback onAddSignatory;

  /// Box that should take focus as soon as it appears (a newly added row).
  final String? pendingFocusBoxId;

  static String firstBoxOfRow(String rowId) => 'row:$rowId:date';
  static String firstBoxOfField(String fieldId) => 'field:$fieldId:label';
  static String firstBoxOfSignatory(String id) => 'sign:$id:heading';

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final paperWidth = math.min(constraints.maxWidth - 16, 820.0);
        // Page text is already enlarged, so very large system text is capped to
        // keep words whole inside the table.
        return MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.2,
          child: _build(context, constraints.maxWidth, paperWidth),
        );
      },
    );
  }

  Widget _build(BuildContext context, double viewWidth, double paperWidth) {
    final pageWidth = style.pagePreset == PdfPagePreset.a4 ? 595.0 : 612.0;
    final contentPoints = pageWidth - style.horizontalMarginInches * 144;
    final padding = (paperWidth * style.horizontalMarginInches * 72 / pageWidth)
        .clamp(10.0, paperWidth < 600 ? 14.0 : 120.0)
        .toDouble();
    final width = paperWidth - padding * 2;
    final page = _PageMetrics(
      width: width,
      fontScale: math.max(width / contentPoints, 1.2) * style.fontScale,
      family: style.fontFamily,
    );

    final side = (viewWidth - paperWidth) / 2;
    return CustomScrollView(
      key: const ValueKey<String>('export_page_scroll'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: <Widget>[
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side, 10, side, 28),
          sliver: DecoratedSliver(
            decoration: const BoxDecoration(
              color: ExportPaper.sheet,
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Color(0x22000000),
                  blurRadius: 10,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            sliver: SliverPadding(
              padding: EdgeInsets.fromLTRB(padding, 18, padding, 28),
              sliver: SliverList(
                delegate: SliverChildListDelegate(
                  <Widget>[
                    if (style.headerStyle != ExportHeaderStyle.none)
                      _keyed('header', _header(context, page)),
                    _keyed(
                      'title',
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: _box(
                          const ExportPageFocus('title', ExportPageItem.text),
                          label: 'Document title',
                          value: sheet.documentTitle,
                          style: page.primary(12, bold: true),
                          align: TextAlign.center,
                          multiline: true,
                          hint: 'Title',
                          apply: (v) => sheet.copyWith(documentTitle: v),
                        ),
                      ),
                    ),
                    if (style.showTraineeNameBlock)
                      _keyed('trainee', _trainee(page)),
                    for (final field in sheet.metadataFields)
                      _keyed('field:${field.id}', _field(field, page)),
                    _keyed(
                      'add-field',
                      _AddButton(label: 'Add line', onTap: onAddField),
                    ),
                    _keyed('table-head', _tableHead(page)),
                    if (_isAttendance)
                      for (final row in sheet.attendanceRows)
                        _keyed('row:${row.id}', _attendanceRow(row, page))
                    else
                      for (final row in sheet.progressRows)
                        _keyed('row:${row.id}', _progressRow(row, page)),
                    _keyed(
                      'add-row',
                      _AddButton(label: 'Add row', onTap: onAddRow),
                    ),
                    if (_isAttendance && style.showTotalHoursRow)
                      _keyed('total', _total(page)),
                    if (style.showSignatures) ...<Widget>[
                      for (var i = 0; i < sheet.signatories.length; i += 2)
                        _keyed(
                          'sign-row:${sheet.signatories[i].id}',
                          _signatureRow(i, page),
                        ),
                      _keyed(
                        'add-sign',
                        _AddButton(
                          label: 'Add signature',
                          onTap: onAddSignatory,
                        ),
                      ),
                    ],
                    _keyed(
                      'footer',
                      _box(
                        const ExportPageFocus('footer', ExportPageItem.text),
                        label: 'Note at the bottom',
                        value: sheet.footerNote,
                        style: page.primary(9),
                        multiline: true,
                        hint: 'Tap to add a note at the bottom',
                        apply: (v) => sheet.copyWith(footerNote: v),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  bool get _isAttendance => kind == ExportReportKind.dailyAttendance;

  /// Keys include the sheet, so switching sheets never reuses another's boxes.
  Widget _keyed(String id, Widget child) => KeyedSubtree(
        key: ValueKey<String>('${sheet.id}/$id'),
        child: child,
      );

  Widget _box(
    ExportPageFocus focus, {
    required String label,
    required String value,
    required TextStyle style,
    required ExportSheet Function(String value) apply,
    TextAlign align = TextAlign.left,
    bool multiline = false,
    bool bulletedList = false,
    bool outlined = true,
    bool underlined = false,
    bool alignTop = false,
    double minHeight = 32,
    String? hint,
  }) {
    return ExportPageTextBox(
      key: ValueKey<String>('box:${focus.boxId}'),
      value: value,
      label: label,
      revision: revision,
      style: style,
      textAlign: align,
      multiline: multiline,
      bulletedList: bulletedList,
      outlined: outlined,
      underlined: underlined,
      alignTop: alignTop,
      minHeight: minHeight,
      hint: hint,
      requestFocus: focus.boxId == pendingFocusBoxId,
      onFocusChanged: (focused) => onFocusChanged(focus, focused),
      onChanged: (text) => onChanged(apply(text), focus.boxId),
    );
  }

  // ---------------------------------------------------------------------------
  // Header
  // ---------------------------------------------------------------------------

  Widget _header(BuildContext context, _PageMetrics page) {
    Widget logo(String asset, double height) => Image.asset(
          asset,
          height: height,
          fit: BoxFit.contain,
          excludeFromSemantics: true,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        );

    if (style.headerStyle == ExportHeaderStyle.officialBanner) {
      return Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                flex: 103,
                child: logo('assets/logos/plplogo.png', page.width * 0.15),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 523,
                child:
                    logo('assets/logos/plpandccsheader.png', page.width * 0.19),
              ),
            ],
          ),
          _AddButton(
            label: 'Type my own header',
            icon: Icons.edit_outlined,
            onTap: () =>
                onHeaderStyleChanged(ExportHeaderStyle.customSchoolHeader),
          ),
        ],
      );
    }

    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _box(
          const ExportPageFocus('school:name', ExportPageItem.text),
          label: 'School name',
          value: sheet.institutionName,
          style: page.primary(10.5, bold: true),
          align: TextAlign.center,
          hint: 'School name',
          apply: (v) => sheet.copyWith(institutionName: v),
        ),
        const SizedBox(height: 3),
        _box(
          const ExportPageFocus('school:address', ExportPageItem.text),
          label: 'School address',
          value: sheet.institutionAddress,
          style: page.primary(9.5),
          align: TextAlign.center,
          hint: 'Address',
          apply: (v) => sheet.copyWith(institutionAddress: v),
        ),
        const SizedBox(height: 3),
        _box(
          const ExportPageFocus('school:college', ExportPageItem.text),
          label: 'College',
          value: sheet.collegeName,
          style: page.primary(9.5, bold: true),
          align: TextAlign.center,
          hint: 'College',
          apply: (v) => sheet.copyWith(collegeName: v),
        ),
      ],
    );
    if (style.headerStyle == ExportHeaderStyle.textOnlyHeader) return text;
    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            SizedBox(
              width: page.width * 0.16,
              child: logo('assets/logos/plplogo.png', page.width * 0.14),
            ),
            const SizedBox(width: 6),
            Expanded(child: text),
          ],
        ),
        _AddButton(
          label: 'Use the PLP & CCS banner',
          icon: Icons.image_outlined,
          onTap: () => onHeaderStyleChanged(ExportHeaderStyle.officialBanner),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Name and fields
  // ---------------------------------------------------------------------------

  Widget _trainee(_PageMetrics page) {
    final name = page.secondary(10.5, bold: true);
    final caption = page.primary(8.5);

    Widget value;
    if (style.singleLineTraineeName) {
      value = _box(
        const ExportPageFocus('name:full', ExportPageItem.text),
        label: 'Trainee name',
        value: sheet.effectiveSingleLineName,
        style: name,
        align: TextAlign.center,
        underlined: true,
        apply: (v) => sheet.copyWith(singleLineNameValue: v),
      );
    } else {
      Widget column(
        String id,
        String label,
        String text,
        ExportSheet Function(String) applyName,
        String captionText,
        ExportSheet Function(String) applyCaption,
      ) {
        return Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _box(
                ExportPageFocus('name:$id', ExportPageItem.text),
                label: label,
                value: text,
                style: name,
                align: TextAlign.center,
                underlined: true,
                apply: applyName,
              ),
              _box(
                ExportPageFocus('caption:$id', ExportPageItem.text),
                label: '$label caption',
                value: captionText,
                style: caption,
                align: TextAlign.center,
                minHeight: 26,
                apply: applyCaption,
              ),
            ],
          ),
        );
      }

      value = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          column(
            'family',
            'Family name',
            sheet.familyName,
            (v) => sheet.copyWith(familyName: v),
            sheet.familySubLabel,
            (v) => sheet.copyWith(familySubLabel: v),
          ),
          column(
            'given',
            'Given name',
            sheet.givenName,
            (v) => sheet.copyWith(givenName: v),
            sheet.givenSubLabel,
            (v) => sheet.copyWith(givenSubLabel: v),
          ),
          column(
            'middle',
            'Middle name',
            sheet.middleName,
            (v) => sheet.copyWith(middleName: v),
            sheet.middleSubLabel,
            (v) => sheet.copyWith(middleSubLabel: v),
          ),
        ],
      );
    }

    final label = _box(
      const ExportPageFocus('name:label', ExportPageItem.text),
      label: 'Trainee name label',
      value: sheet.traineeSectionLabel,
      style: page.primary(10.5, bold: true),
      apply: (v) => sheet.copyWith(traineeSectionLabel: v),
    );
    // On phones the names go under the label, so long ones fit on one line.
    final stacked = !style.singleLineTraineeName &&
        (page.width - page.labelWidth) / 3 < 64 * page.fontScale;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[label, const SizedBox(height: 4), value],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(width: page.labelWidth, child: label),
                const SizedBox(width: 4),
                Expanded(child: value),
              ],
            ),
    );
  }

  Widget _field(ExportMetadataField field, _PageMetrics page) {
    ExportSheet replace(ExportMetadataField next) => sheet.copyWith(
          metadataFields: <ExportMetadataField>[
            for (final item in sheet.metadataFields)
              item.id == field.id ? next : item,
          ],
        );
    final name = field.label.trim().isEmpty ? 'Line' : field.label.trim();

    Widget part(
      String id,
      String label,
      String text,
      ExportMetadataField Function(String) edit, {
      TextAlign align = TextAlign.center,
      bool underlined = true,
      String? hint,
    }) {
      return _box(
        ExportPageFocus(
          'field:${field.id}:$id',
          ExportPageItem.field,
          field.id,
        ),
        label: label,
        value: text,
        style: page.primary(10.5),
        align: align,
        underlined: underlined,
        hint: hint,
        apply: (v) => replace(edit(v)),
      );
    }

    final value = part(
      'value',
      name,
      field.value,
      (v) => field.copyWith(value: v),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          SizedBox(
            width: page.labelWidth,
            child: part(
              'label',
              '$name label',
              field.label,
              (v) => field.copyWith(label: v),
              align: TextAlign.left,
              underlined: false,
              hint: 'Label',
            ),
          ),
          const SizedBox(width: 4),
          if (field.isRange) ...<Widget>[
            Expanded(child: value),
            const SizedBox(width: 2),
            SizedBox(
              width: 32 * math.max(1, page.fontScale / 1.4),
              child: part(
                'connector',
                '$name joining word',
                field.rangeConnector,
                (v) => field.copyWith(rangeConnector: v),
                underlined: false,
              ),
            ),
            const SizedBox(width: 2),
            Expanded(
              child: part(
                'end',
                '$name end',
                field.endValue,
                (v) => field.copyWith(endValue: v),
              ),
            ),
          ] else if (field.isShortBox) ...<Widget>[
            SizedBox(width: page.width * 0.2564, child: value),
            const Spacer(),
          ] else
            Expanded(child: value),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Table
  // ---------------------------------------------------------------------------

  List<double> _columnWidths(_PageMetrics page) {
    final custom = style.columnFlexWeights;
    final weights =
        custom.length == 4 && custom.every((w) => w.isFinite && w > 0)
            ? custom
            : (_isAttendance
                ? ExportDocumentBuilder.defaultAttendanceColumnWeights
                : ExportDocumentBuilder.defaultProgressColumnWeights);
    final total = weights.fold<double>(0, (sum, w) => sum + w);
    final widths = <double>[for (final w in weights) page.width * w / total];

    // Keep narrow columns wide enough to type in on a phone.
    final minimum = math.min(64.0 * page.fontScale / 1.2, page.width / 4);
    final missing = widths.fold<double>(
      0,
      (sum, w) => sum + math.max(0, minimum - w),
    );
    if (missing <= 0) return widths;
    final spare = widths.fold<double>(
      0,
      (sum, w) => sum + math.max(0, w - minimum),
    );
    if (spare <= 0) return List<double>.filled(4, page.width / 4);
    return <double>[
      for (final w in widths)
        w <= minimum ? minimum : w - (w - minimum) * missing / spare,
    ];
  }

  Widget _tableRow(
    List<Widget> cells,
    _PageMetrics page, {
    bool isFirst = false,
  }) {
    final widths = _columnWidths(page);
    final side = BorderSide(
      color: style.showTableBorders ? ExportPaper.line : ExportPaper.outline,
      width: 1,
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (var i = 0; i < 4; i++)
            Container(
              width: widths[i],
              decoration: BoxDecoration(
                border: Border(
                  left: i == 0 ? side : BorderSide.none,
                  top: isFirst ? side : BorderSide.none,
                  right: side,
                  bottom: side,
                ),
              ),
              child: cells[i],
            ),
        ],
      ),
    );
  }

  Widget _tableHead(_PageMetrics page) {
    final headers = List<String>.generate(
      4,
      (i) => i < sheet.tableHeaders.length ? sheet.tableHeaders[i] : '',
    );
    return _tableRow(
      <Widget>[
        for (var i = 0; i < 4; i++)
          _box(
            ExportPageFocus('head:$i', ExportPageItem.text),
            label: 'Column ${i + 1} heading',
            value: headers[i],
            style: page.primary(10.5, bold: true),
            align: TextAlign.center,
            multiline: true,
            outlined: false,
            minHeight: 38,
            apply: (v) => sheet.copyWith(
              tableHeaders: <String>[
                for (var j = 0; j < 4; j++) j == i ? v : headers[j],
              ],
            ),
          ),
      ],
      page,
      isFirst: true,
    );
  }

  Widget _attendanceRow(ExportAttendanceRow row, _PageMetrics page) {
    final name = row.dateText.trim().isEmpty ? 'Empty row' : row.dateText;

    Widget cell(
      String id,
      String label,
      String text,
      ExportAttendanceRow Function(ExportAttendanceRow row, String value)
          edit, {
      TextAlign align = TextAlign.center,
    }) {
      return _box(
        ExportPageFocus('row:${row.id}:$id', ExportPageItem.row, row.id),
        label: '$name, $label',
        value: row.isBlankSeparator ? '' : text,
        style: page.secondary(10),
        align: align,
        outlined: false,
        minHeight: 36,
        // Typing in a blank separator row simply turns it into a normal row.
        apply: (v) => sheet.copyWith(
          attendanceRows: <ExportAttendanceRow>[
            for (final item in sheet.attendanceRows)
              item.id == row.id
                  ? edit(row.copyWith(isBlankSeparator: false), v)
                  : item,
          ],
        ),
      );
    }

    return _tableRow(
      <Widget>[
        cell(
          'date',
          'date',
          row.dateText,
          (r, v) => r.copyWith(dateText: v),
          align: TextAlign.left,
        ),
        cell(
          'in',
          'time in',
          row.timeInText,
          (r, v) => r.copyWith(timeInText: v),
        ),
        cell(
          'out',
          'time out',
          row.timeOutText,
          (r, v) => r.copyWith(timeOutText: v),
        ),
        cell(
          'hours',
          'hours',
          row.hoursText,
          (r, v) => r.copyWith(hoursText: v),
        ),
      ],
      page,
    );
  }

  Widget _progressRow(ExportProgressRow row, _PageMetrics page) {
    final name = row.dateText.trim().isEmpty ? 'Empty row' : row.dateText;

    Widget cell(
      String id,
      String label,
      String text,
      ExportProgressRow Function(ExportProgressRow row, String value) edit, {
      TextAlign align = TextAlign.left,
      bool list = false,
    }) {
      return _box(
        ExportPageFocus('row:${row.id}:$id', ExportPageItem.row, row.id),
        label: '$name, $label',
        value: row.isBlankRow ? '' : text,
        style: page.primary(9.5),
        align: align,
        multiline: true,
        bulletedList: list,
        outlined: false,
        alignTop: align == TextAlign.left,
        minHeight: 56,
        apply: (v) => sheet.copyWith(
          progressRows: <ExportProgressRow>[
            for (final item in sheet.progressRows)
              item.id == row.id
                  ? edit(row.copyWith(isBlankRow: false), v)
                  : item,
          ],
        ),
      );
    }

    return _tableRow(
      <Widget>[
        cell(
          'date',
          'date',
          row.dateText,
          (r, v) => r.copyWith(dateText: v),
          align: TextAlign.center,
        ),
        cell(
          'duties',
          'duties',
          ExportListText.compose(row.duties, bulleted: row.bulletDuties),
          (r, v) {
            final parsed = ExportListText.parse(v);
            return r.copyWith(
              duties: parsed.items,
              bulletDuties: parsed.bulleted,
            );
          },
          list: true,
        ),
        cell(
          'problems',
          'problems',
          ExportListText.compose(row.problems, bulleted: row.bulletProblems),
          (r, v) {
            final parsed = ExportListText.parse(v);
            return r.copyWith(
              problems: parsed.items,
              bulletProblems: parsed.bulleted,
            );
          },
          list: true,
        ),
        cell(
          'remarks',
          'remarks',
          row.remarks,
          (r, v) => r.copyWith(remarks: v),
        ),
      ],
      page,
    );
  }

  Widget _total(_PageMetrics page) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          Flexible(
            child: _box(
              const ExportPageFocus('total:label', ExportPageItem.total),
              label: 'Total hours label',
              value: sheet.totalHoursLabel,
              style: page.primary(10.5),
              apply: (v) => sheet.copyWith(totalHoursLabel: v),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 60 * page.fontScale,
            child: _box(
              const ExportPageFocus('total:value', ExportPageItem.total),
              label: 'Total hours',
              value: sheet.effectiveTotalHoursText,
              style: page.secondary(10.5, bold: true),
              align: TextAlign.center,
              underlined: true,
              apply: (v) => sheet.copyWith(
                autoCalculateTotalHours: false,
                totalHoursOverride: v,
              ),
            ),
          ),
          SizedBox(
            width: 36 * page.fontScale,
            child: _box(
              const ExportPageFocus('total:unit', ExportPageItem.total),
              label: 'Total hours unit',
              value: sheet.totalHoursUnit,
              style: page.primary(10),
              align: TextAlign.right,
              underlined: true,
              apply: (v) => sheet.copyWith(totalHoursUnit: v),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Signatures
  // ---------------------------------------------------------------------------

  Widget _signatureRow(int index, _PageMetrics page) {
    final left = _signatory(sheet.signatories[index], page);
    final hasPair = index + 1 < sheet.signatories.length;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: hasPair
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(child: left),
                const SizedBox(width: 14),
                Expanded(child: _signatory(sheet.signatories[index + 1], page)),
              ],
            )
          : Center(
              child: SizedBox(
                width: math.max(page.width * 0.52, 180),
                child: left,
              ),
            ),
    );
  }

  Widget _signatory(ExportSignatory item, _PageMetrics page) {
    final name =
        item.roleLabel.trim().isEmpty ? 'Signature' : item.roleLabel.trim();

    Widget part(
      String id,
      String label,
      String text,
      TextStyle textStyle,
      ExportSignatory Function(String) edit, {
      TextAlign align = TextAlign.center,
      bool underlined = false,
      double minHeight = 30,
      String? hint,
    }) {
      return _box(
        ExportPageFocus(
          'sign:${item.id}:$id',
          ExportPageItem.signatory,
          item.id,
        ),
        label: '$name, $label',
        value: text,
        style: textStyle,
        align: align,
        underlined: underlined,
        minHeight: minHeight,
        hint: hint,
        apply: (v) => sheet.copyWith(
          signatories: <ExportSignatory>[
            for (final other in sheet.signatories)
              other.id == item.id ? edit(v) : other,
          ],
        ),
      );
    }

    return Column(
      key: ValueKey<String>('signatory:${item.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        part(
          'heading',
          'heading',
          item.heading,
          page.primary(10.5),
          (v) => item.copyWith(heading: v),
          align: TextAlign.left,
          hint: 'Signed by:',
        ),
        const SizedBox(height: 14),
        part(
          'name',
          'printed name',
          item.name,
          page.primary(10, bold: true),
          (v) => item.copyWith(name: v),
          underlined: true,
          hint: 'Name',
        ),
        const SizedBox(height: 3),
        part(
          'role',
          'position',
          item.roleLabel,
          page.primary(10),
          (v) => item.copyWith(roleLabel: v),
          hint: 'Position',
        ),
        part(
          'sub',
          'small note',
          item.subLabel,
          page.primary(8.5),
          (v) => item.copyWith(subLabel: v),
          minHeight: 26,
          hint: 'Small note',
        ),
      ],
    );
  }
}

class _PageMetrics {
  const _PageMetrics({
    required this.width,
    required this.fontScale,
    required this.family,
  });

  final double width;
  final double fontScale;
  final ExportFontFamily family;

  /// The form's label column: 165 of 468 points.
  double get labelWidth => width * 0.3526;

  TextStyle primary(double points, {bool bold = false}) => _style(
        switch (family) {
          ExportFontFamily.classic || ExportFontFamily.sans => 'sans-serif',
          ExportFontFamily.serif => 'serif',
          ExportFontFamily.mono => 'monospace',
        },
        points,
        bold,
      );

  TextStyle secondary(double points, {bool bold = false}) => _style(
        switch (family) {
          ExportFontFamily.sans => 'sans-serif',
          ExportFontFamily.classic || ExportFontFamily.serif => 'serif',
          ExportFontFamily.mono => 'monospace',
        },
        points,
        bold,
      );

  TextStyle _style(String fontFamily, double points, bool bold) => TextStyle(
        fontFamily: fontFamily,
        fontSize: points * fontScale,
        height: 1.2,
        letterSpacing: 0,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
        color: ExportPaper.ink,
      );
}

/// Small on-page button; it is never part of the exported file.
class _AddButton extends StatelessWidget {
  const _AddButton({
    required this.label,
    required this.onTap,
    this.icon = Icons.add_rounded,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = context.palette.accentDark;
    return ExcludeFocusTraversal(
      child: Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: onTap,
          icon: Icon(icon, size: 16),
          label: Text(label),
          style: TextButton.styleFrom(
            foregroundColor: color,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            minimumSize: const Size(0, 40),
            textStyle: const TextStyle(
              fontFamily: 'PlusJakartaSans',
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
