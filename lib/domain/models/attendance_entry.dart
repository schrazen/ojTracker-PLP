import 'dart:convert';

/// Status of an OJT attendance day.
enum AttendanceStatus {
  present,
  holiday,
  absent,
  restDay;

  /// Human-readable label shown in UI and PDF exports.
  String get label {
    switch (this) {
      case AttendanceStatus.present:
        return 'Present';
      case AttendanceStatus.holiday:
        return 'Holiday';
      case AttendanceStatus.absent:
        return 'Absent';
      case AttendanceStatus.restDay:
        return 'Rest Day';
    }
  }

  static AttendanceStatus fromStorage(String? value) {
    return AttendanceStatus.values.firstWhere(
      (e) => e.name == value,
      orElse: () => AttendanceStatus.present,
    );
  }
}

/// Immutable attendance log for a single calendar date (`yyyy-MM-dd`).
class AttendanceEntry {
  const AttendanceEntry({
    required this.dateKey,
    this.status = AttendanceStatus.present,
    this.timeInMinutes,
    this.timeOutMinutes,
    this.manualHoursOverride,
    this.plannedOtMinutes = 0,
    this.isDoubleOt = false,
    this.note = '',
    this.shiftStartMinutes,
    this.shiftEndMinutes,
  });

  final String dateKey;
  final AttendanceStatus status;

  /// Minutes from midnight (`0..1439`), e.g., 8:00 AM = 480, 5:15 PM = 1035.
  final int? timeInMinutes;
  final int? timeOutMinutes;

  /// Optional manual decimal hours override when the user wants a fixed value.
  final double? manualHoursOverride;

  /// Planned overtime minutes for this specific date (`0` = regular shift).
  final int plannedOtMinutes;

  /// Whether overtime is double-credited (physical stay is half of [plannedOtMinutes]).
  final bool isDoubleOt;
  final String note;

  /// Optional per-day shift schedule snapshot (minutes from midnight).
  final int? shiftStartMinutes;
  final int? shiftEndMinutes;

  bool get hasBothTimes => timeInMinutes != null && timeOutMinutes != null;

  /// Whether this entry contains an intentional user/schedule log (rather than
  /// a placeholder row created purely for a default planned-OT value).
  bool get hasLoggedActivity =>
      status != AttendanceStatus.present ||
      timeInMinutes != null ||
      timeOutMinutes != null ||
      manualHoursOverride != null ||
      note.trim().isNotEmpty;

  AttendanceEntry copyWith({
    String? dateKey,
    AttendanceStatus? status,
    int? timeInMinutes,
    bool clearTimeIn = false,
    int? timeOutMinutes,
    bool clearTimeOut = false,
    double? manualHoursOverride,
    bool clearManualHoursOverride = false,
    int? plannedOtMinutes,
    bool? isDoubleOt,
    String? note,
    int? shiftStartMinutes,
    bool clearShiftStart = false,
    int? shiftEndMinutes,
    bool clearShiftEnd = false,
  }) {
    return AttendanceEntry(
      dateKey: dateKey ?? this.dateKey,
      status: status ?? this.status,
      timeInMinutes:
          clearTimeIn ? null : (timeInMinutes ?? this.timeInMinutes),
      timeOutMinutes:
          clearTimeOut ? null : (timeOutMinutes ?? this.timeOutMinutes),
      manualHoursOverride: clearManualHoursOverride
          ? null
          : (manualHoursOverride ?? this.manualHoursOverride),
      plannedOtMinutes: plannedOtMinutes ?? this.plannedOtMinutes,
      isDoubleOt: isDoubleOt ?? this.isDoubleOt,
      note: note ?? this.note,
      shiftStartMinutes: clearShiftStart
          ? null
          : (shiftStartMinutes ?? this.shiftStartMinutes),
      shiftEndMinutes:
          clearShiftEnd ? null : (shiftEndMinutes ?? this.shiftEndMinutes),
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'date_key': dateKey,
      'status': status.name,
      'time_in_minutes': timeInMinutes,
      'time_out_minutes': timeOutMinutes,
      'manual_hours_override': manualHoursOverride,
      'planned_ot_minutes': plannedOtMinutes,
      'is_double_ot': isDoubleOt ? 1 : 0,
      'note': note,
      'shift_start_minutes': shiftStartMinutes,
      'shift_end_minutes': shiftEndMinutes,
    };
  }

  factory AttendanceEntry.fromMap(Map<String, Object?> map) {
    final rawDoubleOt = map['is_double_ot'];
    return AttendanceEntry(
      dateKey: map['date_key'] as String,
      status: AttendanceStatus.fromStorage(map['status'] as String?),
      timeInMinutes: (map['time_in_minutes'] as num?)?.toInt(),
      timeOutMinutes: (map['time_out_minutes'] as num?)?.toInt(),
      manualHoursOverride: (map['manual_hours_override'] as num?)?.toDouble(),
      plannedOtMinutes: (map['planned_ot_minutes'] as num?)?.toInt() ?? 0,
      isDoubleOt: rawDoubleOt == true || ((rawDoubleOt as num?)?.toInt() ?? 0) == 1,
      note: (map['note'] as String?) ?? '',
      shiftStartMinutes: (map['shift_start_minutes'] as num?)?.toInt(),
      shiftEndMinutes: (map['shift_end_minutes'] as num?)?.toInt(),
    );
  }

  String toJson() => jsonEncode(toMap());
}
