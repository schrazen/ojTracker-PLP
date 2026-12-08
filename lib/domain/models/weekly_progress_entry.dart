import 'dart:convert';

/// Daily entry for the OJT Weekly Progress Report (`Date`, `Duties`,
/// `Problem Encountered`, `Remarks`).
class WeeklyProgressEntry {
  const WeeklyProgressEntry({
    required this.dateKey,
    this.duties = const <String>[],
    this.problemsEncountered = const <String>[],
    this.remarks = '',
  });

  final String dateKey;
  final List<String> duties;
  final List<String> problemsEncountered;
  final String remarks;

  bool get isEmpty =>
      duties.isEmpty && problemsEncountered.isEmpty && remarks.trim().isEmpty;

  WeeklyProgressEntry copyWith({
    String? dateKey,
    List<String>? duties,
    List<String>? problemsEncountered,
    String? remarks,
  }) {
    return WeeklyProgressEntry(
      dateKey: dateKey ?? this.dateKey,
      duties: duties ?? this.duties,
      problemsEncountered: problemsEncountered ?? this.problemsEncountered,
      remarks: remarks ?? this.remarks,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'date_key': dateKey,
      'duties_json': jsonEncode(duties),
      'problems_json': jsonEncode(problemsEncountered),
      'remarks': remarks,
    };
  }

  factory WeeklyProgressEntry.fromMap(Map<String, Object?> map) {
    return WeeklyProgressEntry(
      dateKey: map['date_key'] as String,
      duties: _decodeList(map['duties_json'] as String?),
      problemsEncountered: _decodeList(map['problems_json'] as String?),
      remarks: (map['remarks'] as String?) ?? '',
    );
  }

  static List<String> _decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return const <String>[];
    final decoded = jsonDecode(raw);
    if (decoded is List) {
      return decoded.map((e) => e.toString()).toList(growable: false);
    }
    return const <String>[];
  }
}
