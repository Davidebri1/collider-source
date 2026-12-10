import 'package:flutter/material.dart';

import '../../../core/vision/vision_kit.dart';

/// The module's own overlay shell.
///
/// Studio's other surfaces are glass on the wallpaper, so a menu here has to
/// read the same way: a hugging card with a light scrim, never a full-width
/// sheet or a Material dialog with a white slab behind it.
Future<T?> showDocsSheet<T>({
  required BuildContext context,
  required Widget child,
  double maxWidth = 320,
}) {
  return showDialog<T>(
    context: context,
    barrierColor: VOverlay.scrim,
    builder: (context) => Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: VSpace.xl,
        vertical: VSpace.xxl,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxWidth,
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: child,
      ),
    ),
  );
}

/// Glass panel with a heading, a close affordance and a scrolling body.
class DocsSheet extends StatelessWidget {
  const DocsSheet({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.footer,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return VGlass(
      material: VMaterial.modal,
      radius: VRadius.lg,
      padding: const EdgeInsets.all(VSpace.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: VType.title2()),
                    if (subtitle != null) ...[
                      const SizedBox(height: VSpace.xxs),
                      Text(subtitle!, style: VType.caption()),
                    ],
                  ],
                ),
              ),
              VCircleButton(
                icon: Icons.close_rounded,
                size: 28,
                tooltip: 'Close',
                onTap: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
          const SizedBox(height: VSpace.sm),
          Flexible(child: SingleChildScrollView(child: child)),
          if (footer != null) ...[const SizedBox(height: VSpace.sm), footer!],
        ],
      ),
    );
  }
}

/// One row inside a [DocsSheet]: icon, label, optional trailing control.
class DocsMenuRow extends StatelessWidget {
  const DocsMenuRow({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.trailing,
    this.onTap,
    this.destructive = false,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? VColors.accentRed : VColors.textPrimary;
    return VPress(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(
          horizontal: VSpace.sm,
          vertical: VSpace.xs,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(VRadius.sm),
          color: VColors.fillCell,
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 17,
                color: destructive ? VColors.accentRed : VColors.textSecondary,
              ),
              const SizedBox(width: VSpace.sm),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: VType.callout(color: color, weight: FontWeight.w500),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, style: VType.caption()),
                  ],
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}

/// Transient, non-blocking feedback. Errors in Studio are never a dialog: a
/// snack bar sits under the app without stealing the keyboard.
void docsToast(BuildContext context, String message, {bool isError = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: VType.callout(color: VColors.textPrimary),
        ),
        backgroundColor: isError
            ? VColors.accentRed.withValues(alpha: 0.92)
            : VColors.glassDarkHeavy,
        behavior: SnackBarBehavior.floating,
        duration: Duration(milliseconds: isError ? 5000 : 2600),
      ),
    );
}
