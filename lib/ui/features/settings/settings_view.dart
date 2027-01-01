import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../data/services/backup_file_service.dart';
import '../../../data/services/update_check_service.dart';
import '../../../domain/models/holiday_entry.dart';
import '../../../domain/models/ojt_settings.dart';
import '../../../domain/services/backup_service.dart';
import '../../../domain/services/hours_calculator.dart';
import '../../../domain/services/ph_holiday_calendar.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/minimal_components.dart';
import '../../core/widgets/pixel_art_view.dart';
import '../../core/widgets/release_notes_view.dart';
import '../../view_models/ojt_view_model.dart';

/// Dedicated Settings tab for theme selection, notifications, calculation rules,
/// schedule, trainee metadata, and custom holidays.
class SettingsView extends StatefulWidget {
  const SettingsView({super.key, required this.viewModel});

  final OjtViewModel viewModel;

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  late final TextEditingController _familyCtrl;
  late final TextEditingController _givenCtrl;
  late final TextEditingController _middleCtrl;
  late final TextEditingController _partnerCtrl;
  late final TextEditingController _deptCtrl;
  late final TextEditingController _supervisorCtrl;
  late final TextEditingController _coordinatorCtrl;
  late final TextEditingController _institutionCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _collegeCtrl;
  late final TextEditingController _requiredHoursCtrl;

  String _syncedSettingsSnapshot = '';
  bool _isCheckingUpdate = false;
  String _appVersion = UpdateCheckService.fallbackAppVersion;

  @override
  void initState() {
    super.initState();
    _familyCtrl = TextEditingController();
    _givenCtrl = TextEditingController();
    _middleCtrl = TextEditingController();
    _partnerCtrl = TextEditingController();
    _deptCtrl = TextEditingController();
    _supervisorCtrl = TextEditingController();
    _coordinatorCtrl = TextEditingController();
    _institutionCtrl = TextEditingController();
    _addressCtrl = TextEditingController();
    _collegeCtrl = TextEditingController();
    _requiredHoursCtrl = TextEditingController();

    _syncControllers(widget.viewModel.settings);
    _loadAppVersion();
  }

  Future<void> _loadAppVersion() async {
    final ver = await const UpdateCheckService().getCurrentVersion();
    if (mounted && ver != _appVersion) {
      setState(() => _appVersion = ver);
    }
  }

  void _syncControllers(OjtSettings s) {
    final snapshot = s.toJson();
    if (_syncedSettingsSnapshot == snapshot) return;
    _syncedSettingsSnapshot = snapshot;

    _familyCtrl.text = s.familyName;
    _givenCtrl.text = s.givenName;
    _middleCtrl.text = s.middleName;
    _partnerCtrl.text = s.trainingPartner;
    _deptCtrl.text = s.departmentAssigned;
    _supervisorCtrl.text = s.supervisorName;
    _coordinatorCtrl.text = s.coordinatorName;
    _institutionCtrl.text = s.institutionName;
    _addressCtrl.text = s.institutionAddress;
    _collegeCtrl.text = s.collegeName;
    _requiredHoursCtrl.text = s.requiredTotalHours.toStringAsFixed(0);
  }

  OjtSettings _buildMetadataUpdatedSettings(OjtSettings current) {
    final parsedReq = double.tryParse(_requiredHoursCtrl.text.trim());
    final reqHrs = (parsedReq != null && parsedReq > 0)
        ? parsedReq
        : current.requiredTotalHours;
    return current.copyWith(
      familyName: _familyCtrl.text.trim(),
      givenName: _givenCtrl.text.trim(),
      middleName: _middleCtrl.text.trim(),
      trainingPartner: _partnerCtrl.text.trim(),
      departmentAssigned: _deptCtrl.text.trim(),
      supervisorName: _supervisorCtrl.text.trim(),
      coordinatorName: _coordinatorCtrl.text.trim(),
      institutionName: _institutionCtrl.text.trim(),
      institutionAddress: _addressCtrl.text.trim(),
      collegeName: _collegeCtrl.text.trim(),
      requiredTotalHours: reqHrs,
    );
  }

  void _persistMetadataSilently() {
    final next = _buildMetadataUpdatedSettings(widget.viewModel.settings);
    _syncedSettingsSnapshot = next.toJson();
    widget.viewModel.updateSettings(next);
  }

  void _selectTheme(AppThemePreset preset) {
    widget.viewModel.updateSettings(
      widget.viewModel.settings.copyWith(themePreset: preset),
    );
  }

  @override
  void dispose() {
    _familyCtrl.dispose();
    _givenCtrl.dispose();
    _middleCtrl.dispose();
    _partnerCtrl.dispose();
    _deptCtrl.dispose();
    _supervisorCtrl.dispose();
    _coordinatorCtrl.dispose();
    _institutionCtrl.dispose();
    _addressCtrl.dispose();
    _collegeCtrl.dispose();
    _requiredHoursCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final settings = widget.viewModel.settings;
    _syncControllers(settings);

    return SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          const MinimalPageHeader(
            topLabel: 'PREFERENCES',
            title: 'Settings',
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
              children: <Widget>[
                MinimalCard(
                  padding: const EdgeInsets.all(20),
                  borderRadius: 28,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const MinimalCardLabel('APPEARANCE'),
                      const SizedBox(height: 14),
                      _ThemeGrid(
                        presets: AppThemePreset.values
                            .where((preset) => !preset.isCharm)
                            .toList(),
                        selected: settings.themePreset,
                        onSelected: _selectTheme,
                      ),
                      const SizedBox(height: 10),
                      _MoreThemes(
                        selected: settings.themePreset,
                        onSelected: _selectTheme,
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
                      const MinimalCardLabel('NOTIFICATIONS & WARNINGS'),
                      const SizedBox(height: 14),
                      _ToggleRow(
                        title: 'Shift Reminder Notifications',
                        subtitle: 'Local Time-In & Time-Out alerts',
                        value: settings.notificationsEnabled,
                        onChanged: (val) async {
                          if (val) {
                            await widget.viewModel
                                .requestNotificationPermission();
                          }
                          await widget.viewModel.updateSettings(
                            settings.copyWith(notificationsEnabled: val),
                          );
                        },
                      ),
                      const SizedBox(height: 14),
                      _ToggleRow(
                        title: 'Ongoing "On Duty" Notification',
                        subtitle: 'Shows live timer while clocked in',
                        value: settings.showOnDutyNotification,
                        onChanged: (val) async {
                          if (val) {
                            await widget.viewModel
                                .requestNotificationPermission();
                          }
                          await widget.viewModel.updateSettings(
                            settings.copyWith(showOnDutyNotification: val),
                          );
                        },
                      ),
                      if (settings.notificationsEnabled) ...<Widget>[
                        const SizedBox(height: 14),
                        DropdownButtonFormField<NotificationMode>(
                          value: settings.notificationMode,
                          isExpanded: true,
                          dropdownColor: p.background,
                          iconEnabledColor: p.primaryText,
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: p.primaryText,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Reminder Frequency',
                          ),
                          items: NotificationMode.values.map((mode) {
                            return DropdownMenuItem<NotificationMode>(
                              value: mode,
                              child: Text(
                                mode.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              widget.viewModel.updateSettings(
                                settings.copyWith(notificationMode: val),
                              );
                            }
                          },
                        ),
                        if (settings.notificationMode ==
                            NotificationMode.withPreReminders) ...<Widget>[
                          const SizedBox(height: 12),
                          Text(
                            'Pre-Reminder',
                            style: TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: p.primaryText,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: const <int>[5, 10, 15, 30].map((mins) {
                              final selected =
                                  settings.preReminderMinutes == mins;
                              return _PillChoice(
                                label: '${mins}m',
                                selected: selected,
                                onTap: () => widget.viewModel.updateSettings(
                                  settings.copyWith(preReminderMinutes: mins),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                        const SizedBox(height: 14),
                        _ToggleRow(
                          title: 'Notify for Time-In',
                          subtitle: null,
                          value: settings.notifyTimeIn,
                          onChanged: (val) => widget.viewModel.updateSettings(
                            settings.copyWith(notifyTimeIn: val),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _ToggleRow(
                          title: 'Notify for Time-Out / OT',
                          subtitle: null,
                          value: settings.notifyTimeOut,
                          onChanged: (val) => widget.viewModel.updateSettings(
                            settings.copyWith(notifyTimeOut: val),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _ToggleRow(
                          title: 'Strict Exact-Time Reminders',
                          subtitle: 'Prevents battery-saver delays on alarms',
                          value: settings.useExactAlarms,
                          onChanged: (val) async {
                            if (val) {
                              await widget.viewModel
                                  .requestExactAlarmPermission();
                            }
                            await widget.viewModel.updateSettings(
                              settings.copyWith(useExactAlarms: val),
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: () async {
                            await widget.viewModel
                                .requestNotificationPermission();
                            await widget.viewModel.sendTestNotification();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Test notification sent.'),
                                ),
                              );
                            }
                          },
                          icon: const Icon(
                            Icons.notifications_active_outlined,
                            size: 18,
                          ),
                          label: const Text('Send Test Notification'),
                        ),
                      ],
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Divider(),
                      ),
                      _ToggleRow(
                        title: 'Time-In / Time-Out Guard Warnings',
                        subtitle: 'Confirm early or unusual times',
                        value: settings.enableTimeGuardWarnings,
                        onChanged: (val) => widget.viewModel.updateSettings(
                          settings.copyWith(enableTimeGuardWarnings: val),
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Divider(),
                      ),
                      Text(
                        'Default Daily OT Target',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: p.primaryText,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: const <MapEntry<int, String>>[
                          MapEntry(0, 'None'),
                          MapEntry(60, '+1 hr'),
                          MapEntry(120, '+2 hrs'),
                          MapEntry(180, '+3 hrs'),
                          MapEntry(240, '+4 hrs'),
                        ].map((opt) {
                          return _PillChoice(
                            label: opt.value,
                            selected:
                                settings.defaultPlannedOtMinutes == opt.key,
                            onTap: () => widget.viewModel.updateSettings(
                              settings.copyWith(
                                defaultPlannedOtMinutes: opt.key,
                              ),
                            ),
                          );
                        }).toList(),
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
                      const MinimalCardLabel('CALCULATION & EXPORT'),
                      const SizedBox(height: 14),
                      _ToggleRow(
                        title: 'Deduct 1-hour Lunch Break',
                        subtitle: '60 min deduction on shifts ≥ 5 hrs',
                        value: settings.deductLunchBreak,
                        onChanged: (val) => widget.viewModel.updateSettings(
                          settings.copyWith(deductLunchBreak: val),
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Divider(),
                      ),
                      _ToggleRow(
                        title: 'Include Unlogged Holidays',
                        subtitle: 'Show unlogged holidays in schedule',
                        value: settings.includeUnloggedHolidays,
                        onChanged: (val) => widget.viewModel.updateSettings(
                          settings.copyWith(includeUnloggedHolidays: val),
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Divider(),
                      ),
                      _ToggleRow(
                        title: 'Clamp to Official Shift',
                        subtitle: 'Align early Time-In to shift start',
                        value: settings.useShiftClamping,
                        onChanged: (val) => widget.viewModel.updateSettings(
                          settings.copyWith(useShiftClamping: val),
                        ),
                      ),
                      if (settings.useShiftClamping) ...<Widget>[
                        const SizedBox(height: 12),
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
                                onPressed: () => _pickShiftTime(
                                  context: context,
                                  initialMinutes: settings.shiftStartMinutes,
                                  onPicked: (mins) =>
                                      widget.viewModel.updateSettings(
                                    settings.copyWith(shiftStartMinutes: mins),
                                  ),
                                ),
                                child: Text(
                                  'In: ${HoursCalculator.formatTimeWithPeriod(settings.shiftStartMinutes)}',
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
                                onPressed: () => _pickShiftTime(
                                  context: context,
                                  initialMinutes: settings.shiftEndMinutes,
                                  onPicked: (mins) =>
                                      widget.viewModel.updateSettings(
                                    settings.copyWith(shiftEndMinutes: mins),
                                  ),
                                ),
                                child: Text(
                                  'Out: ${HoursCalculator.formatTimeWithPeriod(settings.shiftEndMinutes)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<OvertimeRule>(
                          value: settings.overtimeRule,
                          isExpanded: true,
                          dropdownColor: p.background,
                          iconEnabledColor: p.primaryText,
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: p.primaryText,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Overtime Rule',
                          ),
                          items: OvertimeRule.values.map((rule) {
                            return DropdownMenuItem<OvertimeRule>(
                              value: rule,
                              child: Text(
                                rule.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              widget.viewModel.updateSettings(
                                settings.copyWith(overtimeRule: val),
                              );
                            }
                          },
                        ),
                      ],
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Divider(),
                      ),
                      _ToggleRow(
                        title: 'Official PLP & CCS Header Banner',
                        subtitle: 'Include school logos in PDF',
                        value: settings.useOfficialHeaderBanner,
                        onChanged: (val) => widget.viewModel.updateSettings(
                          settings.copyWith(useOfficialHeaderBanner: val),
                        ),
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<HoursRoundingMode>(
                        value: settings.roundingMode,
                        isExpanded: true,
                        dropdownColor: p.background,
                        iconEnabledColor: p.primaryText,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: p.primaryText,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Decimal Hours Precision',
                        ),
                        items: HoursRoundingMode.values.map((mode) {
                          return DropdownMenuItem<HoursRoundingMode>(
                            value: mode,
                            child: Text(
                              mode.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            widget.viewModel.updateSettings(
                              settings.copyWith(roundingMode: val),
                            );
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<PdfPagePreset>(
                        value: settings.pagePreset,
                        isExpanded: true,
                        dropdownColor: p.background,
                        iconEnabledColor: p.primaryText,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: p.primaryText,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'PDF Page Setup',
                        ),
                        items: PdfPagePreset.values.map((preset) {
                          return DropdownMenuItem<PdfPagePreset>(
                            value: preset,
                            child: Text(
                              preset.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            widget.viewModel.updateSettings(
                              settings.copyWith(pagePreset: val),
                            );
                          }
                        },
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
                      const MinimalCardLabel('SCHEDULE & WORKDAYS'),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await widget.viewModel.applyDecFebSchedulePreset();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Applied Dec 7 – Feb 23 Mon–Sat schedule preset.',
                                ),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.auto_fix_high_outlined, size: 18),
                        label: const Text(
                          'Use Dec–Feb Schedule Preset',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final currentStart = PhHolidayCalendar.parseDateKey(
                            settings.ojtStartDate,
                          );
                          final picked = await _pickDate(context, currentStart);
                          if (picked != null) {
                            await widget.viewModel.updateSettings(
                              settings.copyWith(
                                ojtStartDate:
                                    PhHolidayCalendar.toDateKey(picked),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.event_outlined, size: 18),
                        label: Text(
                          'Week 1 Start: ${settings.ojtStartDate}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                final initial = settings.ojtEndDate != null
                                    ? PhHolidayCalendar.parseDateKey(
                                        settings.ojtEndDate!,
                                      )
                                    : DateTime(2027, 2, 23);
                                final picked = await _pickDate(context, initial);
                                if (picked != null) {
                                  await widget.viewModel.updateSettings(
                                    settings.copyWith(
                                      ojtEndDate:
                                          PhHolidayCalendar.toDateKey(picked),
                                    ),
                                  );
                                }
                              },
                              icon: const Icon(
                                Icons.event_available_outlined,
                                size: 18,
                              ),
                              label: Text(
                                settings.ojtEndDate != null
                                    ? 'End: ${settings.ojtEndDate}'
                                    : 'OJT End Date (Optional)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          if (settings.ojtEndDate != null) ...<Widget>[
                            const SizedBox(width: 6),
                            IconButton(
                              tooltip: 'Clear End Date',
                              onPressed: () => widget.viewModel.updateSettings(
                                settings.copyWith(clearOjtEndDate: true),
                              ),
                              icon: Icon(
                                Icons.close_rounded,
                                color: p.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Active OJT Workdays',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: p.primaryText,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: const <MapEntry<int, String>>[
                          MapEntry(1, 'Mon'),
                          MapEntry(2, 'Tue'),
                          MapEntry(3, 'Wed'),
                          MapEntry(4, 'Thu'),
                          MapEntry(5, 'Fri'),
                          MapEntry(6, 'Sat'),
                          MapEntry(7, 'Sun'),
                        ].map((day) {
                          final selected = settings.workDays.contains(day.key);
                          return _PillChoice(
                            label: day.value,
                            selected: selected,
                            onTap: () {
                              final next = List<int>.from(settings.workDays);
                              if (!selected && !next.contains(day.key)) {
                                next.add(day.key);
                              } else if (selected && next.length > 1) {
                                next.remove(day.key);
                              }
                              next.sort();
                              widget.viewModel.updateSettings(
                                settings.copyWith(workDays: next),
                              );
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              'Skipped / Non-Duty Dates',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'PlusJakartaSans',
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: p.primaryText,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (settings.excludedDates.isNotEmpty)
                            TextButton(
                              onPressed: widget.viewModel.clearExcludedDates,
                              child: const Text('Clear'),
                            ),
                          TextButton.icon(
                            onPressed: () async {
                              final picked =
                                  await _pickDate(context, DateTime.now());
                              if (picked != null) {
                                await widget.viewModel.addExcludedDate(
                                  PhHolidayCalendar.toDateKey(picked),
                                );
                              }
                            },
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text('Add Date'),
                          ),
                        ],
                      ),
                      if (settings.excludedDates.isEmpty)
                        Text(
                          'None added.',
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 12,
                            color: p.textSecondary,
                          ),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: settings.excludedDates.map((d) {
                            return Chip(
                              label: Text(
                                d,
                                style: TextStyle(
                                  fontFamily: 'PlusJakartaSans',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: p.primaryText,
                                ),
                              ),
                              backgroundColor: p.surfaceSecondary,
                              side: BorderSide(color: p.border),
                              deleteIcon: const Icon(Icons.close, size: 16),
                              onDeleted: () =>
                                  widget.viewModel.removeExcludedDate(d),
                            );
                          }).toList(),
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
                      const MinimalCardLabel('TRAINEE & FORM METADATA'),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _familyCtrl,
                        onChanged: (_) => _persistMetadataSilently(),
                        decoration:
                            const InputDecoration(labelText: 'Family Name'),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _givenCtrl,
                        onChanged: (_) => _persistMetadataSilently(),
                        decoration:
                            const InputDecoration(labelText: 'Given Name'),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _middleCtrl,
                        onChanged: (_) => _persistMetadataSilently(),
                        decoration:
                            const InputDecoration(labelText: 'Middle Name'),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _partnerCtrl,
                        onChanged: (_) => _persistMetadataSilently(),
                        decoration: const InputDecoration(
                          labelText: 'Training Partner',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _deptCtrl,
                        onChanged: (_) => _persistMetadataSilently(),
                        decoration: const InputDecoration(
                          labelText: 'Department Assigned',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _supervisorCtrl,
                        onChanged: (_) => _persistMetadataSilently(),
                        decoration: const InputDecoration(
                          labelText: 'Supervisor In-Charge',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _coordinatorCtrl,
                        onChanged: (_) => _persistMetadataSilently(),
                        decoration: const InputDecoration(
                          labelText: 'OJT Coordinator',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _requiredHoursCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => _persistMetadataSilently(),
                        decoration: const InputDecoration(
                          labelText: 'Required OJT Hours',
                        ),
                      ),
                      if (!settings.useOfficialHeaderBanner) ...<Widget>[
                        const SizedBox(height: 14),
                        MinimalCardLabel(
                          'CUSTOM SCHOOL HEADER TEXT',
                          color: p.textSecondary,
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _institutionCtrl,
                          onChanged: (_) => _persistMetadataSilently(),
                          decoration: const InputDecoration(
                            labelText: 'Institution Name',
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _addressCtrl,
                          onChanged: (_) => _persistMetadataSilently(),
                          decoration: const InputDecoration(
                            labelText: 'Institution Address',
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _collegeCtrl,
                          onChanged: (_) => _persistMetadataSilently(),
                          decoration: const InputDecoration(
                            labelText: 'College / Department',
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: () async {
                          final next = _buildMetadataUpdatedSettings(settings);
                          _syncedSettingsSnapshot = next.toJson();
                          await widget.viewModel.updateSettings(next);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content:
                                    Text('Profile and form settings saved.'),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.save_outlined, size: 18),
                        label: const Text('Save Profile'),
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
                      const MinimalCardLabel('CUSTOM HOLIDAYS'),
                      const SizedBox(height: 8),
                      Text(
                        'Built-in PH holidays are included offline.',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 12,
                          color: p.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => _openHolidayDialog(context),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Add Custom Holiday'),
                      ),
                      if (widget.viewModel.customHolidays.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 10),
                        ...widget.viewModel.customHolidays.values.map((h) {
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            onTap: () =>
                                _openHolidayDialog(context, existing: h),
                            title: Text(
                              h.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'PlusJakartaSans',
                                fontWeight: FontWeight.w600,
                                color: p.primaryText,
                              ),
                            ),
                            subtitle: Text(
                              '${h.dateKey} • ${h.isSpecial ? "Special" : "Regular"}',
                              style: TextStyle(
                                fontFamily: 'PlusJakartaSans',
                                fontSize: 12,
                                color: p.textSecondary,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                IconButton(
                                  tooltip: 'Edit',
                                  icon: Icon(
                                    Icons.edit_outlined,
                                    size: 18,
                                    color: p.textSecondary,
                                  ),
                                  onPressed: () =>
                                      _openHolidayDialog(context, existing: h),
                                ),
                                IconButton(
                                  tooltip: 'Delete',
                                  icon: Icon(
                                    Icons.delete_outline,
                                    size: 19,
                                    color: p.textSecondary,
                                  ),
                                  onPressed: () => widget.viewModel
                                      .deleteCustomHoliday(h.dateKey),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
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
                      const MinimalCardLabel('BACKUP & RESTORE'),
                      const SizedBox(height: 8),
                      Text(
                        'Export or restore all logs, progress, holidays, and settings offline.',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 12,
                          color: p.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: () => _exportBackup(context),
                        icon: const Icon(Icons.upload_file_outlined, size: 18),
                        label: const Text(
                          'Export Backup (.json)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () => _importBackupFile(context),
                        icon: const Icon(Icons.download_outlined, size: 18),
                        label: const Text(
                          'Import Backup File',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () => _openPasteBackupDialog(context),
                        icon: const Icon(Icons.content_paste_outlined, size: 18),
                        label: const Text(
                          'Paste Backup JSON',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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
                      const MinimalCardLabel('APP & UPDATES'),
                      const SizedBox(height: 8),
                      Text(
                        'ojTracker v$_appVersion',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: p.primaryText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'GitHub Releases • ${UpdateCheckService.repoOwner}/${UpdateCheckService.repoName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 12,
                          color: p.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _isCheckingUpdate
                            ? null
                            : () => _checkForUpdates(context),
                        icon: _isCheckingUpdate
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(
                                Icons.system_update_outlined,
                                size: 18,
                              ),
                        label: Text(
                          _isCheckingUpdate
                              ? 'Checking...'
                              : 'Check for Updates',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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
                      const MinimalCardLabel('PREFERENCES RESET'),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => _confirmResetSettings(context),
                        icon: const Icon(Icons.restore_rounded, size: 18),
                        label: const Text(
                          'Reset Settings to Defaults',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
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

  Future<void> _pickShiftTime({
    required BuildContext context,
    required int initialMinutes,
    required Future<void> Function(int mins) onPicked,
  }) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: initialMinutes ~/ 60,
        minute: initialMinutes % 60,
      ),
    );
    if (picked != null) {
      await onPicked(picked.hour * 60 + picked.minute);
    }
  }

  Future<void> _confirmResetSettings(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Settings?'),
        content: const Text(
          'Restores shift, schedule, theme, and notification settings to defaults. Saved attendance and progress logs remain untouched.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.viewModel.resetSettingsToDefaults();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Settings restored to defaults.')),
        );
      }
    }
  }

  Future<void> _openHolidayDialog(
    BuildContext context, {
    HolidayEntry? existing,
  }) async {
    final isEditing = existing != null;
    DateTime selectedDate = isEditing
        ? PhHolidayCalendar.parseDateKey(existing.dateKey)
        : DateTime.now();
    bool isSpecial = existing?.isSpecial ?? true;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: Text(isEditing ? 'Edit Custom Holiday' : 'Add Custom Holiday'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await _pickDate(ctx, selectedDate);
                      if (picked != null) {
                        setDialogState(() => selectedDate = picked);
                      }
                    },
                    icon: const Icon(Icons.calendar_today, size: 16),
                    label: Text(PhHolidayCalendar.toDateKey(selectedDate)),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Holiday Name',
                      hintText: 'e.g. Araw ng Pasig',
                    ),
                  ),
                  const SizedBox(height: 12),
                  _ToggleRow(
                    title: 'Special Non-Working Holiday',
                    subtitle: null,
                    value: isSpecial,
                    onChanged: (v) => setDialogState(() => isSpecial = v),
                  ),
                ],
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () async {
                    final name = nameCtrl.text.trim();
                    if (name.isEmpty) return;
                    final nextEntry = HolidayEntry(
                      dateKey: PhHolidayCalendar.toDateKey(selectedDate),
                      name: name,
                      isSpecial: isSpecial,
                      isCustom: true,
                    );
                    if (isEditing) {
                      await widget.viewModel.updateCustomHoliday(
                        existing.dateKey,
                        nextEntry,
                      );
                    } else {
                      await widget.viewModel.addCustomHoliday(nextEntry);
                    }
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: Text(isEditing ? 'Save' : 'Add'),
                ),
              ],
            );
          },
        );
      },
    );
    nameCtrl.dispose();
  }

  Future<void> _exportBackup(BuildContext context) async {
    try {
      final jsonStr = widget.viewModel.exportBackupJson();
      await const BackupFileService().shareBackupJson(jsonStr);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to export backup: $e')),
        );
      }
    }
  }

  Future<void> _importBackupFile(BuildContext context) async {
    try {
      final raw = await const BackupFileService().pickBackupJsonFromDevice();
      if (raw == null || !context.mounted) return;
      final bundle = widget.viewModel.parseBackupJson(raw);
      await _confirmRestoreDialog(context, bundle);
    } on FormatException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to read backup file: $e')),
        );
      }
    }
  }

  Future<void> _openPasteBackupDialog(BuildContext context) async {
    final OjtBackupBundle? bundle = await showDialog<OjtBackupBundle>(
      context: context,
      builder: (_) => _PasteBackupDialog(
        parseBackup: widget.viewModel.parseBackupJson,
      ),
    );

    if (bundle != null && context.mounted) {
      await _confirmRestoreDialog(context, bundle);
    }
  }

  Future<void> _confirmRestoreDialog(
    BuildContext context,
    OjtBackupBundle bundle,
  ) async {
    final p = context.palette;
    final exportedLabel = bundle.exportedAt != null
        ? DateFormat('MMM d, yyyy · h:mm a').format(bundle.exportedAt!.toLocal())
        : 'Unknown date';
    final nameLabel = bundle.settings.fullNameDisplay.isNotEmpty
        ? bundle.settings.fullNameDisplay
        : 'Unnamed Trainee';
    final totalHours =
        HoursCalculator.formatDecimalHours(bundle.computeTotalHours());

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore Backup?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Trainee: $nameLabel',
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: p.primaryText,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Exported: $exportedLabel',
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 12,
                color: p.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '• ${bundle.attendanceCount} attendance logs ($totalHours hrs)\n'
              '• ${bundle.progressCount} weekly progress entries\n'
              '• ${bundle.customHolidayCount} custom holidays',
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 13,
                height: 1.45,
                color: p.primaryText,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Restoring will replace all current logs and settings on this device.',
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 12,
                color: p.textSecondary,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Restore Backup'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await widget.viewModel.restoreFromBackup(bundle);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Backup restored successfully.')),
        );
      }
    }
  }

  Future<void> _checkForUpdates(BuildContext context) async {
    if (_isCheckingUpdate) return;
    setState(() => _isCheckingUpdate = true);
    try {
      final result = await const UpdateCheckService().checkForUpdates(
        currentVersionOverride: _appVersion,
      );
      if (!context.mounted) return;
      if (result.hasUpdate) {
        await _showUpdateAvailableDialog(context, result);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'You are on the latest version (v${result.currentVersion}).',
            ),
          ),
        );
      }
    } on UpdateCheckException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to check for updates: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isCheckingUpdate = false);
      }
    }
  }

  Future<void> _showUpdateAvailableDialog(
    BuildContext context,
    AppUpdateCheckResult result,
  ) async {
    final p = context.palette;
    final latest = result.latest;
    final sizeText = latest.apkSizeBytes != null
        ? ' • ${UpdateCheckService.formatFileSize(latest.apkSizeBytes!)}'
        : '';
    final notes = latest.releaseNotes.isNotEmpty
        ? latest.releaseNotes
        : 'New release published on GitHub.';

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Update Available'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'v${result.currentVersion} → ${latest.tagName}$sizeText',
                style: TextStyle(
                  fontFamily: 'PlusJakartaSans',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: p.primaryText,
                ),
              ),
              const SizedBox(height: 8),
              ReleaseNotesView(markdown: notes),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Later'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await _launchUpdateUrl(context, latest.htmlUrl);
            },
            child: const Text('Release Page'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await _launchUpdateUrl(
                context,
                latest.apkDownloadUrl ?? latest.htmlUrl,
              );
            },
            child: const Text('Download APK'),
          ),
        ],
      ),
    );
  }

  Future<void> _launchUpdateUrl(BuildContext context, String url) async {
    try {
      await const UpdateCheckService().openExternalUrl(url);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to open link: $e')),
        );
      }
    }
  }
}

/// Two-column grid of theme choices.
class _ThemeGrid extends StatelessWidget {
  const _ThemeGrid({
    required this.presets,
    required this.selected,
    required this.onSelected,
  });

  final List<AppThemePreset> presets;
  final AppThemePreset selected;
  final ValueChanged<AppThemePreset> onSelected;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 10.0;
        final tileWidth = (constraints.maxWidth - spacing) / 2;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: presets.map((preset) {
            return SizedBox(
              width: tileWidth,
              child: _ThemeTile(
                preset: preset,
                selected: preset == selected,
                onTap: () => onSelected(preset),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

class _ThemeTile extends StatelessWidget {
  const _ThemeTile({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final AppThemePreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final swatch = AppPalette.forPreset(preset);
    final charm = swatch.charm;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? p.lightAccent : p.surfaceSecondary,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? p.accentDark : p.border,
            width: selected ? 1.8 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                _SwatchCircle(
                  color: swatch.background,
                  borderColor: swatch.border,
                ),
                const SizedBox(width: 5),
                _SwatchCircle(
                  color: swatch.goalCardBg,
                  borderColor: swatch.border,
                ),
                const SizedBox(width: 5),
                _SwatchCircle(
                  color: swatch.accent,
                  borderColor: swatch.border,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          if (charm != null)
                            PixelArtView(charm.badge, height: 14),
                          if (charm != null && selected)
                            const SizedBox(width: 6),
                          if (selected)
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: p.accentDark,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              preset.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: p.primaryText,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              preset.subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: p.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The charm themes, folded away until the row is tapped.
class _MoreThemes extends StatefulWidget {
  const _MoreThemes({required this.selected, required this.onSelected});

  final AppThemePreset selected;
  final ValueChanged<AppThemePreset> onSelected;

  @override
  State<_MoreThemes> createState() => _MoreThemesState();
}

class _MoreThemesState extends State<_MoreThemes> {
  static final List<AppThemePreset> _presets =
      AppThemePreset.values.where((preset) => preset.isCharm).toList();

  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final inUse = widget.selected.isCharm;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          button: true,
          expanded: _expanded,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _expanded = !_expanded),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: inUse ? p.lightAccent : p.surfaceSecondary,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: inUse ? p.accentDark : p.border,
                  width: inUse ? 1.8 : 1,
                ),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'More themes',
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: p.primaryText,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          inUse
                              ? 'Using ${widget.selected.label}'
                              : '${_presets.length} with their own cat and icon',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: p.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !_expanded
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _ThemeGrid(
                        presets: _presets,
                        selected: widget.selected,
                        onSelected: widget.onSelected,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'The app icon changes after you leave the app.',
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class _SwatchCircle extends StatelessWidget {
  const _SwatchCircle({
    required this.color,
    required this.borderColor,
  });

  final Color color;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: borderColor, width: 1),
      ),
    );
  }
}

class _PillChoice extends StatelessWidget {
  const _PillChoice({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? p.primaryText : p.surfaceSecondary,
          borderRadius: BorderRadius.circular(12),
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
            color: selected ? p.onPrimaryPill : p.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: TextStyle(
                  fontFamily: 'PlusJakartaSans',
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: p.primaryText,
                ),
              ),
              if (subtitle != null) ...<Widget>[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: p.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 12),
        MinimalToggle(value: value, onChanged: onChanged),
      ],
    );
  }
}

class _PasteBackupDialog extends StatefulWidget {
  const _PasteBackupDialog({required this.parseBackup});

  final OjtBackupBundle Function(String rawJson) parseBackup;

  @override
  State<_PasteBackupDialog> createState() => _PasteBackupDialogState();
}

class _PasteBackupDialogState extends State<_PasteBackupDialog> {
  late final TextEditingController _ctrl;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Paste Backup JSON'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              controller: _ctrl,
              minLines: 4,
              maxLines: 8,
              decoration: InputDecoration(
                labelText: 'Backup JSON',
                hintText: '{"app": "ojTracker", ...}',
                alignLabelWithHint: true,
                errorText: _errorMsg,
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async {
                final clip = await Clipboard.getData(Clipboard.kTextPlain);
                final text = clip?.text;
                if (text != null && text.isNotEmpty) {
                  _ctrl.text = text;
                  if (mounted) setState(() => _errorMsg = null);
                }
              },
              icon: const Icon(Icons.content_paste_go_rounded, size: 16),
              label: const Text('Paste from Clipboard'),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            try {
              final parsed = widget.parseBackup(_ctrl.text);
              Navigator.pop(context, parsed);
            } on FormatException catch (e) {
              setState(() => _errorMsg = e.message);
            }
          },
          child: const Text('Validate'),
        ),
      ],
    );
  }
}
