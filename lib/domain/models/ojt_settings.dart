import 'dart:convert';

import 'export_document.dart';

/// How time worked past official shift end is counted.
enum OvertimeRule {
  wholeHourOnly,
  capAtRegular,
  exactMinutes;

  String get label {
    switch (this) {
      case OvertimeRule.wholeHourOnly:
        return 'Whole-hour OT blocks';
      case OvertimeRule.capAtRegular:
        return 'Cap at shift end';
      case OvertimeRule.exactMinutes:
        return 'Exact OT minutes';
    }
  }

  static OvertimeRule fromStorage(String? value) {
    return OvertimeRule.values.firstWhere(
      (e) => e.name == value,
      orElse: () => OvertimeRule.wholeHourOnly,
    );
  }
}

/// How fractional minutes converted to 2-decimal hours are rounded.
enum HoursRoundingMode {
  truncate,
  round;

  String get label {
    switch (this) {
      case HoursRoundingMode.truncate:
        return 'Whole hour (floor, e.g. 7.0)';
      case HoursRoundingMode.round:
        return 'Whole hour (round, e.g. 8.0)';
    }
  }

  static HoursRoundingMode fromStorage(String? value) {
    return HoursRoundingMode.values.firstWhere(
      (e) => e.name == value,
      orElse: () => HoursRoundingMode.truncate,
    );
  }
}

/// Paper dimensions used when generating OJT PDF reports.
enum PdfPagePreset {
  folio,
  legal,
  letter,
  a4;

  String get label {
    switch (this) {
      case PdfPagePreset.folio:
        return 'Folio (8.5" × 13")';
      case PdfPagePreset.legal:
        return 'Legal (8.5" × 14")';
      case PdfPagePreset.letter:
        return 'Letter (8.5" × 11")';
      case PdfPagePreset.a4:
        return 'A4 (210 × 297 mm)';
    }
  }

  static PdfPagePreset fromStorage(String? value) {
    return PdfPagePreset.values.firstWhere(
      (e) => e.name == value,
      orElse: () => PdfPagePreset.folio,
    );
  }
}

/// How shift reminder notifications behave.
enum NotificationMode {
  exactOnly,
  withPreReminders;

  String get label {
    switch (this) {
      case NotificationMode.exactOnly:
        return 'One-time (Exact time)';
      case NotificationMode.withPreReminders:
        return 'Multiple (Soon + Exact)';
    }
  }

  static NotificationMode fromStorage(String? value) {
    return NotificationMode.values.firstWhere(
      (e) => e.name == value,
      orElse: () => NotificationMode.withPreReminders,
    );
  }
}

/// Curated minimalist color theme presets: six classic ones, then the charm
/// themes, which also bring their own loading cat and app icon.
enum AppThemePreset {
  sageCream,
  slateMist,
  warmStone,
  monochromeInk,
  charcoalSageDark,
  espressoClayDark,
  lilyPond,
  inkLemon,
  plumMoon,
  sakura,
  softCloud,
  honey,
  cherry,
  starlight;

  String get label {
    switch (this) {
      case AppThemePreset.sageCream:
        return 'Sage & Cream';
      case AppThemePreset.slateMist:
        return 'Slate & Mist';
      case AppThemePreset.warmStone:
        return 'Warm Stone';
      case AppThemePreset.monochromeInk:
        return 'Monochrome Ink';
      case AppThemePreset.charcoalSageDark:
        return 'Charcoal Sage';
      case AppThemePreset.espressoClayDark:
        return 'Espresso Clay';
      case AppThemePreset.lilyPond:
        return 'Lily Pond';
      case AppThemePreset.inkLemon:
        return 'Ink & Lemon';
      case AppThemePreset.plumMoon:
        return 'Plum Moon';
      case AppThemePreset.sakura:
        return 'Sakura';
      case AppThemePreset.softCloud:
        return 'Soft Cloud';
      case AppThemePreset.honey:
        return 'Honey';
      case AppThemePreset.cherry:
        return 'Cherry';
      case AppThemePreset.starlight:
        return 'Starlight';
    }
  }

  String get subtitle {
    switch (this) {
      case AppThemePreset.sageCream:
        return 'Light • Muted sage';
      case AppThemePreset.slateMist:
        return 'Light • Dusty slate';
      case AppThemePreset.warmStone:
        return 'Light • Soft taupe';
      case AppThemePreset.monochromeInk:
        return 'Light • Pure graphite';
      case AppThemePreset.charcoalSageDark:
        return 'Dark • Night sage';
      case AppThemePreset.espressoClayDark:
        return 'Dark • Warm clay';
      case AppThemePreset.lilyPond:
        return 'Light • Leaf green';
      case AppThemePreset.inkLemon:
        return 'Light • Ink and yellow';
      case AppThemePreset.plumMoon:
        return 'Dark • Plum and lilac';
      case AppThemePreset.sakura:
        return 'Light • Soft pink';
      case AppThemePreset.softCloud:
        return 'Light • Sky blue';
      case AppThemePreset.honey:
        return 'Light • Warm amber';
      case AppThemePreset.cherry:
        return 'Light • Cherry red';
      case AppThemePreset.starlight:
        return 'Light • Dreamy lilac';
    }
  }

  bool get isDark =>
      this == AppThemePreset.charcoalSageDark ||
      this == AppThemePreset.espressoClayDark ||
      this == AppThemePreset.plumMoon;

  /// Whether this theme has its own loading cat and app icon.
  bool get isCharm => index >= AppThemePreset.lilyPond.index;

  static AppThemePreset fromStorage(String? value) {
    return AppThemePreset.values.firstWhere(
      (e) => e.name == value,
      orElse: () => AppThemePreset.sageCream,
    );
  }
}

/// Customizable user profile, form metadata, schedule, and calculation rules.
class OjtSettings {
  const OjtSettings({
    this.institutionName = 'Pamantasan ng Lungsod ng Pasig',
    this.institutionAddress = 'Alkalde Jose St. Kapasigan, Pasig City',
    this.collegeName = 'College of Computer Studies',
    this.leftLogoPath,
    this.rightLogoPath,
    this.familyName = '',
    this.givenName = '',
    this.middleName = '',
    this.trainingPartner = '',
    this.departmentAssigned = '',
    this.supervisorName = '',
    this.coordinatorName = '',
    this.ojtStartDate = '2026-12-01',
    this.ojtEndDate,
    this.excludedDates = const <String>[],
    this.requiredTotalHours = 486.0,
    this.workDays = const <int>[1, 2, 3, 4, 5],
    this.deductLunchBreak = true,
    this.lunchBreakMinutes = 60,
    this.lunchMinElapsedMinutes = 300,
    this.useShiftClamping = true,
    this.shiftStartMinutes = 480,
    this.shiftEndMinutes = 1020,
    this.defaultPlannedOtMinutes = 0,
    this.overtimeRule = OvertimeRule.wholeHourOnly,
    this.roundingMode = HoursRoundingMode.truncate,
    this.pagePreset = PdfPagePreset.folio,
    this.useOfficialHeaderBanner = true,
    this.includeUnloggedHolidays = false,
    this.exportLoggedDaysOnly = true,
    this.removeExtraPdfRows = false,
    this.notificationsEnabled = false,
    this.notificationMode = NotificationMode.withPreReminders,
    this.preReminderMinutes = 15,
    this.notifyTimeIn = true,
    this.notifyTimeOut = true,
    this.useExactAlarms = false,
    this.showOnDutyNotification = true,
    this.enableTimeGuardWarnings = true,
    this.savedDutySnippets = const <String>[],
    this.themePreset = AppThemePreset.sageCream,
    this.exportTemplate,
  });

  final String institutionName;
  final String institutionAddress;
  final String collegeName;
  final String? leftLogoPath;
  final String? rightLogoPath;

  final String familyName;
  final String givenName;
  final String middleName;
  final String trainingPartner;
  final String departmentAssigned;
  final String supervisorName;
  final String coordinatorName;

  /// ISO `yyyy-MM-dd` anchor date for Week 1 numbering.
  final String ojtStartDate;

  /// Optional ISO `yyyy-MM-dd` end date cap for the OJT schedule.
  final String? ojtEndDate;

  /// Specific `yyyy-MM-dd` non-duty dates skipped from active report schedules.
  final List<String> excludedDates;
  final double requiredTotalHours;

  /// ISO weekday integers (`1` = Monday .. `7` = Sunday).
  final List<int> workDays;

  /// Whether a 1-hour lunch break is deducted from daily rendered hours.
  final bool deductLunchBreak;
  final int lunchBreakMinutes;
  final int lunchMinElapsedMinutes;

  /// Whether early Time-In is clamped to [shiftStartMinutes] and overtime
  /// follows [overtimeRule].
  final bool useShiftClamping;
  final int shiftStartMinutes;
  final int shiftEndMinutes;

  /// Default daily planned overtime minutes applied to future/unset days.
  final int defaultPlannedOtMinutes;
  final OvertimeRule overtimeRule;
  final HoursRoundingMode roundingMode;
  final PdfPagePreset pagePreset;
  final bool useOfficialHeaderBanner;
  final bool includeUnloggedHolidays;
  final bool exportLoggedDaysOnly;
  final bool removeExtraPdfRows;

  final bool notificationsEnabled;
  final NotificationMode notificationMode;
  final int preReminderMinutes;
  final bool notifyTimeIn;
  final bool notifyTimeOut;
  final bool useExactAlarms;
  final bool showOnDutyNotification;
  final bool enableTimeGuardWarnings;
  final List<String> savedDutySnippets;
  final AppThemePreset themePreset;
  final ExportTemplate? exportTemplate;

  String get fullNameDisplay {
    final parts = <String>[familyName, givenName, middleName]
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    return parts.join(' ');
  }

  /// Applies the Dec 2026 – Feb 2027 Mon–Sat OJT schedule preset with the
  /// year-end break dates (`Dec 26`, `Jan 2`, `Jan 30`) skipped and unlogged
  /// holidays (`Dec 24`, `Dec 25`, `Dec 30`, `Dec 31`, `Jan 1`) exempted.
  OjtSettings withDecFebSchedulePreset() {
    return copyWith(
      ojtStartDate: '2026-12-07',
      ojtEndDate: '2027-02-23',
      workDays: const <int>[1, 2, 3, 4, 5, 6],
      excludedDates: const <String>[
        '2026-12-26',
        '2027-01-02',
        '2027-01-30',
      ],
      includeUnloggedHolidays: false,
    );
  }

  OjtSettings copyWith({
    String? institutionName,
    String? institutionAddress,
    String? collegeName,
    String? leftLogoPath,
    bool clearLeftLogoPath = false,
    String? rightLogoPath,
    bool clearRightLogoPath = false,
    String? familyName,
    String? givenName,
    String? middleName,
    String? trainingPartner,
    String? departmentAssigned,
    String? supervisorName,
    String? coordinatorName,
    String? ojtStartDate,
    String? ojtEndDate,
    bool clearOjtEndDate = false,
    List<String>? excludedDates,
    double? requiredTotalHours,
    List<int>? workDays,
    bool? deductLunchBreak,
    int? lunchBreakMinutes,
    int? lunchMinElapsedMinutes,
    bool? useShiftClamping,
    int? shiftStartMinutes,
    int? shiftEndMinutes,
    int? defaultPlannedOtMinutes,
    OvertimeRule? overtimeRule,
    HoursRoundingMode? roundingMode,
    PdfPagePreset? pagePreset,
    bool? useOfficialHeaderBanner,
    bool? includeUnloggedHolidays,
    bool? exportLoggedDaysOnly,
    bool? removeExtraPdfRows,
    bool? notificationsEnabled,
    NotificationMode? notificationMode,
    int? preReminderMinutes,
    bool? notifyTimeIn,
    bool? notifyTimeOut,
    bool? useExactAlarms,
    bool? showOnDutyNotification,
    bool? enableTimeGuardWarnings,
    List<String>? savedDutySnippets,
    AppThemePreset? themePreset,
    ExportTemplate? exportTemplate,
    bool clearExportTemplate = false,
  }) {
    return OjtSettings(
      institutionName: institutionName ?? this.institutionName,
      institutionAddress: institutionAddress ?? this.institutionAddress,
      collegeName: collegeName ?? this.collegeName,
      leftLogoPath:
          clearLeftLogoPath ? null : (leftLogoPath ?? this.leftLogoPath),
      rightLogoPath:
          clearRightLogoPath ? null : (rightLogoPath ?? this.rightLogoPath),
      familyName: familyName ?? this.familyName,
      givenName: givenName ?? this.givenName,
      middleName: middleName ?? this.middleName,
      trainingPartner: trainingPartner ?? this.trainingPartner,
      departmentAssigned: departmentAssigned ?? this.departmentAssigned,
      supervisorName: supervisorName ?? this.supervisorName,
      coordinatorName: coordinatorName ?? this.coordinatorName,
      ojtStartDate: ojtStartDate ?? this.ojtStartDate,
      ojtEndDate: clearOjtEndDate ? null : (ojtEndDate ?? this.ojtEndDate),
      excludedDates: excludedDates ?? this.excludedDates,
      requiredTotalHours: requiredTotalHours ?? this.requiredTotalHours,
      workDays: workDays ?? this.workDays,
      deductLunchBreak: deductLunchBreak ?? this.deductLunchBreak,
      lunchBreakMinutes: lunchBreakMinutes ?? this.lunchBreakMinutes,
      lunchMinElapsedMinutes:
          lunchMinElapsedMinutes ?? this.lunchMinElapsedMinutes,
      useShiftClamping: useShiftClamping ?? this.useShiftClamping,
      shiftStartMinutes: shiftStartMinutes ?? this.shiftStartMinutes,
      shiftEndMinutes: shiftEndMinutes ?? this.shiftEndMinutes,
      defaultPlannedOtMinutes:
          defaultPlannedOtMinutes ?? this.defaultPlannedOtMinutes,
      overtimeRule: overtimeRule ?? this.overtimeRule,
      roundingMode: roundingMode ?? this.roundingMode,
      pagePreset: pagePreset ?? this.pagePreset,
      useOfficialHeaderBanner:
          useOfficialHeaderBanner ?? this.useOfficialHeaderBanner,
      includeUnloggedHolidays:
          includeUnloggedHolidays ?? this.includeUnloggedHolidays,
      exportLoggedDaysOnly: exportLoggedDaysOnly ?? this.exportLoggedDaysOnly,
      removeExtraPdfRows: removeExtraPdfRows ?? this.removeExtraPdfRows,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      notificationMode: notificationMode ?? this.notificationMode,
      preReminderMinutes: preReminderMinutes ?? this.preReminderMinutes,
      notifyTimeIn: notifyTimeIn ?? this.notifyTimeIn,
      notifyTimeOut: notifyTimeOut ?? this.notifyTimeOut,
      useExactAlarms: useExactAlarms ?? this.useExactAlarms,
      showOnDutyNotification:
          showOnDutyNotification ?? this.showOnDutyNotification,
      enableTimeGuardWarnings:
          enableTimeGuardWarnings ?? this.enableTimeGuardWarnings,
      savedDutySnippets: savedDutySnippets ?? this.savedDutySnippets,
      themePreset: themePreset ?? this.themePreset,
      exportTemplate: clearExportTemplate
          ? null
          : (exportTemplate ?? this.exportTemplate),
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'institutionName': institutionName,
      'institutionAddress': institutionAddress,
      'collegeName': collegeName,
      'leftLogoPath': leftLogoPath,
      'rightLogoPath': rightLogoPath,
      'familyName': familyName,
      'givenName': givenName,
      'middleName': middleName,
      'trainingPartner': trainingPartner,
      'departmentAssigned': departmentAssigned,
      'supervisorName': supervisorName,
      'coordinatorName': coordinatorName,
      'ojtStartDate': ojtStartDate,
      'ojtEndDate': ojtEndDate,
      'excludedDates': excludedDates,
      'requiredTotalHours': requiredTotalHours,
      'workDays': workDays,
      'deductLunchBreak': deductLunchBreak,
      'lunchBreakMinutes': lunchBreakMinutes,
      'lunchMinElapsedMinutes': lunchMinElapsedMinutes,
      'useShiftClamping': useShiftClamping,
      'shiftStartMinutes': shiftStartMinutes,
      'shiftEndMinutes': shiftEndMinutes,
      'defaultPlannedOtMinutes': defaultPlannedOtMinutes,
      'overtimeRule': overtimeRule.name,
      'roundingMode': roundingMode.name,
      'pagePreset': pagePreset.name,
      'useOfficialHeaderBanner': useOfficialHeaderBanner,
      'includeUnloggedHolidays': includeUnloggedHolidays,
      'exportLoggedDaysOnly': exportLoggedDaysOnly,
      'removeExtraPdfRows': removeExtraPdfRows,
      'notificationsEnabled': notificationsEnabled,
      'notificationMode': notificationMode.name,
      'preReminderMinutes': preReminderMinutes,
      'notifyTimeIn': notifyTimeIn,
      'notifyTimeOut': notifyTimeOut,
      'useExactAlarms': useExactAlarms,
      'showOnDutyNotification': showOnDutyNotification,
      'enableTimeGuardWarnings': enableTimeGuardWarnings,
      'savedDutySnippets': savedDutySnippets,
      'themePreset': themePreset.name,
      'exportTemplate': exportTemplate?.toMap(),
    };
  }

  factory OjtSettings.fromMap(Map<String, Object?> map) {
    final rawWorkDays = map['workDays'];
    final parsedWorkDays = rawWorkDays is List
        ? rawWorkDays.map((e) => (e as num).toInt()).toList(growable: false)
        : const <int>[1, 2, 3, 4, 5];
    final rawExcluded = map['excludedDates'];
    final parsedExcluded = rawExcluded is List
        ? rawExcluded.map((e) => e.toString()).toList(growable: false)
        : const <String>[];
    final rawSnippets = map['savedDutySnippets'];
    final parsedSnippets = rawSnippets is List
        ? rawSnippets
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList(growable: false)
        : const <String>[];

    return OjtSettings(
      institutionName:
          (map['institutionName'] as String?) ?? 'Pamantasan ng Lungsod ng Pasig',
      institutionAddress: (map['institutionAddress'] as String?) ??
          'Alkalde Jose St. Kapasigan, Pasig City',
      collegeName:
          (map['collegeName'] as String?) ?? 'College of Computer Studies',
      leftLogoPath: map['leftLogoPath'] as String?,
      rightLogoPath: map['rightLogoPath'] as String?,
      familyName: (map['familyName'] as String?) ?? '',
      givenName: (map['givenName'] as String?) ?? '',
      middleName: (map['middleName'] as String?) ?? '',
      trainingPartner: (map['trainingPartner'] as String?) ?? '',
      departmentAssigned: (map['departmentAssigned'] as String?) ?? '',
      supervisorName: (map['supervisorName'] as String?) ?? '',
      coordinatorName: (map['coordinatorName'] as String?) ?? '',
      ojtStartDate: (map['ojtStartDate'] as String?) ?? '2026-12-01',
      ojtEndDate: map['ojtEndDate'] as String?,
      excludedDates: parsedExcluded,
      requiredTotalHours:
          (map['requiredTotalHours'] as num?)?.toDouble() ?? 486.0,
      workDays: parsedWorkDays.isEmpty ? const <int>[1, 2, 3, 4, 5] : parsedWorkDays,
      deductLunchBreak: (map['deductLunchBreak'] as bool?) ?? true,
      lunchBreakMinutes: (map['lunchBreakMinutes'] as num?)?.toInt() ?? 60,
      lunchMinElapsedMinutes:
          (map['lunchMinElapsedMinutes'] as num?)?.toInt() ?? 300,
      useShiftClamping: (map['useShiftClamping'] as bool?) ?? true,
      shiftStartMinutes: (map['shiftStartMinutes'] as num?)?.toInt() ?? 480,
      shiftEndMinutes: (map['shiftEndMinutes'] as num?)?.toInt() ?? 1020,
      defaultPlannedOtMinutes:
          (map['defaultPlannedOtMinutes'] as num?)?.toInt() ?? 0,
      overtimeRule: OvertimeRule.fromStorage(map['overtimeRule'] as String?),
      roundingMode:
          HoursRoundingMode.fromStorage(map['roundingMode'] as String?),
      pagePreset: PdfPagePreset.fromStorage(map['pagePreset'] as String?),
      useOfficialHeaderBanner:
          (map['useOfficialHeaderBanner'] as bool?) ?? true,
      includeUnloggedHolidays:
          (map['includeUnloggedHolidays'] as bool?) ?? false,
      exportLoggedDaysOnly:
          (map['exportLoggedDaysOnly'] as bool?) ?? true,
      removeExtraPdfRows: (map['removeExtraPdfRows'] as bool?) ?? false,
      notificationsEnabled: (map['notificationsEnabled'] as bool?) ?? false,
      notificationMode:
          NotificationMode.fromStorage(map['notificationMode'] as String?),
      preReminderMinutes: (map['preReminderMinutes'] as num?)?.toInt() ?? 15,
      notifyTimeIn: (map['notifyTimeIn'] as bool?) ?? true,
      notifyTimeOut: (map['notifyTimeOut'] as bool?) ?? true,
      useExactAlarms: (map['useExactAlarms'] as bool?) ?? false,
      showOnDutyNotification:
          (map['showOnDutyNotification'] as bool?) ?? true,
      enableTimeGuardWarnings:
          (map['enableTimeGuardWarnings'] as bool?) ?? true,
      savedDutySnippets: parsedSnippets,
      themePreset: AppThemePreset.fromStorage(map['themePreset'] as String?),
      exportTemplate: _parseExportTemplate(map['exportTemplate']),
    );
  }

  static ExportTemplate? _parseExportTemplate(Object? raw) {
    if (raw is! Map) return null;
    final map = <String, Object?>{};
    raw.forEach((key, value) {
      map[key.toString()] = value;
    });
    return ExportTemplate.fromMap(map);
  }

  String toJson() => jsonEncode(toMap());

  factory OjtSettings.fromJson(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) {
      return OjtSettings.fromMap(decoded.cast<String, Object?>());
    }
    return const OjtSettings();
  }
}
