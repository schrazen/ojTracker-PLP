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

  Future<void> sendTestNotification() async {
    if (!_enablePlatformCalls) return;
    await initialize();
    await _plugin.show(
      9999,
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

    await _plugin.cancelAll();
    if (!settings.notificationsEnabled) return;

    final now = nowOverride ?? DateTime.now();
    final startAnchor = PhHolidayCalendar.parseDateKey(settings.ojtStartDate);
    final startNorm =
        DateTime(startAnchor.year, startAnchor.month, startAnchor.day);
    final endCap = _parseEndCap(settings.ojtEndDate);
    final excludedSet = settings.excludedDates.toSet();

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

      final baseId = dayOffset * 10;

      // Schedule Time-In notifications if not already timed in.
      if (settings.notifyTimeIn && entry?.timeInMinutes == null) {
        final targetIn = _dateAtMinutes(date, settings.shiftStartMinutes);
        final inLabel =
            HoursCalculator.formatTimeWithPeriod(settings.shiftStartMinutes);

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
          );
        }

        await _scheduleIfFuture(
          id: baseId + 2,
          when: targetIn,
          now: now,
          title: 'Time-In Reminder',
          body: 'It is $inLabel — time to log your OJT Time-In.',
        );
      }

      // Schedule Time-Out notifications if not already timed out.
      if (settings.notifyTimeOut && entry?.timeOutMinutes == null) {
        final effectiveEndMins = settings.shiftEndMinutes + plannedOt;
        final targetOut = _dateAtMinutes(date, effectiveEndMins);
        final outLabel = HoursCalculator.formatTimeWithPeriod(effectiveEndMins);
        final otSuffix = plannedOt > 0 ? ' (with ${_formatOt(plannedOt)})' : '';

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
          );
        }

        await _scheduleIfFuture(
          id: baseId + 4,
          when: targetOut,
          now: now,
          title: 'Time-Out Reminder',
          body: 'It is $outLabel — time to log your OJT Time-Out$otSuffix.',
        );
      }
    }
  }

  Future<void> _scheduleIfFuture({
    required int id,
    required DateTime when,
    required DateTime now,
    required String title,
    required String body,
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
    try {
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        scheduled,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDescription,
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (_) {
      // Never allow scheduling edge errors to interrupt attendance logging.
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
