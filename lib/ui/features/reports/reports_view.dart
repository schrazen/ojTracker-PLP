import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../../data/services/pdf_export_service.dart';
import '../../../domain/models/export_document.dart';
import '../../../domain/services/ph_holiday_calendar.dart';
import '../../../domain/services/week_organizer.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/minimal_components.dart';
import '../../view_models/ojt_view_model.dart';
import 'export_editor_screen.dart';
import 'text_summary_editor_sheet.dart';

/// Dedicated Reports tab for generating and exporting Folio PDF forms.
class ReportsView extends StatefulWidget {
  const ReportsView({super.key, required this.viewModel});

  final OjtViewModel viewModel;

  @override
  State<ReportsView> createState() => _ReportsViewState();
}

class _ReportsViewState extends State<ReportsView> {
  late int _attendancePairIndex;
  late int _progressWeekNumber;
  String? _lastStartDate;
  bool _isExporting = false;
  final Map<String, bool> _useDraftOverride = <String, bool>{};

  DateTime? _attendanceStartOverride;
  DateTime? _attendanceEndOverride;
  DateTime? _progressStartOverride;
  DateTime? _progressEndOverride;

  @override
  void initState() {
    super.initState();
    _syncToCurrentStart();
  }

  void _syncToCurrentStart() {
    _lastStartDate = widget.viewModel.settings.ojtStartDate;
    final currentWeek = widget.viewModel.currentWeekNumber();
    final maxPairs = widget.viewModel.maxSelectablePair;
    final maxWeeks = widget.viewModel.maxSelectableWeek;
    _attendancePairIndex = ((currentWeek + 1) ~/ 2).clamp(1, maxPairs);
    _progressWeekNumber = currentWeek.clamp(1, maxWeeks);
    _attendanceStartOverride = null;
    _attendanceEndOverride = null;
    _progressStartOverride = null;
    _progressEndOverride = null;
  }

  Future<void> _handleRefresh() async {
    await widget.viewModel.refresh();
    if (mounted) {
      setState(() => _syncToCurrentStart());
    }
  }

  bool _shouldUseDraft(String draftKey) {
    if (!widget.viewModel.hasExportDraft(draftKey)) return false;
    return _useDraftOverride[draftKey] ?? true;
  }

  ExportDocument _resolveActiveDocument({
    required String draftKey,
    required ExportDocument Function() buildAuto,
  }) {
    if (_shouldUseDraft(draftKey)) {
      final saved = widget.viewModel.getExportDraftDocument(draftKey);
      if (saved != null) return saved;
    }
    return buildAuto();
  }

  void _setUseDraft(String draftKey, bool useDraft) {
    setState(() {
      _useDraftOverride[draftKey] = useDraft;
    });
  }

  Future<void> _discardDraft(String draftKey) async {
    await widget.viewModel.deleteExportDraft(draftKey);
    if (mounted) {
      setState(() {
        _useDraftOverride.remove(draftKey);
      });
    }
  }

  String _toDocxFilename(String pdfFilename) {
    if (pdfFilename.toLowerCase().endsWith('.pdf')) {
      return '${pdfFilename.substring(0, pdfFilename.length - 4)}.docx';
    }
    return '$pdfFilename.docx';
  }

  Widget _buildSavedDraftBadge(BuildContext context) {
    final pal = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: pal.lightAccent,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: pal.border),
      ),
      child: Text(
        'Saved Draft',
        style: TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
          color: pal.textSecondary,
        ),
      ),
    );
  }

  Widget _buildDraftControls(BuildContext context, String draftKey) {
    if (!widget.viewModel.hasExportDraft(draftKey)) {
      return const SizedBox.shrink();
    }
    final pal = context.palette;
    final usingDraft = _shouldUseDraft(draftKey);

    Widget option(String label, bool selected, VoidCallback onTap) {
      return InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: selected ? pal.accent : pal.background,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? pal.accent : pal.border),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'PlusJakartaSans',
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: selected ? pal.onAccent : pal.primaryText,
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          _buildSavedDraftBadge(context),
          option('Use Draft', usingDraft, () => _setUseDraft(draftKey, true)),
          option('Use Auto', !usingDraft, () => _setUseDraft(draftKey, false)),
          InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () => _discardDraft(draftKey),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Text(
                'Discard',
                style: TextStyle(
                  fontFamily: 'PlusJakartaSans',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: pal.accentDark,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSecondaryExportRow({
    required BuildContext context,
    required VoidCallback onCustomize,
    required VoidCallback onWord,
  }) {
    final style = OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
    );
    return Row(
      children: <Widget>[
        Expanded(
          child: OutlinedButton.icon(
            onPressed: onCustomize,
            style: style,
            icon: const Icon(Icons.tune_rounded, size: 16),
            label: const Text(
              'Customize',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: onWord,
            style: style,
            icon: const Icon(Icons.description_outlined, size: 16),
            label: const Text(
              'Word (.docx)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _previewDocument({
    required String filename,
    required ExportDocument Function() resolveDocument,
  }) async {
    if (_isExporting) return;
    final doc = resolveDocument();
    await _previewPdf(
      title: filename,
      style: doc.style,
      buildBytes: () => widget.viewModel.buildPdfFromDocument(doc),
    );
  }

  Future<void> _shareDocumentPdf({
    required String filename,
    required ExportDocument Function() resolveDocument,
  }) async {
    if (_isExporting) return;
    final doc = resolveDocument();
    await _sharePdf(
      filename: filename,
      buildBytes: () => widget.viewModel.buildPdfFromDocument(doc),
    );
  }

  Future<void> _shareDocx({
    required String filename,
    required Future<Uint8List> Function() buildBytes,
  }) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final bytes = await buildBytes();
      final tempDir = await getTemporaryDirectory();
      final outFile = File(p.join(tempDir.path, filename));
      await outFile.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles(<XFile>[XFile(outFile.path)], text: filename);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to export Word document: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  Future<void> _openExportEditor({
    required String draftKey,
    required ExportDocument Function() resolveDocument,
    required ExportDocument Function() buildAutoDocument,
    required String pdfFilename,
    required bool allowMultiSheet,
  }) async {
    if (_isExporting) return;
    final initialDocument = resolveDocument();
    final kind = initialDocument.kind;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ExportEditorScreen(
          initialDocument: initialDocument,
          buildAutoDocument: buildAutoDocument,
          buildBlankSheet: (tabLabel) => widget.viewModel.buildBlankExportSheet(
            kind: kind,
            tabLabel: tabLabel,
          ),
          onPreviewPdf: (doc) => _previewPdf(
            title: pdfFilename,
            style: doc.style,
            buildBytes: () => widget.viewModel.buildPdfFromDocument(doc),
          ),
          onSharePdf: (doc) => _sharePdf(
            filename: pdfFilename,
            buildBytes: () => widget.viewModel.buildPdfFromDocument(doc),
          ),
          onShareDocx: (doc) => _shareDocx(
            filename: _toDocxFilename(pdfFilename),
            buildBytes: () => widget.viewModel.buildDocxFromDocument(doc),
          ),
          onSaveDraft: (doc) async {
            await widget.viewModel.saveExportDraft(doc);
            if (mounted) {
              setState(() {
                _useDraftOverride.remove(draftKey);
              });
            }
          },
          onDiscardDraft: () async {
            await widget.viewModel.deleteExportDraft(draftKey);
            if (mounted) {
              setState(() {
                _useDraftOverride.remove(draftKey);
              });
            }
          },
          onSaveTemplate: (template) =>
              widget.viewModel.saveExportTemplate(template),
          hasSavedDraft: widget.viewModel.hasExportDraft(draftKey),
          hasCustomTemplate:
              widget.viewModel.settings.exportTemplate?.hasCustomizations ??
                  false,
          allowMultiSheet: allowMultiSheet,
        ),
      ),
    );
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _openTextSummaryEditor() async {
    if (!mounted) return;
    final draftKey = OjtViewModel.textSummaryDraftKey;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) {
        return AnimatedBuilder(
          animation: widget.viewModel,
          builder: (_, __) {
            final autoGenerated = widget.viewModel.generateTextSummary();
            final initialText =
                widget.viewModel.getTextSummaryDraft() ?? autoGenerated;
            return TextSummaryEditorSheet(
              initialText: initialText,
              autoGeneratedText: autoGenerated,
              hasSavedDraft: widget.viewModel.hasExportDraft(draftKey),
              onSaveDraft: (text) async {
                await widget.viewModel.saveTextSummaryDraft(text);
                if (mounted) setState(() {});
              },
              onResetDraft: () async {
                await widget.viewModel.deleteExportDraft(draftKey);
                if (mounted) setState(() {});
              },
              onCopy: (text) async {
                await Clipboard.setData(ClipboardData(text: text));
                if (mounted) {
                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                    const SnackBar(
                      content: Text('OJT Summary copied to clipboard!'),
                    ),
                  );
                }
              },
              onShare: (text) async {
                try {
                  final tempDir = await getTemporaryDirectory();
                  final file = File(p.join(tempDir.path, 'OJT_Summary.txt'));
                  await file.writeAsString(text, flush: true);
                  await Share.shareXFiles(
                    <XFile>[XFile(file.path)],
                    text: 'OJT Progress Summary',
                  );
                } catch (error) {
                  if (mounted) {
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                      SnackBar(content: Text('Unable to share summary: $error')),
                    );
                  }
                }
              },
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final settings = widget.viewModel.settings;
    if (_lastStartDate != settings.ojtStartDate) {
      _syncToCurrentStart();
    }
    final maxPairs = widget.viewModel.maxSelectablePair;
    if (_attendancePairIndex > maxPairs) _attendancePairIndex = maxPairs;
    final maxWeeks = widget.viewModel.maxSelectableWeek;
    if (_progressWeekNumber > maxWeeks) _progressWeekNumber = maxWeeks;

    final pair = widget.viewModel.buildTwoWeekPair(_attendancePairIndex);
    final week = widget.viewModel.buildWeek(_progressWeekNumber);

    final attStart = _attendanceStartOverride ?? pair.periodStart;
    final attEnd = _attendanceEndOverride ?? pair.periodEnd;
    final progStart = _progressStartOverride ?? week.effectiveStart;
    final progEnd = _progressEndOverride ?? week.effectiveEnd;
    final dateFmt = DateFormat('MMM d, yy');
    final fileDateFmt = DateFormat('yyyyMMdd');

    final loggedAttKeys = widget.viewModel.attendanceMap.entries
        .where((e) => e.value.hasLoggedActivity)
        .map((e) => e.key)
        .toSet();
    final attHasOverride =
        _attendanceStartOverride != null || _attendanceEndOverride != null;
    final rawAttDates = attHasOverride
        ? WeekOrganizer.buildDatesInRange(
            start: attStart,
            end: attEnd,
            settings: settings,
            loggedDateKeys: loggedAttKeys,
            customHolidays: widget.viewModel.customHolidays,
          )
        : <DateTime>[...pair.week1.dates, ...pair.week2.dates];
    final attDatesCount = settings.exportLoggedDaysOnly
        ? rawAttDates
            .where((d) => loggedAttKeys.contains(PhHolidayCalendar.toDateKey(d)))
            .length
        : rawAttDates.length;

    final loggedProgKeys = widget.viewModel.progressMap.entries
        .where((e) => !e.value.isEmpty)
        .map((e) => e.key)
        .toSet();
    final progHasOverride =
        _progressStartOverride != null || _progressEndOverride != null;
    final rawProgDates = progHasOverride
        ? WeekOrganizer.buildDatesInRange(
            start: progStart,
            end: progEnd,
            settings: settings,
            loggedDateKeys: loggedProgKeys,
            customHolidays: widget.viewModel.customHolidays,
          )
        : week.dates;
    final progDatesCount = settings.exportLoggedDaysOnly
        ? rawProgDates
            .where((d) => loggedProgKeys.contains(PhHolidayCalendar.toDateKey(d)))
            .length
        : rawProgDates.length;

    final holidayModeNote = settings.includeUnloggedHolidays
        ? 'All holidays included'
        : 'Holidays exempted unless logged';
    final compiledPairs = widget.viewModel.buildCompilationAttendancePairs();
    final compiledWeeks = widget.viewModel.buildCompilationProgressWeeks();
    final hasCustomTemplate =
        settings.exportTemplate?.hasCustomizations ?? false;

    final attendanceDraftKey = OjtViewModel.attendanceDraftKey(
      _attendancePairIndex,
    );
    final progressDraftKey = OjtViewModel.progressDraftKey(
      _progressWeekNumber,
    );
    const compiledAttendanceDraftKey = OjtViewModel.compiledAttendanceDraftKey;
    const compiledProgressDraftKey = OjtViewModel.compiledProgressDraftKey;

    const compiledAttendancePdfName =
        'OJT_Daily_Attendance_Compilation_All_Weeks.pdf';
    const compiledProgressPdfName =
        'OJT_Weekly_Progress_Compilation_All_Weeks.pdf';
    final attendancePdfName =
        'Daily_Attendance_${pair.weekNumberLabel}_${fileDateFmt.format(attStart)}_${fileDateFmt.format(attEnd)}.pdf';
    final progressPdfName =
        'Weekly_Progress_Week_${week.weekNumber}_${fileDateFmt.format(progStart)}_${fileDateFmt.format(progEnd)}.pdf';

    ExportDocument buildAttendanceAuto() =>
        widget.viewModel.buildDailyAttendanceDocument(
          pairIndex: _attendancePairIndex,
          periodStartOverride: _attendanceStartOverride,
          periodEndOverride: _attendanceEndOverride,
        );
    ExportDocument resolveAttendanceDoc() => _resolveActiveDocument(
          draftKey: attendanceDraftKey,
          buildAuto: buildAttendanceAuto,
        );

    ExportDocument buildProgressAuto() =>
        widget.viewModel.buildWeeklyProgressDocument(
          weekNumber: _progressWeekNumber,
          periodStartOverride: _progressStartOverride,
          periodEndOverride: _progressEndOverride,
        );
    ExportDocument resolveProgressDoc() => _resolveActiveDocument(
          draftKey: progressDraftKey,
          buildAuto: buildProgressAuto,
        );

    ExportDocument buildCompiledAttendanceAuto() =>
        widget.viewModel.buildCompiledDailyAttendanceDocument();
    ExportDocument resolveCompiledAttendanceDoc() => _resolveActiveDocument(
          draftKey: compiledAttendanceDraftKey,
          buildAuto: buildCompiledAttendanceAuto,
        );

    ExportDocument buildCompiledProgressAuto() =>
        widget.viewModel.buildCompiledWeeklyProgressDocument();
    ExportDocument resolveCompiledProgressDoc() => _resolveActiveDocument(
          draftKey: compiledProgressDraftKey,
          buildAuto: buildCompiledProgressAuto,
        );

    final hasSummaryDraft = widget.viewModel
        .hasExportDraft(OjtViewModel.textSummaryDraftKey);

    return SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          MinimalPageHeader(
            topLabel: 'FOLIO PDF EXPORT',
            title: 'Reports',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  settings.pagePreset.name.toUpperCase(),
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                    color: pal.accentDark,
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: _handleRefresh,
                  child: Tooltip(
                    message: 'Refresh',
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: pal.surfaceSecondary,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: pal.border),
                      ),
                      child: Icon(
                        Icons.refresh_rounded,
                        size: 16,
                        color: pal.primaryText,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: pal.accentDark,
              backgroundColor: pal.background,
              onRefresh: _handleRefresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
                children: <Widget>[
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    decoration: BoxDecoration(
                      color: pal.surfaceSecondary,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: pal.border),
                    ),
                    child: Row(
                      children: <Widget>[
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: pal.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${settings.pagePreset.label} • ${settings.useOfficialHeaderBanner ? "Official PLP & CCS Header" : "Custom Header"}',
                            style: TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: pal.primaryText,
                            ),
                          ),
                        ),
                        if (hasCustomTemplate) ...<Widget>[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: pal.lightAccent,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: pal.border),
                            ),
                            child: Text(
                              'Custom Template',
                              style: TextStyle(
                                fontFamily: 'PlusJakartaSans',
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.4,
                                color: pal.accentDark,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () async {
                              await widget.viewModel.resetExportTemplate();
                              if (mounted) setState(() {});
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                              child: Text(
                                'Reset',
                                style: TextStyle(
                                  fontFamily: 'PlusJakartaSans',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: pal.accentDark,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                   MinimalCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    borderRadius: 20,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    'Logged Days Only',
                                    style: TextStyle(
                                      fontFamily: 'PlusJakartaSans',
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: pal.primaryText,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    settings.exportLoggedDaysOnly
                                        ? 'Only dates with saved input are printed'
                                        : 'Prints all scheduled workdays in range',
                                    style: TextStyle(
                                      fontFamily: 'PlusJakartaSans',
                                      fontSize: 12,
                                      color: pal.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            MinimalToggle(
                              value: settings.exportLoggedDaysOnly,
                              onChanged: (val) => widget.viewModel.updateSettings(
                                settings.copyWith(exportLoggedDaysOnly: val),
                              ),
                            ),
                          ],
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Divider(),
                        ),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    'Remove Unused Trailing Rows',
                                    style: TextStyle(
                                      fontFamily: 'PlusJakartaSans',
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: pal.primaryText,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    settings.removeExtraPdfRows
                                        ? 'Removes extra blank rows below entries (keeps week separator)'
                                        : 'Pads tables with blank rows to fill form layout',
                                    style: TextStyle(
                                      fontFamily: 'PlusJakartaSans',
                                      fontSize: 12,
                                      color: pal.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            MinimalToggle(
                              value: settings.removeExtraPdfRows,
                              onChanged: (val) => widget.viewModel.updateSettings(
                                settings.copyWith(removeExtraPdfRows: val),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                MinimalCard(
                  padding: const EdgeInsets.all(20),
                  borderRadius: 28,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          const Flexible(
                            child: MinimalCardLabel(
                              'DAILY ATTENDANCE REPORT (2 WEEKS)',
                            ),
                          ),
                          if (attHasOverride)
                            GestureDetector(
                              onTap: () => setState(() {
                                _attendanceStartOverride = null;
                                _attendanceEndOverride = null;
                              }),
                              child: Text(
                                'Reset to auto',
                                style: TextStyle(
                                  fontFamily: 'PlusJakartaSans',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: pal.accentDark,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        value: _attendancePairIndex,
                        isExpanded: true,
                        dropdownColor: pal.background,
                        iconEnabledColor: pal.primaryText,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: pal.primaryText,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Week Number',
                        ),
                        items:
                            List<DropdownMenuItem<int>>.generate(maxPairs, (i) {
                          final idx = i + 1;
                          final w1 = (idx - 1) * 2 + 1;
                          final w2 = w1 + 1;
                          return DropdownMenuItem<int>(
                            value: idx,
                            child: Text(
                              'Weeks $w1-$w2',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              _attendancePairIndex = val;
                              _attendanceStartOverride = null;
                              _attendanceEndOverride = null;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 12,
                                ),
                              ),
                              onPressed: () async {
                                final picked =
                                    await _pickDate(context, attStart);
                                if (picked != null) {
                                  setState(() {
                                    _attendanceStartOverride = picked;
                                    if (picked.isAfter(attEnd)) {
                                      _attendanceEndOverride = picked;
                                    }
                                  });
                                }
                              },
                              child: Text(
                                'From: ${dateFmt.format(attStart)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 12,
                                ),
                              ),
                              onPressed: () async {
                                final picked = await _pickDate(context, attEnd);
                                if (picked != null) {
                                  setState(() {
                                    _attendanceEndOverride = picked;
                                    if (picked.isBefore(attStart)) {
                                      _attendanceStartOverride = picked;
                                    }
                                  });
                                }
                              },
                              child: Text(
                                'To: ${dateFmt.format(attEnd)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        settings.exportLoggedDaysOnly
                            ? (attDatesCount == 0
                                ? 'No logged entries in this range yet'
                                : '$attDatesCount logged ${attDatesCount == 1 ? "day" : "days"} selected')
                            : '$attDatesCount scheduled ${attDatesCount == 1 ? "day" : "days"} • $holidayModeNote',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: pal.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _buildDraftControls(context, attendanceDraftKey),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _previewDocument(
                                filename: attendancePdfName,
                                resolveDocument: resolveAttendanceDoc,
                              ),
                              icon: const Icon(Icons.visibility_outlined,
                                  size: 18),
                              label: const Text(
                                'Preview',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => _shareDocumentPdf(
                                filename: attendancePdfName,
                                resolveDocument: resolveAttendanceDoc,
                              ),
                              icon: const Icon(Icons.share_outlined, size: 18),
                              label: const Text(
                                'Export PDF',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _buildSecondaryExportRow(
                        context: context,
                        onCustomize: () => _openExportEditor(
                          draftKey: attendanceDraftKey,
                          resolveDocument: resolveAttendanceDoc,
                          buildAutoDocument: buildAttendanceAuto,
                          pdfFilename: attendancePdfName,
                          allowMultiSheet: false,
                        ),
                        onWord: () => _shareDocx(
                          filename: _toDocxFilename(attendancePdfName),
                          buildBytes: () async {
                            final doc = resolveAttendanceDoc();
                            return widget.viewModel.buildDocxFromDocument(doc);
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                MinimalCard(
                  padding: const EdgeInsets.all(20),
                  borderRadius: 28,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          const Flexible(
                            child: MinimalCardLabel(
                              'WEEKLY PROGRESS REPORT (1 WEEK)',
                            ),
                          ),
                          if (progHasOverride)
                            GestureDetector(
                              onTap: () => setState(() {
                                _progressStartOverride = null;
                                _progressEndOverride = null;
                              }),
                              child: Text(
                                'Reset to auto',
                                style: TextStyle(
                                  fontFamily: 'PlusJakartaSans',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: pal.accentDark,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        value: _progressWeekNumber,
                        isExpanded: true,
                        dropdownColor: pal.background,
                        iconEnabledColor: pal.primaryText,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: pal.primaryText,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Week #',
                        ),
                        items:
                            List<DropdownMenuItem<int>>.generate(maxWeeks, (i) {
                          final w = i + 1;
                          return DropdownMenuItem<int>(
                            value: w,
                            child: Text(
                              'Week $w',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              _progressWeekNumber = val;
                              _progressStartOverride = null;
                              _progressEndOverride = null;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 12,
                                ),
                              ),
                              onPressed: () async {
                                final picked =
                                    await _pickDate(context, progStart);
                                if (picked != null) {
                                  setState(() {
                                    _progressStartOverride = picked;
                                    if (picked.isAfter(progEnd)) {
                                      _progressEndOverride = picked;
                                    }
                                  });
                                }
                              },
                              child: Text(
                                'From: ${dateFmt.format(progStart)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 12,
                                ),
                              ),
                              onPressed: () async {
                                final picked =
                                    await _pickDate(context, progEnd);
                                if (picked != null) {
                                  setState(() {
                                    _progressEndOverride = picked;
                                    if (picked.isBefore(progStart)) {
                                      _progressStartOverride = picked;
                                    }
                                  });
                                }
                              },
                              child: Text(
                                'To: ${dateFmt.format(progEnd)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        settings.exportLoggedDaysOnly
                            ? (progDatesCount == 0
                                ? 'No logged entries in this range yet'
                                : '$progDatesCount logged ${progDatesCount == 1 ? "day" : "days"} selected')
                            : '$progDatesCount scheduled ${progDatesCount == 1 ? "day" : "days"} • $holidayModeNote',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: pal.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _buildDraftControls(context, progressDraftKey),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _previewDocument(
                                filename: progressPdfName,
                                resolveDocument: resolveProgressDoc,
                              ),
                              icon: const Icon(Icons.visibility_outlined,
                                  size: 18),
                              label: const Text(
                                'Preview',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => _shareDocumentPdf(
                                filename: progressPdfName,
                                resolveDocument: resolveProgressDoc,
                              ),
                              icon: const Icon(Icons.share_outlined, size: 18),
                              label: const Text(
                                'Export PDF',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _buildSecondaryExportRow(
                        context: context,
                        onCustomize: () => _openExportEditor(
                          draftKey: progressDraftKey,
                          resolveDocument: resolveProgressDoc,
                          buildAutoDocument: buildProgressAuto,
                          pdfFilename: progressPdfName,
                          allowMultiSheet: false,
                        ),
                        onWord: () => _shareDocx(
                          filename: _toDocxFilename(progressPdfName),
                          buildBytes: () async {
                            final doc = resolveProgressDoc();
                            return widget.viewModel.buildDocxFromDocument(doc);
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                MinimalCard(
                  padding: const EdgeInsets.all(20),
                  borderRadius: 28,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const MinimalCardLabel('FULL OJT COMPILATION'),
                      const SizedBox(height: 8),
                      Text(
                        '${compiledPairs.length} attendance ${compiledPairs.length == 1 ? "sheet" : "sheets"} • ${compiledWeeks.length} progress ${compiledWeeks.length == 1 ? "sheet" : "sheets"}',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: pal.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'All Daily Attendance (Compiled PDF)',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: pal.primaryText,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _buildDraftControls(
                        context,
                        compiledAttendanceDraftKey,
                      ),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _previewDocument(
                                filename: compiledAttendancePdfName,
                                resolveDocument: resolveCompiledAttendanceDoc,
                              ),
                              icon: const Icon(
                                Icons.visibility_outlined,
                                size: 18,
                              ),
                              label: const Text(
                                'Preview',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => _shareDocumentPdf(
                                filename: compiledAttendancePdfName,
                                resolveDocument: resolveCompiledAttendanceDoc,
                              ),
                              icon: const Icon(Icons.share_outlined, size: 18),
                              label: const Text(
                                'Export PDF',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _buildSecondaryExportRow(
                        context: context,
                        onCustomize: () => _openExportEditor(
                          draftKey: compiledAttendanceDraftKey,
                          resolveDocument: resolveCompiledAttendanceDoc,
                          buildAutoDocument: buildCompiledAttendanceAuto,
                          pdfFilename: compiledAttendancePdfName,
                          allowMultiSheet: true,
                        ),
                        onWord: () => _shareDocx(
                          filename:
                              _toDocxFilename(compiledAttendancePdfName),
                          buildBytes: () async {
                            final doc = resolveCompiledAttendanceDoc();
                            return widget.viewModel
                                .buildDocxFromDocument(doc);
                          },
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Divider(),
                      ),
                      Text(
                        'All Weekly Progress (Compiled PDF)',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: pal.primaryText,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _buildDraftControls(
                        context,
                        compiledProgressDraftKey,
                      ),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _previewDocument(
                                filename: compiledProgressPdfName,
                                resolveDocument: resolveCompiledProgressDoc,
                              ),
                              icon: const Icon(
                                Icons.visibility_outlined,
                                size: 18,
                              ),
                              label: const Text(
                                'Preview',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => _shareDocumentPdf(
                                filename: compiledProgressPdfName,
                                resolveDocument: resolveCompiledProgressDoc,
                              ),
                              icon: const Icon(Icons.share_outlined, size: 18),
                              label: const Text(
                                'Export PDF',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _buildSecondaryExportRow(
                        context: context,
                        onCustomize: () => _openExportEditor(
                          draftKey: compiledProgressDraftKey,
                          resolveDocument: resolveCompiledProgressDoc,
                          buildAutoDocument: buildCompiledProgressAuto,
                          pdfFilename: compiledProgressPdfName,
                          allowMultiSheet: true,
                        ),
                        onWord: () => _shareDocx(
                          filename: _toDocxFilename(compiledProgressPdfName),
                          buildBytes: () async {
                            final doc = resolveCompiledProgressDoc();
                            return widget.viewModel
                                .buildDocxFromDocument(doc);
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _WeekSectionHeader(
                  title: 'QUICK EXPORT',
                  rangeText: 'Clipboard Text Summary',
                ),
                MinimalCard(
                  padding: const EdgeInsets.all(16),
                  borderRadius: 20,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              'OJT Progress Text Summary',
                              style: TextStyle(
                                fontFamily: 'PlusJakartaSans',
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: pal.primaryText,
                              ),
                            ),
                          ),
                          if (hasSummaryDraft) ...<Widget>[
                            const SizedBox(width: 8),
                            _buildSavedDraftBadge(context),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Copy a formatted plain-text summary of your hours, pacing, and completion stats to share via chat or notes.',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 12,
                          color: pal.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () {
                            final summary =
                                widget.viewModel.getTextSummaryDraft() ??
                                    widget.viewModel.generateTextSummary();
                            Clipboard.setData(ClipboardData(text: summary));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('OJT Summary copied to clipboard!'),
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy_outlined, size: 18),
                          label: const Text('📋 Copy OJT Summary'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _openTextSummaryEditor,
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('Edit Summary'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<DateTime?> _pickDate(BuildContext context, DateTime initial) {
    return showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
  }

  Future<void> _previewPdf({
    required String title,
    required Future<Uint8List> Function() buildBytes,
    ExportStyle? style,
  }) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final format = style != null
          ? PdfExportService.resolvePageFormatFromStyle(style)
          : PdfExportService.resolvePageFormat(
              widget.viewModel.settings.pagePreset,
            );
      await Printing.layoutPdf(
        name: title,
        format: format,
        onLayout: (_) => buildBytes(),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to preview PDF: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  Future<void> _sharePdf({
    required String filename,
    required Future<Uint8List> Function() buildBytes,
  }) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final bytes = await buildBytes();
      final tempDir = await getTemporaryDirectory();
      final outFile = File(p.join(tempDir.path, filename));
      await outFile.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles(<XFile>[XFile(outFile.path)], text: filename);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to export PDF: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }
}

class _WeekSectionHeader extends StatelessWidget {
  const _WeekSectionHeader({
    required this.title,
    required this.rangeText,
  });

  final String title;
  final String rangeText;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          MinimalCardLabel(title, color: p.textSecondary),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              rangeText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: p.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
