import 'package:flutter/material.dart';

import '../../../domain/models/export_document.dart';
import '../../../domain/models/ojt_settings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/minimal_components.dart';

/// Layout, page setup, typography, header, and template editor section for [ExportEditorScreen].
class ExportStyleSection extends StatelessWidget {
  const ExportStyleSection({
    super.key,
    required this.kind,
    required this.style,
    required this.onChanged,
    required this.onSaveAsTemplate,
    required this.onResetStyle,
    this.hasCustomTemplate = false,
  });

  final ExportReportKind kind;
  final ExportStyle style;
  final ValueChanged<ExportStyle> onChanged;
  final VoidCallback onSaveAsTemplate;
  final VoidCallback onResetStyle;
  final bool hasCustomTemplate;

  static const double _kHorizontalMin = 0.35;
  static const double _kHorizontalMax = 1.75;
  static const double _kVerticalMin = 0.25;
  static const double _kVerticalMax = 1.25;
  static const double _kColumnMin = 0.5;
  static const double _kColumnMax = 3.0;

  List<double> _columnWeights() {
    final weights = style.columnFlexWeights;
    return List<double>.generate(
      4,
      (index) => index < weights.length ? weights[index] : 1.0,
      growable: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: <Widget>[
        _styleCard(
          context,
          'PAGE & HEADER',
          <Widget>[
            _pageSizeDropdown(context),
            const SizedBox(height: 14),
            _headerStyleDropdown(context),
            const SizedBox(height: 18),
            _marginSlider(
              context,
              'Horizontal Margin',
              style.horizontalMarginInches,
              _kHorizontalMin,
              _kHorizontalMax,
              (value) =>
                  onChanged(style.copyWith(horizontalMarginInches: value)),
            ),
            const SizedBox(height: 14),
            _marginSlider(
              context,
              'Vertical Margin',
              style.verticalMarginInches,
              _kVerticalMin,
              _kVerticalMax,
              (value) => onChanged(style.copyWith(verticalMarginInches: value)),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _styleCard(
          context,
          'TYPOGRAPHY & DENSITY',
          <Widget>[
            _fontFamilyChips(context),
            const SizedBox(height: 16),
            _fontScaleSlider(context),
            const SizedBox(height: 16),
            _rowDensityChips(context),
          ],
        ),
        const SizedBox(height: 16),
        _styleCard(
          context,
          'STRUCTURE & COLUMNS',
          <Widget>[
            ..._structureToggles(context),
            const SizedBox(height: 18),
            ..._columnSliders(context),
            const SizedBox(height: 12),
            _resetWidthsButton(context),
          ],
        ),
        const SizedBox(height: 16),
        _templateCard(context),
      ],
    );
  }

  Widget _styleCard(BuildContext context, String label, List<Widget> children) {
    return MinimalCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          MinimalCardLabel(label),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  Widget _pageSizeDropdown(BuildContext context) {
    final p = context.palette;
    return DropdownButtonFormField<PdfPagePreset>(
      value: style.pagePreset,
      isExpanded: true,
      dropdownColor: p.background,
      iconEnabledColor: p.primaryText,
      style: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: p.primaryText,
      ),
      decoration: InputDecoration(
        labelText: 'Page Size',
        filled: true,
        fillColor: p.surfaceSecondary,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.accentDark, width: 1.5),
        ),
      ),
      items: PdfPagePreset.values.map((preset) {
        return DropdownMenuItem<PdfPagePreset>(
          value: preset,
          child: Text(
            preset.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 13),
          ),
        );
      }).toList(),
      onChanged: (value) {
        if (value != null) {
          onChanged(style.copyWith(pagePreset: value));
        }
      },
    );
  }

  Widget _headerStyleDropdown(BuildContext context) {
    final p = context.palette;
    return DropdownButtonFormField<ExportHeaderStyle>(
      value: style.headerStyle,
      isExpanded: true,
      dropdownColor: p.background,
      iconEnabledColor: p.primaryText,
      style: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: p.primaryText,
      ),
      decoration: InputDecoration(
        labelText: 'Header Style',
        filled: true,
        fillColor: p.surfaceSecondary,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.accentDark, width: 1.5),
        ),
      ),
      items: ExportHeaderStyle.values.map((headerStyle) {
        return DropdownMenuItem<ExportHeaderStyle>(
          value: headerStyle,
          child: Text(
            headerStyle.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 13),
          ),
        );
      }).toList(),
      onChanged: (value) {
        if (value != null) {
          onChanged(style.copyWith(headerStyle: value));
        }
      },
    );
  }

  Widget _marginSlider(
    BuildContext context,
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              label,
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: p.primaryText,
              ),
            ),
            Text(
              '${value.toStringAsFixed(2)} in',
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: p.accentDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: ((max - min) / 0.05).round(),
          activeColor: p.accent,
          onChanged: onChanged,
        ),
      ],
    );
  }

  Widget _fontFamilyChips(BuildContext context) {
    final p = context.palette;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: ExportFontFamily.values.map((family) {
        final selected = style.fontFamily == family;
        return FilterChip(
          label: Text(
            _fontFamilyLabel(family),
            style: TextStyle(
              fontFamily: 'PlusJakartaSans',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: selected ? p.onAccent : p.primaryText,
            ),
          ),
          selected: selected,
          onSelected: (_) => onChanged(style.copyWith(fontFamily: family)),
          backgroundColor: p.surfaceSecondary,
          selectedColor: p.accent,
          checkmarkColor: p.onAccent,
          side: BorderSide(color: p.border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        );
      }).toList(),
    );
  }

  String _fontFamilyLabel(ExportFontFamily family) {
    switch (family) {
      case ExportFontFamily.classic:
        return 'Classic';
      case ExportFontFamily.sans:
        return 'Sans';
      case ExportFontFamily.serif:
        return 'Serif';
      case ExportFontFamily.mono:
        return 'Mono';
    }
  }

  Widget _fontScaleSlider(BuildContext context) {
    final p = context.palette;
    final percent = (style.fontScale * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              'Font Scale',
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: p.primaryText,
              ),
            ),
            Text(
              '$percent%',
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: p.accentDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Slider(
          value: style.fontScale.clamp(0.8, 1.3),
          min: 0.8,
          max: 1.3,
          divisions: 10,
          activeColor: p.accent,
          onChanged: (value) =>
              onChanged(style.copyWith(fontScale: value)),
        ),
      ],
    );
  }

  Widget _rowDensityChips(BuildContext context) {
    final p = context.palette;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: ExportRowDensity.values.map((density) {
        final selected = style.rowDensity == density;
        return FilterChip(
          label: Text(
            density.label,
            style: TextStyle(
              fontFamily: 'PlusJakartaSans',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: selected ? p.onAccent : p.primaryText,
            ),
          ),
          selected: selected,
          onSelected: (_) =>
              onChanged(style.copyWith(rowDensity: density)),
          backgroundColor: p.surfaceSecondary,
          selectedColor: p.accent,
          checkmarkColor: p.onAccent,
          side: BorderSide(color: p.border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        );
      }).toList(),
    );
  }

  List<Widget> _structureToggles(BuildContext context) {
    final children = <Widget>[
      _toggleRow(
        context,
        'Table Borders',
        style.showTableBorders,
        (value) => onChanged(style.copyWith(showTableBorders: value)),
      ),
      _toggleRow(
        context,
        'Trainee Name Block',
        style.showTraineeNameBlock,
        (value) => onChanged(style.copyWith(showTraineeNameBlock: value)),
      ),
      if (style.showTraineeNameBlock)
        _toggleRow(
          context,
          'Single-Line Trainee Name',
          style.singleLineTraineeName,
          (value) => onChanged(style.copyWith(singleLineTraineeName: value)),
        ),
      if (kind == ExportReportKind.dailyAttendance) ...<Widget>[
        _toggleRow(
          context,
          'Week 1 / Week 2 Separator',
          style.showWeekSeparator,
          (value) => onChanged(style.copyWith(showWeekSeparator: value)),
        ),
        _toggleRow(
          context,
          'Total Hours Row',
          style.showTotalHoursRow,
          (value) => onChanged(style.copyWith(showTotalHoursRow: value)),
        ),
      ],
      _toggleRow(
        context,
        'Trim Trailing Blank Rows',
        style.trimTrailingBlankRows,
        (value) => onChanged(style.copyWith(trimTrailingBlankRows: value)),
      ),
      _toggleRow(
        context,
        'Signature Block',
        style.showSignatures,
        (value) => onChanged(style.copyWith(showSignatures: value)),
      ),
    ];
    return children.whereType<Widget>().toList(growable: false);
  }

  Widget _toggleRow(
    BuildContext context,
    String label,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: p.primaryText,
              ),
            ),
          ),
          MinimalToggle(value: value, onChanged: onChanged),
        ],
      ),
    );
  }

  List<Widget> _columnSliders(BuildContext context) {
    final weights = _columnWeights();
    return List.generate(4, (index) {
      return _marginSlider(
        context,
        'Col ${index + 1}',
        weights[index],
        _kColumnMin,
        _kColumnMax,
        (value) {
          final next = List<double>.from(_columnWeights());
          next[index] = value;
          onChanged(style.copyWith(columnFlexWeights: next));
        },
      );
    });
  }

  Widget _resetWidthsButton(BuildContext context) {
    final p = context.palette;
    return OutlinedButton.icon(
      icon: const Icon(Icons.refresh, size: 16),
      label: const Text(
        'Reset Widths',
        style: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 13),
      ),
      style: OutlinedButton.styleFrom(
        foregroundColor: p.primaryText,
        backgroundColor: p.background,
        side: BorderSide(color: p.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      onPressed: () =>
          onChanged(style.copyWith(columnFlexWeights: const <double>[])),
    );
  }

  Widget _templateCard(BuildContext context) {
    final p = context.palette;
    return MinimalCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const MinimalCardLabel('REUSABLE TEMPLATE'),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      hasCustomTemplate
                          ? 'Custom template active'
                          : 'No custom template saved.',
                      style: TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: p.primaryText,
                      ),
                    ),
                    if (hasCustomTemplate) ...<Widget>[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: p.lightAccent,
                          borderRadius: BorderRadius.circular(9999),
                          border: Border.all(color: p.border),
                        ),
                        child: Text(
                          'Active',
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                            color: p.accentDark,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              icon: const Icon(Icons.save_outlined, size: 16),
              label: const Text('Save as Reusable Template'),
              onPressed: onSaveAsTemplate,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Reset Style to Default'),
              onPressed: onResetStyle,
            ),
          ),
        ],
      ),
    );
  }
}
