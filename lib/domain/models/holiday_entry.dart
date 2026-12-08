/// Calendar holiday metadata for a specific date (`yyyy-MM-dd`).
class HolidayEntry {
  const HolidayEntry({
    required this.dateKey,
    required this.name,
    this.isSpecial = false,
    this.isCustom = false,
  });

  final String dateKey;
  final String name;
  final bool isSpecial;
  final bool isCustom;

  HolidayEntry copyWith({
    String? dateKey,
    String? name,
    bool? isSpecial,
    bool? isCustom,
  }) {
    return HolidayEntry(
      dateKey: dateKey ?? this.dateKey,
      name: name ?? this.name,
      isSpecial: isSpecial ?? this.isSpecial,
      isCustom: isCustom ?? this.isCustom,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'date_key': dateKey,
      'name': name,
      'is_special': isSpecial ? 1 : 0,
    };
  }

  factory HolidayEntry.fromCustomMap(Map<String, Object?> map) {
    return HolidayEntry(
      dateKey: map['date_key'] as String,
      name: map['name'] as String,
      isSpecial: ((map['is_special'] as num?)?.toInt() ?? 0) == 1,
      isCustom: true,
    );
  }
}
