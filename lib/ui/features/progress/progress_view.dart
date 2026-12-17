import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../domain/models/weekly_progress_entry.dart';
import '../../../domain/services/ph_holiday_calendar.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/minimal_components.dart';
import '../../view_models/ojt_view_model.dart';

/// Weekly Progress Report log viewer/editor (`Date`, `Duties`,
/// `Problem Encountered`, `Remarks`) organized week by week.
class ProgressView extends StatefulWidget {
  const ProgressView({
    super.key,
    required this.viewModel,
    this.pendingOpenDate,
    this.onPendingOpenDateHandled,
  });

  final OjtViewModel viewModel;
  final DateTime? pendingOpenDate;
  final VoidCallback? onPendingOpenDateHandled;

  @override
  State<ProgressView> createState() => _ProgressViewState();
}

class _ProgressViewState extends State<ProgressView> {
  late int _selectedWeek;
  String? _lastStartDate;

  @override
  void initState() {
    super.initState();
    _syncToCurrentStart();
    _schedulePendingOpen();
  }

  @override
  void didUpdateWidget(covariant ProgressView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pendingOpenDate != null &&
        widget.pendingOpenDate != oldWidget.pendingOpenDate) {
      _schedulePendingOpen();
    }
  }

  void _schedulePendingOpen() {
    final targetDate = widget.pendingOpenDate;
    if (targetDate == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final maxWeeks = widget.viewModel.maxSelectableWeek;
      final targetWeek =
          widget.viewModel.currentWeekNumber(targetDate).clamp(1, maxWeeks);
      setState(() => _selectedWeek = targetWeek);
      widget.onPendingOpenDateHandled?.call();
      final key = PhHolidayCalendar.toDateKey(targetDate);
      _openEditor(context, targetDate, widget.viewModel.progressMap[key]);
    });
  }

  void _syncToCurrentStart() {
    _lastStartDate = widget.viewModel.settings.ojtStartDate;
    final maxWeeks = widget.viewModel.maxSelectableWeek;
    _selectedWeek = widget.viewModel.currentWeekNumber().clamp(1, maxWeeks);
  }

  Future<void> _handleRefresh() async {
    await widget.viewModel.refresh();
    if (mounted) {
      setState(() => _syncToCurrentStart());
    }
  }

  Future<void> _pickAndAddEntry(BuildContext context) async {
    final initial = widget.viewModel.buildWeek(_selectedWeek).effectiveStart;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && context.mounted) {
      final key = PhHolidayCalendar.toDateKey(picked);
      await _openEditor(context, picked, widget.viewModel.progressMap[key]);
      if (mounted) {
        final targetWeek = widget.viewModel.currentWeekNumber(picked);
        final maxWeeks = widget.viewModel.maxSelectableWeek;
        setState(() {
          _selectedWeek = targetWeek.clamp(1, maxWeeks);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final currentStart = widget.viewModel.settings.ojtStartDate;
    if (_lastStartDate != currentStart) {
      _syncToCurrentStart();
    }
    final maxWeeks = widget.viewModel.maxSelectableWeek;
    if (_selectedWeek > maxWeeks) _selectedWeek = maxWeeks;
    final week = widget.viewModel.buildWeek(_selectedWeek);
    final rangeLabel =
        '${DateFormat('MMM d').format(week.effectiveStart)} – ${DateFormat('MMM d').format(week.effectiveEnd)}';

    return SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          MinimalDropdownHeader<int>(
            topLabel: 'WEEKLY PROGRESS',
            value: _selectedWeek,
            items: List<DropdownMenuItem<int>>.generate(
              maxWeeks,
              (i) {
                final w = i + 1;
                return DropdownMenuItem<int>(
                  value: w,
                  child: Text(
                    'Week $w',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              },
            ),
            onChanged: (val) {
              if (val != null) {
                setState(() => _selectedWeek = val);
              }
            },
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: p.surfaceSecondary,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: p.border),
              ),
              child: Text(
                rangeLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'PlusJakartaSans',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: p.textSecondary,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _selectedWeek > 1
                        ? () => setState(() => _selectedWeek--)
                        : null,
                    icon: const Icon(Icons.chevron_left_rounded, size: 18),
                    label: const Text(
                      'Previous',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _selectedWeek < maxWeeks
                        ? () => setState(() => _selectedWeek++)
                        : null,
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            'Next',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        SizedBox(width: 6),
                        Icon(Icons.chevron_right_rounded, size: 18),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickAndAddEntry(context),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text(
                      'Add Entry',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                  onPressed: _handleRefresh,
                  child: const Icon(Icons.refresh_rounded, size: 18),
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: p.accentDark,
              backgroundColor: p.background,
              onRefresh: _handleRefresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
                children: week.dates.isEmpty
                    ? <Widget>[
                        MinimalCard(
                          padding: const EdgeInsets.all(20),
                          borderRadius: 24,
                          child: Text(
                            'No duty days scheduled for Week $_selectedWeek. Tap "Add Entry" to log a day manually.',
                            style: TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              fontSize: 13,
                              color: p.textSecondary,
                            ),
                          ),
                        ),
                      ]
                    : week.dates.map((day) {
                final key = PhHolidayCalendar.toDateKey(day);
                final entry = widget.viewModel.progressMap[key];
                final hasContent = entry != null && !entry.isEmpty;

                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: MinimalCard(
                    padding: const EdgeInsets.all(20),
                    borderRadius: 28,
                    onTap: () => _openEditor(context, day, entry),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Expanded(
                              child: Row(
                                children: <Widget>[
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: hasContent ? p.accent : p.border,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      DateFormat('EEEE, MMM d').format(day),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'PlusJakartaSans',
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: p.primaryText,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              hasContent
                                  ? Icons.edit_outlined
                                  : Icons.add_rounded,
                              size: 18,
                              color: p.accentDark,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (!hasContent)
                          Text(
                            'Tap to log duties, problems encountered, and remarks.',
                            style: TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              fontSize: 13,
                              fontWeight: FontWeight.w400,
                              color: p.textTertiary,
                            ),
                          )
                        else ...<Widget>[
                          if (entry.duties.isNotEmpty) ...<Widget>[
                            MinimalCardLabel(
                              'DUTIES (${entry.duties.length})',
                              color: p.textSecondary,
                            ),
                            const SizedBox(height: 4),
                            ...entry.duties.map(
                              (d) => Padding(
                                padding: const EdgeInsets.only(bottom: 2),
                                child: Text(
                                  '• $d',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'PlusJakartaSans',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: p.primaryText,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          if (entry.problemsEncountered.isNotEmpty) ...<Widget>[
                            MinimalCardLabel(
                              'PROBLEM ENCOUNTERED (${entry.problemsEncountered.length})',
                              color: p.textSecondary,
                            ),
                            const SizedBox(height: 4),
                            ...entry.problemsEncountered.map(
                              (prob) => Padding(
                                padding: const EdgeInsets.only(bottom: 2),
                                child: Text(
                                  '• $prob',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'PlusJakartaSans',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: p.primaryText,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          if (entry.remarks.trim().isNotEmpty) ...<Widget>[
                            MinimalCardLabel(
                              'REMARKS',
                              color: p.textSecondary,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              entry.remarks,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'PlusJakartaSans',
                                fontSize: 13,
                                fontWeight: FontWeight.w400,
                                color: p.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                );
              }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openEditor(
    BuildContext context,
    DateTime day,
    WeeklyProgressEntry? existing,
  ) async {
    final palette = context.palette;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: palette.background,
      builder: (_) => _ProgressEditorSheet(
        viewModel: widget.viewModel,
        day: day,
        existing: existing,
      ),
    );
  }
}

class _ProgressEditorSheet extends StatefulWidget {
  const _ProgressEditorSheet({
    required this.viewModel,
    required this.day,
    required this.existing,
  });

  final OjtViewModel viewModel;
  final DateTime day;
  final WeeklyProgressEntry? existing;

  @override
  State<_ProgressEditorSheet> createState() => _ProgressEditorSheetState();
}

class _ProgressEditorSheetState extends State<_ProgressEditorSheet> {
  late final TextEditingController _dutiesCtrl;
  late final TextEditingController _problemsCtrl;
  late final TextEditingController _remarksCtrl;

  @override
  void initState() {
    super.initState();
    _dutiesCtrl = TextEditingController(
      text: (widget.existing?.duties ?? const <String>[]).join('\n'),
    );
    _problemsCtrl = TextEditingController(
      text: (widget.existing?.problemsEncountered ?? const <String>[])
          .join('\n'),
    );
    _remarksCtrl = TextEditingController(text: widget.existing?.remarks ?? '');
  }

  @override
  void dispose() {
    _dutiesCtrl.dispose();
    _problemsCtrl.dispose();
    _remarksCtrl.dispose();
    super.dispose();
  }

  static void _appendDutyLine(TextEditingController ctrl, String snippet) {
    final trimmed = snippet.trim();
    if (trimmed.isEmpty) return;
    final existingLines = ctrl.text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (existingLines.contains(trimmed)) return;
    existingLines.add(trimmed);
    ctrl.text = existingLines.join('\n');
    ctrl.selection = TextSelection.collapsed(offset: ctrl.text.length);
  }

  Future<void> _promptAddDutyChip(BuildContext context) async {
    final lines = _dutiesCtrl.text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    final initialText = lines.isNotEmpty ? lines.last : '';
    final String? savedText = await showDialog<String>(
      context: context,
      builder: (_) => _SaveDutyChipDialog(initialText: initialText),
    );
    if (savedText != null && savedText.isNotEmpty) {
      await widget.viewModel.addDutySnippet(savedText);
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final snippets = widget.viewModel.settings.savedDutySnippets;

    return Padding(
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const MinimalSheetHandle(),
            const SizedBox(height: 16),
            const MinimalCardLabel('WEEKLY PROGRESS ENTRY'),
            const SizedBox(height: 6),
            Text(
              DateFormat('EEEE, MMMM d, yyyy').format(widget.day),
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: p.primaryText,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _dutiesCtrl,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Duties (one bullet per line)',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 10),
            MinimalCardLabel(
              'QUICK DUTY CHIPS',
              color: p.textSecondary,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ...snippets.map(
                  (snippet) => Container(
                    decoration: BoxDecoration(
                      color: p.surfaceSecondary,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: p.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        InkWell(
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(12),
                          ),
                          onTap: () {
                            _appendDutyLine(_dutiesCtrl, snippet);
                            setState(() {});
                          },
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 210),
                              child: Text(
                                '+ $snippet',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'PlusJakartaSans',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: p.primaryText,
                                ),
                              ),
                            ),
                          ),
                        ),
                        InkWell(
                          borderRadius: const BorderRadius.horizontal(
                            right: Radius.circular(12),
                          ),
                          onTap: () async {
                            await widget.viewModel.removeDutySnippet(snippet);
                            if (mounted) setState(() {});
                          },
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
                            child: Icon(
                              Icons.close_rounded,
                              size: 14,
                              color: p.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _promptAddDutyChip(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: p.lightAccent,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: p.border),
                    ),
                    child: Text(
                      '+ Save Chip',
                      style: TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: p.accentDark,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _problemsCtrl,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Problem Encountered (one bullet per line)',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _remarksCtrl,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Remarks',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: <Widget>[
                if (widget.existing != null && !widget.existing!.isEmpty)
                  TextButton(
                    onPressed: () async {
                      await widget.viewModel.deleteWeeklyProgress(
                        PhHolidayCalendar.toDateKey(widget.day),
                      );
                      if (context.mounted) Navigator.pop(context);
                    },
                    child: const Text('Clear'),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () async {
                    List<String> splitLines(String raw) => raw
                        .split('\n')
                        .map((line) => line.trim())
                        .where((line) => line.isNotEmpty)
                        .toList(growable: false);

                    await widget.viewModel.saveWeeklyProgress(
                      WeeklyProgressEntry(
                        dateKey: PhHolidayCalendar.toDateKey(widget.day),
                        duties: splitLines(_dutiesCtrl.text),
                        problemsEncountered: splitLines(_problemsCtrl.text),
                        remarks: _remarksCtrl.text.trim(),
                      ),
                    );
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: const Text('Save Progress'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SaveDutyChipDialog extends StatefulWidget {
  const _SaveDutyChipDialog({required this.initialText});

  final String initialText;

  @override
  State<_SaveDutyChipDialog> createState() => _SaveDutyChipDialogState();
}

class _SaveDutyChipDialogState extends State<_SaveDutyChipDialog> {
  late final TextEditingController _chipCtrl;

  @override
  void initState() {
    super.initState();
    _chipCtrl = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _chipCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Save Quick Duty Chip'),
      content: TextField(
        controller: _chipCtrl,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Duty template',
          hintText: 'e.g. Assisted with helpdesk tickets',
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final text = _chipCtrl.text.trim();
            if (text.isEmpty) return;
            Navigator.pop(context, text);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
