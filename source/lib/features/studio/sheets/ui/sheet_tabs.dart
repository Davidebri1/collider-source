import 'package:flutter/material.dart';

import '../../../../core/vision/vision_kit.dart';
import '../model/workbook.dart';

/// Worksheet tabs along the bottom, with add / rename / delete.
class SheetsTabs extends StatelessWidget {
  final Workbook workbook;
  final int activeIndex;
  final void Function(int index) onSelect;
  final VoidCallback onAdd;
  final void Function(int index) onRename;
  final void Function(int index) onDelete;

  const SheetsTabs({
    super.key,
    required this.workbook,
    required this.activeIndex,
    required this.onSelect,
    required this.onAdd,
    required this.onRename,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 42,
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: VColors.borderLight, width: 0.5)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: VSpace.xs, vertical: VSpace.xxs),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  for (var i = 0; i < workbook.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: VSpace.xxs),
                      child: _Tab(
                        name: workbook.sheets[i].name,
                        active: i == activeIndex,
                        canDelete: workbook.length > 1,
                        onTap: () => onSelect(i),
                        onRename: () => onRename(i),
                        onDelete: () => onDelete(i),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: VSpace.xxs),
          VCircleButton(
            icon: Icons.add_rounded,
            tooltip: 'Add sheet',
            size: 28,
            onTap: onAdd,
          ),
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  final String name;
  final bool active;
  final bool canDelete;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  const _Tab({
    required this.name,
    required this.active,
    required this.canDelete,
    required this.onTap,
    required this.onRename,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return VPress(
      onTap: onTap,
      child: GestureDetector(
        onDoubleTap: onRename,
        onLongPress: canDelete ? onDelete : null,
        child: AnimatedContainer(
          duration: VMotion.fast,
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: VSpace.sm),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? VColors.fillActive : VColors.fillCell,
            borderRadius: BorderRadius.circular(VRadius.sm),
            border: Border.all(
              color: active ? VColors.borderHeavy : VColors.borderLight,
              width: 0.5,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 130),
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: VType.callout(
                    color: active ? VColors.textPrimary : VColors.textSecondary,
                    weight: active ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (canDelete) ...[
                const SizedBox(width: VSpace.xxs),
                VPress(
                  onTap: onDelete,
                  child: const Padding(
                    padding: EdgeInsets.all(2),
                    child: Icon(Icons.close_rounded, size: 12, color: VColors.textTertiary),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Prompts for a worksheet name, pre-filled with the current one.
Future<String?> promptForSheetName(BuildContext context, String initial) async {
  final controller = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (context) {
      return AlertDialog(
        backgroundColor: VColors.glassDark,
        title: Text('Rename sheet', style: VType.title2()),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 31,
          style: VType.body(),
          cursorColor: VColors.accentBlue,
          decoration: InputDecoration(
            isDense: true,
            counterStyle: VType.caption(),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          VButton(label: 'Cancel', dense: true, variant: VButtonVariant.ghost, onTap: () => Navigator.of(context).pop()),
          VButton(
            label: 'Rename',
            dense: true,
            variant: VButtonVariant.primary,
            onTap: () => Navigator.of(context).pop(controller.text),
          ),
        ],
      );
    },
  );
  controller.dispose();
  return result;
}