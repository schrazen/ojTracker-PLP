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
  const ProgressView({super.key, required this.viewModel});

  final OjtViewModel viewModel;

  @override
  State<ProgressView> createState() => _ProgressViewState();
}

class _ProgressViewState extends State<ProgressView> {
  late int _selectedWeek;

  @override
  void initState() {
    super.initState();
    _selectedWeek = widget.viewModel.currentWeekNumber();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final maxWeeks = widget.viewModel.maxSelectableWeek;
    if (_selectedWeek > maxWeeks) _selectedWeek = maxWeeks;
    final week = widget.viewModel.buildWeek(_selectedWeek);
    final rangeLabel =
        '${DateFormat('MMM d').format(week.effectiveStart)} – ${DateFormat('MMM d').format(week.effectiveEnd)}';

    return SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'WEEKLY PROGRESS',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.4,
                          color: p.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: p.surfaceSecondary,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: p.border),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                            value: _selectedWeek,
                            dropdownColor: p.background,
                            isDense: true,
                            icon: Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: p.primaryText,
                              size: 20,
                            ),
                            style: TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: p.primaryText,
                            ),
                            items: List<DropdownMenuItem<int>>.generate(
                              maxWeeks,
                              (i) {
                                final w = i + 1;
                                return DropdownMenuItem<int>(
                                  value: w,
                                  child: Text('Week $w'),
                                );
                              },
                            ),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() => _selectedWeek = val);
                              }
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    rangeLabel,
                    style: TextStyle(
                      fontFamily: 'PlusJakartaSans',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: p.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _selectedWeek > 1
                        ? () => setState(() => _selectedWeek--)
                        : null,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.primaryText,
                      side: BorderSide(color: p.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      textStyle: const TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    icon: const Icon(Icons.chevron_left_rounded, size: 18),
                    label: const Text('Previous'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _selectedWeek < maxWeeks
                        ? () => setState(() => _selectedWeek++)
                        : null,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.primaryText,
                      side: BorderSide(color: p.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      textStyle: const TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Text('Next'),
                        SizedBox(width: 6),
                        Icon(Icons.chevron_right_rounded, size: 18),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
              children: week.dates.map((day) {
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
                            Row(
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
                                Text(
                                  DateFormat('EEEE, MMM d').format(day),
                                  style: TextStyle(
                                    fontFamily: 'PlusJakartaSans',
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: p.primaryText,
                                  ),
                                ),
                              ],
                            ),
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
    final dutiesCtrl = TextEditingController(
      text: (existing?.duties ?? const <String>[]).join('\n'),
    );
    final problemsCtrl = TextEditingController(
      text: (existing?.problemsEncountered ?? const <String>[]).join('\n'),
    );
    final remarksCtrl = TextEditingController(text: existing?.remarks ?? '');

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: palette.background,
      builder: (ctx) {
        final p = ctx.palette;
        return Padding(
          padding: EdgeInsets.only(
            left: 24,
            right: 24,
            top: 24,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const MinimalCardLabel('WEEKLY PROGRESS ENTRY'),
                const SizedBox(height: 6),
                Text(
                  DateFormat('EEEE, MMMM d, yyyy').format(day),
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: p.primaryText,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: dutiesCtrl,
                  minLines: 3,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: 'Duties (one bullet per line)',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: problemsCtrl,
                  minLines: 3,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: 'Problem Encountered (one bullet per line)',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: remarksCtrl,
                  minLines: 3,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: 'Remarks',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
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
                            dateKey: PhHolidayCalendar.toDateKey(day),
                            duties: splitLines(dutiesCtrl.text),
                            problemsEncountered: splitLines(problemsCtrl.text),
                            remarks: remarksCtrl.text.trim(),
                          ),
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      child: const Text('Save Progress'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );

    dutiesCtrl.dispose();
    problemsCtrl.dispose();
    remarksCtrl.dispose();
  }
}
