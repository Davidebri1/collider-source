import 'package:flutter/material.dart';

import '../../../../core/vision/vision_kit.dart';

/// The module's empty state. Sheets must offer its own "Open file"
/// affordance, so this never defers to the Studio container.
class SheetsEmptyState extends StatelessWidget {
  final Future<void> Function() onOpen;
  final VoidCallback onNew;
  final String? busyMessage;

  const SheetsEmptyState({
    super.key,
    required this.onOpen,
    required this.onNew,
    this.busyMessage,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: VGlass(
            material: VMaterial.prompt,
            radius: VRadius.card,
            padding: const EdgeInsets.all(VSpace.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 62,
                  height: 62,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF6EE7B7), Color(0xFF047857)],
                    ),
                  ),
                  child: const Icon(Icons.grid_on_rounded, color: Colors.white, size: 30),
                ),
                const SizedBox(height: VSpace.lg),
                Text('Open or create a spreadsheet', style: VType.title2(), textAlign: TextAlign.center),
                const SizedBox(height: VSpace.xs),
                Text(
                  'Build a workbook with formulas, or open an .xlsx or .csv to keep working on it.',
                  style: VType.footnote(),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: VSpace.lg),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: VSpace.sm,
                  runSpacing: VSpace.sm,
                  children: [
                    VButton(
                      label: 'Open file',
                      icon: Icons.folder_open_rounded,
                      variant: VButtonVariant.primary,
                      onTap: () => onOpen(),
                    ),
                    VButton(
                      label: 'New spreadsheet',
                      icon: Icons.add_rounded,
                      onTap: onNew,
                    ),
                  ],
                ),
                if (busyMessage != null) ...[
                  const SizedBox(height: VSpace.md),
                  Text(busyMessage!, style: VType.caption()),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown while a large workbook is being decoded.
class SheetsBusyOverlay extends StatelessWidget {
  final String message;

  const SheetsBusyOverlay({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: ColoredBox(
        color: VOverlay.scrim,
        child: Center(
          child: VGlass(
            material: VMaterial.modal,
            radius: VRadius.card,
            padding: const EdgeInsets.symmetric(horizontal: VSpace.xl, vertical: VSpace.lg),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: VColors.accentGreen),
                ),
                const SizedBox(width: VSpace.md),
                Text(message, style: VType.body()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}