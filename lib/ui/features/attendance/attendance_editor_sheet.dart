import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../domain/models/attendance_entry.dart';
import '../../../domain/models/holiday_entry.dart';
import '../../../domain/services/hours_calculator.dart';
import '../../../domain/services/ph_holiday_calendar.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/minimal_components.dart';
import '../../view_models/ojt_view_model.dart';

/// Shared bottom-sheet modal to edit Time-In, Time-Out, Status, or manual
/// decimal hours override for any date.
Future<void> showAttendanceEditorSheet({
  required BuildContext context,
  required OjtViewModel viewModel,
  required DateTime date,
  HolidayEntry? detectedHoliday,
}) async {
  final dateKey = PhHolidayCalendar.toDateKey(date);
  final existing = viewModel.attendanceMap[dateKey];
  final palette = context.palette;

  AttendanceStatus status = existing?.status ??
      (detectedHoliday != null
          ? AttendanceStatus.holiday
          : AttendanceStatus.present);
  int? timeIn = existing?.timeInMinutes;
  int? timeOut = existing?.timeOutMinutes;
  final overrideController = TextEditingController(
    text: existing?.manualHoursOverride?.toStringAsFixed(1) ?? '',
  );
  final noteController = TextEditingController(text: existing?.note ?? '');
  String? overrideError;

  final globalSettings = viewModel.settings;
  bool useCustomShift =
      existing?.shiftStartMinutes != null || existing?.shiftEndMinutes != null;
  int shiftStart =
      existing?.shiftStartMinutes ?? globalSettings.shiftStartMinutes;
  int shiftEnd = existing?.shiftEndMinutes ?? globalSettings.shiftEndMinutes;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: palette.background,
    builder: (ctx) {
      final p = ctx.palette;
      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          Future<void> pickTime(bool isStart) async {
            final current = isStart ? timeIn : timeOut;
            final initial = current != null
                ? TimeOfDay(hour: current ~/ 60, minute: current % 60)
                : (isStart
                    ? TimeOfDay(
                        hour: (shiftStart ~/ 60) % 24,
                        minute: shiftStart % 60,
                      )
                    : TimeOfDay(
                        hour: (shiftEnd ~/ 60) % 24,
                        minute: shiftEnd % 60,
                      ));
            final picked = await showTimePicker(
              context: ctx,
              initialTime: initial,
            );
            if (picked != null) {
              setSheetState(() {
                final mins = picked.hour * 60 + picked.minute;
                if (isStart) {
                  timeIn = mins;
                } else {
                  timeOut = mins;
                }
              });
            }
          }

          Future<void> pickShift(bool isStart) async {
            final current = isStart ? shiftStart : shiftEnd;
            final picked = await showTimePicker(
              context: ctx,
              initialTime: TimeOfDay(
                hour: (current ~/ 60) % 24,
                minute: current % 60,
              ),
            );
            if (picked != null) {
              setSheetState(() {
                final mins = picked.hour * 60 + picked.minute;
                if (isStart) {
                  shiftStart = mins;
                } else {
                  shiftEnd = mins;
                }
                useCustomShift = true;
              });
            }
          }

          int effectiveShiftStart() => useCustomShift
              ? shiftStart
              : globalSettings.shiftStartMinutes;
          int effectiveShiftEnd() =>
              useCustomShift ? shiftEnd : globalSettings.shiftEndMinutes;

          double? previewHours;
          if (status == AttendanceStatus.present &&
              timeIn != null &&
              timeOut != null) {
            previewHours = HoursCalculator.computeDecimalHours(
              AttendanceEntry(
                dateKey: dateKey,
                status: AttendanceStatus.present,
                timeInMinutes: timeIn,
                timeOutMinutes: timeOut,
              ),
              globalSettings.copyWith(
                shiftStartMinutes: effectiveShiftStart(),
                shiftEndMinutes: effectiveShiftEnd(),
              ),
            );
          }

          Widget choiceChip({
            required bool selected,
            required String label,
            required VoidCallback onTap,
          }) {
            return GestureDetector(
              onTap: onTap,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: selected ? p.primaryText : p.surfaceSecondary,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: selected ? p.primaryText : p.border,
                  ),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected ? p.onPrimaryPill : p.primaryText,
                  ),
                ),
              ),
            );
          }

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
                  const MinimalSheetHandle(),
                  const SizedBox(height: 16),
                  const MinimalCardLabel('LOG ATTENDANCE'),
                  const SizedBox(height: 6),
                  Text(
                    DateFormat('EEEE, MMM d, yyyy').format(date),
                    style: TextStyle(
                      fontFamily: 'PlusJakartaSans',
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: p.primaryText,
                    ),
                  ),
                  if (detectedHoliday != null) ...<Widget>[
                    const SizedBox(height: 6),
                    Text(
                      'Calendar Holiday: ${detectedHoliday.name}',
                      style: TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: p.accentDark,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: AttendanceStatus.values.map((s) {
                      final selected = status == s;
                      return GestureDetector(
                        onTap: () => setSheetState(() => status = s),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? p.primaryText
                                : p.surfaceSecondary,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: selected ? p.primaryText : p.border,
                            ),
                          ),
                          child: Text(
                            s.label,
                            style: TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color:
                                  selected ? p.onPrimaryPill : p.primaryText,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  if (status == AttendanceStatus.present) ...<Widget>[
                    const SizedBox(height: 16),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 12,
                              ),
                            ),
                            onPressed: () => pickTime(true),
                            icon: const Icon(Icons.login_rounded, size: 18),
                            label: Text(
                              timeIn != null
                                  ? 'In: ${HoursCalculator.formatTimeWithPeriod(timeIn)}'
                                  : 'Set Time-In',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 12,
                              ),
                            ),
                            onPressed: () => pickTime(false),
                            icon: const Icon(Icons.logout_rounded, size: 18),
                            label: Text(
                              timeOut != null
                                  ? 'Out: ${HoursCalculator.formatTimeWithPeriod(timeOut)}'
                                  : 'Set Time-Out',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (timeOut != null) ...<Widget>[
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => setSheetState(() => timeOut = null),
                          child: const Text('Clear Time-Out'),
                        ),
                      ),
                    ],
                    if (timeIn != null &&
                        timeOut != null &&
                        timeOut! <= timeIn! &&
                        viewModel.settings.useShiftClamping) ...<Widget>[
                      const SizedBox(height: 8),
                      Text(
                        'Time-Out is before Time-In (computes 0.0 hrs). Check AM/PM.',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(ctx).colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: overrideController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) {
                        if (overrideError != null) {
                          setSheetState(() => overrideError = null);
                        }
                      },
                      decoration: InputDecoration(
                        labelText: 'Manual Hours (optional)',
                        hintText: 'Whole hours (e.g. 8)',
                        errorText: overrideError,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const MinimalCardLabel('DAY SHIFT SCHEDULE'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        choiceChip(
                          selected: !useCustomShift,
                          label:
                              'Default (${HoursCalculator.formatTimeWithPeriod(globalSettings.shiftStartMinutes)} – ${HoursCalculator.formatTimeWithPeriod(globalSettings.shiftEndMinutes)})',
                          onTap: () => setSheetState(() {
                            useCustomShift = false;
                            shiftStart = globalSettings.shiftStartMinutes;
                            shiftEnd = globalSettings.shiftEndMinutes;
                          }),
                        ),
                        choiceChip(
                          selected: useCustomShift,
                          label: 'Custom Shift',
                          onTap: () =>
                              setSheetState(() => useCustomShift = true),
                        ),
                      ],
                    ),
                    if (useCustomShift) ...<Widget>[
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 12,
                                ),
                              ),
                              onPressed: () => pickShift(true),
                              icon: const Icon(Icons.schedule_rounded, size: 18),
                              label: Text(
                                'Shift In: ${HoursCalculator.formatTimeWithPeriod(shiftStart)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 12,
                                ),
                              ),
                              onPressed: () => pickShift(false),
                              icon: const Icon(Icons.schedule_rounded, size: 18),
                              label: Text(
                                'Shift Out: ${HoursCalculator.formatTimeWithPeriod(shiftEnd)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => setSheetState(() {
                            useCustomShift = false;
                            shiftStart = globalSettings.shiftStartMinutes;
                            shiftEnd = globalSettings.shiftEndMinutes;
                          }),
                          child: const Text('Reset to Default'),
                        ),
                      ),
                    ],
                    if (previewHours != null) ...<Widget>[
                      const SizedBox(height: 8),
                      Text(
                        'Time preview: ${HoursCalculator.formatDecimalHours(previewHours)} hrs (${HoursCalculator.formatTimeWithPeriod(effectiveShiftStart())} – ${HoursCalculator.formatTimeWithPeriod(effectiveShiftEnd())})',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteController,
                    decoration: const InputDecoration(
                      labelText: 'Note (optional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (viewModel.settings.excludedDates.contains(dateKey))
                    OutlinedButton.icon(
                      onPressed: () async {
                        await viewModel.removeExcludedDate(dateKey);
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      icon: const Icon(Icons.restore_rounded, size: 18),
                      label: const Text(
                        'Restore Day to Schedule',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: () async {
                        final previousEntry = existing;
                        final messenger = ScaffoldMessenger.maybeOf(context);
                        await viewModel.removeDayFromSchedule(dateKey);
                        if (ctx.mounted) Navigator.pop(ctx);
                        messenger?.showSnackBar(
                          SnackBar(
                            content: Text(
                              'Removed ${DateFormat('MMM d').format(date)} from schedule.',
                            ),
                            action: SnackBarAction(
                              label: 'Undo',
                              onPressed: () async {
                                await viewModel.removeExcludedDate(dateKey);
                                if (previousEntry != null) {
                                  await viewModel.saveAttendance(previousEntry);
                                }
                              },
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.event_busy_outlined, size: 18),
                      label: const Text(
                        'Remove Day from Schedule',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  const SizedBox(height: 16),
                  Row(
                    children: <Widget>[
                      if (existing != null)
                        TextButton(
                          onPressed: () async {
                            await viewModel.deleteAttendance(dateKey);
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                          child: const Text('Clear'),
                        ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () async {
                          final rawOverride = overrideController.text.trim();
                          double? parsedOverride;
                          if (status == AttendanceStatus.present &&
                              rawOverride.isNotEmpty) {
                            final parsed = double.tryParse(rawOverride);
                            if (parsed == null || parsed < 0) {
                              setSheetState(() {
                                overrideError =
                                    'Enter a valid number of hours (e.g. 8)';
                              });
                              return;
                            }
                            parsedOverride = parsed;
                          }
                          if (viewModel.settings.excludedDates
                              .contains(dateKey)) {
                            await viewModel.removeExcludedDate(dateKey);
                          }
                          await viewModel.saveAttendance(
                            AttendanceEntry(
                              dateKey: dateKey,
                              status: status,
                              timeInMinutes: status == AttendanceStatus.present
                                  ? timeIn
                                  : null,
                              timeOutMinutes: status == AttendanceStatus.present
                                  ? timeOut
                                  : null,
                              manualHoursOverride:
                                  status == AttendanceStatus.present
                                      ? parsedOverride
                                      : null,
                              plannedOtMinutes:
                                  status == AttendanceStatus.present
                                      ? (existing?.plannedOtMinutes ??
                                          viewModel
                                              .settings.defaultPlannedOtMinutes)
                                      : 0,
                              isDoubleOt: existing?.isDoubleOt ?? false,
                              shiftStartMinutes:
                                  status == AttendanceStatus.present &&
                                          useCustomShift
                                      ? shiftStart
                                      : null,
                              shiftEndMinutes:
                                  status == AttendanceStatus.present &&
                                          useCustomShift
                                      ? shiftEnd
                                      : null,
                              note: noteController.text.trim(),
                            ),
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        child: const Text('Save'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
  overrideController.dispose();
  noteController.dispose();
}
