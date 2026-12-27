import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/repositories/ojt_repository.dart';
import '../../data/services/notification_service.dart';
import '../../domain/models/attendance_entry.dart';
import '../../domain/models/export_document.dart';
import '../../domain/models/holiday_entry.dart';
import '../../domain/models/ojt_settings.dart';
import '../../domain/models/weekly_progress_entry.dart';
import '../../domain/services/backup_service.dart';
import '../../domain/services/export_document_builder.dart';
import '../../domain/services/hours_calculator.dart';
import '../../domain/services/ojt_forecast_service.dart';
import '../../domain/services/ph_holiday_calendar.dart';
import '../../domain/services/week_organizer.dart';

/// Central MVVM ViewModel managing offline attendance logs, weekly progress,
/// holiday lookups, customizable settings, and PDF/DOCX exports.
class OjtViewModel extends ChangeNotifier {
  OjtViewModel({
    OjtRepository? repository,
    NotificationService? notificationService,
  })  : _repository = repository ?? OjtRepository(),
        _notificationService = notificationService ?? NotificationService();

  static String attendanceDraftKey(int pairIndex) =>
      'attendance_pair_$pairIndex';
  static String progressDraftKey(int weekNumber) => 'progress_week_$weekNumber';
  static const String compiledAttendanceDraftKey = 'compiled_attendance';
  static const String compiledProgressDraftKey = 'compiled_progress';
  static const String textSummaryDraftKey = 'text_summary';

  final OjtRepository _repository;
  final NotificationService _notificationService;

  bool _isLoading = true;
  bool get isLoading => _isLoading;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  OjtSettings _settings = const OjtSettings();
  OjtSettings get settings => _settings;

  Map<String, AttendanceEntry> _attendanceMap = <String, AttendanceEntry>{};
  Map<String, AttendanceEntry> get attendanceMap =>
      Map<String, AttendanceEntry>.unmodifiable(_attendanceMap);

  Map<String, WeeklyProgressEntry> _progressMap =
      <String, WeeklyProgressEntry>{};
  Map<String, WeeklyProgressEntry> get progressMap =>
      Map<String, WeeklyProgressEntry>.unmodifiable(_progressMap);

  Map<String, HolidayEntry> _customHolidays = <String, HolidayEntry>{};
  Map<String, HolidayEntry> get customHolidays =>
      Map<String, HolidayEntry>.unmodifiable(_customHolidays);

  Map<String, SavedExportDraft> _exportDrafts =
      <String, SavedExportDraft>{};
  Map<String, SavedExportDraft> get exportDrafts =>
      Map<String, SavedExportDraft>.unmodifiable(_exportDrafts);

  Future<void> initialize() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _notificationService.initialize();
      final results = await Future.wait<Object>(<Future<Object>>[
        _repository.loadSettings(),
        _repository.loadAllAttendance(),
        _repository.loadAllProgress(),
        _repository.loadCustomHolidays(),
        _repository.loadAllExportDrafts(),
      ]);
      _settings = results[0] as OjtSettings;
      _attendanceMap = results[1] as Map<String, AttendanceEntry>;
      _progressMap = results[2] as Map<String, WeeklyProgressEntry>;
      _customHolidays = results[3] as Map<String, HolidayEntry>;
      _exportDrafts = results[4] as Map<String, SavedExportDraft>;
      await _backfillShiftSnapshotsV4();
      await _syncNotifications();
    } catch (e) {
      _errorMessage = 'Failed to load local OJT data: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Reloads settings, attendance logs, weekly progress, and custom holidays
  /// from local storage without triggering the startup splash screen.
  Future<void> refresh() async {
    _errorMessage = null;
    try {
      final results = await Future.wait<Object>(<Future<Object>>[
        _repository.loadSettings(),
        _repository.loadAllAttendance(),
        _repository.loadAllProgress(),
        _repository.loadCustomHolidays(),
        _repository.loadAllExportDrafts(),
      ]);
      _settings = results[0] as OjtSettings;
      _attendanceMap = results[1] as Map<String, AttendanceEntry>;
      _progressMap = results[2] as Map<String, WeeklyProgressEntry>;
      _customHolidays = results[3] as Map<String, HolidayEntry>;
      _exportDrafts = results[4] as Map<String, SavedExportDraft>;
      await _syncNotifications();
    } catch (e) {
      _errorMessage = 'Failed to refresh local OJT data: $e';
    }
    notifyListeners();
  }

  /// Total rendered hours across all logged attendance days.
  double get totalRenderedHours {
    double sum = 0.0;
    for (final entry in _attendanceMap.values) {
      final hrs = _repository.computeHours(entry, _settings);
      if (hrs != null) {
        sum += hrs;
      }
    }
    return sum;
  }

  double? computeHours(AttendanceEntry entry) =>
      _repository.computeHours(entry, _settings);

  HolidayEntry? lookupHoliday(DateTime date) =>
      _repository.lookupHoliday(date, _customHolidays);

  int currentWeekNumber([DateTime? now]) =>
      WeekOrganizer.weekNumberForDate(now ?? DateTime.now(), _settings);

  int get maxSelectableWeek {
    int maxWeek = currentWeekNumber();
    final rawEnd = _settings.ojtEndDate?.trim();
    if (rawEnd != null && rawEnd.isNotEmpty) {
      try {
        final endWeek = WeekOrganizer.weekNumberForDate(
          PhHolidayCalendar.parseDateKey(rawEnd),
          _settings,
        );
        if (endWeek > maxWeek) maxWeek = endWeek;
      } catch (_) {
        // Ignore invalid optional end date format.
      }
    }
    for (final key in <String>{
      ..._attendanceMap.keys,
      ..._progressMap.keys,
    }) {
      final w = WeekOrganizer.weekNumberForDate(
        PhHolidayCalendar.parseDateKey(key),
        _settings,
      );
      if (w > maxWeek) maxWeek = w;
    }
    return maxWeek < 4 ? 4 : maxWeek + 2;
  }

  int get maxSelectablePair => (maxSelectableWeek + 1) ~/ 2;

  OjtWeekRange buildWeek(int weekNumber) {
    final loggedKeys = <String>{
      ..._attendanceMap.entries
          .where((e) => e.value.hasLoggedActivity)
          .map((e) => e.key),
      ..._progressMap.entries
          .where((e) => !e.value.isEmpty)
          .map((e) => e.key),
    };
    return WeekOrganizer.buildWeek(
      weekNumber,
      _settings,
      loggedDateKeys: loggedKeys,
      customHolidays: _customHolidays,
    );
  }

  OjtTwoWeekPair buildTwoWeekPair(int pairIndex) {
    return WeekOrganizer.buildTwoWeekPair(
      pairIndex,
      _settings,
      attendanceMap: _attendanceMap,
      customHolidays: _customHolidays,
    );
  }

  double sumPairHours(OjtTwoWeekPair pair) {
    double sum = 0.0;
    for (final d in <DateTime>[...pair.week1.dates, ...pair.week2.dates]) {
      final entry = _attendanceMap[PhHolidayCalendar.toDateKey(d)];
      if (entry != null) {
        final hrs = computeHours(entry);
        if (hrs != null) sum += hrs;
      }
    }
    return sum;
  }

  int effectivePlannedOtForDate(DateTime date) {
    final entry = _attendanceMap[PhHolidayCalendar.toDateKey(date)];
    if (entry != null) {
      return entry.plannedOtMinutes;
    }
    return _settings.defaultPlannedOtMinutes;
  }

  bool isDoubleOtForDate(DateTime date) {
    final entry = _attendanceMap[PhHolidayCalendar.toDateKey(date)];
    return entry?.isDoubleOt ?? false;
  }

  Future<void> setTodayPlannedOt(int otMinutes, [DateTime? now]) async {
    final dt = now ?? DateTime.now();
    final key = PhHolidayCalendar.toDateKey(dt);
    final existing = _attendanceMap[key];
    final safeOt = otMinutes < 0 ? 0 : otMinutes;
    if (safeOt == 0 && (existing == null || !existing.hasLoggedActivity)) {
      if (existing != null) {
        await deleteAttendance(key);
      }
      return;
    }
    final updated = (existing ?? AttendanceEntry(dateKey: key)).copyWith(
      plannedOtMinutes: safeOt,
      isDoubleOt: safeOt == 0 ? false : existing?.isDoubleOt,
    );
    await saveAttendance(updated);
  }

  Future<void> setTodayDoubleOt(bool enabled, [DateTime? now]) async {
    final dt = now ?? DateTime.now();
    final key = PhHolidayCalendar.toDateKey(dt);
    final existing = _attendanceMap[key];
    if (enabled) {
      final int effectiveOt = (existing != null && existing.plannedOtMinutes > 0)
          ? existing.plannedOtMinutes
          : (_settings.defaultPlannedOtMinutes > 0
              ? _settings.defaultPlannedOtMinutes
              : 120);
      final updated = (existing ?? AttendanceEntry(dateKey: key)).copyWith(
        plannedOtMinutes: effectiveOt,
        isDoubleOt: true,
      );
      await saveAttendance(updated);
      return;
    }

    if (existing == null) return;
    if (!existing.hasLoggedActivity && existing.plannedOtMinutes == 0) {
      await deleteAttendance(key);
      return;
    }
    await saveAttendance(existing.copyWith(isDoubleOt: false));
  }

  Future<void> _backfillShiftSnapshotsV4() async {
    final updatedMap = Map<String, AttendanceEntry>.from(_attendanceMap);
    final toPersist = <AttendanceEntry>[];
    for (final entry in _attendanceMap.values) {
      if (entry.status == AttendanceStatus.present &&
          entry.hasLoggedActivity &&
          entry.shiftStartMinutes == null &&
          entry.shiftEndMinutes == null) {
        final snapshot = entry.copyWith(
          shiftStartMinutes: _settings.shiftStartMinutes,
          shiftEndMinutes: _settings.shiftEndMinutes,
        );
        updatedMap[entry.dateKey] = snapshot;
        toPersist.add(snapshot);
      }
    }
    if (toPersist.isEmpty) return;

    for (final entry in toPersist) {
      await _repository.saveAttendance(entry);
    }
    _attendanceMap = updatedMap;
  }

  AttendanceEntry _withShiftSnapshot(
    AttendanceEntry entry,
    AttendanceEntry? existing,
  ) {
    if (entry.status != AttendanceStatus.present) return entry;
    final shiftStart = entry.shiftStartMinutes ??
        existing?.shiftStartMinutes ??
        _settings.shiftStartMinutes;
    final shiftEnd = entry.shiftEndMinutes ??
        existing?.shiftEndMinutes ??
        _settings.shiftEndMinutes;
    if (entry.shiftStartMinutes == shiftStart &&
        entry.shiftEndMinutes == shiftEnd) {
      return entry;
    }
    return entry.copyWith(
      shiftStartMinutes: shiftStart,
      shiftEndMinutes: shiftEnd,
    );
  }

  Future<void> timeInNow([DateTime? now]) async {
    final dt = now ?? DateTime.now();
    final key = PhHolidayCalendar.toDateKey(dt);
    final minutes = dt.hour * 60 + dt.minute;
    final existing = _attendanceMap[key];
    final base = existing ??
        AttendanceEntry(
          dateKey: key,
          plannedOtMinutes: _settings.defaultPlannedOtMinutes,
        );
    final updated = base.copyWith(
      status: AttendanceStatus.present,
      timeInMinutes: minutes,
      shiftStartMinutes:
          base.shiftStartMinutes ?? existing?.shiftStartMinutes ?? _settings.shiftStartMinutes,
      shiftEndMinutes:
          base.shiftEndMinutes ?? existing?.shiftEndMinutes ?? _settings.shiftEndMinutes,
    );
    await saveAttendance(updated);
  }

  Future<void> timeOutNow([DateTime? now, int? timeOutMinutesOverride]) async {
    final dt = now ?? DateTime.now();
    final key = PhHolidayCalendar.toDateKey(dt);
    final minutes =
        (timeOutMinutesOverride ?? (dt.hour * 60 + dt.minute)).clamp(0, 1439);
    final existing = _attendanceMap[key];
    final base = existing ??
        AttendanceEntry(
          dateKey: key,
          plannedOtMinutes: _settings.defaultPlannedOtMinutes,
        );
    final updated = base.copyWith(
      status: AttendanceStatus.present,
      timeOutMinutes: minutes,
      shiftStartMinutes:
          base.shiftStartMinutes ?? existing?.shiftStartMinutes ?? _settings.shiftStartMinutes,
      shiftEndMinutes:
          base.shiftEndMinutes ?? existing?.shiftEndMinutes ?? _settings.shiftEndMinutes,
    );
    await saveAttendance(updated);
  }

  Future<void> markAsHoliday(DateTime date, {String note = ''}) async {
    final key = PhHolidayCalendar.toDateKey(date);
    final existing = _attendanceMap[key];
    final updated = existing != null
        ? existing.copyWith(
            status: AttendanceStatus.holiday,
            note: note.isEmpty ? existing.note : note,
          )
        : AttendanceEntry(
            dateKey: key,
            status: AttendanceStatus.holiday,
            note: note,
          );
    await saveAttendance(updated);
  }

  Future<void> saveAttendance(AttendanceEntry entry) async {
    final existing = _attendanceMap[entry.dateKey];
    final entryToSave = _withShiftSnapshot(entry, existing);
    await _repository.saveAttendance(entryToSave);
    _attendanceMap = <String, AttendanceEntry>{
      ..._attendanceMap,
      entryToSave.dateKey: entryToSave,
    };
    notifyListeners();
    await _syncNotifications();
  }

  Future<void> deleteAttendance(String dateKey) async {
    await _repository.deleteAttendance(dateKey);
    final next = Map<String, AttendanceEntry>.from(_attendanceMap);
    next.remove(dateKey);
    _attendanceMap = next;
    notifyListeners();
    await _syncNotifications();
  }

  Future<void> saveWeeklyProgress(WeeklyProgressEntry entry) async {
    await _repository.saveProgress(entry);
    final next = Map<String, WeeklyProgressEntry>.from(_progressMap);
    if (entry.isEmpty) {
      next.remove(entry.dateKey);
    } else {
      next[entry.dateKey] = entry;
    }
    _progressMap = next;
    notifyListeners();
  }

  Future<void> deleteWeeklyProgress(String dateKey) async {
    await _repository.deleteProgress(dateKey);
    final next = Map<String, WeeklyProgressEntry>.from(_progressMap);
    next.remove(dateKey);
    _progressMap = next;
    notifyListeners();
  }

  Future<void> updateSettings(OjtSettings nextSettings) async {
    await _repository.saveSettings(nextSettings);
    _settings = nextSettings;
    notifyListeners();
    await _syncNotifications();
  }

  Future<void> applyDecFebSchedulePreset() {
    return updateSettings(_settings.withDecFebSchedulePreset());
  }

  Future<void> addExcludedDate(String dateKey) async {
    if (_settings.excludedDates.contains(dateKey)) return;
    final next = List<String>.from(_settings.excludedDates)..add(dateKey);
    next.sort();
    await updateSettings(_settings.copyWith(excludedDates: next));
  }

  Future<void> removeExcludedDate(String dateKey) async {
    final next = List<String>.from(_settings.excludedDates)..remove(dateKey);
    await updateSettings(_settings.copyWith(excludedDates: next));
  }

  /// Removes a specific date from the active attendance schedule (deleting any
  /// existing attendance entry and adding [dateKey] to skipped/excluded dates).
  Future<void> removeDayFromSchedule(String dateKey) async {
    if (_attendanceMap.containsKey(dateKey)) {
      await _repository.deleteAttendance(dateKey);
      final next = Map<String, AttendanceEntry>.from(_attendanceMap);
      next.remove(dateKey);
      _attendanceMap = next;
    }
    if (!_settings.excludedDates.contains(dateKey)) {
      final nextExcluded = List<String>.from(_settings.excludedDates)
        ..add(dateKey)
        ..sort();
      final nextSettings = _settings.copyWith(excludedDates: nextExcluded);
      await _repository.saveSettings(nextSettings);
      _settings = nextSettings;
    }
    notifyListeners();
    await _syncNotifications();
  }

  Future<void> clearExcludedDates() async {
    if (_settings.excludedDates.isEmpty) return;
    await updateSettings(_settings.copyWith(excludedDates: const <String>[]));
  }

  Future<void> resetSettingsToDefaults() {
    return updateSettings(const OjtSettings());
  }

  Future<bool> requestNotificationPermission() =>
      _notificationService.requestPermissions();

  Future<bool> requestExactAlarmPermission() =>
      _notificationService.requestExactAlarmPermission();

  Future<void> sendTestNotification() =>
      _notificationService.sendTestNotification();

  Future<void> addCustomHoliday(HolidayEntry entry) async {
    await _repository.saveCustomHoliday(entry);
    _customHolidays = <String, HolidayEntry>{
      ..._customHolidays,
      entry.dateKey: entry.copyWith(isCustom: true),
    };
    notifyListeners();
    await _syncNotifications();
  }

  Future<void> updateCustomHoliday(
    String oldDateKey,
    HolidayEntry updated,
  ) async {
    if (oldDateKey != updated.dateKey) {
      await _repository.deleteCustomHoliday(oldDateKey);
    }
    await _repository.saveCustomHoliday(updated);
    final next = Map<String, HolidayEntry>.from(_customHolidays);
    if (oldDateKey != updated.dateKey) {
      next.remove(oldDateKey);
    }
    next[updated.dateKey] = updated.copyWith(isCustom: true);
    _customHolidays = next;
    notifyListeners();
    await _syncNotifications();
  }

  Future<void> deleteCustomHoliday(String dateKey) async {
    await _repository.deleteCustomHoliday(dateKey);
    final next = Map<String, HolidayEntry>.from(_customHolidays);
    next.remove(dateKey);
    _customHolidays = next;
    notifyListeners();
    await _syncNotifications();
  }

  Future<void> _syncNotifications() {
    return _notificationService.rescheduleUpcoming(
      settings: _settings,
      attendanceMap: _attendanceMap,
      customHolidays: _customHolidays,
    );
  }

  Future<Uint8List> buildDailyAttendancePdf({
    required int pairIndex,
    DateTime? periodStartOverride,
    DateTime? periodEndOverride,
  }) {
    final pair = buildTwoWeekPair(pairIndex);
    return _repository.exportDailyAttendancePdf(
      settings: _settings,
      pair: pair,
      attendanceMap: _attendanceMap,
      customHolidays: _customHolidays,
      periodStartOverride: periodStartOverride,
      periodEndOverride: periodEndOverride,
    );
  }

  Future<Uint8List> buildWeeklyProgressPdf({
    required int weekNumber,
    DateTime? periodStartOverride,
    DateTime? periodEndOverride,
  }) {
    final week = buildWeek(weekNumber);
    return _repository.exportWeeklyProgressPdf(
      settings: _settings,
      week: week,
      progressMap: _progressMap,
      customHolidays: _customHolidays,
      periodStartOverride: periodStartOverride,
      periodEndOverride: periodEndOverride,
    );
  }

  int _lastRelevantWeek({required Iterable<String> dateKeys}) {
    int lastWeek = currentWeekNumber();
    final rawEnd = _settings.ojtEndDate?.trim();
    if (rawEnd != null && rawEnd.isNotEmpty) {
      try {
        final endWeek = WeekOrganizer.weekNumberForDate(
          PhHolidayCalendar.parseDateKey(rawEnd),
          _settings,
        );
        if (endWeek > lastWeek) lastWeek = endWeek;
      } catch (_) {}
    }
    for (final key in dateKeys) {
      try {
        final w = WeekOrganizer.weekNumberForDate(
          PhHolidayCalendar.parseDateKey(key),
          _settings,
        );
        if (w > lastWeek) lastWeek = w;
      } catch (_) {}
    }
    return lastWeek < 1 ? 1 : lastWeek;
  }

  /// Builds all two-week attendance pairs for full-OJT compilation export.
  List<OjtTwoWeekPair> buildCompilationAttendancePairs() {
    final loggedKeys = _attendanceMap.entries
        .where((e) => e.value.hasLoggedActivity)
        .map((e) => e.key)
        .toSet();
    final lastWeek = _lastRelevantWeek(dateKeys: loggedKeys);
    final maxPair = ((lastWeek < 2 ? 2 : lastWeek) + 1) ~/ 2;
    final allPairs = List<OjtTwoWeekPair>.generate(
      maxPair,
      (i) => buildTwoWeekPair(i + 1),
    );
    if (!_settings.exportLoggedDaysOnly) {
      return allPairs;
    }
    final filtered = allPairs.where((pair) {
      final dates = <DateTime>[...pair.week1.dates, ...pair.week2.dates];
      return dates.any(
        (d) => loggedKeys.contains(PhHolidayCalendar.toDateKey(d)),
      );
    }).toList(growable: false);
    return filtered.isNotEmpty ? filtered : <OjtTwoWeekPair>[buildTwoWeekPair(1)];
  }

  /// Builds all weekly progress ranges for full-OJT compilation export.
  List<OjtWeekRange> buildCompilationProgressWeeks() {
    final loggedKeys = _progressMap.entries
        .where((e) => !e.value.isEmpty)
        .map((e) => e.key)
        .toSet();
    final lastWeek = _lastRelevantWeek(dateKeys: loggedKeys);
    final allWeeks = List<OjtWeekRange>.generate(
      lastWeek,
      (i) => buildWeek(i + 1),
    );
    if (!_settings.exportLoggedDaysOnly) {
      return allWeeks;
    }
    final filtered = allWeeks.where((week) {
      return week.dates.any(
        (d) => loggedKeys.contains(PhHolidayCalendar.toDateKey(d)),
      );
    }).toList(growable: false);
    return filtered.isNotEmpty ? filtered : <OjtWeekRange>[buildWeek(1)];
  }

  Future<Uint8List> buildCompiledDailyAttendancePdf() {
    return _repository.exportCompiledDailyAttendancePdf(
      settings: _settings,
      pairs: buildCompilationAttendancePairs(),
      attendanceMap: _attendanceMap,
      customHolidays: _customHolidays,
    );
  }

  Future<Uint8List> buildCompiledWeeklyProgressPdf() {
    return _repository.exportCompiledWeeklyProgressPdf(
      settings: _settings,
      weeks: buildCompilationProgressWeeks(),
      progressMap: _progressMap,
      customHolidays: _customHolidays,
    );
  }

  bool hasExportDraft(String draftKey) =>
      _exportDrafts.containsKey(draftKey);

  SavedExportDraft? getExportDraft(String draftKey) => _exportDrafts[draftKey];

  ExportDocument? getExportDraftDocument(String draftKey) {
    final draft = _exportDrafts[draftKey];
    if (draft == null) return null;
    try {
      return ExportDocument.fromJson(draft.payloadJson);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveExportDraft(ExportDocument doc, {String? title}) async {
    final existing = _exportDrafts[doc.draftKey];
    final firstSheetTitle = doc.sheets.isNotEmpty
        ? doc.sheets.first.documentTitle.trim()
        : '';
    final resolvedTitle = (title != null && title.trim().isNotEmpty)
        ? title
        : (existing != null && existing.title.trim().isNotEmpty)
            ? existing.title
            : firstSheetTitle.isNotEmpty
                ? firstSheetTitle
                : doc.kind.label;
    final draft = SavedExportDraft(
      draftKey: doc.draftKey,
      reportType: doc.kind.name,
      title: resolvedTitle,
      updatedAt: DateTime.now(),
      payloadJson: doc.toJson(),
    );
    await _repository.saveExportDraft(draft);
    _exportDrafts = <String, SavedExportDraft>{
      ..._exportDrafts,
      draft.draftKey: draft,
    };
    notifyListeners();
  }

  Future<void> deleteExportDraft(String draftKey) async {
    await _repository.deleteExportDraft(draftKey);
    final next = Map<String, SavedExportDraft>.from(_exportDrafts);
    next.remove(draftKey);
    _exportDrafts = next;
    notifyListeners();
  }

  Future<void> saveTextSummaryDraft(String text) async {
    final draft = SavedExportDraft(
      draftKey: textSummaryDraftKey,
      reportType: 'textSummary',
      title: 'OJT Progress Summary',
      updatedAt: DateTime.now(),
      payloadJson: jsonEncode(<String, Object?>{'text': text}),
    );
    await _repository.saveExportDraft(draft);
    _exportDrafts = <String, SavedExportDraft>{
      ..._exportDrafts,
      draft.draftKey: draft,
    };
    notifyListeners();
  }

  String? getTextSummaryDraft() {
    final draft = _exportDrafts[textSummaryDraftKey];
    if (draft == null) return null;
    try {
      final decoded = jsonDecode(draft.payloadJson);
      if (decoded is Map) {
        final text = decoded['text'];
        if (text is String) return text;
      }
    } catch (_) {
      // Ignore malformed text summary drafts.
    }
    return null;
  }

  Future<void> saveExportTemplate(ExportTemplate template) async {
    await updateSettings(_settings.copyWith(exportTemplate: template));
  }

  Future<void> resetExportTemplate() async {
    await updateSettings(_settings.copyWith(clearExportTemplate: true));
  }

  ExportDocument buildDailyAttendanceDocument({
    required int pairIndex,
    DateTime? periodStartOverride,
    DateTime? periodEndOverride,
  }) {
    return ExportDocumentBuilder.buildDailyAttendanceDocument(
      settings: _settings,
      pair: buildTwoWeekPair(pairIndex),
      attendanceMap: _attendanceMap,
      customHolidays: _customHolidays,
      periodStartOverride: periodStartOverride,
      periodEndOverride: periodEndOverride,
      draftKey: attendanceDraftKey(pairIndex),
    );
  }

  ExportDocument buildWeeklyProgressDocument({
    required int weekNumber,
    DateTime? periodStartOverride,
    DateTime? periodEndOverride,
  }) {
    return ExportDocumentBuilder.buildWeeklyProgressDocument(
      settings: _settings,
      week: buildWeek(weekNumber),
      progressMap: _progressMap,
      customHolidays: _customHolidays,
      periodStartOverride: periodStartOverride,
      periodEndOverride: periodEndOverride,
      draftKey: progressDraftKey(weekNumber),
    );
  }

  ExportDocument buildCompiledDailyAttendanceDocument() {
    return ExportDocumentBuilder.buildCompiledDailyAttendanceDocument(
      settings: _settings,
      pairs: buildCompilationAttendancePairs(),
      attendanceMap: _attendanceMap,
      customHolidays: _customHolidays,
      draftKey: compiledAttendanceDraftKey,
    );
  }

  ExportDocument buildCompiledWeeklyProgressDocument() {
    return ExportDocumentBuilder.buildCompiledWeeklyProgressDocument(
      settings: _settings,
      weeks: buildCompilationProgressWeeks(),
      progressMap: _progressMap,
      customHolidays: _customHolidays,
      draftKey: compiledProgressDraftKey,
    );
  }

  ExportSheet buildBlankExportSheet({
    required ExportReportKind kind,
    String? tabLabel,
    String? id,
  }) {
    return ExportDocumentBuilder.buildBlankSheet(
      kind: kind,
      settings: _settings,
      tabLabel: tabLabel,
      id: id,
    );
  }

  Future<Uint8List> buildPdfFromDocument(
    ExportDocument doc, {
    bool loadAssetLogos = true,
  }) {
    return _repository.exportPdfFromDocument(
      document: doc,
      settings: _settings,
      loadAssetLogos: loadAssetLogos,
    );
  }

  Future<Uint8List> buildDocxFromDocument(
    ExportDocument doc, {
    bool loadAssetLogos = true,
  }) {
    return _repository.exportDocxFromDocument(
      document: doc,
      settings: _settings,
      loadAssetLogos: loadAssetLogos,
    );
  }

  Future<Uint8List> buildDailyAttendanceDocx({
    required int pairIndex,
    DateTime? periodStartOverride,
    DateTime? periodEndOverride,
    bool loadAssetLogos = true,
  }) {
    return _repository.exportDailyAttendanceDocx(
      settings: _settings,
      pair: buildTwoWeekPair(pairIndex),
      attendanceMap: _attendanceMap,
      customHolidays: _customHolidays,
      periodStartOverride: periodStartOverride,
      periodEndOverride: periodEndOverride,
      loadAssetLogos: loadAssetLogos,
    );
  }

  Future<Uint8List> buildWeeklyProgressDocx({
    required int weekNumber,
    DateTime? periodStartOverride,
    DateTime? periodEndOverride,
    bool loadAssetLogos = true,
  }) {
    return _repository.exportWeeklyProgressDocx(
      settings: _settings,
      week: buildWeek(weekNumber),
      progressMap: _progressMap,
      customHolidays: _customHolidays,
      periodStartOverride: periodStartOverride,
      periodEndOverride: periodEndOverride,
      loadAssetLogos: loadAssetLogos,
    );
  }

  Future<Uint8List> buildCompiledDailyAttendanceDocx({
    bool loadAssetLogos = true,
  }) {
    return _repository.exportCompiledDailyAttendanceDocx(
      settings: _settings,
      pairs: buildCompilationAttendancePairs(),
      attendanceMap: _attendanceMap,
      customHolidays: _customHolidays,
      loadAssetLogos: loadAssetLogos,
    );
  }

  Future<Uint8List> buildCompiledWeeklyProgressDocx({
    bool loadAssetLogos = true,
  }) {
    return _repository.exportCompiledWeeklyProgressDocx(
      settings: _settings,
      weeks: buildCompilationProgressWeeks(),
      progressMap: _progressMap,
      customHolidays: _customHolidays,
      loadAssetLogos: loadAssetLogos,
    );
  }

  String formatTodayHours(AttendanceEntry? entry) {
    if (entry == null) return '-';
    return HoursCalculator.formatDecimalHours(computeHours(entry));
  }

  String exportBackupJson({DateTime? now}) {
    return BackupService.encodeBackupJson(
      settings: _settings,
      attendanceMap: _attendanceMap,
      progressMap: _progressMap,
      customHolidays: _customHolidays,
      exportDrafts: _exportDrafts.values.toList(),
      exportedAt: now,
    );
  }

  OjtBackupBundle parseBackupJson(String rawJson) {
    return BackupService.parseBackupJson(rawJson);
  }

  Future<void> restoreFromBackup(OjtBackupBundle bundle) async {
    await _repository.restoreAllData(
      settings: bundle.settings,
      attendance: bundle.attendance,
      progress: bundle.weeklyProgress,
      customHolidays: bundle.customHolidays,
      exportDrafts: bundle.exportDrafts,
    );
    _settings = bundle.settings;
    _attendanceMap = <String, AttendanceEntry>{
      for (final e in bundle.attendance) e.dateKey: e,
    };
    _progressMap = <String, WeeklyProgressEntry>{
      for (final e in bundle.weeklyProgress) e.dateKey: e,
    };
    _customHolidays = <String, HolidayEntry>{
      for (final e in bundle.customHolidays) e.dateKey: e,
    };
    _exportDrafts = await _repository.loadAllExportDrafts();
    await _backfillShiftSnapshotsV4();
    notifyListeners();
    await _syncNotifications();
  }

  Future<void> addDutySnippet(String rawSnippet) async {
    final trimmed = rawSnippet.trim();
    if (trimmed.isEmpty) return;
    final lower = trimmed.toLowerCase();
    if (_settings.savedDutySnippets.any((s) => s.toLowerCase() == lower)) {
      return;
    }
    final next = <String>[..._settings.savedDutySnippets, trimmed];
    await updateSettings(_settings.copyWith(savedDutySnippets: next));
  }

  Future<void> removeDutySnippet(String snippet) async {
    final next = _settings.savedDutySnippets
        .where((s) => s != snippet)
        .toList(growable: false);
    if (next.length == _settings.savedDutySnippets.length) return;
    await updateSettings(_settings.copyWith(savedDutySnippets: next));
  }

  String generateTextSummary() {
    final target = _settings.requiredTotalHours > 0
        ? _settings.requiredTotalHours
        : 486.0;
    final total = totalRenderedHours;
    final pct = target > 0 ? (total / target * 100).toStringAsFixed(1) : '0.0';
    final forecast = OjtForecastService.calculate(
      settings: _settings,
      attendanceMap: _attendanceMap,
      customHolidays: _customHolidays,
    );
    final estFinish = forecast.estimatedFinishDate != null
        ? DateFormat('MMM d, yyyy').format(forecast.estimatedFinishDate!)
        : 'Completed / N/A';
    final loggedDays =
        _attendanceMap.values.where((e) => e.hasLoggedActivity).length;

    return '''📋 OJT PROGRESS SUMMARY — ojTracker-PLP
Student: ${_settings.fullNameDisplay.isNotEmpty ? _settings.fullNameDisplay : 'Not Set'}
Partner: ${_settings.trainingPartner.isNotEmpty ? _settings.trainingPartner : 'Not Set'}
Department: ${_settings.departmentAssigned.isNotEmpty ? _settings.departmentAssigned : 'Not Set'}
-------------------------------------
Rendered Hours: ${total.toStringAsFixed(2)} / ${target.toStringAsFixed(1)} hrs ($pct%)
Pacing Status: ${forecast.status.name.toUpperCase()}
Estimated Finish: $estFinish
Days Logged: $loggedDays days
-------------------------------------
Generated via ojTracker-PLP
''';
  }
}
