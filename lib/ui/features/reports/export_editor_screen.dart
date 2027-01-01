import 'package:flutter/material.dart';

import '../../../domain/models/export_document.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/minimal_components.dart';
import 'export_page_editor.dart';
import 'export_style_section.dart';

/// Full-screen export editor: the report is shown as a page, and every text on
/// it is a box the user taps and types in before exporting as PDF or Word.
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
    required this.onSaveTemplate,
    this.currentTemplate,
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
  final Future<void> Function(ExportTemplate template) onSaveTemplate;

  /// The template saved so far, so saving one report type keeps the other's.
  final ExportTemplate? Function()? currentTemplate;
  final bool hasCustomTemplate;
  final bool allowMultiSheet;

  @override
  State<ExportEditorScreen> createState() => _ExportEditorScreenState();
}

class _ExportEditorScreenState extends State<ExportEditorScreen> {
  static const int _maxUndoSteps = 50;

  late ExportDocument _document;
  int _sheetIndex = 0;
  bool _dirty = false;
  bool _isBusy = false;

  /// Bumped when text is replaced from outside the boxes (undo, start over).
  int _revision = 0;
  ExportPageFocus? _focus;
  String? _pendingFocusBoxId;

  final List<({ExportDocument document, int sheetIndex})> _undo =
      <({ExportDocument document, int sheetIndex})>[];

  /// Box of the latest undo step; typing on in the same box extends that step.
  String? _undoBoxId;

  @override
  void initState() {
    super.initState();
    _document = _prepare(widget.initialDocument);
  }

  @override
  void didUpdateWidget(covariant ExportEditorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.initialDocument, widget.initialDocument)) {
      _document = _prepare(widget.initialDocument);
      _sheetIndex = 0;
      _dirty = false;
      _undo.clear();
      _undoBoxId = null;
      _revision += 1;
    }
  }

  /// Guarantees at least one sheet and unique ids, which the page relies on to
  /// tell its boxes apart (older drafts may contain repeated ids).
  ExportDocument _prepare(ExportDocument document) {
    final sheets = document.sheets.isEmpty
        ? <ExportSheet>[widget.buildBlankSheet('Sheet 1')]
        : document.sheets;
    List<T> unique<T>(
      List<T> items,
      String Function(T item) idOf,
      T Function(T item, String id) withId,
    ) {
      final used = <String>{};
      return <T>[
        for (var i = 0; i < items.length; i++)
          if (idOf(items[i]).isNotEmpty && used.add(idOf(items[i])))
            items[i]
          else
            withId(items[i], _newId('item_$i')),
      ];
    }

    return document.copyWith(
      sheets: unique<ExportSheet>(
        <ExportSheet>[
          for (final sheet in sheets)
            sheet.copyWith(
              metadataFields: unique<ExportMetadataField>(
                sheet.metadataFields,
                (e) => e.id,
                (e, id) => e.copyWith(id: id),
              ),
              attendanceRows: unique<ExportAttendanceRow>(
                sheet.attendanceRows,
                (e) => e.id,
                (e, id) => e.copyWith(id: id),
              ),
              progressRows: unique<ExportProgressRow>(
                sheet.progressRows,
                (e) => e.id,
                (e, id) => e.copyWith(id: id),
              ),
              signatories: unique<ExportSignatory>(
                sheet.signatories,
                (e) => e.id,
                (e, id) => e.copyWith(id: id),
              ),
            ),
        ],
        (e) => e.id,
        (e, id) => e.copyWith(id: id),
      ),
    );
  }

  static int _idCounter = 0;

  static String _newId(String prefix) =>
      '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${_idCounter++}';

  ExportSheet get _sheet => _document.sheets[_sheetIndex];

  bool get _isAttendance => _document.kind == ExportReportKind.dailyAttendance;

  // ---------------------------------------------------------------------------
  // Editing and undo
  // ---------------------------------------------------------------------------

  void _rememberForUndo({String? boxId}) {
    if (boxId != null && boxId == _undoBoxId) return;
    _undo.add((document: _document, sheetIndex: _sheetIndex));
    if (_undo.length > _maxUndoSteps) _undo.removeAt(0);
    _undoBoxId = boxId;
  }

  void _replaceSheet(ExportSheet sheet) {
    final sheets = List<ExportSheet>.of(_document.sheets);
    sheets[_sheetIndex] = sheet;
    _document = _document.copyWith(sheets: sheets);
    _dirty = true;
  }

  void _handleTyping(ExportSheet sheet, String boxId) {
    setState(() {
      _rememberForUndo(boxId: boxId);
      _replaceSheet(sheet);
    });
  }

  /// Applies an add, move, or delete, optionally moving focus to [focusBoxId].
  void _editSheet(ExportSheet sheet, {String? focusBoxId}) {
    if (_isBusy) return;
    setState(() {
      _rememberForUndo();
      _replaceSheet(sheet);
    });
    if (focusBoxId != null) _focusWhenBuilt(focusBoxId);
  }

  void _focusWhenBuilt(String boxId) {
    _pendingFocusBoxId = boxId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pendingFocusBoxId = null;
    });
  }

  void _handleUndo() {
    if (_undo.isEmpty || _isBusy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      final step = _undo.removeLast();
      _document = step.document;
      _sheetIndex = step.sheetIndex;
      _undoBoxId = null;
      _dirty = true;
      _revision += 1;
    });
  }

  void _handleFocus(ExportPageFocus focus, bool focused) {
    if (!mounted) return;
    if (focused) {
      setState(() => _focus = focus);
    } else if (_focus?.boxId == focus.boxId) {
      setState(() => _focus = null);
    }
  }

  void _handleStyle(ExportStyle style, {String? undoId}) {
    if (_isBusy) return;
    setState(() {
      _rememberForUndo(boxId: undoId);
      _document = _document.copyWith(style: style);
      _dirty = true;
    });
  }

  void _handleStartOver() {
    if (_isBusy) return;
    setState(() {
      _rememberForUndo();
      _document = _prepare(widget.buildAutoDocument());
      _sheetIndex = 0;
      _focus = null;
      _dirty = true;
      _revision += 1;
    });
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Everything is back to your tracked logs.'),
          action: SnackBarAction(label: 'Undo', onPressed: _handleUndo),
        ),
      );
  }

  // ---------------------------------------------------------------------------
  // Lines, rows, and signatures
  // ---------------------------------------------------------------------------

  /// Adds a line, row, or signature after [afterId], or at the end.
  void _addItem(ExportPageItem type, {String? afterId}) {
    final sheet = _sheet;
    switch (type) {
      case ExportPageItem.field:
        final item = ExportMetadataField(id: _newId('meta'), label: '');
        _editSheet(
          sheet.copyWith(
            metadataFields: _insertAfter<ExportMetadataField>(
              sheet.metadataFields,
              item,
              (e) => e.id == afterId,
            ),
          ),
          focusBoxId: ExportPageEditor.firstBoxOfField(item.id),
        );
      case ExportPageItem.row:
        final id = _newId('row');
        _editSheet(
          _isAttendance
              ? sheet.copyWith(
                  attendanceRows: _insertAfter<ExportAttendanceRow>(
                    sheet.attendanceRows,
                    ExportAttendanceRow(id: id),
                    (e) => e.id == afterId,
                  ),
                )
              : sheet.copyWith(
                  progressRows: _insertAfter<ExportProgressRow>(
                    sheet.progressRows,
                    ExportProgressRow(id: id),
                    (e) => e.id == afterId,
                  ),
                ),
          focusBoxId: ExportPageEditor.firstBoxOfRow(id),
        );
      case ExportPageItem.signatory:
        final item = ExportSignatory(
          id: _newId('sig'),
          heading: '',
          roleLabel: '',
        );
        _editSheet(
          sheet.copyWith(
            signatories: _insertAfter<ExportSignatory>(
              sheet.signatories,
              item,
              (e) => e.id == afterId,
            ),
          ),
          focusBoxId: ExportPageEditor.firstBoxOfSignatory(item.id),
        );
      case ExportPageItem.text || ExportPageItem.total:
        break;
    }
  }

  static List<T> _insertAfter<T>(
    List<T> items,
    T item,
    bool Function(T item) isAnchor,
  ) {
    final anchor = items.indexWhere(isAnchor);
    return List<T>.of(items)
      ..insert(anchor < 0 ? items.length : anchor + 1, item);
  }

  int _itemIndex(ExportPageFocus focus) => switch (focus.item) {
        ExportPageItem.field =>
          _sheet.metadataFields.indexWhere((e) => e.id == focus.itemId),
        ExportPageItem.row => _isAttendance
            ? _sheet.attendanceRows.indexWhere((e) => e.id == focus.itemId)
            : _sheet.progressRows.indexWhere((e) => e.id == focus.itemId),
        ExportPageItem.signatory =>
          _sheet.signatories.indexWhere((e) => e.id == focus.itemId),
        ExportPageItem.text || ExportPageItem.total => -1,
      };

  int _itemCount(ExportPageItem type) => switch (type) {
        ExportPageItem.field => _sheet.metadataFields.length,
        ExportPageItem.row => _isAttendance
            ? _sheet.attendanceRows.length
            : _sheet.progressRows.length,
        ExportPageItem.signatory => _sheet.signatories.length,
        ExportPageItem.text || ExportPageItem.total => 0,
      };

  void _moveOrDelete(ExportPageFocus focus, {int? moveBy}) {
    final index = _itemIndex(focus);
    if (index < 0) return;
    List<T> change<T>(List<T> items) {
      final next = List<T>.of(items);
      final item = next.removeAt(index);
      if (moveBy != null) {
        next.insert((index + moveBy).clamp(0, next.length).toInt(), item);
      }
      return next;
    }

    final sheet = _sheet;
    final updated = switch (focus.item) {
      ExportPageItem.field =>
        sheet.copyWith(metadataFields: change(sheet.metadataFields)),
      ExportPageItem.row => _isAttendance
          ? sheet.copyWith(attendanceRows: change(sheet.attendanceRows))
          : sheet.copyWith(progressRows: change(sheet.progressRows)),
      ExportPageItem.signatory =>
        sheet.copyWith(signatories: change(sheet.signatories)),
      ExportPageItem.text || ExportPageItem.total => sheet,
    };
    if (moveBy == null) {
      FocusScope.of(context).unfocus();
      _focus = null;
    }
    // A moved signature can land in another pair, which rebuilds its boxes.
    _editSheet(updated, focusBoxId: moveBy == null ? null : focus.boxId);
  }

  // ---------------------------------------------------------------------------
  // Sheets
  // ---------------------------------------------------------------------------

  void _selectSheet(int index) {
    if (index == _sheetIndex) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _sheetIndex = index;
      _focus = null;
      _undoBoxId = null;
    });
  }

  void _changeSheets(List<ExportSheet> sheets, int nextIndex) {
    if (_isBusy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _rememberForUndo();
      _document = _document.copyWith(sheets: sheets);
      _sheetIndex = nextIndex;
      _focus = null;
      _dirty = true;
    });
  }

  void _addSheet() {
    final sheets = _document.sheets;
    final blank = widget.buildBlankSheet('Sheet ${sheets.length + 1}');
    _changeSheets(
      <ExportSheet>[...sheets, blank.copyWith(id: _newId('sheet'))],
      sheets.length,
    );
  }

  void _duplicateSheet() {
    final copy = _sheet.copyWith(
      id: _newId('sheet'),
      sheetTabLabel: '${_sheet.sheetTabLabel} (Copy)',
    );
    _changeSheets(
      List<ExportSheet>.of(_document.sheets)..insert(_sheetIndex + 1, copy),
      _sheetIndex + 1,
    );
  }

  void _deleteSheet() {
    if (_document.sheets.length <= 1) return;
    final sheets = List<ExportSheet>.of(_document.sheets)
      ..removeAt(_sheetIndex);
    _changeSheets(sheets, _sheetIndex.clamp(0, sheets.length - 1).toInt());
  }

  // ---------------------------------------------------------------------------
  // Saving and exporting
  // ---------------------------------------------------------------------------

  Future<bool> _runGuarded(Future<void> Function() action) async {
    if (_isBusy) return false;
    setState(() => _isBusy = true);
    try {
      await action();
      return true;
    } catch (error) {
      if (mounted) _showMessage('Unable to complete action: $error');
      return false;
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  void _showMessage(String text) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<bool> _handleSave() async {
    final saving = _document;
    final saved = await _runGuarded(() => widget.onSaveDraft(saving));
    if (saved && mounted) {
      setState(() => _dirty = !identical(saving, _document));
      _showMessage('Saved.');
    }
    return saved;
  }

  Future<void> _handleSaveTemplate() async {
    final template = _document.extractTemplate(
      existing: widget.currentTemplate?.call(),
    );
    final saved = await _runGuarded(() => widget.onSaveTemplate(template));
    if (saved && mounted) {
      _showMessage('Saved. New exports will start from this layout.');
    }
  }

  Future<void> _confirmLeave() async {
    final choice = await showDialog<_LeaveChoice>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save your changes?'),
        content: const Text(
          'Your changes to this page have not been saved yet.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, _LeaveChoice.discard),
            child: const Text('Discard'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _LeaveChoice.save),
            child: const Text('Save changes'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == _LeaveChoice.save && !await _handleSave()) return;
    if (!mounted) return;
    setState(() => _dirty = false);
    // Leave after this frame, once PopScope has picked up the change above.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  Future<void> _openPageSetup() async {
    FocusScope.of(context).unfocus();
    _undoBoxId = null;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.palette.background,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, refresh) => FractionallySizedBox(
          heightFactor: 0.85,
          child: Column(
            children: <Widget>[
              const SizedBox(height: 10),
              const MinimalSheetHandle(),
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: TextButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _handleStartOver();
                    },
                    icon: const Icon(Icons.restart_alt_rounded, size: 18),
                    label: const Text('Start over'),
                  ),
                ),
              ),
              Expanded(
                child: ExportStyleSection(
                  kind: _document.kind,
                  style: _document.style,
                  hasCustomTemplate: widget.hasCustomTemplate,
                  onChanged: (style) {
                    _handleStyle(style, undoId: 'page-setup');
                    refresh(() {});
                  },
                  onResetStyle: () {
                    _handleStyle(
                      widget.buildAutoDocument().style,
                      undoId: 'page-setup',
                    );
                    refresh(() {});
                  },
                  onSaveAsTemplate: () {
                    Navigator.pop(sheetContext);
                    _handleSaveTemplate();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    _undoBoxId = null;
  }

  // ---------------------------------------------------------------------------
  // Screen
  // ---------------------------------------------------------------------------

  Widget _buildSheetBar(BuildContext context) {
    final p = context.palette;
    final sheets = _document.sheets;
    return Container(
      padding: const EdgeInsets.only(left: 12, right: 4),
      decoration: BoxDecoration(
        color: p.background,
        border: Border(bottom: BorderSide(color: p.border)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  for (var i = 0; i < sheets.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(sheets[i].sheetTabLabel),
                        selected: i == _sheetIndex,
                        showCheckmark: false,
                        onSelected: _isBusy ? null : (_) => _selectSheet(i),
                        labelStyle: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: i == _sheetIndex ? p.onAccent : p.primaryText,
                        ),
                        selectedColor: p.accent,
                        backgroundColor: p.surfaceSecondary,
                        side: BorderSide(
                          color: i == _sheetIndex ? p.accent : p.border,
                        ),
                      ),
                    ),
                  ActionChip(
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
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Duplicate sheet',
            onPressed: _isBusy ? null : _duplicateSheet,
            icon: const Icon(Icons.copy_rounded, size: 18),
          ),
          IconButton(
            tooltip: 'Delete sheet',
            onPressed: _isBusy || sheets.length <= 1 ? null : _deleteSheet,
            icon: const Icon(Icons.delete_outline_rounded, size: 20),
          ),
        ],
      ),
    );
  }

  Widget _bar(BuildContext context, {required Widget child}) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.background,
        border: Border(top: BorderSide(color: p.border)),
      ),
      child: SafeArea(top: false, child: child),
    );
  }

  /// Shown above the keyboard while typing, in place of the export buttons.
  Widget _buildTypingBar(BuildContext context, ExportPageFocus focus) {
    final index = _itemIndex(focus);
    final count = _itemCount(focus.item);
    final noun = switch (focus.item) {
      ExportPageItem.field => 'line',
      ExportPageItem.row => 'row',
      ExportPageItem.signatory => 'signature',
      ExportPageItem.text || ExportPageItem.total => '',
    };
    Widget action(String tooltip, IconData icon, VoidCallback? onPressed) =>
        IconButton(
          tooltip: tooltip,
          onPressed: _isBusy ? null : onPressed,
          icon: Icon(icon, size: 22),
        );

    return TextFieldTapRegion(
      child: _bar(
        context,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Row(
            children: <Widget>[
              if (index >= 0) ...<Widget>[
                action(
                  'Add $noun below',
                  Icons.add_rounded,
                  () => _addItem(focus.item, afterId: focus.itemId),
                ),
                action(
                  'Move $noun up',
                  Icons.arrow_upward_rounded,
                  index == 0 ? null : () => _moveOrDelete(focus, moveBy: -1),
                ),
                action(
                  'Move $noun down',
                  Icons.arrow_downward_rounded,
                  index == count - 1
                      ? null
                      : () => _moveOrDelete(focus, moveBy: 1),
                ),
                action(
                  'Delete $noun',
                  Icons.delete_outline_rounded,
                  () => _moveOrDelete(focus),
                ),
              ],
              Expanded(
                child: focus.item == ExportPageItem.total &&
                        !_sheet.autoCalculateTotalHours
                    ? Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () {
                            FocusScope.of(context).unfocus();
                            _editSheet(
                              _sheet.copyWith(autoCalculateTotalHours: true),
                            );
                          },
                          child: const Text(
                            'Add up the hours for me',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              TextButton(
                onPressed: () => FocusScope.of(context).unfocus(),
                child: const Text('Done'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExportBar(BuildContext context) {
    final p = context.palette;
    const padding = EdgeInsets.symmetric(horizontal: 8, vertical: 12);
    VoidCallback? run(Future<void> Function(ExportDocument doc) action) =>
        _isBusy ? null : () => _runGuarded(() => action(_document));

    Widget label(String text) =>
        FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1));
    return _bar(
      context,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton.icon(
                onPressed: run(widget.onPreviewPdf),
                icon: const Icon(Icons.visibility_outlined, size: 18),
                label: label('Preview'),
                style: OutlinedButton.styleFrom(padding: padding),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                onPressed: run(widget.onSharePdf),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: label('PDF'),
                style: FilledButton.styleFrom(padding: padding),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                onPressed: run(widget.onShareDocx),
                icon: const Icon(Icons.description_outlined, size: 18),
                label: label('Word'),
                style: FilledButton.styleFrom(
                  backgroundColor: p.primaryText,
                  foregroundColor: p.background,
                  padding: padding,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final focus = _focus;
    return PopScope<void>(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        backgroundColor: p.surfaceSecondary,
        appBar: AppBar(
          titleSpacing: 0,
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
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: p.primaryText,
                ),
              ),
              Text(
                'Tap any text to change it',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'PlusJakartaSans',
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: p.textSecondary,
                ),
              ),
            ],
          ),
          actions: <Widget>[
            IconButton(
              tooltip: 'Undo',
              onPressed: _undo.isEmpty || _isBusy ? null : _handleUndo,
              icon: const Icon(Icons.undo_rounded, size: 22),
            ),
            IconButton(
              tooltip: 'Page setup',
              onPressed: _isBusy ? null : _openPageSetup,
              icon: const Icon(Icons.settings_outlined, size: 21),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 2, right: 10),
              child: FilledButton(
                onPressed: _isBusy ? null : _handleSave,
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  minimumSize: const Size(0, 36),
                ),
                child: const Text('Save'),
              ),
            ),
          ],
        ),
        body: Column(
          children: <Widget>[
            if (widget.allowMultiSheet || _document.sheets.length > 1)
              _buildSheetBar(context),
            Expanded(
              child: ExportPageEditor(
                key: ValueKey<String>('page:${_sheet.id}'),
                kind: _document.kind,
                style: _document.style,
                sheet: _sheet,
                revision: _revision,
                pendingFocusBoxId: _pendingFocusBoxId,
                onChanged: _handleTyping,
                onFocusChanged: _handleFocus,
                onHeaderStyleChanged: (headerStyle) => _handleStyle(
                  _document.style.copyWith(headerStyle: headerStyle),
                ),
                onAddField: () => _addItem(ExportPageItem.field),
                onAddRow: () => _addItem(ExportPageItem.row),
                onAddSignatory: () => _addItem(ExportPageItem.signatory),
              ),
            ),
            if (focus == null)
              _buildExportBar(context)
            else
              _buildTypingBar(context, focus),
          ],
        ),
      ),
    );
  }
}

enum _LeaveChoice { save, discard }
