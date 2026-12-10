import 'package:flutter/material.dart';

import '../../../core/vision/vision_kit.dart';
import 'pdf_model.dart';

/// What the text-box editor hands back.
class PdfTextBoxDraft {
  final String text;
  final double fontSize;
  final PdfColorValue color;
  final bool bold;
  const PdfTextBoxDraft(this.text, this.fontSize, this.color, this.bold);
}

/// What the inline text-edit dialog hands back.
class PdfTextEditDraft {
  final String text;
  const PdfTextEditDraft(this.text);
}

/// The palette offered for text, highlight and ink. Deliberately the same list
/// in every editor so colour means the same thing everywhere in the module.
const _swatches = <int>[
  0xFF000000,
  0xFFD93025,
  0xFF1A73E8,
  0xFF188038,
  0xFFE37400,
  0xFFA142F4,
  0xFF0B8043,
  0xFF9AA0A6,
];

const _sizes = <double>[10, 12, 14, 18, 24, 32, 48];

/// A glass card sized like a pause menu, never full width.
class _SheetFrame extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final List<Widget> actions;

  const _SheetFrame({
    required this.title,
    required this.children,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width < 768 ? 340 : 400,
          ),
          child: Padding(
            padding: const EdgeInsets.all(VSpace.lg),
            child: VGlass(
              material: VMaterial.modal,
              radius: VRadius.lg,
              padding: const EdgeInsets.all(VSpace.md),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title, style: VType.title2()),
                  const SizedBox(height: VSpace.sm),
                  ...children,
                  if (actions.isNotEmpty) ...[
                    const SizedBox(height: VSpace.md),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: actions,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Edit or create a text box's content and typography.
Future<PdfTextBoxDraft?> showTextBoxEditor(
  BuildContext context, {
  String initialText = '',
  double initialSize = 14,
  PdfColorValue? initialColor,
  bool initialBold = false,
  required String title,
}) {
  final textController = TextEditingController(text: initialText);
  var size = initialSize;
  var color = initialColor ?? PdfColorValue.black;
  var bold = initialBold;

  return showDialog<PdfTextBoxDraft>(
    context: context,
    barrierColor: VOverlay.scrim,
    builder: (context) {
      return StatefulBuilder(
        builder: (context, setSheet) {
          return _SheetFrame(
            title: title,
            actions: [
              VButton(
                label: 'Cancel',
                variant: VButtonVariant.ghost,
                dense: true,
                onTap: () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: VSpace.xs),
              VButton(
                label: 'Add',
                variant: VButtonVariant.primary,
                dense: true,
                onTap: () => Navigator.of(context).pop(
                  PdfTextBoxDraft(textController.text, size, color, bold),
                ),
              ),
            ],
            children: [
              TextField(
                controller: textController,
                autofocus: true,
                maxLines: 5,
                minLines: 2,
                style: VType.body(),
                decoration: InputDecoration(
                  hintText: 'Type here',
                  hintStyle: VType.body(color: VColors.textTertiary),
                  filled: true,
                  fillColor: VColors.fillRecessed,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(VRadius.sm),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: VSpace.sm),
              _SizeRow(
                sizes: _sizes,
                selected: size,
                onSelect: (v) => setSheet(() => size = v),
              ),
              const SizedBox(height: VSpace.xs),
              _SwatchRow(
                swatches: _swatches,
                selected: color,
                onSelect: (v) => setSheet(() => color = v),
              ),
              const SizedBox(height: VSpace.xs),
              _BoldToggle(
                value: bold,
                onChanged: (v) => setSheet(() => bold = v),
              ),
            ],
          );
        },
      );
    },
  );
}

/// Edit text that came from a real selection in the page.
Future<PdfTextEditDraft?> showTextEditDialog(
  BuildContext context, {
  required String before,
  required String after,
}) {
  final controller = TextEditingController(text: after);
  return showDialog<PdfTextEditDraft>(
    context: context,
    barrierColor: VOverlay.scrim,
    builder: (context) {
      return _SheetFrame(
        title: 'Edit selected text',
        actions: [
          VButton(
            label: 'Cancel',
            variant: VButtonVariant.ghost,
            dense: true,
            onTap: () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: VSpace.xs),
          VButton(
            label: 'Apply',
            variant: VButtonVariant.primary,
            dense: true,
            onTap: () =>
                Navigator.of(context).pop(PdfTextEditDraft(controller.text)),
          ),
        ],
        children: [
          Text('Original: $before', style: VType.caption()),
          const SizedBox(height: VSpace.xs),
          TextField(
            controller: controller,
            autofocus: true,
            maxLines: 4,
            minLines: 2,
            style: VType.body(),
            decoration: InputDecoration(
              hintText: 'Replacement',
              hintStyle: VType.body(color: VColors.textTertiary),
              filled: true,
              fillColor: VColors.fillRecessed,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(VRadius.sm),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: VSpace.xs),
          Text(
            'The original span is covered with white and the new text is drawn in its place when you save.',
            style: VType.caption(),
          ),
        ],
      );
    },
  );
}

/// A one-field prompt, used for notes.
Future<String?> showNoteEditor(
  BuildContext context, {
  String initialText = '',
  required String title,
}) {
  final controller = TextEditingController(text: initialText);
  return showDialog<String>(
    context: context,
    barrierColor: VOverlay.scrim,
    builder: (context) {
      return _SheetFrame(
        title: title,
        actions: [
          VButton(
            label: 'Cancel',
            variant: VButtonVariant.ghost,
            dense: true,
            onTap: () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: VSpace.xs),
          VButton(
            label: 'Save',
            variant: VButtonVariant.primary,
            dense: true,
            onTap: () => Navigator.of(context).pop(controller.text),
          ),
        ],
        children: [
          TextField(
            controller: controller,
            autofocus: true,
            maxLines: 6,
            minLines: 3,
            style: VType.body(),
            decoration: InputDecoration(
              hintText: 'Your note',
              hintStyle: VType.body(color: VColors.textTertiary),
              filled: true,
              fillColor: VColors.fillRecessed,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(VRadius.sm),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// Page-by-page note list.
Future<void> showNotesPanel(
  BuildContext context, {
  required int pageNumber,
  required List<PdfNote> notes,
  required void Function(String text) onAdd,
  required void Function(String id, String text) onEdit,
  required void Function(String id) onDelete,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: VOverlay.scrim,
    builder: (context) {
      return _SheetFrame(
        title: 'Notes on page $pageNumber',
        actions: [
          VButton(
            label: 'Close',
            variant: VButtonVariant.ghost,
            dense: true,
            onTap: () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: VSpace.xs),
          VButton(
            label: 'Add note',
            variant: VButtonVariant.primary,
            dense: true,
            onTap: () async {
              final text = await showNoteEditor(context, title: 'New note');
              if (text != null && text.trim().isNotEmpty) {
                onAdd(text);
                if (context.mounted) Navigator.of(context).pop();
              }
            },
          ),
        ],
        children: [
          if (notes.isEmpty)
            Text('No notes on this page yet.', style: VType.footnote())
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: notes.length,
                separatorBuilder: (_, __) => const SizedBox(height: VSpace.xxs),
                itemBuilder: (context, i) {
                  final note = notes[i];
                  return Container(
                    padding: const EdgeInsets.all(VSpace.xs),
                    decoration: BoxDecoration(
                      color: VColors.fillCell,
                      borderRadius: BorderRadius.circular(VRadius.sm),
                      border: Border(
                        left: BorderSide(
                          color: Color(note.color.argb),
                          width: 3,
                        ),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: Text(note.text, style: VType.callout())),
                        VCircleButton(
                          icon: Icons.edit_rounded,
                          size: 28,
                          onTap: () async {
                            final next = await showNoteEditor(
                              context,
                              initialText: note.text,
                              title: 'Edit note',
                            );
                            if (next != null && next.trim().isNotEmpty) {
                              onEdit(note.id, next);
                              if (context.mounted) Navigator.of(context).pop();
                            }
                          },
                        ),
                        VCircleButton(
                          icon: Icons.close_rounded,
                          size: 28,
                          onTap: () => onDelete(note.id),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      );
    },
  );
}

/// Jump to a page by number.
Future<int?> showJumpToPage(
  BuildContext context, {
  required int pageCount,
  required int current,
}) {
  final controller = TextEditingController(text: '$current');
  return showDialog<int>(
    context: context,
    barrierColor: VOverlay.scrim,
    builder: (context) {
      return _SheetFrame(
        title: 'Go to page',
        actions: [
          VButton(
            label: 'Cancel',
            variant: VButtonVariant.ghost,
            dense: true,
            onTap: () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: VSpace.xs),
          VButton(
            label: 'Go',
            variant: VButtonVariant.primary,
            dense: true,
            onTap: () {
              final v = int.tryParse(controller.text.trim());
              if (v != null) Navigator.of(context).pop(v);
            },
          ),
        ],
        children: [
          TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            style: VType.body(),
            decoration: InputDecoration(
              hintText: '1 - $pageCount',
              hintStyle: VType.body(color: VColors.textTertiary),
              filled: true,
              fillColor: VColors.fillRecessed,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(VRadius.sm),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// Ask for a page range, used by split and extract.
class PdfPageRange {
  final int from;
  final int to;
  const PdfPageRange(this.from, this.to);
}

Future<PdfPageRange?> showPageRangeDialog(
  BuildContext context, {
  required String title,
  required int pageCount,
}) {
  final fromC = TextEditingController(text: '1');
  final toC = TextEditingController(text: '$pageCount');
  return showDialog<PdfPageRange>(
    context: context,
    barrierColor: VOverlay.scrim,
    builder: (context) {
      return _SheetFrame(
        title: title,
        actions: [
          VButton(
            label: 'Cancel',
            variant: VButtonVariant.ghost,
            dense: true,
            onTap: () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: VSpace.xs),
          VButton(
            label: 'Create',
            variant: VButtonVariant.primary,
            dense: true,
            onTap: () {
              final a = int.tryParse(fromC.text.trim());
              final b = int.tryParse(toC.text.trim());
              if (a == null || b == null) return;
              if (a < 1 || b < 1 || a > pageCount || b > pageCount || a > b) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('That range is outside the document.')),
                );
                return;
              }
              Navigator.of(context).pop(PdfPageRange(a, b));
            },
          ),
        ],
        children: [
          Row(
            children: [
              Expanded(child: _NumberField(controller: fromC, label: 'From')),
              const SizedBox(width: VSpace.xs),
              Expanded(child: _NumberField(controller: toC, label: 'To')),
            ],
          ),
          const SizedBox(height: VSpace.xs),
          Text('Page numbers are 1 to $pageCount.', style: VType.caption()),
        ],
      );
    },
  );
}

/// A determinate progress row for OCR / save.
class PdfProgressRow extends StatelessWidget {
  final String label;
  final int done;
  final int total;

  const PdfProgressRow({
    super.key,
    required this.label,
    required this.done,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    final t = total <= 0 ? 0.0 : (done / total).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: VType.callout())),
            Text('$done / $total', style: VType.caption()),
          ],
        ),
        const SizedBox(height: VSpace.xxs),
        ClipRRect(
          borderRadius: BorderRadius.circular(VRadius.full),
          child: LinearProgressIndicator(
            value: t,
            minHeight: 4,
            backgroundColor: VColors.fillCell,
            valueColor: const AlwaysStoppedAnimation(VColors.accentBlue),
          ),
        ),
      ],
    );
  }
}

class _NumberField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  const _NumberField({required this.controller, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: VType.caption()),
        const SizedBox(height: VSpace.xxs),
        TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          style: VType.body(),
          decoration: InputDecoration(
            filled: true,
            fillColor: VColors.fillRecessed,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(VRadius.sm),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ],
    );
  }
}

class _SizeRow extends StatelessWidget {
  final List<double> sizes;
  final double selected;
  final ValueChanged<double> onSelect;

  const _SizeRow({
    required this.sizes,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: VSpace.xxs,
      runSpacing: VSpace.xxs,
      children: [
        for (final s in sizes)
          VChip(
            label: '${s.toInt()}',
            selected: s == selected,
            onTap: () => onSelect(s),
          ),
      ],
    );
  }
}

class _SwatchRow extends StatelessWidget {
  final List<int> swatches;
  final PdfColorValue selected;
  final ValueChanged<PdfColorValue> onSelect;

  const _SwatchRow({
    required this.swatches,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: VSpace.xs,
      runSpacing: VSpace.xs,
      children: [
        for (final argb in swatches)
          VPress(
            onTap: () => onSelect(PdfColorValue(argb)),
            child: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: Color(argb),
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected.argb == argb
                      ? VColors.textPrimary
                      : VColors.borderLight,
                  width: selected.argb == argb ? 2 : 1,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _BoldToggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const _BoldToggle({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return VPress(
      onTap: () => onChanged(!value),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            value ? Icons.check_circle_rounded : Icons.circle_outlined,
            size: 18,
            color: value ? VColors.accentBlue : VColors.textTertiary,
          ),
          const SizedBox(width: VSpace.xxs),
          Text('Bold', style: VType.callout()),
        ],
      ),
    );
  }
}
