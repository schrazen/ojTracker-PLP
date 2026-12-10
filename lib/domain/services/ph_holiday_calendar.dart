import '../models/holiday_entry.dart';

/// Offline Philippine Regular & Special Non-Working Holiday calendar, merged
/// with user-defined custom holidays.
class PhHolidayCalendar {
  const PhHolidayCalendar._();

  static String toDateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime parseDateKey(String dateKey) {
    final parts = dateKey.trim().split('-');
    if (parts.length == 3) {
      final y = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      final d = int.tryParse(parts[2]);
      if (y != null && m != null && d != null && m >= 1 && m <= 12 && d >= 1 && d <= 31) {
        return DateTime(y, m, d);
      }
    }
    return DateTime(2026, 12, 1);
  }

  /// Returns a [HolidayEntry] if [date] is a custom holiday or an offline PH
  /// holiday; custom holidays override built-in ones.
  static HolidayEntry? lookup(
    DateTime date, {
    Map<String, HolidayEntry> customHolidays = const <String, HolidayEntry>{},
  }) {
    final key = toDateKey(date);
    final custom = customHolidays[key];
    if (custom != null) return custom;

    final fixed = _fixedMonthDayHolidays[_monthDayKey(date.month, date.day)];
    if (fixed != null) {
      return HolidayEntry(
        dateKey: key,
        name: fixed.$1,
        isSpecial: fixed.$2,
      );
    }

    // National Heroes Day: Last Monday of August.
    if (date.month == DateTime.august &&
        date.weekday == DateTime.monday &&
        date.day > 24) {
      return HolidayEntry(
        dateKey: key,
        name: 'National Heroes Day',
        isSpecial: false,
      );
    }

    final movable = _movableHolidays[key];
    if (movable != null) {
      return HolidayEntry(
        dateKey: key,
        name: movable.$1,
        isSpecial: movable.$2,
      );
    }

    return null;
  }

  static String _monthDayKey(int month, int day) =>
      '${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';

  // (Name, isSpecial)
  static const Map<String, (String, bool)> _fixedMonthDayHolidays =
      <String, (String, bool)>{
    '01-01': ("New Year's Day", false),
    '02-25': ('EDSA People Power Revolution Anniversary', true),
    '04-09': ('Araw ng Kagitingan (Day of Valor)', false),
    '05-01': ('Labor Day', false),
    '06-12': ('Independence Day', false),
    '08-21': ('Ninoy Aquino Day', true),
    '11-01': ("All Saints' Day", true),
    '11-02': ("All Souls' Day", true),
    '11-30': ('Bonifacio Day', false),
    '12-08': ('Feast of the Immaculate Conception of Mary', true),
    '12-24': ('Christmas Eve', true),
    '12-25': ('Christmas Day', false),
    '12-30': ('Rizal Day', false),
    '12-31': ('Last Day of the Year', true),
  };

  // Movable Philippine holidays (Holy Week & Chinese New Year, 2025-2027).
  static const Map<String, (String, bool)> _movableHolidays =
      <String, (String, bool)>{
    // 2025
    '2025-01-29': ('Chinese New Year', true),
    '2025-04-17': ('Maundy Thursday', false),
    '2025-04-18': ('Good Friday', false),
    '2025-04-19': ('Black Saturday', true),
    // 2026
    '2026-02-17': ('Chinese New Year', true),
    '2026-04-02': ('Maundy Thursday', false),
    '2026-04-03': ('Good Friday', false),
    '2026-04-04': ('Black Saturday', true),
    // 2027
    '2027-02-06': ('Chinese New Year', true),
    '2027-03-25': ('Maundy Thursday', false),
    '2027-03-26': ('Good Friday', false),
    '2027-03-27': ('Black Saturday', true),
  };
}
