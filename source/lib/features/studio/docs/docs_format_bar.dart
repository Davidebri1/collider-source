import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';

import '../../../core/vision/vision_kit.dart';
import 'docs_ui.dart';

/// Writer's formatting bar.
///
/// Built by hand rather than with `QuillSimpleToolbar` for two reasons. Quill's
/// own toolbar reads its labels from `FlutterQuillLocalizations`, and Collider
/// does not register that delegate, so every stock button would throw on its
/// tooltip; and the bar has to look like the rest of Studio, which means the V
/// tokens rather than Material's. The engine underneath is still Quill's —
/// these buttons only call `formatSelection`, `indentSelection`, `undo` and
/// `redo`, exactly as the stock ones do.
class DocsFormatBar extends StatefulWidget {
  const DocsFormatBar({
    super.key,
    required this.controller,
    required this.onPickImage,
    required this.onTakePhoto,
    required this.onInsertTable,
  });

  final QuillController controller;
  final VoidCallback onPickImage;
  final VoidCallback onTakePhoto;
  final VoidCallback onInsertTable;

  @override
  State<DocsFormatBar> createState() => _DocsFormatBarState();
}

/// A Delta carries a colour as a hex string, so both directions are needed:
/// the swatch under the button and the value written into the document.
Color _fromHex(String hex) =>
    Color(int.parse('FF${hex.replaceFirst('#', '')}', radix: 16));

class _DocsFormatBarState extends State<DocsFormatBar> {
  QuillController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.addListener(_refresh);
  }

  @override
  void didUpdateWidget(covariant DocsFormatBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, _c)) {
      oldWidget.controller.removeListener(_refresh);
      _c.addListener(_refresh);
    }
  }

  @override
  void dispose() {
    _c.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  /// The selection can briefly be invalid (right after a document swap), and a
  /// toolbar must never be the thing that crashes the editor.
  Style? get _style {
    try {
      return _c.getSelectionStyle();
    } catch (_) {
      return null;
    }
  }

  bool _isOn(Attribute a) => _style?.attributes[a.key]?.value == a.value;

  void _toggle(Attribute a) =>
      _c.formatSelection(_isOn(a) ? Attribute.clone(a, null) : a);

  void _set(String key, AttributeScope scope, Object? value) =>
      _c.formatSelection(Attribute(key, scope, value));

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: VColors.borderLight, width: 0.5),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(
          horizontal: VSpace.sm,
          vertical: VSpace.xs,
        ),
        child: Row(
          children: [
            _FmtButton(
              icon: Icons.undo_rounded,
              tooltip: 'Undo',
              onTap: _c.hasUndo ? _c.undo : null,
            ),
            _FmtButton(
              icon: Icons.redo_rounded,
              tooltip: 'Redo',
              onTap: _c.hasRedo ? _c.redo : null,
            ),
            const _GroupDivider(),

            _FmtMenu(
              tooltip: 'Paragraph style',
              icon: Icons.title_rounded,
              label: _headerLabel(),
              onTap: _pickHeader,
            ),
            _FmtMenu(
              tooltip: 'Font size',
              icon: Icons.format_size_rounded,
              label: _sizeLabel(),
              onTap: _pickSize,
            ),
            _FmtMenu(
              tooltip: 'Font family',
              icon: Icons.font_download_rounded,
              label: _fontLabel(),
              onTap: _pickFont,
            ),
            const _GroupDivider(),

            _FmtButton(
              glyph: 'B',
              bold: true,
              tooltip: 'Bold',
              onTap: () => _toggle(Attribute.bold),
              active: _isOn(Attribute.bold),
            ),
            _FmtButton(
              glyph: 'I',
              italic: true,
              tooltip: 'Italic',
              onTap: () => _toggle(Attribute.italic),
              active: _isOn(Attribute.italic),
            ),
            _FmtButton(
              glyph: 'U',
              underline: true,
              tooltip: 'Underline',
              onTap: () => _toggle(Attribute.underline),
              active: _isOn(Attribute.underline),
            ),
            _FmtButton(
              glyph: 'S',
              strike: true,
              tooltip: 'Strikethrough',
              onTap: () => _toggle(Attribute.strikeThrough),
              active: _isOn(Attribute.strikeThrough),
            ),
            _FmtButton(
              icon: Icons.text_fields_rounded,
              tooltip: 'Text colour',
              onTap: _pickTextColor,
              swatch: _style?.attributes[Attribute.color.key]?.value
                  ?.toString(),
            ),
            _FmtButton(
              icon: Icons.border_color_rounded,
              tooltip: 'Highlight colour',
              onTap: _pickHighlight,
              swatch: _style?.attributes[Attribute.background.key]?.value
                  ?.toString(),
            ),
            const _GroupDivider(),

            _FmtButton(
              icon: Icons.format_list_bulleted_rounded,
              tooltip: 'Bullet list',
              active: _isOn(Attribute.ul),
              onTap: () => _toggle(Attribute.ul),
            ),
            _FmtButton(
              icon: Icons.format_list_numbered_rounded,
              tooltip: 'Numbered list',
              active: _isOn(Attribute.ol),
              onTap: () => _toggle(Attribute.ol),
            ),
            _FmtButton(
              icon: Icons.checklist_rounded,
              tooltip: 'Checklist',
              active: _isOn(Attribute.unchecked),
              onTap: () => _toggle(
                _isOn(Attribute.checked)
                    ? Attribute.unchecked
                    : Attribute.checked,
              ),
            ),
            _FmtButton(
              icon: Icons.format_quote_rounded,
              tooltip: 'Blockquote',
              active: _isOn(Attribute.blockQuote),
              onTap: () => _toggle(Attribute.blockQuote),
            ),
            _FmtButton(
              icon: Icons.code_rounded,
              tooltip: 'Code block',
              active: _isOn(Attribute.codeBlock),
              onTap: () => _toggle(Attribute.codeBlock),
            ),
            const _GroupDivider(),

            _FmtButton(
              icon: Icons.format_align_left_rounded,
              tooltip: 'Align left',
              active: _isOn(Attribute.leftAlignment),
              onTap: () => _toggle(Attribute.leftAlignment),
            ),
            _FmtButton(
              icon: Icons.format_align_center_rounded,
              tooltip: 'Align centre',
              active: _isOn(Attribute.centerAlignment),
              onTap: () => _toggle(Attribute.centerAlignment),
            ),
            _FmtButton(
              icon: Icons.format_align_right_rounded,
              tooltip: 'Align right',
              active: _isOn(Attribute.rightAlignment),
              onTap: () => _toggle(Attribute.rightAlignment),
            ),
            _FmtButton(
              icon: Icons.format_align_justify_rounded,
              tooltip: 'Justify',
              active: _isOn(Attribute.justifyAlignment),
              onTap: () => _toggle(Attribute.justifyAlignment),
            ),
            _FmtButton(
              icon: Icons.format_indent_increase_rounded,
              tooltip: 'Indent',
              onTap: () => _c.indentSelection(true),
            ),
            _FmtButton(
              icon: Icons.format_indent_decrease_rounded,
              tooltip: 'Outdent',
              onTap: () => _c.indentSelection(false),
            ),
            _FmtButton(
              icon: Icons.format_clear_rounded,
              tooltip: 'Clear formatting',
              onTap: _clearFormat,
            ),
            const _GroupDivider(),

            _FmtButton(
              icon: Icons.image_rounded,
              tooltip: 'Image from gallery',
              onTap: widget.onPickImage,
            ),
            _FmtButton(
              icon: Icons.photo_camera_rounded,
              tooltip: 'Photo',
              onTap: widget.onTakePhoto,
            ),
            _FmtButton(
              icon: Icons.table_chart_rounded,
              tooltip: 'Insert table',
              onTap: widget.onInsertTable,
            ),
          ],
        ),
      ),
    );
  }

  void _clearFormat() {
    try {
      final seen = <Attribute>{};
      for (final style in _c.getAllSelectionStyles()) {
        seen.addAll(style.attributes.values);
      }
      for (final a in seen) {
        _c.formatSelection(Attribute.clone(a, null));
      }
    } catch (_) {
      // Nothing selected, or the selection was mid-flight. Nothing to clear.
    }
  }

  // ---- labels for the three dropdowns ----

  String _headerLabel() {
    final v = _style?.attributes[Attribute.header.key]?.value;
    return v == null ? 'Body' : 'H$v';
  }

  String _sizeLabel() =>
      _style?.attributes[Attribute.size.key]?.value?.toString() ?? '16';

  String _fontLabel() {
    final v = _style?.attributes[Attribute.font.key]?.value;
    if (v == null) return 'Font';
    final s = v.toString();
    return s.length > 10 ? '${s.substring(0, 9)}…' : s;
  }

  Future<void> _pickHeader() async {
    final value = await _sheet(
      title: 'Paragraph style',
      items: const [
        (null, 'Body text'),
        ('1', 'Heading 1'),
        ('2', 'Heading 2'),
        ('3', 'Heading 3'),
      ],
      selected: _style?.attributes[Attribute.header.key]?.value?.toString(),
    );
    if (value.didPick) {
      _set(Attribute.header.key, AttributeScope.block, value.value);
    }
  }

  Future<void> _pickSize() async {
    final value = await _sheet(
      title: 'Font size',
      items: const [
        ('10', '10'),
        ('11', '11'),
        ('12', '12'),
        ('14', '14'),
        ('16', '16'),
        ('18', '18'),
        ('20', '20'),
        ('24', '24'),
        ('28', '28'),
        ('32', '32'),
        ('48', '48'),
      ],
      selected: _style?.attributes[Attribute.size.key]?.value?.toString(),
    );
    if (value.didPick) {
      _set(Attribute.size.key, AttributeScope.inline, value.value);
    }
  }

  Future<void> _pickFont() async {
    final value = await _sheet(
      title: 'Font family',
      items: const [
        (null, 'System'),
        ('Instrument Sans', 'Instrument Sans'),
        ('Georgia', 'Georgia'),
        ('Palatino', 'Palatino'),
        ('Times New Roman', 'Times'),
        ('Courier New', 'Courier New'),
        ('Consolas', 'Consolas'),
      ],
      selected: _style?.attributes[Attribute.font.key]?.value?.toString(),
    );
    if (value.didPick) {
      _set(Attribute.font.key, AttributeScope.inline, value.value);
    }
  }

  Future<void> _pickTextColor() =>
      _pickColor(Attribute.color.key, 'Text colour', const [
        '#FFFFFF',
        '#111111',
        '#FF453A',
        '#FF9F0A',
        '#B98900',
        '#30D158',
        '#64D2FF',
        '#0A84FF',
        '#BF5AF2',
        '#E56FA0',
        '#8A8A8E',
      ]);

  Future<void> _pickHighlight() =>
      _pickColor(Attribute.background.key, 'Highlight', const [
        'none',
        '#FFF3A0',
        '#BFF3C4',
        '#BFE4FF',
        '#FFD3E4',
        '#E6D6FF',
        '#FFE0B3',
      ]);

  Future<void> _pickColor(
    String key,
    String title,
    List<String> palette,
  ) async {
    final picked = await showDocsSheet<String>(
      context: context,
      maxWidth: 260,
      child: DocsSheet(
        title: title,
        child: Wrap(
          spacing: VSpace.xs,
          runSpacing: VSpace.xs,
          children: [
            for (final c in palette)
              VPress(
                tooltip: c == 'none' ? 'None' : c,
                onTap: () => Navigator.of(context).pop(c),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: c == 'none' ? VColors.fillCell : _fromHex(c),
                    borderRadius: BorderRadius.circular(VRadius.sm),
                    border: Border.all(color: VColors.borderLight, width: 0.5),
                  ),
                  child: c == 'none'
                      ? const Icon(
                          Icons.block_rounded,
                          size: 14,
                          color: VColors.textSecondary,
                        )
                      : null,
                ),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    _set(
      key,
      AttributeScope.inline,
      picked == 'none' ? null : picked.toUpperCase(),
    );
  }

  /// Shared dropdown plumbing: one sheet, one selected row. An empty string
  /// means "explicitly no value" (Body text / System); null means dismissed.
  Future<({bool didPick, String? value})> _sheet({
    required String title,
    required List<(String?, String)> items,
    String? selected,
  }) async {
    final result = await showDocsSheet<String>(
      context: context,
      child: DocsSheet(
        title: title,
        child: Column(
          children: [
            for (final (value, label) in items)
              Padding(
                padding: const EdgeInsets.only(bottom: VSpace.xs),
                child: DocsMenuRow(
                  title: label,
                  onTap: () => Navigator.of(context).pop(value ?? ''),
                  trailing: selected != null && selected == value
                      ? const Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: VColors.accentBlue,
                        )
                      : null,
                ),
              ),
          ],
        ),
      ),
    );
    return result == null
        ? (didPick: false, value: null)
        : (didPick: true, value: result.isEmpty ? null : result);
  }
}

class _GroupDivider extends StatelessWidget {
  const _GroupDivider();

  @override
  Widget build(BuildContext context) => Container(
    width: 0.5,
    height: 18,
    margin: const EdgeInsets.symmetric(horizontal: VSpace.xs),
    color: VColors.borderLight,
  );
}

/// Capsule toolbar button. Icons and letter glyphs share one shape so the bar
/// has a single rhythm instead of two.
class _FmtButton extends StatelessWidget {
  const _FmtButton({
    this.icon,
    this.glyph,
    this.tooltip,
    this.onTap,
    this.active = false,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strike = false,
    this.swatch,
  }) : assert(
         icon != null || glyph != null,
         'a button needs an icon or a glyph',
       );

  final IconData? icon;
  final String? glyph;
  final String? tooltip;
  final VoidCallback? onTap;
  final bool active;
  final bool bold;
  final bool italic;
  final bool underline;
  final bool strike;
  final String? swatch;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final Widget content;
    if (glyph != null) {
      content = Text(
        glyph!,
        style:
            VType.callout(
              color: active ? VColors.textPrimary : VColors.textSecondary,
              weight: bold ? FontWeight.w700 : FontWeight.w600,
            ).copyWith(
              fontStyle: italic ? FontStyle.italic : FontStyle.normal,
              decoration: TextDecoration.combine([
                if (underline) TextDecoration.underline,
                if (strike) TextDecoration.lineThrough,
              ]),
            ),
      );
    } else if (swatch != null) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 15,
            color: active ? VColors.textPrimary : VColors.textSecondary,
          ),
          const SizedBox(height: 2),
          Container(
            width: 14,
            height: 2.5,
            decoration: BoxDecoration(
              color: swatch!.startsWith('#')
                  ? _fromHex(swatch!)
                  : VColors.accentBlue,
              borderRadius: BorderRadius.circular(1),
            ),
          ),
        ],
      );
    } else {
      content = Icon(
        icon,
        size: 15,
        color: active ? VColors.textPrimary : VColors.textSecondary,
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1.5),
      child: VPress(
        onTap: onTap,
        tooltip: tooltip,
        child: AnimatedContainer(
          duration: VMotion.fast,
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: VSpace.xs),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? VColors.fillActive : Colors.transparent,
            borderRadius: BorderRadius.circular(VRadius.sm),
            border: Border.all(
              color: active ? VColors.borderHeavy : Colors.transparent,
              width: 0.5,
            ),
          ),
          child: Opacity(opacity: enabled ? 1 : 0.35, child: content),
        ),
      ),
    );
  }
}

/// Dropdown that shows its current value, so a paragraph style or font size is
/// readable without opening anything.
class _FmtMenu extends StatelessWidget {
  const _FmtMenu({
    required this.tooltip,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1.5),
      child: VPress(
        onTap: onTap,
        tooltip: tooltip,
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: VSpace.xs),
          decoration: BoxDecoration(
            color: VColors.fillCell,
            borderRadius: BorderRadius.circular(VRadius.sm),
            border: Border.all(color: VColors.borderLight, width: 0.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: VColors.textSecondary),
              const SizedBox(width: VSpace.xxs),
              Text(
                label,
                style: VType.callout(
                  color: VColors.textPrimary,
                  weight: FontWeight.w500,
                ).copyWith(fontSize: VType.xs),
              ),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 13,
                color: VColors.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
