import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/minimal_components.dart';
import '../../../domain/models/export_document.dart';

/// Table headers, rows, blank separators, and total hours editor for [ExportEditorScreen].
class ExportTableSection extends StatelessWidget {
  const ExportTableSection({
    super.key,
    required this.kind,
    required this.sheet,
    required this.onChanged,
  });

  final ExportReportKind kind;
  final ExportSheet sheet;
  final ValueChanged<ExportSheet> onChanged;

  static const int _columnHeaderCount = 4;

  List<String> _paddedHeaders() {
    final headers = <String>[];
    headers.addAll(sheet.tableHeaders.take(_columnHeaderCount));
    while (headers.length < _columnHeaderCount) {
      headers.add('');
    }
    return headers;
  }

  List<ExportAttendanceRow> _reorderAttendanceRows(int from, int to) {
    final next = List<ExportAttendanceRow>.from(sheet.attendanceRows);
    if (from < 0 || to < 0 || from >= next.length || to >= next.length) {
      return next;
    }
    final item = next.removeAt(from);
    next.insert(to, item);
    return next;
  }

  void _updateAttendanceRow(int index, ExportAttendanceRow row) {
    final next = List<ExportAttendanceRow>.from(sheet.attendanceRows);
    next[index] = row;
    onChanged(sheet.copyWith(attendanceRows: next));
  }

  void _addAttendanceRow() {
    final id = 'att_${DateTime.now().millisecondsSinceEpoch}_${sheet.attendanceRows.length}';
    final next = List<ExportAttendanceRow>.from(sheet.attendanceRows)
      ..add(ExportAttendanceRow(id: id));
    onChanged(sheet.copyWith(attendanceRows: next));
  }

  void _addBlankAttendanceRow() {
    final id = 'att_${DateTime.now().millisecondsSinceEpoch}_${sheet.attendanceRows.length}';
    final next = List<ExportAttendanceRow>.from(sheet.attendanceRows)
      ..add(ExportAttendanceRow(id: id, isBlankSeparator: true));
    onChanged(sheet.copyWith(attendanceRows: next));
  }

  void _deleteAttendanceRow(int index) {
    final next = List<ExportAttendanceRow>.from(sheet.attendanceRows);
    next.removeAt(index);
    onChanged(sheet.copyWith(attendanceRows: next));
  }

  void _trimBlankAttendanceRows() {
    final next = List<ExportAttendanceRow>.from(sheet.attendanceRows);
    while (next.isNotEmpty && next.last.isBlankSeparator) {
      next.removeLast();
    }
    onChanged(sheet.copyWith(attendanceRows: next));
  }

  List<ExportProgressRow> _reorderProgressRows(int from, int to) {
    final next = List<ExportProgressRow>.from(sheet.progressRows);
    if (from < 0 || to < 0 || from >= next.length || to >= next.length) {
      return next;
    }
    final item = next.removeAt(from);
    next.insert(to, item);
    return next;
  }

  void _updateProgressRow(int index, ExportProgressRow row) {
    final next = List<ExportProgressRow>.from(sheet.progressRows);
    next[index] = row;
    onChanged(sheet.copyWith(progressRows: next));
  }

  void _addProgressRow() {
    final id = 'prog_${DateTime.now().millisecondsSinceEpoch}_${sheet.progressRows.length}';
    final next = List<ExportProgressRow>.from(sheet.progressRows)
      ..add(ExportProgressRow(id: id));
    onChanged(sheet.copyWith(progressRows: next));
  }

  void _addBlankProgressRow() {
    final id = 'prog_${DateTime.now().millisecondsSinceEpoch}_${sheet.progressRows.length}';
    final next = List<ExportProgressRow>.from(sheet.progressRows)
      ..add(ExportProgressRow(id: id, isBlankRow: true));
    onChanged(sheet.copyWith(progressRows: next));
  }

  void _deleteProgressRow(int index) {
    final next = List<ExportProgressRow>.from(sheet.progressRows);
    next.removeAt(index);
    onChanged(sheet.copyWith(progressRows: next));
  }

  static List<String> _lines(String value) {
    final lines = value.split('\n');
    if (lines.isNotEmpty && lines.last.isEmpty) {
      lines.removeLast();
    }
    return lines;
  }

  Widget _field({
    required BuildContext context,
    required Key key,
    required String initialValue,
    required ValueChanged<String> onChanged,
    bool multiline = false,
    TextInputType keyboardType = TextInputType.text,
  }) {
    final p = context.palette;
    return TextFormField(
      key: key,
      initialValue: initialValue,
      onChanged: onChanged,
      keyboardType: multiline ? TextInputType.multiline : keyboardType,
      maxLines: multiline ? null : 1,
      minLines: multiline ? 3 : 1,
      textAlignVertical: multiline ? TextAlignVertical.top : null,
      style: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: p.primaryText,
      ),
      decoration: InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        filled: true,
        fillColor: p.surfaceSecondary,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.accentDark, width: 1.5),
        ),
      ),
    );
  }

  Widget _actionButton(BuildContext context, {
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final p = context.palette;
    return TextButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 18, color: p.accentDark),
      label: Text(
        label,
        style: TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: p.accentDark,
        ),
      ),
      style: TextButton.styleFrom(
        foregroundColor: p.accentDark,
        backgroundColor: p.surfaceSecondary,
        minimumSize: const Size(double.infinity, 44),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: p.border),
        ),
      ),
    );
  }

  Widget _buildHeadersCard(BuildContext context) {
    final headers = _paddedHeaders();
    return MinimalCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const MinimalCardLabel('COLUMN HEADERS'),
          const SizedBox(height: 12),
          for (var row = 0; row < 2; row += 1) ...<Widget>[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: <Widget>[
                  for (var col = 0; col < 2; col += 1) ...<Widget>[
                    Expanded(
                      child: _field(
                        context: context,
                        key: ValueKey('table_header_${row * 2 + col}'),
                        initialValue: headers[row * 2 + col],
                        onChanged: (value) {
                          final next = List<String>.from(headers);
                          next[row * 2 + col] = value;
                          onChanged(sheet.copyWith(tableHeaders: next));
                        },
                      ),
                    ),
                    if (col == 0) const SizedBox(width: 10),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAttendanceRow(BuildContext context, ExportAttendanceRow row, int index) {
    final p = context.palette;
    final isFirst = index == 0;
    final isLast = index == sheet.attendanceRows.length - 1;

    return MinimalCard(
      key: ValueKey('attendance_card_${row.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                'Row ${index + 1}',
                style: TextStyle(
                  fontFamily: 'PlusJakartaSans',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: p.primaryText,
                ),
              ),
              const Spacer(),
              IconButton(
                icon: Icon(Icons.arrow_upward_rounded, color: p.textTertiary),
                onPressed: isFirst ? null : () {
                  final next = _reorderAttendanceRows(index, index - 1);
                  onChanged(sheet.copyWith(attendanceRows: next));
                },
              ),
              IconButton(
                icon: Icon(Icons.arrow_downward_rounded, color: p.textTertiary),
                onPressed: isLast ? null : () {
                  final next = _reorderAttendanceRows(index, index + 1);
                  onChanged(sheet.copyWith(attendanceRows: next));
                },
              ),
              IconButton(
                icon: Icon(Icons.copy_rounded, color: p.textTertiary),
                onPressed: () {
                  final next = List<ExportAttendanceRow>.from(sheet.attendanceRows);
                  next.insert(index + 1, row.copyWith(id: 'att_${DateTime.now().millisecondsSinceEpoch}_${sheet.attendanceRows.length}'));
                  onChanged(sheet.copyWith(attendanceRows: next));
                },
              ),
              IconButton(
                icon: Icon(Icons.delete_outline_rounded, color: p.textTertiary),
                onPressed: () => _deleteAttendanceRow(index),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (row.isBlankSeparator) ...<Widget>[
            Text(
              'Blank Separator Row',
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: p.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: _actionButton(
                context,
                label: 'Convert to Data Row',
                icon: Icons.change_circle_rounded,
                onTap: () {
                  final next = List<ExportAttendanceRow>.from(sheet.attendanceRows);
                  next[index] = row.copyWith(isBlankSeparator: false);
                  onChanged(sheet.copyWith(attendanceRows: next));
                },
              ),
            ),
          ] else ...<Widget>[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: _field(
                      context: context,
                      key: ValueKey('attendance_${row.id}_date'),
                      initialValue: row.dateText,
                      onChanged: (value) => _updateAttendanceRow(
                        index,
                        row.copyWith(dateText: value),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _field(
                      context: context,
                      key: ValueKey('attendance_${row.id}_timeIn'),
                      initialValue: row.timeInText,
                      onChanged: (value) => _updateAttendanceRow(
                        index,
                        row.copyWith(timeInText: value),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: _field(
                      context: context,
                      key: ValueKey('attendance_${row.id}_timeOut'),
                      initialValue: row.timeOutText,
                      onChanged: (value) => _updateAttendanceRow(
                        index,
                        row.copyWith(timeOutText: value),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _field(
                      context: context,
                      key: ValueKey('attendance_${row.id}_hours'),
                      initialValue: row.hoursText,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (value) => _updateAttendanceRow(
                        index,
                        row.copyWith(hoursText: value),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAttendanceActions(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: _actionButton(
            context,
            label: 'Add Row',
            icon: Icons.add,
            onTap: _addAttendanceRow,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _actionButton(
            context,
            label: 'Blank Row',
            icon: Icons.add_outlined,
            onTap: _addBlankAttendanceRow,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _actionButton(
            context,
            label: 'Trim Blanks',
            icon: Icons.delete_outline,
            onTap: _trimBlankAttendanceRows,
          ),
        ),
      ],
    );
  }

  Widget _buildTotalHoursCard(BuildContext context) {
    final p = context.palette;
    return MinimalCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const MinimalCardLabel('TOTAL HOURS'),
          const SizedBox(height: 12),
          _field(
            context: context,
            key: const ValueKey('total_label'),
            initialValue: sheet.totalHoursLabel,
            onChanged: (value) => onChanged(sheet.copyWith(totalHoursLabel: value)),
          ),
          const SizedBox(height: 10),
          _field(
            context: context,
            key: const ValueKey('total_unit'),
            initialValue: sheet.totalHoursUnit,
            onChanged: (value) => onChanged(sheet.copyWith(totalHoursUnit: value)),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              const _InlineLabel(text: 'Auto-sum from table'),
              const Spacer(),
              MinimalToggle(
                value: sheet.autoCalculateTotalHours,
                onChanged: (next) => onChanged(sheet.copyWith(autoCalculateTotalHours: next)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            sheet.effectiveTotalHoursText.isEmpty
                ? 'No data rows yet'
                : '${sheet.effectiveTotalHoursText} ${sheet.totalHoursUnit}',
            style: TextStyle(
              fontFamily: 'PlusJakartaSans',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: sheet.autoCalculateTotalHours ? p.accentDark : p.textSecondary,
            ),
          ),
          if (!sheet.autoCalculateTotalHours) ...<Widget>[
            const SizedBox(height: 10),
            _field(
              context: context,
              key: const ValueKey('total_override'),
              initialValue: sheet.totalHoursOverride,
              onChanged: (value) => onChanged(sheet.copyWith(totalHoursOverride: value)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProgressRow(BuildContext context, ExportProgressRow row, int index) {
    final p = context.palette;
    final isFirst = index == 0;
    final isLast = index == sheet.progressRows.length - 1;

    return MinimalCard(
      key: ValueKey('progress_card_${row.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                'Row ${index + 1}',
                style: TextStyle(
                  fontFamily: 'PlusJakartaSans',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: p.primaryText,
                ),
              ),
              const Spacer(),
              IconButton(
                icon: Icon(Icons.arrow_upward_rounded, color: p.textTertiary),
                onPressed: isFirst ? null : () {
                  final next = _reorderProgressRows(index, index - 1);
                  onChanged(sheet.copyWith(progressRows: next));
                },
              ),
              IconButton(
                icon: Icon(Icons.arrow_downward_rounded, color: p.textTertiary),
                onPressed: isLast ? null : () {
                  final next = _reorderProgressRows(index, index + 1);
                  onChanged(sheet.copyWith(progressRows: next));
                },
              ),
              IconButton(
                icon: Icon(Icons.copy_rounded, color: p.textTertiary),
                onPressed: () {
                  final next = List<ExportProgressRow>.from(sheet.progressRows);
                  next.insert(index + 1, row.copyWith(id: 'prog_${DateTime.now().millisecondsSinceEpoch}_${sheet.progressRows.length}'));
                  onChanged(sheet.copyWith(progressRows: next));
                },
              ),
              IconButton(
                icon: Icon(Icons.delete_outline_rounded, color: p.textTertiary),
                onPressed: () => _deleteProgressRow(index),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _field(
            context: context,
            key: ValueKey('progress_${row.id}_date'),
            initialValue: row.dateText,
            onChanged: (value) => _updateProgressRow(index, row.copyWith(dateText: value)),
          ),
          const SizedBox(height: 10),
          _field(
            context: context,
            key: ValueKey('progress_${row.id}_duties'),
            initialValue: row.duties.join('\n'),
            multiline: true,
            onChanged: (value) => _updateProgressRow(
              index,
              row.copyWith(duties: _lines(value)),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              const _InlineLabel(text: 'Bullets'),
              const Spacer(),
              MinimalToggle(
                value: row.bulletDuties,
                onChanged: (next) => _updateProgressRow(
                  index,
                  row.copyWith(bulletDuties: next),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _field(
            context: context,
            key: ValueKey('progress_${row.id}_problems'),
            initialValue: row.problems.join('\n'),
            multiline: true,
            onChanged: (value) => _updateProgressRow(
              index,
              row.copyWith(problems: _lines(value)),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              const _InlineLabel(text: 'Bullets'),
              const Spacer(),
              MinimalToggle(
                value: row.bulletProblems,
                onChanged: (next) => _updateProgressRow(
                  index,
                  row.copyWith(bulletProblems: next),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _field(
            context: context,
            key: ValueKey('progress_${row.id}_remarks'),
            initialValue: row.remarks,
            multiline: true,
            onChanged: (value) => _updateProgressRow(index, row.copyWith(remarks: value)),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressActions(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: _actionButton(
            context,
            label: 'Add Row',
            icon: Icons.add,
            onTap: _addProgressRow,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _actionButton(
            context,
            label: 'Blank Row',
            icon: Icons.add_outlined,
            onTap: _addBlankProgressRow,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        _buildHeadersCard(context),
        const SizedBox(height: 16),
        if (kind == ExportReportKind.dailyAttendance) ...<Widget>[
          for (var index = 0; index < sheet.attendanceRows.length; index += 1) ...<Widget>[
            _buildAttendanceRow(context, sheet.attendanceRows[index], index),
            const SizedBox(height: 10),
          ],
          _buildAttendanceActions(context),
          const SizedBox(height: 16),
          _buildTotalHoursCard(context),
        ] else ...<Widget>[
          for (var index = 0; index < sheet.progressRows.length; index += 1) ...<Widget>[
            _buildProgressRow(context, sheet.progressRows[index], index),
            const SizedBox(height: 10),
          ],
          _buildProgressActions(context),
        ],
      ],
    );
  }
}

class _InlineLabel extends StatelessWidget {
  const _InlineLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Text(
      text,
      style: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: p.textSecondary,
      ),
    );
  }
}
