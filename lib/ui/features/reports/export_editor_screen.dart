import 'package:flutter/material.dart';

import '../../../domain/models/export_document.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/minimal_components.dart';
import 'export_style_section.dart';
import 'export_table_section.dart';

/// Full-screen interactive Export Editor allowing users to freely customize any
/// text, metadata field, table header/cell/row, signatory, footer note, sheet,
/// or page style before exporting as PDF or editable Word (.docx).
class ExportEditorScreen extends StatefulWidget {
  const ExportEditorScreen({
    super.key,
    required this.initialDocument,
    required this.buildAutoDocument,
    required this.buildBlankSheet,
    required this.onPreviewPdf,
    required this.onSharePdf,
    required this.onShareDocx,
    required this.onSaveDraft,
    this.onDiscardDraft,
    required this.onSaveTemplate,
    this.hasSavedDraft = false,
    this.hasCustomTemplate = false,
    this.allowMultiSheet = false,
  });

  final ExportDocument initialDocument;
  final ExportDocument Function() buildAutoDocument;
  final ExportSheet Function(String tabLabel) buildBlankSheet;
  final Future<void> Function(ExportDocument doc) onPreviewPdf;
  final Future<void> Function(ExportDocument doc) onSharePdf;
  final Future<void> Function(ExportDocument doc) onShareDocx;
  final Future<void> Function(ExportDocument doc) onSaveDraft;
  final Future<void> Function()? onDiscardDraft;
  final Future<void> Function(ExportTemplate template) onSaveTemplate;
  final bool hasSavedDraft;
  final bool hasCustomTemplate;
  final bool allowMultiSheet;

  @override
  State<ExportEditorScreen> createState() => _ExportEditorScreenState();
}

class _ExportEditorScreenState extends State<ExportEditorScreen>
    with SingleTickerProviderStateMixin {
  late ExportDocument _document;
  late final TabController _tabController;
  int _activeSheetIndex = 0;
  bool _dirty = false;
  bool _isBusy = false;
  int _formRevision = 0;

  @override
  void initState() {
    super.initState();
    _document = widget.initialDocument;
    if (_document.sheets.isEmpty) {
      _document = _document.copyWith(
        sheets: <ExportSheet>[widget.buildBlankSheet('Sheet 1')],
      );
    }
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void didUpdateWidget(covariant ExportEditorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.initialDocument, widget.initialDocument)) {
      _document = widget.initialDocument;
      if (_document.sheets.isEmpty) {
        _document = _document.copyWith(
          sheets: <ExportSheet>[widget.buildBlankSheet('Sheet 1')],
        );
      }
      _activeSheetIndex = 0;
      _dirty = false;
      _formRevision += 1;
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  int get _safeIndex {
    if (_document.sheets.isEmpty) return 0;
    if (_activeSheetIndex < 0) return 0;
    if (_activeSheetIndex >= _document.sheets.length) {
      return _document.sheets.length - 1;
    }
    return _activeSheetIndex;
  }

  ExportSheet get _activeSheet => _document.sheets[_safeIndex];

  Key _fieldKey(ExportSheet sheet, String name) {
    return ValueKey<String>(
      '${sheet.id}:$_safeIndex:$_formRevision:$name',
    );
  }

  void _updateDocument(ExportDocument next, {bool dirty = true}) {
    setState(() {
      _document = next;
      if (dirty) _dirty = true;
    });
  }

  void _updateSheet(ExportSheet updated) {
    final sheets = List<ExportSheet>.from(_document.sheets);
    final index = _safeIndex;
    sheets[index] = updated;
    _updateDocument(_document.copyWith(sheets: sheets));
  }

  void _updateActiveSheet(ExportSheet Function(ExportSheet sheet) transform) {
    _updateSheet(transform(_activeSheet));
  }

  Future<void> _runGuarded(Future<void> Function() action) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('Unable to complete action: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  void _handleReset() {
    if (_isBusy) return;
    final auto = widget.buildAutoDocument();
    final sheets = auto.sheets.isNotEmpty
        ? auto.sheets
        : <ExportSheet>[widget.buildBlankSheet('Sheet 1')];
    setState(() {
      _document = auto.copyWith(sheets: sheets);
      _activeSheetIndex = 0;
      _dirty = false;
      _formRevision += 1;
    });
  }

  Future<void> _handleSave() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await widget.onSaveDraft(_document);
      if (mounted) {
        setState(() => _dirty = false);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('Unable to save draft: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  void _handleResetStyle() {
    if (_isBusy) return;
    final autoStyle = widget.buildAutoDocument().style;
    setState(() {
      _document = _document.copyWith(style: autoStyle);
      _dirty = true;
    });
  }

  void _handleSaveTemplate() {
    if (_isBusy) return;
    final template = _document.extractTemplate();
    _runGuarded(() => widget.onSaveTemplate(template));
  }

  // ---------------------------------------------------------------------------
  // Multi-sheet operations
  // ---------------------------------------------------------------------------

  void _selectSheet(int index) {
    if (index < 0 || index >= _document.sheets.length) return;
    if (index == _safeIndex) return;
    setState(() {
      _activeSheetIndex = index;
      _formRevision += 1;
    });
  }

  void _addSheet() {
    if (_isBusy) return;
    final label = 'Sheet ${_document.sheets.length + 1}';
    final blank = widget.buildBlankSheet(label);
    final sheets = List<ExportSheet>.from(_document.sheets)..add(blank);
    setState(() {
      _document = _document.copyWith(sheets: sheets);
      _activeSheetIndex = sheets.length - 1;
      _dirty = true;
      _formRevision += 1;
    });
  }

  void _duplicateSheet() {
    if (_isBusy || _document.sheets.length <= 1) return;
    final source = _activeSheet;
    final stamp = DateTime.now().microsecondsSinceEpoch.toString();
    final copy = source.copyWith(
      id: '${source.id}_copy_$stamp',
      sheetTabLabel: '${source.sheetTabLabel} (Copy)',
      metadataFields: source.metadataFields
          .map((field) => field.copyWith(id: '${field.id}_copy_$stamp'))
          .toList(growable: false),
      signatories: source.signatories
          .map((item) => item.copyWith(id: '${item.id}_copy_$stamp'))
          .toList(growable: false),
      attendanceRows: source.attendanceRows
          .map((row) => row.copyWith(id: '${row.id}_copy_$stamp'))
          .toList(growable: false),
      progressRows: source.progressRows
          .map((row) => row.copyWith(id: '${row.id}_copy_$stamp'))
          .toList(growable: false),
    );
    final sheets = List<ExportSheet>.from(_document.sheets)..add(copy);
    setState(() {
      _document = _document.copyWith(sheets: sheets);
      _activeSheetIndex = sheets.length - 1;
      _dirty = true;
      _formRevision += 1;
    });
  }

  void _deleteSheet() {
    if (_isBusy || _document.sheets.length <= 1) return;
    final index = _safeIndex;
    final sheets = List<ExportSheet>.from(_document.sheets)..removeAt(index);
    var nextIndex = index;
    if (nextIndex >= sheets.length) nextIndex = sheets.length - 1;
    setState(() {
      _document = _document.copyWith(sheets: sheets);
      _activeSheetIndex = nextIndex;
      _dirty = true;
      _formRevision += 1;
    });
  }

  // ---------------------------------------------------------------------------
  // Metadata field operations
  // ---------------------------------------------------------------------------

  void _addMetadataField() {
    if (_isBusy) return;
    final stamp = DateTime.now().microsecondsSinceEpoch.toString();
    _updateActiveSheet((sheet) {
      final fields = List<ExportMetadataField>.from(sheet.metadataFields)
        ..add(
          ExportMetadataField(
            id: 'meta_${stamp}_${sheet.metadataFields.length}',
            label: 'New Field',
          ),
        );
      return sheet.copyWith(metadataFields: fields);
    });
  }

  void _updateMetadataField(
    String fieldId,
    ExportMetadataField Function(ExportMetadataField field) transform,
  ) {
    _updateActiveSheet((sheet) {
      final fields = List<ExportMetadataField>.from(sheet.metadataFields);
      final index = fields.indexWhere((field) => field.id == fieldId);
      if (index < 0) return sheet;
      fields[index] = transform(fields[index]);
      return sheet.copyWith(metadataFields: fields);
    });
  }

  void _moveMetadataField(int index, int delta) {
    _updateActiveSheet((sheet) {
      final fields = List<ExportMetadataField>.from(sheet.metadataFields);
      final target = index + delta;
      if (index < 0 ||
          index >= fields.length ||
          target < 0 ||
          target >= fields.length) {
        return sheet;
      }
      final item = fields.removeAt(index);
      fields.insert(target, item);
      return sheet.copyWith(metadataFields: fields);
    });
  }

  void _deleteMetadataField(int index) {
    _updateActiveSheet((sheet) {
      final fields = List<ExportMetadataField>.from(sheet.metadataFields);
      if (index < 0 || index >= fields.length) return sheet;
      fields.removeAt(index);
      return sheet.copyWith(metadataFields: fields);
    });
  }

  // ---------------------------------------------------------------------------
  // Signatory operations
  // ---------------------------------------------------------------------------

  void _addSignatory() {
    if (_isBusy) return;
    final stamp = DateTime.now().microsecondsSinceEpoch.toString();
    _updateActiveSheet((sheet) {
      final next = List<ExportSignatory>.from(sheet.signatories)
        ..add(
          ExportSignatory(
            id: 'sig_${stamp}_${sheet.signatories.length}',
            heading: 'Signed by:',
            roleLabel: '',
          ),
        );
      return sheet.copyWith(signatories: next);
    });
  }

  void _addSignatoryPreset({
    required String heading,
    required String roleLabel,
    required bool useTraineeName,
  }) {
    if (_isBusy) return;
    final stamp = DateTime.now().microsecondsSinceEpoch.toString();
    _updateActiveSheet((sheet) {
      final next = List<ExportSignatory>.from(sheet.signatories)
        ..add(
          ExportSignatory(
            id: 'sig_${stamp}_${sheet.signatories.length}',
            heading: heading,
            name: useTraineeName ? sheet.effectiveSingleLineName : '',
            roleLabel: roleLabel,
            subLabel: 'Signature over Printed Name',
          ),
        );
      return sheet.copyWith(signatories: next);
    });
  }

  void _updateSignatory(
    String signatoryId,
    ExportSignatory Function(ExportSignatory item) transform,
  ) {
    _updateActiveSheet((sheet) {
      final items = List<ExportSignatory>.from(sheet.signatories);
      final index = items.indexWhere((item) => item.id == signatoryId);
      if (index < 0) return sheet;
      items[index] = transform(items[index]);
      return sheet.copyWith(signatories: items);
    });
  }

  void _moveSignatory(int index, int delta) {
    _updateActiveSheet((sheet) {
      final items = List<ExportSignatory>.from(sheet.signatories);
      final target = index + delta;
      if (index < 0 ||
          index >= items.length ||
          target < 0 ||
          target >= items.length) {
        return sheet;
      }
      final item = items.removeAt(index);
      items.insert(target, item);
      return sheet.copyWith(signatories: items);
    });
  }

  void _deleteSignatory(int index) {
    _updateActiveSheet((sheet) {
      final items = List<ExportSignatory>.from(sheet.signatories);
      if (index < 0 || index >= items.length) return sheet;
      items.removeAt(index);
      return sheet.copyWith(signatories: items);
    });
  }

  // ---------------------------------------------------------------------------
  // Shared UI helpers
  // ---------------------------------------------------------------------------

  Widget _buildTextField({
    required BuildContext context,
    required Key key,
    required String initialValue,
    required String label,
    required ValueChanged<String> onChanged,
    bool multiline = false,
    int minLines = 1,
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    final p = context.palette;
    return TextFormField(
      key: key,
      initialValue: initialValue,
      onChanged: onChanged,
      keyboardType: multiline ? TextInputType.multiline : keyboardType,
      minLines: multiline ? minLines : 1,
      maxLines: multiline ? maxLines : 1,
      textInputAction:
          multiline ? TextInputAction.newline : TextInputAction.done,
      style: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: p.primaryText,
      ),
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: p.surfaceSecondary,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        labelStyle: TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: p.textSecondary,
        ),
        floatingLabelStyle: TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: p.accentDark,
        ),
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

  Widget _buildToggleRow({
    required BuildContext context,
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
    Key? toggleKey,
  }) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: p.primaryText,
              ),
            ),
          ),
          MinimalToggle(
            key: toggleKey,
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _buildCardIconButton({
    required BuildContext context,
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    final p = context.palette;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(
        icon,
        size: 20,
        color: onPressed == null ? p.border : p.textTertiary,
      ),
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      padding: EdgeInsets.zero,
    );
  }

  Widget _buildActionButton({
    required BuildContext context,
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
    Key? key,
  }) {
    final p = context.palette;
    return OutlinedButton.icon(
      key: key,
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: p.accentDark,
        backgroundColor: p.surfaceSecondary,
        disabledForegroundColor: p.textTertiary,
        minimumSize: const Size(double.infinity, 44),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        side: BorderSide(color: p.border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: const TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Screen chrome
  // ---------------------------------------------------------------------------

  Widget _buildInfoBanner(BuildContext context) {
    final p = context.palette;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: p.lightAccent,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.border),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.info_outline_rounded, size: 16, color: p.accentDark),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Edits only affect this export and never alter tracked OJT logs.',
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: p.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMultiSheetBar(BuildContext context) {
    final p = context.palette;
    final sheets = _document.sheets;
    final canManageSheets = sheets.length > 1 && !_isBusy;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      decoration: BoxDecoration(
        color: p.background,
        border: Border(
          bottom: BorderSide(color: p.border),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: <Widget>[
                for (var index = 0; index < sheets.length; index += 1) ...<Widget>[
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(sheets[index].sheetTabLabel),
                      selected: index == _safeIndex,
                      showCheckmark: false,
                      onSelected: _isBusy
                          ? null
                          : (_) => _selectSheet(index),
                      labelStyle: TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: index == _safeIndex
                            ? p.onAccent
                            : p.primaryText,
                      ),
                      selectedColor: p.accent,
                      backgroundColor: p.surfaceSecondary,
                      disabledColor: p.surfaceSecondary,
                      side: BorderSide(
                        color: index == _safeIndex ? p.accent : p.border,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
                ActionChip(
                  avatar: Icon(
                    Icons.add_rounded,
                    size: 16,
                    color: p.accentDark,
                  ),
                  label: Text(
                    '+ Sheet',
                    style: TextStyle(
                      fontFamily: 'PlusJakartaSans',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: p.accentDark,
                    ),
                  ),
                  onPressed: _isBusy ? null : _addSheet,
                  backgroundColor: p.background,
                  side: BorderSide(color: p.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              OutlinedButton.icon(
                onPressed: canManageSheets ? _duplicateSheet : null,
                icon: const Icon(Icons.copy_rounded, size: 15),
                label: const Text('Duplicate'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  textStyle: const TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: canManageSheets ? _deleteSheet : null,
                icon: const Icon(Icons.delete_outline_rounded, size: 15),
                label: const Text('Delete'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  textStyle: const TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.background,
        border: Border(
          top: BorderSide(color: p.border),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isBusy
                      ? null
                      : () => _runGuarded(
                            () => widget.onPreviewPdf(_document),
                          ),
                  icon: const Icon(Icons.visibility_outlined, size: 18),
                  label: const Text(
                    'Preview',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 12,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _isBusy
                      ? null
                      : () => _runGuarded(
                            () => widget.onSharePdf(_document),
                          ),
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                  label: const Text(
                    'PDF',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 12,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _isBusy
                      ? null
                      : () => _runGuarded(
                            () => widget.onShareDocx(_document),
                          ),
                  icon: const Icon(Icons.description_outlined, size: 18),
                  label: const Text(
                    'Word',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: p.primaryText,
                    foregroundColor: p.background,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 12,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Header tab
  // ---------------------------------------------------------------------------

  Widget _buildHeaderTab(BuildContext context) {
    final p = context.palette;
    final sheet = _activeSheet;
    final style = _document.style;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: <Widget>[
        MinimalCard(
          padding: const EdgeInsets.all(18),
          borderRadius: 22,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const MinimalCardLabel('Document Title'),
              const SizedBox(height: 12),
              _buildTextField(
                context: context,
                key: _fieldKey(sheet, 'document_title'),
                initialValue: sheet.documentTitle,
                label: 'Document Title',
                multiline: true,
                minLines: 2,
                maxLines: 4,
                onChanged: (value) => _updateActiveSheet(
                  (current) => current.copyWith(documentTitle: value),
                ),
              ),
              const SizedBox(height: 12),
              _buildTextField(
                context: context,
                key: _fieldKey(sheet, 'sheet_tab_label'),
                initialValue: sheet.sheetTabLabel,
                label: 'Sheet Tab Label',
                onChanged: (value) => _updateActiveSheet(
                  (current) => current.copyWith(sheetTabLabel: value),
                ),
              ),
            ],
          ),
        ),
        if (style.headerStyle != ExportHeaderStyle.none) ...<Widget>[
          const SizedBox(height: 14),
          MinimalCard(
            padding: const EdgeInsets.all(18),
            borderRadius: 22,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const MinimalCardLabel('School Header'),
                const SizedBox(height: 12),
                _buildTextField(
                  context: context,
                  key: _fieldKey(sheet, 'institution_name'),
                  initialValue: sheet.institutionName,
                  label: 'Institution',
                  onChanged: (value) => _updateActiveSheet(
                    (current) => current.copyWith(institutionName: value),
                  ),
                ),
                const SizedBox(height: 10),
                _buildTextField(
                  context: context,
                  key: _fieldKey(sheet, 'institution_address'),
                  initialValue: sheet.institutionAddress,
                  label: 'Address',
                  onChanged: (value) => _updateActiveSheet(
                    (current) => current.copyWith(institutionAddress: value),
                  ),
                ),
                const SizedBox(height: 10),
                _buildTextField(
                  context: context,
                  key: _fieldKey(sheet, 'college_name'),
                  initialValue: sheet.collegeName,
                  label: 'College',
                  onChanged: (value) => _updateActiveSheet(
                    (current) => current.copyWith(collegeName: value),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (style.showTraineeNameBlock) ...<Widget>[
          const SizedBox(height: 14),
          MinimalCard(
            padding: const EdgeInsets.all(18),
            borderRadius: 22,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const MinimalCardLabel('Trainee Name'),
                const SizedBox(height: 12),
                _buildTextField(
                  context: context,
                  key: _fieldKey(sheet, 'trainee_section_label'),
                  initialValue: sheet.traineeSectionLabel,
                  label: 'Section Label',
                  onChanged: (value) => _updateActiveSheet(
                    (current) => current.copyWith(traineeSectionLabel: value),
                  ),
                ),
                const SizedBox(height: 10),
                if (style.singleLineTraineeName)
                  _buildTextField(
                    context: context,
                    key: _fieldKey(sheet, 'single_line_name'),
                    initialValue: sheet.singleLineNameValue,
                    label: 'Single-Line Value',
                    onChanged: (value) => _updateActiveSheet(
                      (current) =>
                          current.copyWith(singleLineNameValue: value),
                    ),
                  )
                else ...<Widget>[
                  _buildTextField(
                    context: context,
                    key: _fieldKey(sheet, 'family_name'),
                    initialValue: sheet.familyName,
                    label: 'Family Name',
                    onChanged: (value) => _updateActiveSheet(
                      (current) => current.copyWith(familyName: value),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildTextField(
                    context: context,
                    key: _fieldKey(sheet, 'family_sub_label'),
                    initialValue: sheet.familySubLabel,
                    label: 'Family Sub-Label',
                    onChanged: (value) => _updateActiveSheet(
                      (current) => current.copyWith(familySubLabel: value),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildTextField(
                    context: context,
                    key: _fieldKey(sheet, 'given_name'),
                    initialValue: sheet.givenName,
                    label: 'Given Name',
                    onChanged: (value) => _updateActiveSheet(
                      (current) => current.copyWith(givenName: value),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildTextField(
                    context: context,
                    key: _fieldKey(sheet, 'given_sub_label'),
                    initialValue: sheet.givenSubLabel,
                    label: 'Given Sub-Label',
                    onChanged: (value) => _updateActiveSheet(
                      (current) => current.copyWith(givenSubLabel: value),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildTextField(
                    context: context,
                    key: _fieldKey(sheet, 'middle_name'),
                    initialValue: sheet.middleName,
                    label: 'Middle Name',
                    onChanged: (value) => _updateActiveSheet(
                      (current) => current.copyWith(middleName: value),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildTextField(
                    context: context,
                    key: _fieldKey(sheet, 'middle_sub_label'),
                    initialValue: sheet.middleSubLabel,
                    label: 'Middle Sub-Label',
                    onChanged: (value) => _updateActiveSheet(
                      (current) => current.copyWith(middleSubLabel: value),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: <Widget>[
            const Expanded(child: MinimalCardLabel('Metadata Fields')),
            Text(
              '${sheet.metadataFields.length} ${sheet.metadataFields.length == 1 ? "field" : "fields"}',
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: p.textTertiary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (var index = 0;
            index < sheet.metadataFields.length;
            index += 1) ...<Widget>[
          _buildMetadataCard(
            context,
            sheet,
            sheet.metadataFields[index],
            index,
          ),
          const SizedBox(height: 10),
        ],
        _buildActionButton(
          context: context,
          key: ValueKey<String>('add_metadata_field_${sheet.id}'),
          label: 'Add Field',
          icon: Icons.add_rounded,
          onPressed: _isBusy ? null : _addMetadataField,
        ),
      ],
    );
  }

  Widget _buildMetadataCard(
    BuildContext context,
    ExportSheet sheet,
    ExportMetadataField field,
    int index,
  ) {
    final p = context.palette;
    final isFirst = index == 0;
    final isLast = index == sheet.metadataFields.length - 1;
    final togglePrefix = 'metadata_${field.id}';
    return MinimalCard(
      key: ValueKey<String>('metadata_card_${sheet.id}_${field.id}'),
      padding: const EdgeInsets.all(16),
      borderRadius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Field ${index + 1}',
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: p.primaryText,
                  ),
                ),
              ),
              _buildCardIconButton(
                context: context,
                tooltip: 'Move field up',
                icon: Icons.arrow_upward_rounded,
                onPressed: isFirst || _isBusy
                    ? null
                    : () => _moveMetadataField(index, -1),
              ),
              _buildCardIconButton(
                context: context,
                tooltip: 'Move field down',
                icon: Icons.arrow_downward_rounded,
                onPressed: isLast || _isBusy
                    ? null
                    : () => _moveMetadataField(index, 1),
              ),
              _buildCardIconButton(
                context: context,
                tooltip: 'Delete field',
                icon: Icons.delete_outline_rounded,
                onPressed:
                    _isBusy ? null : () => _deleteMetadataField(index),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _buildTextField(
            context: context,
            key: _fieldKey(sheet, 'metadata_${field.id}_label'),
            initialValue: field.label,
            label: 'Label',
            onChanged: (value) => _updateMetadataField(
              field.id,
              (current) => current.copyWith(label: value),
            ),
          ),
          const SizedBox(height: 10),
          _buildTextField(
            context: context,
            key: _fieldKey(sheet, 'metadata_${field.id}_value'),
            initialValue: field.value,
            label: 'Value',
            onChanged: (value) => _updateMetadataField(
              field.id,
              (current) => current.copyWith(value: value),
            ),
          ),
          const SizedBox(height: 8),
          _buildToggleRow(
            context: context,
            label: 'Range',
            value: field.isRange,
            toggleKey: ValueKey<String>('${togglePrefix}_range_toggle'),
            onChanged: (value) => _updateMetadataField(
              field.id,
              (current) => current.copyWith(isRange: value),
            ),
          ),
          if (field.isRange) ...<Widget>[
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                Expanded(
                  child: _buildTextField(
                    context: context,
                    key: _fieldKey(sheet, 'metadata_${field.id}_connector'),
                    initialValue: field.rangeConnector,
                    label: 'Connector',
                    onChanged: (value) => _updateMetadataField(
                      field.id,
                      (current) => current.copyWith(rangeConnector: value),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildTextField(
                    context: context,
                    key: _fieldKey(sheet, 'metadata_${field.id}_end_value'),
                    initialValue: field.endValue,
                    label: 'End Value',
                    onChanged: (value) => _updateMetadataField(
                      field.id,
                      (current) => current.copyWith(endValue: value),
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 4),
          _buildToggleRow(
            context: context,
            label: 'Short Box',
            value: field.isShortBox,
            toggleKey: ValueKey<String>('${togglePrefix}_short_box_toggle'),
            onChanged: (value) => _updateMetadataField(
              field.id,
              (current) => current.copyWith(isShortBox: value),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Table tab
  // ---------------------------------------------------------------------------

  Widget _buildTableTab(BuildContext context) {
    return ExportTableSection(
      kind: _document.kind,
      sheet: _activeSheet,
      onChanged: _updateSheet,
    );
  }

  // ---------------------------------------------------------------------------
  // Signatures tab
  // ---------------------------------------------------------------------------

  Widget _buildSignaturesTab(BuildContext context) {
    final p = context.palette;
    final sheet = _activeSheet;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: <Widget>[
        Row(
          children: <Widget>[
            const Expanded(child: MinimalCardLabel('Signatories')),
            Text(
              '${sheet.signatories.length} ${sheet.signatories.length == 1 ? "signatory" : "signatories"}',
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: p.textTertiary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (var index = 0;
            index < sheet.signatories.length;
            index += 1) ...<Widget>[
          _buildSignatoryCard(
            context,
            sheet,
            sheet.signatories[index],
            index,
          ),
          const SizedBox(height: 10),
        ],
        _buildActionButton(
          context: context,
          key: ValueKey<String>('add_signatory_${sheet.id}'),
          label: 'Add Signatory',
          icon: Icons.add_rounded,
          onPressed: _isBusy ? null : _addSignatory,
        ),
        const SizedBox(height: 14),
        MinimalCard(
          padding: const EdgeInsets.all(16),
          borderRadius: 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const MinimalCardLabel('Quick Presets'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  _buildPresetChip(
                    context,
                    label: 'Prepared by (Trainee)',
                    onPressed: _isBusy
                        ? null
                        : () => _addSignatoryPreset(
                              heading: 'Prepared by:',
                              roleLabel: 'Student Trainee',
                              useTraineeName: true,
                            ),
                  ),
                  _buildPresetChip(
                    context,
                    label: 'Noted by (Dean)',
                    onPressed: _isBusy
                        ? null
                        : () => _addSignatoryPreset(
                              heading: 'Noted by:',
                              roleLabel: 'Dean',
                              useTraineeName: false,
                            ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        MinimalCard(
          padding: const EdgeInsets.all(16),
          borderRadius: 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const MinimalCardLabel('Footer Note'),
              const SizedBox(height: 10),
              _buildTextField(
                context: context,
                key: _fieldKey(sheet, 'footer_note'),
                initialValue: sheet.footerNote,
                label: 'Footer Note',
                multiline: true,
                minLines: 2,
                maxLines: 4,
                onChanged: (value) => _updateActiveSheet(
                  (current) => current.copyWith(footerNote: value),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPresetChip(
    BuildContext context, {
    required String label,
    required VoidCallback? onPressed,
  }) {
    final p = context.palette;
    return ActionChip(
      label: Text(
        label,
        style: TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: onPressed == null ? p.textTertiary : p.accentDark,
        ),
      ),
      onPressed: onPressed,
      backgroundColor: p.surfaceSecondary,
      disabledColor: p.surfaceSecondary,
      side: BorderSide(color: p.border),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
    );
  }

  Widget _buildSignatoryCard(
    BuildContext context,
    ExportSheet sheet,
    ExportSignatory signatory,
    int index,
  ) {
    final p = context.palette;
    final isFirst = index == 0;
    final isLast = index == sheet.signatories.length - 1;
    return MinimalCard(
      key: ValueKey<String>(
        'signatory_card_${sheet.id}_${signatory.id}',
      ),
      padding: const EdgeInsets.all(16),
      borderRadius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Signatory ${index + 1}',
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: p.primaryText,
                  ),
                ),
              ),
              _buildCardIconButton(
                context: context,
                tooltip: 'Move signatory up',
                icon: Icons.arrow_upward_rounded,
                onPressed: isFirst || _isBusy
                    ? null
                    : () => _moveSignatory(index, -1),
              ),
              _buildCardIconButton(
                context: context,
                tooltip: 'Move signatory down',
                icon: Icons.arrow_downward_rounded,
                onPressed: isLast || _isBusy
                    ? null
                    : () => _moveSignatory(index, 1),
              ),
              _buildCardIconButton(
                context: context,
                tooltip: 'Delete signatory',
                icon: Icons.delete_outline_rounded,
                onPressed:
                    _isBusy ? null : () => _deleteSignatory(index),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _buildTextField(
            context: context,
            key: _fieldKey(sheet, 'signatory_${signatory.id}_heading'),
            initialValue: signatory.heading,
            label: 'Heading',
            onChanged: (value) => _updateSignatory(
              signatory.id,
              (current) => current.copyWith(heading: value),
            ),
          ),
          const SizedBox(height: 10),
          _buildTextField(
            context: context,
            key: _fieldKey(sheet, 'signatory_${signatory.id}_name'),
            initialValue: signatory.name,
            label: 'Printed Name',
            onChanged: (value) => _updateSignatory(
              signatory.id,
              (current) => current.copyWith(name: value),
            ),
          ),
          const SizedBox(height: 10),
          _buildTextField(
            context: context,
            key: _fieldKey(sheet, 'signatory_${signatory.id}_role'),
            initialValue: signatory.roleLabel,
            label: 'Role Label',
            onChanged: (value) => _updateSignatory(
              signatory.id,
              (current) => current.copyWith(roleLabel: value),
            ),
          ),
          const SizedBox(height: 10),
          _buildTextField(
            context: context,
            key: _fieldKey(sheet, 'signatory_${signatory.id}_sub_label'),
            initialValue: signatory.subLabel,
            label: 'Sub-Label',
            onChanged: (value) => _updateSignatory(
              signatory.id,
              (current) => current.copyWith(subLabel: value),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Layout tab
  // ---------------------------------------------------------------------------

  Widget _buildLayoutTab(BuildContext context) {
    return ExportStyleSection(
      kind: _document.kind,
      style: _document.style,
      hasCustomTemplate: widget.hasCustomTemplate,
      onChanged: (style) {
        if (_isBusy) return;
        setState(() {
          _document = _document.copyWith(style: style);
          _dirty = true;
        });
      },
      onSaveAsTemplate: _handleSaveTemplate,
      onResetStyle: _handleResetStyle,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final sheet = _activeSheet;
    final showMultiSheet =
        widget.allowMultiSheet || _document.sheets.length > 1;

    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(
        toolbarHeight: 68,
        titleSpacing: 16,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              'Customize Export',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
                color: p.primaryText,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Flexible(
                  child: Text(
                    sheet.sheetTabLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'PlusJakartaSans',
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: p.textSecondary,
                    ),
                  ),
                ),
                if (_dirty)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Container(
                      key: const ValueKey<String>('export_editor_dirty_dot'),
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: p.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: _isBusy ? null : _handleReset,
            style: TextButton.styleFrom(
              foregroundColor: p.textSecondary,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              textStyle: const TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: const Text('Reset'),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(
              onPressed: _isBusy ? null : _handleSave,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                minimumSize: const Size(0, 36),
                textStyle: const TextStyle(
                  fontFamily: 'PlusJakartaSans',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Text('Save'),
            ),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          _buildInfoBanner(context),
          if (showMultiSheet) _buildMultiSheetBar(context),
          Container(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: p.border),
              ),
            ),
            child: TabBar(
              controller: _tabController,
              labelColor: p.accentDark,
              unselectedLabelColor: p.textSecondary,
              indicatorColor: p.accent,
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              labelStyle: const TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
              unselectedLabelStyle: const TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
              tabs: const <Widget>[
                Tab(text: 'Header'),
                Tab(text: 'Table'),
                Tab(text: 'Signatures'),
                Tab(text: 'Layout'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: <Widget>[
                _buildHeaderTab(context),
                _buildTableTab(context),
                _buildSignaturesTab(context),
                _buildLayoutTab(context),
              ],
            ),
          ),
          _buildBottomBar(context),
        ],
      ),
    );
  }
}
