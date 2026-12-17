import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../domain/models/attendance_entry.dart';
import '../../domain/models/holiday_entry.dart';
import '../../domain/models/ojt_settings.dart';
import '../../domain/services/hours_calculator.dart';
import '../../domain/services/ph_holiday_calendar.dart';

/// Offline Android local notification scheduler for Time-In, Time-Out,
/// Overtime (OT), and optional "soon" pre-reminders.
class NotificationService {
  NotificationService({bool? enablePlatformCalls})
      : _enablePlatformCalls =
            enablePlatformCalls ?? (!kIsWeb && Platform.isAndroid);

  factory NotificationService.disabled() =>
      NotificationService(enablePlatformCalls: false);

  static const String _channelId = 'ojtracker_reminders';
  static const String _channelName = 'OJT Shift Reminders';
  static const String _channelDescription =
      'Offline reminders for OJT Time-In, Time-Out, and Overtime targets.';

  static const String _onDutyChannelId = 'ojtracker_on_duty';
  static const String _onDutyChannelName = 'On Duty Status';
  static const String _onDutyChannelDescription =
      'Quiet ongoing status notification while you are clocked in.';
  static const int _onDutyNotificationId = 8888;
  static const int _testNotificationId = 9999;

  final bool _enablePlatformCalls;
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> initialize() async {
    if (!_enablePlatformCalls || _initialized) return;

    tz_data.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation('Asia/Manila'));
    } catch (_) {
      // Fallback to default UTC if timezone name lookup is unavailable.
    }

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidSettings);
    await _plugin.initialize(initSettings);

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: _channelDescription,
        importance: Importance.high,
      ),
    );
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        _onDutyChannelId,
        _onDutyChannelName,
        description: _onDutyChannelDescription,
        importance: Importance.low,
        playSound: false,
        enableVibration: false,
      ),
    );
    _initialized = true;
  }

  Future<bool> requestPermissions() async {
    if (!_enablePlatformCalls) return false;
    await initialize();
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final granted = await androidPlugin?.requestNotificationsPermission();
    return granted ?? true;
  }

  Future<bool> canScheduleExactAlarms() async {
    if (!_enablePlatformCalls) return false;
    await initialize();
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final allowed = await androidPlugin?.canScheduleExactNotifications();
    return allowed ?? true;
  }

  Future<bool> requestExactAlarmPermission() async {
    if (!_enablePlatformCalls) return false;
    await initialize();
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final granted = await androidPlugin?.requestExactAlarmsPermission();
    return granted ?? true;
  }

  Future<void> sendTestNotification() async {
    if (!_enablePlatformCalls) return;
    await initialize();
    await _plugin.show(
      _testNotificationId,
      'ojTracker Reminder Ready',
      'Shift notifications are active and work 100% offline.',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  }

  Future<void> rescheduleUpcoming({
    required OjtSettings settings,
    required Map<String, AttendanceEntry> attendanceMap,
    required Map<String, HolidayEntry> customHolidays,
    DateTime? nowOverride,
  }) async {
    if (!_enablePlatformCalls) return;
    await initialize();

    final pending = await _plugin.pendingNotificationRequests();
    for (final req in pending) {
      if (req.id != _onDutyNotificationId && req.id != _testNotificationId) {
        await _plugin.cancel(req.id);
      }
    }

    final now = nowOverride ?? DateTime.now();
    if (!settings.notificationsEnabled) {
      await _syncOnDutyNotification(
        settings: settings,
        attendanceMap: attendanceMap,
        now: now,
      );
      return;
    }
    final startAnchor = PhHolidayCalendar.parseDateKey(settings.ojtStartDate);
    final startNorm =
        DateTime(startAnchor.year, startAnchor.month, startAnchor.day);
    final endCap = _parseEndCap(settings.ojtEndDate);
    final excludedSet = settings.excludedDates.toSet();
    final bool useExact =
        settings.useExactAlarms && await canScheduleExactAlarms();

    for (int dayOffset = 0; dayOffset < 14; dayOffset++) {
      final date = DateTime(now.year, now.month, now.day + dayOffset);
      final key = PhHolidayCalendar.toDateKey(date);
      final entry = attendanceMap[key];
      final hasRealLog = entry?.hasLoggedActivity == true;

      if (date.isBefore(startNorm)) continue;
      if (endCap != null && date.isAfter(endCap)) continue;
      if (excludedSet.contains(key) && !hasRealLog) continue;
      if (!settings.workDays.contains(date.weekday) && !hasRealLog) continue;

      final holiday =
          PhHolidayCalendar.lookup(date, customHolidays: customHolidays);
      if (holiday != null &&
          !settings.includeUnloggedHolidays &&
          !hasRealLog) {
        continue;
      }
      if (entry != null && entry.status != AttendanceStatus.present) {
        continue;
      }

      final plannedOt =
          entry != null ? entry.plannedOtMinutes : settings.defaultPlannedOtMinutes;
      // Per-day shift snapshots override global Settings for dates with an entry.
      final shiftStartMins =
          entry?.shiftStartMinutes ?? settings.shiftStartMinutes;
      final shiftEndMins = entry?.shiftEndMinutes ?? settings.shiftEndMinutes;

      final baseId = dayOffset * 10;

      // Schedule Time-In notifications if not already timed in.
      if (settings.notifyTimeIn && entry?.timeInMinutes == null) {
        final targetIn = _dateAtMinutes(date, shiftStartMins);
        final inLabel =
            HoursCalculator.formatTimeWithPeriod(shiftStartMins);

        if (settings.notificationMode == NotificationMode.withPreReminders &&
            settings.preReminderMinutes > 0) {
          final soonIn = targetIn
              .subtract(Duration(minutes: settings.preReminderMinutes));
          await _scheduleIfFuture(
            id: baseId + 1,
            when: soonIn,
            now: now,
            title: 'Time-In Soon',
            body:
                'Your OJT shift begins in ${settings.preReminderMinutes} minutes ($inLabel).',
            useExactAlarms: useExact,
          );
        }

        await _scheduleIfFuture(
          id: baseId + 2,
          when: targetIn,
          now: now,
          title: 'Time-In Reminder',
          body: 'It is $inLabel — time to log your OJT Time-In.',
          useExactAlarms: useExact,
        );
      }

      // Schedule Time-Out notifications if not already timed out.
      if (settings.notifyTimeOut && entry?.timeOutMinutes == null) {
        final isDoubleOt = entry?.isDoubleOt == true && plannedOt > 0;
        final physicalEndMins = HoursCalculator.physicalTargetOutMinutes(
          settings: settings,
          plannedOtMinutes: plannedOt,
          isDoubleOt: isDoubleOt,
          shiftEndMinutesOverride: shiftEndMins,
        );
        final creditedEndMins = shiftEndMins + plannedOt;
        final targetOut = _dateAtMinutes(date, physicalEndMins);
        final outLabel = HoursCalculator.formatTimeWithPeriod(physicalEndMins);
        final creditedLabel =
            HoursCalculator.formatTimeWithPeriod(creditedEndMins);
        final otSuffix = plannedOt > 0
            ? (isDoubleOt
                ? ' (2x OT -> logs $creditedLabel)'
                : ' (with ${_formatOt(plannedOt)})')
            : '';

        if (settings.notificationMode == NotificationMode.withPreReminders &&
            settings.preReminderMinutes > 0) {
          final soonOut = targetOut
              .subtract(Duration(minutes: settings.preReminderMinutes));
          await _scheduleIfFuture(
            id: baseId + 3,
            when: soonOut,
            now: now,
            title: 'Time-Out Soon',
            body:
                'Your OJT shift$otSuffix ends in ${settings.preReminderMinutes} minutes ($outLabel).',
            useExactAlarms: useExact,
          );
        }

        await _scheduleIfFuture(
          id: baseId + 4,
          when: targetOut,
          now: now,
          title: 'Time-Out Reminder',
          body: 'It is $outLabel — time to log your OJT Time-Out$otSuffix.',
          useExactAlarms: useExact,
        );
      }
    }

    await _syncOnDutyNotification(
      settings: settings,
      attendanceMap: attendanceMap,
      now: now,
    );
  }

  Future<void> _syncOnDutyNotification({
    required OjtSettings settings,
    required Map<String, AttendanceEntry> attendanceMap,
    required DateTime now,
  }) async {
    final todayEntry = attendanceMap[PhHolidayCalendar.toDateKey(now)];
    final isActiveOnDuty = settings.showOnDutyNotification &&
        todayEntry != null &&
        todayEntry.status == AttendanceStatus.present &&
        todayEntry.timeInMinutes != null &&
        todayEntry.timeOutMinutes == null &&
        todayEntry.manualHoursOverride == null;

    if (!isActiveOnDuty) {
      try {
        await _plugin.cancel(_onDutyNotificationId);
      } catch (_) {}
      return;
    }

    final timeInMins = todayEntry.timeInMinutes!;
    final timeInDateTime = _dateAtMinutes(now, timeInMins);
    final shiftEndMins =
        todayEntry.shiftEndMinutes ?? settings.shiftEndMinutes;
    final isDoubleOt =
        todayEntry.isDoubleOt && todayEntry.plannedOtMinutes > 0;
    final physicalEndMins = HoursCalculator.physicalTargetOutMinutes(
      settings: settings,
      plannedOtMinutes: todayEntry.plannedOtMinutes,
      isDoubleOt: isDoubleOt,
      shiftEndMinutesOverride: shiftEndMins,
    );
    final creditedEndMins = shiftEndMins + todayEntry.plannedOtMinutes;
    final inLabel = HoursCalculator.formatTimeWithPeriod(timeInMins);
    final physicalLabel =
        HoursCalculator.formatTimeWithPeriod(physicalEndMins);
    final creditedLabel =
        HoursCalculator.formatTimeWithPeriod(creditedEndMins);
    final body = isDoubleOt
        ? 'Timed in at $inLabel · Leave $physicalLabel (2× OT → $creditedLabel)'
        : 'Timed in at $inLabel · Target out $physicalLabel${todayEntry.plannedOtMinutes > 0 ? ' (${_formatOt(todayEntry.plannedOtMinutes)})' : ''}';

    try {
      await _plugin.show(
        _onDutyNotificationId,
        'On Duty · ojTracker',
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            _onDutyChannelId,
            _onDutyChannelName,
            channelDescription: _onDutyChannelDescription,
            importance: Importance.low,
            priority: Priority.low,
            ongoing: true,
            autoCancel: false,
            onlyAlertOnce: true,
            showWhen: true,
            usesChronometer: true,
            when: timeInDateTime.millisecondsSinceEpoch,
          ),
        ),
      );
    } catch (_) {
      // Never allow notification permission denial to interrupt time logging.
    }
  }

  Future<void> _scheduleIfFuture({
    required int id,
    required DateTime when,
    required DateTime now,
    required String title,
    required String body,
    bool useExactAlarms = false,
  }) async {
    if (!when.isAfter(now)) return;
    final scheduled = tz.TZDateTime(
      tz.local,
      when.year,
      when.month,
      when.day,
      when.hour,
      when.minute,
    );
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDescription,
        importance: Importance.high,
        priority: Priority.high,
      ),
    );
    try {
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        scheduled,
        details,
        androidScheduleMode: useExactAlarms
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (_) {
      if (useExactAlarms) {
        try {
          await _plugin.zonedSchedule(
            id,
            title,
            body,
            scheduled,
            details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
          );
        } catch (_) {
          // Never allow scheduling edge errors to interrupt attendance logging.
        }
      }
    }
  }

  static DateTime _dateAtMinutes(DateTime date, int totalMinutes) {
    return DateTime(date.year, date.month, date.day).add(
      Duration(minutes: totalMinutes),
    );
  }

  static DateTime? _parseEndCap(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    try {
      return PhHolidayCalendar.parseDateKey(trimmed);
    } catch (_) {
      return null;
    }
  }

  static String _formatOt(int otMinutes) {
    final hours = otMinutes ~/ 60;
    final mins = otMinutes % 60;
    if (hours > 0 && mins > 0) return '+${hours}h ${mins}m OT';
    if (hours > 0) return '+${hours}h OT';
    return '+${mins}m OT';
  }
}
