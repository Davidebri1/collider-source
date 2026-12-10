import 'package:flutter/material.dart';

import '../../../../core/vision/vision_kit.dart';
import '../model/cell.dart';

/// Everything the toolbar can ask the module to do.
///
/// A handler object rather than thirty constructor parameters, so the toolbar
/// stays a dumb view and the controller stays the only place with behaviour.
abstract class SheetsToolbarHost {
  Future<void> onNewWorkbook();
  Future<void> onOpenFile();
  Future<void> onSave();
  Future<void> onSaveACopy();
  Future<void> onExportCsv();
  Future<void> onShare();
  Future<void> onOpenIn();

  void onUndo();
  void onRedo();
  void onCopy();
  void onCut();
  void onPaste();
  void onClearSelection();
  void onSelectAll();
  void onFillDown();
  void onFillRight();

  void onInsertRow();
  void onInsertColumn();
  void onDeleteRow();
  void onDeleteColumn();
  void onAutoSizeColumn();
  void onAutoSizeRow();

  void onToggleBold();
  void onToggleItalic();
  void onToggleUnderline();
  void onAlign(SheetAlign align);
  void onNumberFormat(SheetNumberFormat format);
  void onTextColor(int? argb);
  void onFillColor(int? argb);
}

/// The Sheets toolbar: its own menus (File / Edit / Insert / Format) and its
/// own format tools. Studio's window bar sits above this; nothing is shared.
class SheetsToolbar extends StatelessWidget {
  final SheetsToolbarHost host;
  final CellStyleSpec selectionStyle;
  final bool canUndo;
  final bool canRedo;
  final bool hasWorkbook;
  final String statusText;

  const SheetsToolbar({
    super.key,
    required this.host,
    required this.selectionStyle,
    required this.canUndo,
    required this.canRedo,
    required this.hasWorkbook,
    required this.statusText,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: VColors.borderLight, width: 0.5)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: VSpace.xs, vertical: VSpace.xxs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                _MenuButton(
                  label: 'File',
                  onTap: (anchor) => _fileMenu(context, anchor),
                ),
                _MenuButton(label: 'Edit', onTap: (a) => _editMenu(context, a)),
                _MenuButton(label: 'Insert', onTap: (a) => _insertMenu(context, a)),
                _MenuButton(label: 'Format', onTap: (a) => _formatMenu(context, a)),
                const SizedBox(width: VSpace.sm),
                _ToolButton(icon: Icons.undo_rounded, tooltip: 'Undo', onTap: host.onUndo, enabled: canUndo),
                _ToolButton(icon: Icons.redo_rounded, tooltip: 'Redo', onTap: host.onRedo, enabled: canRedo),
                const SizedBox(width: VSpace.xs),
                _ToolButton(icon: Icons.copy_rounded, tooltip: 'Copy', onTap: host.onCopy, enabled: hasWorkbook),
                _ToolButton(icon: Icons.cut_rounded, tooltip: 'Cut', onTap: host.onCut, enabled: hasWorkbook),
                _ToolButton(icon: Icons.content_paste_rounded, tooltip: 'Paste', onTap: host.onPaste, enabled: hasWorkbook),
                _ToolButton(icon: Icons.backspace_rounded, tooltip: 'Clear cells', onTap: host.onClearSelection, enabled: hasWorkbook),
              ],
            ),
          ),
          const SizedBox(height: VSpace.xxs),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                _ToolButton(
                  icon: Icons.format_bold_rounded,
                  tooltip: 'Bold',
                  onTap: host.onToggleBold,
                  enabled: hasWorkbook,
                  active: selectionStyle.bold,
                ),
                _ToolButton(
                  icon: Icons.format_italic_rounded,
                  tooltip: 'Italic',
                  onTap: host.onToggleItalic,
                  enabled: hasWorkbook,
                  active: selectionStyle.italic,
                ),
                _ToolButton(
                  icon: Icons.format_underlined_rounded,
                  tooltip: 'Underline',
                  onTap: host.onToggleUnderline,
                  enabled: hasWorkbook,
                  active: selectionStyle.underline,
                ),
                const _VDivider(),
                _AlignButton(icon: Icons.format_align_left_rounded, align: SheetAlign.left, host: host, current: selectionStyle.align),
                _AlignButton(icon: Icons.format_align_center_rounded, align: SheetAlign.center, host: host, current: selectionStyle.align),
                _AlignButton(icon: Icons.format_align_right_rounded, align: SheetAlign.right, host: host, current: selectionStyle.align),
                const _VDivider(),
                _NumberFormatButton(host: host, current: selectionStyle.numberFormat),
                const _VDivider(),
                _ColorButton(
                  tooltip: 'Text colour',
                  icon: Icons.text_fields_rounded,
                  current: selectionStyle.textColor,
                  onPick: host.onTextColor,
                  enabled: hasWorkbook,
                ),
                _ColorButton(
                  tooltip: 'Fill colour',
                  icon: Icons.format_color_fill_rounded,
                  current: selectionStyle.fillColor,
                  onPick: host.onFillColor,
                  enabled: hasWorkbook,
                ),
                const _VDivider(),
                _ToolButton(icon: Icons.vertical_align_bottom_rounded, tooltip: 'Fill down', onTap: host.onFillDown, enabled: hasWorkbook),
                _ToolButton(icon: Icons.view_week_rounded, tooltip: 'Fill right', onTap: host.onFillRight, enabled: hasWorkbook),
              ],
            ),
          ),
          if (statusText.isNotEmpty) ...[
            const SizedBox(height: VSpace.xxs),
            Text(statusText, style: VType.caption()),
          ],
        ],
      ),
    );
  }

  Future<void> _fileMenu(BuildContext context, Offset anchor) async {
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(anchor.dx, anchor.dy, anchor.dx, anchor.dy),
      items: const [
        PopupMenuItem(value: 'new', child: Text('New spreadsheet')),
        PopupMenuItem(value: 'open', child: Text('Open .xlsx or .csv…')),
        PopupMenuDivider(),
        PopupMenuItem(value: 'save', child: Text('Save')),
        PopupMenuItem(value: 'copy', child: Text('Save a copy…')),
        PopupMenuDivider(),
        PopupMenuItem(value: 'csv', child: Text('Export active sheet as CSV')),
        PopupMenuItem(value: 'share', child: Text('Share…')),
        PopupMenuItem(value: 'openin', child: Text('Open in…')),
      ],
    );
    switch (choice) {
      case 'new':
        await host.onNewWorkbook();
      case 'open':
        await host.onOpenFile();
      case 'save':
        await host.onSave();
      case 'copy':
        await host.onSaveACopy();
      case 'csv':
        await host.onExportCsv();
      case 'share':
        await host.onShare();
      case 'openin':
        await host.onOpenIn();
    }
  }

  Future<void> _editMenu(BuildContext context, Offset anchor) async {
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(anchor.dx, anchor.dy, anchor.dx, anchor.dy),
      items: const [
        PopupMenuItem(value: 'undo', child: Text('Undo')),
        PopupMenuItem(value: 'redo', child: Text('Redo')),
        PopupMenuDivider(),
        PopupMenuItem(value: 'copy', child: Text('Copy')),
        PopupMenuItem(value: 'cut', child: Text('Cut')),
        PopupMenuItem(value: 'paste', child: Text('Paste')),
        PopupMenuDivider(),
        PopupMenuItem(value: 'clear', child: Text('Clear selection')),
        PopupMenuItem(value: 'all', child: Text('Select all')),
      ],
    );
    switch (choice) {
      case 'undo':
        host.onUndo();
      case 'redo':
        host.onRedo();
      case 'copy':
        host.onCopy();
      case 'cut':
        host.onCut();
      case 'paste':
        host.onPaste();
      case 'clear':
        host.onClearSelection();
      case 'all':
        host.onSelectAll();
    }
  }

  Future<void> _insertMenu(BuildContext context, Offset anchor) async {
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(anchor.dx, anchor.dy, anchor.dx, anchor.dy),
      items: const [
        PopupMenuItem(value: 'row-above', child: Text('Row above')),
        PopupMenuItem(value: 'col-left', child: Text('Column left')),
        PopupMenuDivider(),
        PopupMenuItem(value: 'del-row', child: Text('Delete row')),
        PopupMenuItem(value: 'del-col', child: Text('Delete column')),
        PopupMenuDivider(),
        PopupMenuItem(value: 'size-col', child: Text('Auto-fit column')),
        PopupMenuItem(value: 'size-row', child: Text('Auto-fit row')),
      ],
    );
    switch (choice) {
      case 'row-above':
        host.onInsertRow();
      case 'col-left':
        host.onInsertColumn();
      case 'del-row':
        host.onDeleteRow();
      case 'del-col':
        host.onDeleteColumn();
      case 'size-col':
        host.onAutoSizeColumn();
      case 'size-row':
        host.onAutoSizeRow();
    }
  }

  Future<void> _formatMenu(BuildContext context, Offset anchor) async {
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(anchor.dx, anchor.dy, anchor.dx, anchor.dy),
      items: const [
        PopupMenuItem(value: 'bold', child: Text('Bold')),
        PopupMenuItem(value: 'italic', child: Text('Italic')),
        PopupMenuItem(value: 'underline', child: Text('Underline')),
        PopupMenuDivider(),
        PopupMenuItem(value: 'left', child: Text('Align left')),
        PopupMenuItem(value: 'center', child: Text('Align centre')),
        PopupMenuItem(value: 'right', child: Text('Align right')),
        PopupMenuDivider(),
        PopupMenuItem(value: 'general', child: Text('Format: General')),
        PopupMenuItem(value: 'number', child: Text('Format: Number')),
        PopupMenuItem(value: 'currency', child: Text('Format: Currency')),
        PopupMenuItem(value: 'percent', child: Text('Format: Percent')),
        PopupMenuItem(value: 'date', child: Text('Format: Date')),
        PopupMenuDivider(),
        PopupMenuItem(value: 'text-color', child: Text('Text colour…')),
        PopupMenuItem(value: 'fill-color', child: Text('Fill colour…')),
      ],
    );
    if (!context.mounted) return;
    switch (choice) {
      case 'bold':
        host.onToggleBold();
      case 'italic':
        host.onToggleItalic();
      case 'underline':
        host.onToggleUnderline();
      case 'left':
        host.onAlign(SheetAlign.left);
      case 'center':
        host.onAlign(SheetAlign.center);
      case 'right':
        host.onAlign(SheetAlign.right);
      case 'general':
        host.onNumberFormat(SheetNumberFormat.general);
      case 'number':
        host.onNumberFormat(SheetNumberFormat.number);
      case 'currency':
        host.onNumberFormat(SheetNumberFormat.currency);
      case 'percent':
        host.onNumberFormat(SheetNumberFormat.percent);
      case 'date':
        host.onNumberFormat(SheetNumberFormat.date);
      case 'text-color':
        final c = await _pickColor(context, selectionStyle.textColor);
        if (!context.mounted) return;
        host.onTextColor(_colourOrNull(c));
      case 'fill-color':
        final c = await _pickColor(context, selectionStyle.fillColor);
        if (!context.mounted) return;
        host.onFillColor(_colourOrNull(c));
    }
  }
}

/// The palette returns -1 for "no colour" and null for a dismissed sheet.
int? _colourOrNull(int? code) => code == null || code < 0 ? null : code;

/// The small palette offered for text and fill. These are the kit accents plus
/// the two neutrals, so nothing here invents a colour the design system does
/// not already have.
const List<int> _palette = [
  0xFFFFFFFF,
  0xFFB3FFFFFF,
  0xFF0A84FF,
  0xFF30D158,
  0xFFFF9F0A,
  0xFFFF453A,
  0xFFBF5AF2,
  0xFF64D2FF,
  0xFF14141E,
];

Future<int?> _pickColor(BuildContext context, int? current) {
  return showModalBottomSheet<int?>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (context) {
      return VGlass(
        material: VMaterial.modal,
        radius: VRadius.card,
        padding: const EdgeInsets.all(VSpace.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Colour', style: VType.headline()),
            const SizedBox(height: VSpace.md),
            Wrap(
              spacing: VSpace.sm,
              runSpacing: VSpace.sm,
              alignment: WrapAlignment.center,
              children: [
                for (final argb in _palette)
                  VPress(
                    onTap: () => Navigator.of(context).pop(argb),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(argb),
                        border: Border.all(
                          color: current == argb ? VColors.accentBlue : VColors.borderHeavy,
                          width: current == argb ? 2.4 : 0.8,
                        ),
                      ),
                    ),
                  ),
                VButton(label: 'None', dense: true, variant: VButtonVariant.ghost, onTap: () => Navigator.of(context).pop(-1)),
              ],
            ),
          ],
        ),
      );
    },
  );
}

class _MenuButton extends StatelessWidget {
  final String label;
  final void Function(Offset) onTap;

  const _MenuButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (context) => VPress(
        onTap: () {
          final box = context.findRenderObject() as RenderBox?;
          final origin = box == null ? Offset.zero : box.localToGlobal(Offset.zero);
          onTap(origin + Offset(0, box!.size.height));
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: VSpace.sm, vertical: 5),
          child: Text(label, style: VType.callout(weight: FontWeight.w600)),
        ),
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool enabled;
  final bool active;

  const _ToolButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    required this.enabled,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1.5),
      child: VCircleButton(
        icon: icon,
        tooltip: tooltip,
        size: 30,
        selected: active,
        onTap: enabled ? onTap : null,
      ),
    );
  }
}

class _AlignButton extends StatelessWidget {
  final IconData icon;
  final SheetAlign align;
  final SheetsToolbarHost host;
  final SheetAlign current;

  const _AlignButton({
    required this.icon,
    required this.align,
    required this.host,
    required this.current,
  });

  @override
  Widget build(BuildContext context) {
    return _ToolButton(
      icon: icon,
      tooltip: switch (align) {
        SheetAlign.left => 'Align left',
        SheetAlign.center => 'Align centre',
        SheetAlign.right => 'Align right',
        SheetAlign.general => 'Align',
      },
      onTap: () => host.onAlign(align),
      enabled: true,
      active: current == align,
    );
  }
}

class _NumberFormatButton extends StatelessWidget {
  final SheetsToolbarHost host;
  final SheetNumberFormat current;

  const _NumberFormatButton({required this.host, required this.current});

  static const Map<SheetNumberFormat, String> _labels = {
    SheetNumberFormat.general: 'General',
    SheetNumberFormat.number: 'Number',
    SheetNumberFormat.currency: 'Currency',
    SheetNumberFormat.percent: 'Percent',
    SheetNumberFormat.date: 'Date',
  };

  @override
  Widget build(BuildContext context) {
    return VPress(
      onTap: () async {
        final choice = await showMenu<SheetNumberFormat>(
          context: context,
          position: const RelativeRect.fromLTRB(80, 74, 80, 74),
          items: [
            for (final entry in _labels.entries)
              PopupMenuItem(value: entry.key, child: Text(entry.value)),
          ],
        );
        if (choice != null) host.onNumberFormat(choice);
      },
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: VSpace.sm),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: current == SheetNumberFormat.general ? VColors.fillCell : VColors.fillActive,
          borderRadius: BorderRadius.circular(VRadius.full),
          border: Border.all(color: VColors.borderLight, width: 0.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_labels[current] ?? 'General', style: VType.caption(color: VColors.textPrimary)),
            const SizedBox(width: 3),
            const Icon(Icons.arrow_drop_down_rounded, size: 15, color: VColors.textTertiary),
          ],
        ),
      ),
    );
  }
}

class _ColorButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final int? current;
  final ValueChanged<int?> onPick;
  final bool enabled;

  const _ColorButton({
    required this.tooltip,
    required this.icon,
    required this.current,
    required this.onPick,
    required this.enabled,
  });

  @override
  Widget build(BuildContext context) {
    return VPress(
      onTap: enabled
          ? () async {
              final code = await _pickColor(context, current);
              if (!context.mounted) return;
              onPick(_colourOrNull(code));
            }
          : null,
      child: Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        decoration: BoxDecoration(
          color: VColors.fillCell,
          shape: BoxShape.circle,
          border: Border.all(color: VColors.borderLight, width: 0.5),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 13, color: VColors.textSecondary),
            Container(
              height: 3,
              width: 16,
              decoration: BoxDecoration(
                color: current != null ? Color(current!) : VColors.borderHeavy,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VDivider extends StatelessWidget {
  const _VDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 20,
      margin: const EdgeInsets.symmetric(horizontal: VSpace.xs),
      color: VColors.borderLight,
    );
  }
}