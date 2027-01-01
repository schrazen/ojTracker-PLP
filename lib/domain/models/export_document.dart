import 'dart:convert';

import 'ojt_settings.dart';

/// Supported report formats for editable export documents.
enum ExportReportKind {
  dailyAttendance,
  weeklyProgress;

  String get label {
    switch (this) {
      case ExportReportKind.dailyAttendance:
        return 'Daily Attendance Report';
      case ExportReportKind.weeklyProgress:
        return 'Weekly Progress Report';
    }
  }

  static ExportReportKind fromStorage(String? value) {
    return ExportReportKind.values.firstWhere(
      (e) => e.name == value,
      orElse: () => ExportReportKind.dailyAttendance,
    );
  }
}

/// Visual header layout for exported PDF and DOCX reports.
enum ExportHeaderStyle {
  officialBanner,
  customSchoolHeader,
  textOnlyHeader,
  none;

  String get label {
    switch (this) {
      case ExportHeaderStyle.officialBanner:
        return 'Official PLP & CCS Banner';
      case ExportHeaderStyle.customSchoolHeader:
        return 'Custom School Header';
      case ExportHeaderStyle.textOnlyHeader:
        return 'Minimal Text-Only Header';
      case ExportHeaderStyle.none:
        return 'No Header';
    }
  }

  static ExportHeaderStyle fromStorage(String? value) {
    return ExportHeaderStyle.values.firstWhere(
      (e) => e.name == value,
      orElse: () => ExportHeaderStyle.officialBanner,
    );
  }
}

/// Font pairing preset for exported documents.
enum ExportFontFamily {
  classic,
  sans,
  serif,
  mono;

  String get label {
    switch (this) {
      case ExportFontFamily.classic:
        return 'Classic (Helvetica + Times)';
      case ExportFontFamily.sans:
        return 'Clean Sans (Helvetica)';
      case ExportFontFamily.serif:
        return 'Formal Serif (Times)';
      case ExportFontFamily.mono:
        return 'Monospace (Courier)';
    }
  }

  static ExportFontFamily fromStorage(String? value) {
    return ExportFontFamily.values.firstWhere(
      (e) => e.name == value,
      orElse: () => ExportFontFamily.classic,
    );
  }
}

/// Row vertical spacing density for export tables.
enum ExportRowDensity {
  compact,
  standard,
  spacious;

  String get label {
    switch (this) {
      case ExportRowDensity.compact:
        return 'Compact';
      case ExportRowDensity.standard:
        return 'Standard';
      case ExportRowDensity.spacious:
        return 'Spacious';
    }
  }

  double get attendanceRowHeight {
    switch (this) {
      case ExportRowDensity.compact:
        return 15.0;
      case ExportRowDensity.standard:
        return 18.0;
      case ExportRowDensity.spacious:
        return 23.0;
    }
  }

  double get progressRowMinHeight {
    switch (this) {
      case ExportRowDensity.compact:
        return 40.0;
      case ExportRowDensity.standard:
        return 54.0;
      case ExportRowDensity.spacious:
        return 72.0;
    }
  }

  static ExportRowDensity fromStorage(String? value) {
    return ExportRowDensity.values.firstWhere(
      (e) => e.name == value,
      orElse: () => ExportRowDensity.standard,
    );
  }
}

/// Page layout, typography, header, and table style options for an export.
class ExportStyle {
  const ExportStyle({
    this.pagePreset = PdfPagePreset.folio,
    this.horizontalMarginInches = 1.0,
    this.verticalMarginInches = 0.45,
    this.headerStyle = ExportHeaderStyle.officialBanner,
    this.fontFamily = ExportFontFamily.classic,
    this.fontScale = 1.0,
    this.rowDensity = ExportRowDensity.standard,
    this.showTableBorders = true,
    this.showWeekSeparator = true,
    this.trimTrailingBlankRows = false,
    this.columnFlexWeights = const <double>[],
    this.showTraineeNameBlock = true,
    this.singleLineTraineeName = false,
    this.showTotalHoursRow = true,
    this.showSignatures = true,
  });

  final PdfPagePreset pagePreset;
  final double horizontalMarginInches;
  final double verticalMarginInches;
  final ExportHeaderStyle headerStyle;
  final ExportFontFamily fontFamily;
  final double fontScale;
  final ExportRowDensity rowDensity;
  final bool showTableBorders;
  final bool showWeekSeparator;
  final bool trimTrailingBlankRows;
  final List<double> columnFlexWeights;
  final bool showTraineeNameBlock;
  final bool singleLineTraineeName;
  final bool showTotalHoursRow;
  final bool showSignatures;

  static double _clampHorizontal(double value, double fallback) {
    if (!value.isFinite) return fallback.clamp(0.35, 2.0).toDouble();
    return value.clamp(0.35, 2.0).toDouble();
  }

  static double _clampVertical(double value, double fallback) {
    if (!value.isFinite) return fallback.clamp(0.25, 1.5).toDouble();
    return value.clamp(0.25, 1.5).toDouble();
  }

  static double _clampFontScale(double value, double fallback) {
    if (!value.isFinite) return fallback.clamp(0.8, 1.35).toDouble();
    return value.clamp(0.8, 1.35).toDouble();
  }

  ExportStyle copyWith({
    PdfPagePreset? pagePreset,
    double? horizontalMarginInches,
    double? verticalMarginInches,
    ExportHeaderStyle? headerStyle,
    ExportFontFamily? fontFamily,
    double? fontScale,
    ExportRowDensity? rowDensity,
    bool? showTableBorders,
    bool? showWeekSeparator,
    bool? trimTrailingBlankRows,
    List<double>? columnFlexWeights,
    bool? showTraineeNameBlock,
    bool? singleLineTraineeName,
    bool? showTotalHoursRow,
    bool? showSignatures,
  }) {
    return ExportStyle(
      pagePreset: pagePreset ?? this.pagePreset,
      horizontalMarginInches: horizontalMarginInches == null
          ? this.horizontalMarginInches
          : _clampHorizontal(horizontalMarginInches, this.horizontalMarginInches),
      verticalMarginInches: verticalMarginInches == null
          ? this.verticalMarginInches
          : _clampVertical(verticalMarginInches, this.verticalMarginInches),
      headerStyle: headerStyle ?? this.headerStyle,
      fontFamily: fontFamily ?? this.fontFamily,
      fontScale: fontScale == null
          ? this.fontScale
          : _clampFontScale(fontScale, this.fontScale),
      rowDensity: rowDensity ?? this.rowDensity,
      showTableBorders: showTableBorders ?? this.showTableBorders,
      showWeekSeparator: showWeekSeparator ?? this.showWeekSeparator,
      trimTrailingBlankRows:
          trimTrailingBlankRows ?? this.trimTrailingBlankRows,
      columnFlexWeights: columnFlexWeights == null
          ? this.columnFlexWeights
          : List<double>.unmodifiable(columnFlexWeights),
      showTraineeNameBlock: showTraineeNameBlock ?? this.showTraineeNameBlock,
      singleLineTraineeName:
          singleLineTraineeName ?? this.singleLineTraineeName,
      showTotalHoursRow: showTotalHoursRow ?? this.showTotalHoursRow,
      showSignatures: showSignatures ?? this.showSignatures,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'pagePreset': pagePreset.name,
      'horizontalMarginInches': horizontalMarginInches,
      'verticalMarginInches': verticalMarginInches,
      'headerStyle': headerStyle.name,
      'fontFamily': fontFamily.name,
      'fontScale': fontScale,
      'rowDensity': rowDensity.name,
      'showTableBorders': showTableBorders,
      'showWeekSeparator': showWeekSeparator,
      'trimTrailingBlankRows': trimTrailingBlankRows,
      'columnFlexWeights': columnFlexWeights,
      'showTraineeNameBlock': showTraineeNameBlock,
      'singleLineTraineeName': singleLineTraineeName,
      'showTotalHoursRow': showTotalHoursRow,
      'showSignatures': showSignatures,
    };
  }

  factory ExportStyle.fromMap(Map<String, Object?> map) {
    const defaults = ExportStyle();
    final rawWeights = map['columnFlexWeights'];
    final weights = <double>[];
    if (rawWeights is List) {
      for (final entry in rawWeights) {
        if (entry is num) {
          final value = entry.toDouble();
          if (value.isFinite) weights.add(value);
        } else if (entry is String) {
          final value = double.tryParse(entry.trim());
          if (value != null && value.isFinite) weights.add(value);
        }
      }
    }
    final horizontal = _readDouble(map['horizontalMarginInches']);
    final vertical = _readDouble(map['verticalMarginInches']);
    final scale = _readDouble(map['fontScale']);
    return ExportStyle(
      pagePreset: PdfPagePreset.fromStorage(_readString(map['pagePreset'])),
      horizontalMarginInches: horizontal == null
          ? defaults.horizontalMarginInches
          : _clampHorizontal(horizontal, defaults.horizontalMarginInches),
      verticalMarginInches: vertical == null
          ? defaults.verticalMarginInches
          : _clampVertical(vertical, defaults.verticalMarginInches),
      headerStyle:
          ExportHeaderStyle.fromStorage(_readString(map['headerStyle'])),
      fontFamily: ExportFontFamily.fromStorage(_readString(map['fontFamily'])),
      fontScale: scale == null
          ? defaults.fontScale
          : _clampFontScale(scale, defaults.fontScale),
      rowDensity: ExportRowDensity.fromStorage(_readString(map['rowDensity'])),
      showTableBorders: _readBool(map['showTableBorders'], true),
      showWeekSeparator: _readBool(map['showWeekSeparator'], true),
      trimTrailingBlankRows: _readBool(map['trimTrailingBlankRows'], false),
      columnFlexWeights: List<double>.unmodifiable(weights),
      showTraineeNameBlock: _readBool(map['showTraineeNameBlock'], true),
      singleLineTraineeName: _readBool(map['singleLineTraineeName'], false),
      showTotalHoursRow: _readBool(map['showTotalHoursRow'], true),
      showSignatures: _readBool(map['showSignatures'], true),
    );
  }
}

/// Reusable export customization template saved inside [OjtSettings].
class ExportTemplate {
  const ExportTemplate({
    this.styleOverride,
    this.customAttendanceTitle,
    this.customProgressTitle,
    this.customTraineeLabel,
    this.customFamilySubLabel,
    this.customGivenSubLabel,
    this.customMiddleSubLabel,
    this.customPartnerLabelAttendance,
    this.customPartnerLabelProgress,
    this.customPeriodLabel,
    this.customDepartmentLabel,
    this.customWeekLabelAttendance,
    this.customWeekLabelProgress,
    this.customAttendanceHeaders,
    this.customProgressHeaders,
    this.customTotalHoursLabel,
    this.customTotalHoursUnit,
    this.customAttendanceSignatories,
    this.customProgressSignatories,
    this.extraMetadataFields = const <ExportMetadataField>[],
    this.customAttendanceFields,
    this.customProgressFields,
    this.defaultFooterNote,
  });

  final ExportStyle? styleOverride;
  final String? customAttendanceTitle;
  final String? customProgressTitle;
  final String? customTraineeLabel;
  final String? customFamilySubLabel;
  final String? customGivenSubLabel;
  final String? customMiddleSubLabel;
  final String? customPartnerLabelAttendance;
  final String? customPartnerLabelProgress;
  final String? customPeriodLabel;
  final String? customDepartmentLabel;
  final String? customWeekLabelAttendance;
  final String? customWeekLabelProgress;
  final List<String>? customAttendanceHeaders;
  final List<String>? customProgressHeaders;
  final String? customTotalHoursLabel;
  final String? customTotalHoursUnit;
  final List<ExportSignatory>? customAttendanceSignatories;
  final List<ExportSignatory>? customProgressSignatories;
  final List<ExportMetadataField> extraMetadataFields;

  /// Full list of lines above the table, in order, when customized. Lines with
  /// a built-in id (such as `partner` or `period`) still fill in automatically.
  final List<ExportMetadataField>? customAttendanceFields;
  final List<ExportMetadataField>? customProgressFields;
  final String? defaultFooterNote;

  bool get hasCustomizations {
    if (styleOverride != null) return true;
    if (_hasText(customAttendanceTitle) ||
        _hasText(customProgressTitle) ||
        _hasText(customTraineeLabel) ||
        _hasText(customFamilySubLabel) ||
        _hasText(customGivenSubLabel) ||
        _hasText(customMiddleSubLabel) ||
        _hasText(customPartnerLabelAttendance) ||
        _hasText(customPartnerLabelProgress) ||
        _hasText(customPeriodLabel) ||
        _hasText(customDepartmentLabel) ||
        _hasText(customWeekLabelAttendance) ||
        _hasText(customWeekLabelProgress) ||
        _hasText(customTotalHoursLabel) ||
        _hasText(customTotalHoursUnit) ||
        _hasText(defaultFooterNote)) {
      return true;
    }
    if (customAttendanceHeaders != null && customAttendanceHeaders!.isNotEmpty) {
      return true;
    }
    if (customProgressHeaders != null && customProgressHeaders!.isNotEmpty) {
      return true;
    }
    if (customAttendanceSignatories != null &&
        customAttendanceSignatories!.isNotEmpty) {
      return true;
    }
    if (customProgressSignatories != null &&
        customProgressSignatories!.isNotEmpty) {
      return true;
    }
    if (extraMetadataFields.isNotEmpty) return true;
    return customAttendanceFields != null || customProgressFields != null;
  }

  ExportTemplate copyWith({
    ExportStyle? styleOverride,
    bool clearStyleOverride = false,
    String? customAttendanceTitle,
    String? customProgressTitle,
    String? customTraineeLabel,
    String? customFamilySubLabel,
    String? customGivenSubLabel,
    String? customMiddleSubLabel,
    String? customPartnerLabelAttendance,
    String? customPartnerLabelProgress,
    String? customPeriodLabel,
    String? customDepartmentLabel,
    String? customWeekLabelAttendance,
    String? customWeekLabelProgress,
    List<String>? customAttendanceHeaders,
    List<String>? customProgressHeaders,
    String? customTotalHoursLabel,
    String? customTotalHoursUnit,
    List<ExportSignatory>? customAttendanceSignatories,
    List<ExportSignatory>? customProgressSignatories,
    List<ExportMetadataField>? extraMetadataFields,
    List<ExportMetadataField>? customAttendanceFields,
    List<ExportMetadataField>? customProgressFields,
    String? defaultFooterNote,
  }) {
    return ExportTemplate(
      styleOverride:
          clearStyleOverride ? null : (styleOverride ?? this.styleOverride),
      customAttendanceTitle:
          customAttendanceTitle ?? this.customAttendanceTitle,
      customProgressTitle: customProgressTitle ?? this.customProgressTitle,
      customTraineeLabel: customTraineeLabel ?? this.customTraineeLabel,
      customFamilySubLabel: customFamilySubLabel ?? this.customFamilySubLabel,
      customGivenSubLabel: customGivenSubLabel ?? this.customGivenSubLabel,
      customMiddleSubLabel: customMiddleSubLabel ?? this.customMiddleSubLabel,
      customPartnerLabelAttendance:
          customPartnerLabelAttendance ?? this.customPartnerLabelAttendance,
      customPartnerLabelProgress:
          customPartnerLabelProgress ?? this.customPartnerLabelProgress,
      customPeriodLabel: customPeriodLabel ?? this.customPeriodLabel,
      customDepartmentLabel: customDepartmentLabel ?? this.customDepartmentLabel,
      customWeekLabelAttendance:
          customWeekLabelAttendance ?? this.customWeekLabelAttendance,
      customWeekLabelProgress:
          customWeekLabelProgress ?? this.customWeekLabelProgress,
      customAttendanceHeaders:
          customAttendanceHeaders ?? this.customAttendanceHeaders,
      customProgressHeaders:
          customProgressHeaders ?? this.customProgressHeaders,
      customTotalHoursLabel: customTotalHoursLabel ?? this.customTotalHoursLabel,
      customTotalHoursUnit: customTotalHoursUnit ?? this.customTotalHoursUnit,
      customAttendanceSignatories:
          customAttendanceSignatories ?? this.customAttendanceSignatories,
      customProgressSignatories:
          customProgressSignatories ?? this.customProgressSignatories,
      extraMetadataFields: extraMetadataFields ?? this.extraMetadataFields,
      customAttendanceFields:
          customAttendanceFields ?? this.customAttendanceFields,
      customProgressFields: customProgressFields ?? this.customProgressFields,
      defaultFooterNote: defaultFooterNote ?? this.defaultFooterNote,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'styleOverride': styleOverride?.toMap(),
      'customAttendanceTitle': customAttendanceTitle,
      'customProgressTitle': customProgressTitle,
      'customTraineeLabel': customTraineeLabel,
      'customFamilySubLabel': customFamilySubLabel,
      'customGivenSubLabel': customGivenSubLabel,
      'customMiddleSubLabel': customMiddleSubLabel,
      'customPartnerLabelAttendance': customPartnerLabelAttendance,
      'customPartnerLabelProgress': customPartnerLabelProgress,
      'customPeriodLabel': customPeriodLabel,
      'customDepartmentLabel': customDepartmentLabel,
      'customWeekLabelAttendance': customWeekLabelAttendance,
      'customWeekLabelProgress': customWeekLabelProgress,
      'customAttendanceHeaders': customAttendanceHeaders,
      'customProgressHeaders': customProgressHeaders,
      'customTotalHoursLabel': customTotalHoursLabel,
      'customTotalHoursUnit': customTotalHoursUnit,
      'customAttendanceSignatories': customAttendanceSignatories
          ?.map((e) => e.toMap())
          .toList(growable: false),
      'customProgressSignatories': customProgressSignatories
          ?.map((e) => e.toMap())
          .toList(growable: false),
      'extraMetadataFields': extraMetadataFields
          .map((e) => e.toMap())
          .toList(growable: false),
      'customAttendanceFields': customAttendanceFields
          ?.map((e) => e.toMap())
          .toList(growable: false),
      'customProgressFields': customProgressFields
          ?.map((e) => e.toMap())
          .toList(growable: false),
      'defaultFooterNote': defaultFooterNote,
    };
  }

  factory ExportTemplate.fromMap(Map<String, Object?> map) {
    final rawStyle = map['styleOverride'];
    final style = rawStyle is Map
        ? ExportStyle.fromMap(_stringKeyedMap(rawStyle))
        : null;
    final attendanceHeaders = _readNullableStringList(
      map['customAttendanceHeaders'],
    );
    final progressHeaders = _readNullableStringList(
      map['customProgressHeaders'],
    );
    final attendanceSignatories = _readNullableSignatoryList(
      map['customAttendanceSignatories'],
    );
    final progressSignatories = _readNullableSignatoryList(
      map['customProgressSignatories'],
    );
    final metadata = _readMetadataList(map['extraMetadataFields']);
    return ExportTemplate(
      styleOverride: style,
      customAttendanceTitle: _readNullableString(map['customAttendanceTitle']),
      customProgressTitle: _readNullableString(map['customProgressTitle']),
      customTraineeLabel: _readNullableString(map['customTraineeLabel']),
      customFamilySubLabel: _readNullableString(map['customFamilySubLabel']),
      customGivenSubLabel: _readNullableString(map['customGivenSubLabel']),
      customMiddleSubLabel: _readNullableString(map['customMiddleSubLabel']),
      customPartnerLabelAttendance:
          _readNullableString(map['customPartnerLabelAttendance']),
      customPartnerLabelProgress:
          _readNullableString(map['customPartnerLabelProgress']),
      customPeriodLabel: _readNullableString(map['customPeriodLabel']),
      customDepartmentLabel: _readNullableString(map['customDepartmentLabel']),
      customWeekLabelAttendance:
          _readNullableString(map['customWeekLabelAttendance']),
      customWeekLabelProgress:
          _readNullableString(map['customWeekLabelProgress']),
      customAttendanceHeaders: attendanceHeaders == null
          ? null
          : List<String>.unmodifiable(attendanceHeaders),
      customProgressHeaders: progressHeaders == null
          ? null
          : List<String>.unmodifiable(progressHeaders),
      customTotalHoursLabel: _readNullableString(map['customTotalHoursLabel']),
      customTotalHoursUnit: _readNullableString(map['customTotalHoursUnit']),
      customAttendanceSignatories: attendanceSignatories == null
          ? null
          : List<ExportSignatory>.unmodifiable(attendanceSignatories),
      customProgressSignatories: progressSignatories == null
          ? null
          : List<ExportSignatory>.unmodifiable(progressSignatories),
      extraMetadataFields:
          List<ExportMetadataField>.unmodifiable(metadata),
      customAttendanceFields: map['customAttendanceFields'] is List
          ? List<ExportMetadataField>.unmodifiable(
              _readMetadataList(map['customAttendanceFields']),
            )
          : null,
      customProgressFields: map['customProgressFields'] is List
          ? List<ExportMetadataField>.unmodifiable(
              _readMetadataList(map['customProgressFields']),
            )
          : null,
      defaultFooterNote: _readNullableString(map['defaultFooterNote']),
    );
  }
}

/// Editable metadata row above the report table (single value, range, or short box).
class ExportMetadataField {
  const ExportMetadataField({
    required this.id,
    required this.label,
    this.value = '',
    this.isRange = false,
    this.rangeConnector = 'To',
    this.endValue = '',
    this.isShortBox = false,
  });

  final String id;
  final String label;
  final String value;
  final bool isRange;
  final String rangeConnector;
  final String endValue;
  final bool isShortBox;

  ExportMetadataField copyWith({
    String? id,
    String? label,
    String? value,
    bool? isRange,
    String? rangeConnector,
    String? endValue,
    bool? isShortBox,
  }) {
    return ExportMetadataField(
      id: id ?? this.id,
      label: label ?? this.label,
      value: value ?? this.value,
      isRange: isRange ?? this.isRange,
      rangeConnector: rangeConnector ?? this.rangeConnector,
      endValue: endValue ?? this.endValue,
      isShortBox: isShortBox ?? this.isShortBox,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'label': label,
      'value': value,
      'isRange': isRange,
      'rangeConnector': rangeConnector,
      'endValue': endValue,
      'isShortBox': isShortBox,
    };
  }

  factory ExportMetadataField.fromMap(Map<String, Object?> map) {
    return ExportMetadataField(
      id: _readString(map['id']),
      label: _readString(map['label']),
      value: _readString(map['value']),
      isRange: _readBool(map['isRange'], false),
      rangeConnector: _readStringOr(map['rangeConnector'], 'To'),
      endValue: _readString(map['endValue']),
      isShortBox: _readBool(map['isShortBox'], false),
    );
  }
}

/// Single row in an editable Daily Attendance table.
class ExportAttendanceRow {
  const ExportAttendanceRow({
    required this.id,
    this.isBlankSeparator = false,
    this.dateText = '',
    this.timeInText = '',
    this.timeOutText = '',
    this.hoursText = '',
  });

  final String id;
  final bool isBlankSeparator;
  final String dateText;
  final String timeInText;
  final String timeOutText;
  final String hoursText;

  ExportAttendanceRow copyWith({
    String? id,
    bool? isBlankSeparator,
    String? dateText,
    String? timeInText,
    String? timeOutText,
    String? hoursText,
  }) {
    return ExportAttendanceRow(
      id: id ?? this.id,
      isBlankSeparator: isBlankSeparator ?? this.isBlankSeparator,
      dateText: dateText ?? this.dateText,
      timeInText: timeInText ?? this.timeInText,
      timeOutText: timeOutText ?? this.timeOutText,
      hoursText: hoursText ?? this.hoursText,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'isBlankSeparator': isBlankSeparator,
      'dateText': dateText,
      'timeInText': timeInText,
      'timeOutText': timeOutText,
      'hoursText': hoursText,
    };
  }

  factory ExportAttendanceRow.fromMap(Map<String, Object?> map) {
    return ExportAttendanceRow(
      id: _readString(map['id']),
      isBlankSeparator: _readBool(map['isBlankSeparator'], false),
      dateText: _readString(map['dateText']),
      timeInText: _readString(map['timeInText']),
      timeOutText: _readString(map['timeOutText']),
      hoursText: _readString(map['hoursText']),
    );
  }
}

/// Single row in an editable Weekly Progress table.
class ExportProgressRow {
  const ExportProgressRow({
    required this.id,
    this.isBlankRow = false,
    this.dateText = '',
    this.duties = const <String>[],
    this.problems = const <String>[],
    this.remarks = '',
    this.bulletDuties = true,
    this.bulletProblems = true,
  });

  final String id;
  final bool isBlankRow;
  final String dateText;
  final List<String> duties;
  final List<String> problems;
  final String remarks;
  final bool bulletDuties;
  final bool bulletProblems;

  ExportProgressRow copyWith({
    String? id,
    bool? isBlankRow,
    String? dateText,
    List<String>? duties,
    List<String>? problems,
    String? remarks,
    bool? bulletDuties,
    bool? bulletProblems,
  }) {
    return ExportProgressRow(
      id: id ?? this.id,
      isBlankRow: isBlankRow ?? this.isBlankRow,
      dateText: dateText ?? this.dateText,
      duties: duties ?? this.duties,
      problems: problems ?? this.problems,
      remarks: remarks ?? this.remarks,
      bulletDuties: bulletDuties ?? this.bulletDuties,
      bulletProblems: bulletProblems ?? this.bulletProblems,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'isBlankRow': isBlankRow,
      'dateText': dateText,
      'duties': duties,
      'problems': problems,
      'remarks': remarks,
      'bulletDuties': bulletDuties,
      'bulletProblems': bulletProblems,
    };
  }

  factory ExportProgressRow.fromMap(Map<String, Object?> map) {
    return ExportProgressRow(
      id: _readString(map['id']),
      isBlankRow: _readBool(map['isBlankRow'], false),
      dateText: _readString(map['dateText']),
      duties: List<String>.unmodifiable(_readStringList(map['duties'])),
      problems: List<String>.unmodifiable(_readStringList(map['problems'])),
      remarks: _readString(map['remarks']),
      bulletDuties: _readBool(map['bulletDuties'], true),
      bulletProblems: _readBool(map['bulletProblems'], true),
    );
  }
}

/// Editable signatory block rendered at the bottom of a report sheet.
class ExportSignatory {
  const ExportSignatory({
    required this.id,
    required this.heading,
    this.name = '',
    required this.roleLabel,
    this.subLabel = '',
  });

  final String id;
  final String heading;
  final String name;
  final String roleLabel;
  final String subLabel;

  ExportSignatory copyWith({
    String? id,
    String? heading,
    String? name,
    String? roleLabel,
    String? subLabel,
  }) {
    return ExportSignatory(
      id: id ?? this.id,
      heading: heading ?? this.heading,
      name: name ?? this.name,
      roleLabel: roleLabel ?? this.roleLabel,
      subLabel: subLabel ?? this.subLabel,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'heading': heading,
      'name': name,
      'roleLabel': roleLabel,
      'subLabel': subLabel,
    };
  }

  factory ExportSignatory.fromMap(Map<String, Object?> map) {
    return ExportSignatory(
      id: _readString(map['id']),
      heading: _readString(map['heading']),
      name: _readString(map['name']),
      roleLabel: _readString(map['roleLabel']),
      subLabel: _readString(map['subLabel']),
    );
  }
}

/// One editable report sheet/section (compiled exports contain multiple sheets).
class ExportSheet {
  const ExportSheet({
    required this.id,
    required this.sheetTabLabel,
    required this.documentTitle,
    this.institutionName = 'Pamantasan ng Lungsod ng Pasig',
    this.institutionAddress = 'Alkalde Jose St. Kapasigan, Pasig City',
    this.collegeName = 'College of Computer Studies',
    this.traineeSectionLabel = 'Name of Student Trainee:',
    this.familyName = '',
    this.givenName = '',
    this.middleName = '',
    this.familySubLabel = 'Family Name',
    this.givenSubLabel = 'Given Name',
    this.middleSubLabel = 'Middle Name',
    this.singleLineNameValue = '',
    this.metadataFields = const <ExportMetadataField>[],
    this.tableHeaders = const <String>[],
    this.attendanceRows = const <ExportAttendanceRow>[],
    this.progressRows = const <ExportProgressRow>[],
    this.totalHoursLabel = 'Total No. of Hours Rendered:',
    this.totalHoursUnit = 'hrs.',
    this.autoCalculateTotalHours = true,
    this.totalHoursOverride = '',
    this.signatories = const <ExportSignatory>[],
    this.footerNote = '',
  });

  final String id;
  final String sheetTabLabel;
  final String documentTitle;
  final String institutionName;
  final String institutionAddress;
  final String collegeName;
  final String traineeSectionLabel;
  final String familyName;
  final String givenName;
  final String middleName;
  final String familySubLabel;
  final String givenSubLabel;
  final String middleSubLabel;
  final String singleLineNameValue;
  final List<ExportMetadataField> metadataFields;
  final List<String> tableHeaders;
  final List<ExportAttendanceRow> attendanceRows;
  final List<ExportProgressRow> progressRows;
  final String totalHoursLabel;
  final String totalHoursUnit;
  final bool autoCalculateTotalHours;
  final String totalHoursOverride;
  final List<ExportSignatory> signatories;
  final String footerNote;

  /// Effective total hours string for Daily Attendance sheets.
  String get effectiveTotalHoursText {
    if (!autoCalculateTotalHours) {
      return totalHoursOverride;
    }
    double sum = 0;
    for (final row in attendanceRows) {
      if (row.isBlankSeparator) continue;
      final value = double.tryParse(row.hoursText.trim());
      if (value != null && value.isFinite) {
        sum += value;
      }
    }
    if (sum <= 0) return '';
    final fixed = sum.toStringAsFixed(2);
    if (fixed.endsWith('.00')) {
      return sum.toStringAsFixed(1);
    }
    var trimmed = fixed.replaceFirst(RegExp(r'0+$'), '');
    if (trimmed.endsWith('.')) {
      trimmed = '${trimmed}0';
    }
    return trimmed;
  }

  /// Effective single-line trainee full name when single-line mode is enabled.
  String get effectiveSingleLineName {
    final single = singleLineNameValue.trim();
    if (single.isNotEmpty) return single;
    final family = familyName.trim();
    final given = givenName.trim();
    final middle = middleName.trim();
    if (family.isNotEmpty && (given.isNotEmpty || middle.isNotEmpty)) {
      final rest = <String>[
        if (given.isNotEmpty) given,
        if (middle.isNotEmpty) middle,
      ].join(' ');
      return '$family, $rest';
    }
    return <String>[
      if (family.isNotEmpty) family,
      if (given.isNotEmpty) given,
      if (middle.isNotEmpty) middle,
    ].join(' ');
  }

  ExportSheet copyWith({
    String? id,
    String? sheetTabLabel,
    String? documentTitle,
    String? institutionName,
    String? institutionAddress,
    String? collegeName,
    String? traineeSectionLabel,
    String? familyName,
    String? givenName,
    String? middleName,
    String? familySubLabel,
    String? givenSubLabel,
    String? middleSubLabel,
    String? singleLineNameValue,
    List<ExportMetadataField>? metadataFields,
    List<String>? tableHeaders,
    List<ExportAttendanceRow>? attendanceRows,
    List<ExportProgressRow>? progressRows,
    String? totalHoursLabel,
    String? totalHoursUnit,
    bool? autoCalculateTotalHours,
    String? totalHoursOverride,
    List<ExportSignatory>? signatories,
    String? footerNote,
  }) {
    return ExportSheet(
      id: id ?? this.id,
      sheetTabLabel: sheetTabLabel ?? this.sheetTabLabel,
      documentTitle: documentTitle ?? this.documentTitle,
      institutionName: institutionName ?? this.institutionName,
      institutionAddress: institutionAddress ?? this.institutionAddress,
      collegeName: collegeName ?? this.collegeName,
      traineeSectionLabel: traineeSectionLabel ?? this.traineeSectionLabel,
      familyName: familyName ?? this.familyName,
      givenName: givenName ?? this.givenName,
      middleName: middleName ?? this.middleName,
      familySubLabel: familySubLabel ?? this.familySubLabel,
      givenSubLabel: givenSubLabel ?? this.givenSubLabel,
      middleSubLabel: middleSubLabel ?? this.middleSubLabel,
      singleLineNameValue: singleLineNameValue ?? this.singleLineNameValue,
      metadataFields: metadataFields ?? this.metadataFields,
      tableHeaders: tableHeaders ?? this.tableHeaders,
      attendanceRows: attendanceRows ?? this.attendanceRows,
      progressRows: progressRows ?? this.progressRows,
      totalHoursLabel: totalHoursLabel ?? this.totalHoursLabel,
      totalHoursUnit: totalHoursUnit ?? this.totalHoursUnit,
      autoCalculateTotalHours:
          autoCalculateTotalHours ?? this.autoCalculateTotalHours,
      totalHoursOverride: totalHoursOverride ?? this.totalHoursOverride,
      signatories: signatories ?? this.signatories,
      footerNote: footerNote ?? this.footerNote,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'sheetTabLabel': sheetTabLabel,
      'documentTitle': documentTitle,
      'institutionName': institutionName,
      'institutionAddress': institutionAddress,
      'collegeName': collegeName,
      'traineeSectionLabel': traineeSectionLabel,
      'familyName': familyName,
      'givenName': givenName,
      'middleName': middleName,
      'familySubLabel': familySubLabel,
      'givenSubLabel': givenSubLabel,
      'middleSubLabel': middleSubLabel,
      'singleLineNameValue': singleLineNameValue,
      'metadataFields': metadataFields
          .map((e) => e.toMap())
          .toList(growable: false),
      'tableHeaders': tableHeaders,
      'attendanceRows': attendanceRows
          .map((e) => e.toMap())
          .toList(growable: false),
      'progressRows': progressRows
          .map((e) => e.toMap())
          .toList(growable: false),
      'totalHoursLabel': totalHoursLabel,
      'totalHoursUnit': totalHoursUnit,
      'autoCalculateTotalHours': autoCalculateTotalHours,
      'totalHoursOverride': totalHoursOverride,
      'signatories': signatories
          .map((e) => e.toMap())
          .toList(growable: false),
      'footerNote': footerNote,
    };
  }

  factory ExportSheet.fromMap(Map<String, Object?> map) {
    final rawMetadata = map['metadataFields'];
    final metadata = <ExportMetadataField>[];
    if (rawMetadata is List) {
      for (final entry in rawMetadata) {
        if (entry is Map) {
          metadata.add(ExportMetadataField.fromMap(_stringKeyedMap(entry)));
        }
      }
    }
    final rawAttendance = map['attendanceRows'];
    final attendance = <ExportAttendanceRow>[];
    if (rawAttendance is List) {
      for (final entry in rawAttendance) {
        if (entry is Map) {
          attendance.add(ExportAttendanceRow.fromMap(_stringKeyedMap(entry)));
        }
      }
    }
    final rawProgress = map['progressRows'];
    final progress = <ExportProgressRow>[];
    if (rawProgress is List) {
      for (final entry in rawProgress) {
        if (entry is Map) {
          progress.add(ExportProgressRow.fromMap(_stringKeyedMap(entry)));
        }
      }
    }
    final rawSignatories = map['signatories'];
    final signatories = <ExportSignatory>[];
    if (rawSignatories is List) {
      for (final entry in rawSignatories) {
        if (entry is Map) {
          signatories.add(ExportSignatory.fromMap(_stringKeyedMap(entry)));
        }
      }
    }
    return ExportSheet(
      id: _readString(map['id']),
      sheetTabLabel: _readString(map['sheetTabLabel']),
      documentTitle: _readString(map['documentTitle']),
      institutionName: _readStringOr(
        map['institutionName'],
        'Pamantasan ng Lungsod ng Pasig',
      ),
      institutionAddress: _readStringOr(
        map['institutionAddress'],
        'Alkalde Jose St. Kapasigan, Pasig City',
      ),
      collegeName: _readStringOr(
        map['collegeName'],
        'College of Computer Studies',
      ),
      traineeSectionLabel: _readStringOr(
        map['traineeSectionLabel'],
        'Name of Student Trainee:',
      ),
      familyName: _readString(map['familyName']),
      givenName: _readString(map['givenName']),
      middleName: _readString(map['middleName']),
      familySubLabel: _readStringOr(map['familySubLabel'], 'Family Name'),
      givenSubLabel: _readStringOr(map['givenSubLabel'], 'Given Name'),
      middleSubLabel: _readStringOr(map['middleSubLabel'], 'Middle Name'),
      singleLineNameValue: _readString(map['singleLineNameValue']),
      metadataFields: List<ExportMetadataField>.unmodifiable(metadata),
      tableHeaders: List<String>.unmodifiable(
        _readStringList(map['tableHeaders']),
      ),
      attendanceRows: List<ExportAttendanceRow>.unmodifiable(attendance),
      progressRows: List<ExportProgressRow>.unmodifiable(progress),
      totalHoursLabel: _readStringOr(
        map['totalHoursLabel'],
        'Total No. of Hours Rendered:',
      ),
      totalHoursUnit: _readStringOr(map['totalHoursUnit'], 'hrs.'),
      autoCalculateTotalHours:
          _readBool(map['autoCalculateTotalHours'], true),
      totalHoursOverride: _readString(map['totalHoursOverride']),
      signatories: List<ExportSignatory>.unmodifiable(signatories),
      footerNote: _readString(map['footerNote']),
    );
  }
}

/// Complete editable export document shared by PDF, DOCX, and the In-App Editor.
class ExportDocument {
  const ExportDocument({
    required this.draftKey,
    required this.kind,
    required this.suggestedFileBaseName,
    required this.style,
    required this.sheets,
  });

  final String draftKey;
  final ExportReportKind kind;
  final String suggestedFileBaseName;
  final ExportStyle style;
  final List<ExportSheet> sheets;

  ExportDocument copyWith({
    String? draftKey,
    ExportReportKind? kind,
    String? suggestedFileBaseName,
    ExportStyle? style,
    List<ExportSheet>? sheets,
  }) {
    return ExportDocument(
      draftKey: draftKey ?? this.draftKey,
      kind: kind ?? this.kind,
      suggestedFileBaseName:
          suggestedFileBaseName ?? this.suggestedFileBaseName,
      style: style ?? this.style,
      sheets: sheets ?? this.sheets,
    );
  }

  /// Extracts reusable style, titles, labels, headers, and signatories into an [ExportTemplate].
  ExportTemplate extractTemplate({ExportTemplate? existing}) {
    final base = existing ?? const ExportTemplate();
    if (sheets.isEmpty) {
      return base.copyWith(styleOverride: style);
    }
    final first = sheets.first;
    final isAttendance = kind == ExportReportKind.dailyAttendance;
    final title = first.documentTitle.trim().isNotEmpty
        ? first.documentTitle
        : null;
    final headers =
        first.tableHeaders.isNotEmpty ? first.tableHeaders : null;
    final signatories =
        first.signatories.isNotEmpty ? first.signatories : null;
    return base.copyWith(
      styleOverride: style,
      customAttendanceTitle: isAttendance ? title : null,
      customProgressTitle: isAttendance ? null : title,
      customTraineeLabel: _nonEmptyOrNull(first.traineeSectionLabel),
      customFamilySubLabel: _nonEmptyOrNull(first.familySubLabel),
      customGivenSubLabel: _nonEmptyOrNull(first.givenSubLabel),
      customMiddleSubLabel: _nonEmptyOrNull(first.middleSubLabel),
      customAttendanceHeaders: isAttendance && headers != null
          ? List<String>.unmodifiable(headers)
          : null,
      customProgressHeaders: !isAttendance && headers != null
          ? List<String>.unmodifiable(headers)
          : null,
      customTotalHoursLabel: _nonEmptyOrNull(first.totalHoursLabel),
      customTotalHoursUnit: _nonEmptyOrNull(first.totalHoursUnit),
      customAttendanceSignatories: isAttendance && signatories != null
          ? List<ExportSignatory>.unmodifiable(signatories)
          : null,
      customProgressSignatories: !isAttendance && signatories != null
          ? List<ExportSignatory>.unmodifiable(signatories)
          : null,
      customAttendanceFields: isAttendance
          ? List<ExportMetadataField>.unmodifiable(first.metadataFields)
          : null,
      customProgressFields: isAttendance
          ? null
          : List<ExportMetadataField>.unmodifiable(first.metadataFields),
      defaultFooterNote: _nonEmptyOrNull(first.footerNote),
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'draftKey': draftKey,
      'kind': kind.name,
      'suggestedFileBaseName': suggestedFileBaseName,
      'style': style.toMap(),
      'sheets': sheets.map((e) => e.toMap()).toList(growable: false),
    };
  }

  factory ExportDocument.fromMap(Map<String, Object?> map) {
    final rawStyle = map['style'];
    final style = rawStyle is Map
        ? ExportStyle.fromMap(_stringKeyedMap(rawStyle))
        : const ExportStyle();
    final rawSheets = map['sheets'];
    final sheets = <ExportSheet>[];
    if (rawSheets is List) {
      for (final entry in rawSheets) {
        if (entry is Map) {
          sheets.add(ExportSheet.fromMap(_stringKeyedMap(entry)));
        }
      }
    }
    return ExportDocument(
      draftKey: _readString(map['draftKey']),
      kind: ExportReportKind.fromStorage(_readString(map['kind'])),
      suggestedFileBaseName: _readString(map['suggestedFileBaseName']),
      style: style,
      sheets: List<ExportSheet>.unmodifiable(sheets),
    );
  }

  String toJson() => jsonEncode(toMap());

  factory ExportDocument.fromJson(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is Map) {
      return ExportDocument.fromMap(_stringKeyedMap(decoded));
    }
    return const ExportDocument(
      draftKey: '',
      kind: ExportReportKind.dailyAttendance,
      suggestedFileBaseName: '',
      style: ExportStyle(),
      sheets: <ExportSheet>[],
    );
  }
}

/// Persisted detached draft stored in SQLite `export_drafts` table.
class SavedExportDraft {
  const SavedExportDraft({
    required this.draftKey,
    required this.reportType,
    required this.title,
    required this.updatedAt,
    required this.payloadJson,
  });

  final String draftKey;
  final String reportType;
  final String title;
  final DateTime updatedAt;
  final String payloadJson;

  SavedExportDraft copyWith({
    String? draftKey,
    String? reportType,
    String? title,
    DateTime? updatedAt,
    String? payloadJson,
  }) {
    return SavedExportDraft(
      draftKey: draftKey ?? this.draftKey,
      reportType: reportType ?? this.reportType,
      title: title ?? this.title,
      updatedAt: updatedAt ?? this.updatedAt,
      payloadJson: payloadJson ?? this.payloadJson,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'draft_key': draftKey,
      'report_type': reportType,
      'title': title,
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'payload_json': payloadJson,
    };
  }

  factory SavedExportDraft.fromMap(Map<String, Object?> map) {
    final rawUpdatedAt = map['updated_at'] ?? map['updatedAt'];
    DateTime updatedAt;
    if (rawUpdatedAt is DateTime) {
      updatedAt = rawUpdatedAt;
    } else if (rawUpdatedAt is String) {
      updatedAt =
          DateTime.tryParse(rawUpdatedAt) ?? DateTime.utc(1970, 1, 1);
    } else if (rawUpdatedAt is num) {
      updatedAt = DateTime.fromMillisecondsSinceEpoch(
        rawUpdatedAt.toInt(),
        isUtc: true,
      );
    } else {
      updatedAt = DateTime.utc(1970, 1, 1);
    }
    return SavedExportDraft(
      draftKey: _readString(map['draft_key'] ?? map['draftKey']),
      reportType: _readString(map['report_type'] ?? map['reportType']),
      title: _readString(map['title']),
      updatedAt: updatedAt,
      payloadJson: _readString(
        map['payload_json'] ?? map['payloadJson'],
      ),
    );
  }
}

Map<String, Object?> _stringKeyedMap(Map<dynamic, dynamic> raw) {
  return raw.map(
    (key, value) => MapEntry(key.toString(), value as Object?),
  );
}

String _readString(Object? value) {
  if (value is String) return value;
  if (value == null) return '';
  return value.toString();
}

String? _readNullableString(Object? value) {
  if (value == null) return null;
  if (value is String) return value;
  return value.toString();
}

String _readStringOr(Object? value, String fallback) {
  if (value is String) return value;
  if (value == null) return fallback;
  return value.toString();
}

double? _readDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim());
  return null;
}

bool _readBool(Object? value, bool fallback) {
  if (value is bool) return value;
  return fallback;
}

List<String> _readStringList(Object? value) {
  if (value is! List) return const <String>[];
  return value.map((e) => _readString(e)).toList(growable: false);
}

List<String>? _readNullableStringList(Object? value) {
  if (value is! List) return null;
  return value.map((e) => _readString(e)).toList(growable: false);
}

List<ExportSignatory>? _readNullableSignatoryList(Object? value) {
  if (value is! List) return null;
  final result = <ExportSignatory>[];
  for (final entry in value) {
    if (entry is Map) {
      result.add(ExportSignatory.fromMap(_stringKeyedMap(entry)));
    }
  }
  return result;
}

List<ExportMetadataField> _readMetadataList(Object? value) {
  if (value is! List) return const <ExportMetadataField>[];
  final result = <ExportMetadataField>[];
  for (final entry in value) {
    if (entry is Map) {
      result.add(ExportMetadataField.fromMap(_stringKeyedMap(entry)));
    }
  }
  return result;
}

bool _hasText(String? value) => value != null && value.trim().isNotEmpty;

String? _nonEmptyOrNull(String value) =>
    value.trim().isNotEmpty ? value : null;
