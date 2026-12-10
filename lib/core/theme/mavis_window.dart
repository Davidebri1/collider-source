import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import 'mavis_controls.dart';
import 'mavis_theme.dart';

/// A window in the room, never the room.
///
/// Every app that opens inside Mavis (Docs, the Smart Gen hub, the Gallery)
/// is one of these: a centred glass window with a header, sized so the
/// wallpaper stays visible on all four sides. Nothing here is full width or
/// full height.
class MavisWindow extends StatelessWidget {
  const MavisWindow({
    super.key,
    required this.title,
    required this.child,
    required this.onClose,
    this.subtitle,
    this.leading,
    this.actions = const <Widget>[],
    this.maxWidth = 980,
    this.maxHeight = 760,
    this.heightFactor = 0.78,
    this.widthFactor = 0.86,
    this.padding,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final VoidCallback onClose;
  final Widget? leading;
  final List<Widget> actions;
  final double maxWidth;
  final double maxHeight;
  final double heightFactor;
  final double widthFactor;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final t = context.mavis;
    final size = MediaQuery.sizeOf(context);
    final w = (size.width * widthFactor).clamp(300.0, maxWidth);
    final h = (size.height * heightFactor).clamp(360.0, maxHeight);

    return Center(
      child: SizedBox(
        width: w,
        height: h,
        child: MavisGlassPanel(
          radius: 28,
          tint: t.glass,
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(t.spaceMd, t.spaceSm, t.spaceSm, t.spaceSm),
                child: Row(
                  children: [
                    if (leading != null) ...[leading!, SizedBox(width: t.spaceXs)],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.headline),
                          if (subtitle != null)
                            Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.caption.copyWith(color: t.textMuted)),
                        ],
                      ),
                    ),
                    for (final a in actions) ...[SizedBox(width: t.spaceXs), a],
                    SizedBox(width: t.spaceXs),
                    MavisGlassIconButton(icon: Icons.close_rounded, tooltip: 'Close', onPressed: onClose),
                  ],
                ),
              ),
              Container(height: 0.5, color: t.hairline),
              Expanded(child: Padding(padding: padding ?? EdgeInsets.all(t.spaceMd), child: child)),
            ],
          ),
        ),
      ),
    ).animate().fadeIn(duration: MavisMotion.base, curve: MavisMotion.glide).scaleXY(begin: 0.975, duration: MavisMotion.base, curve: MavisMotion.glide);
  }
}

/// Section label used inside windows.
class MavisSectionLabel extends StatelessWidget {
  const MavisSectionLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = context.mavis;
    return Padding(
      padding: EdgeInsets.only(bottom: t.spaceXs),
      child: Row(
        children: [
          Text(text, style: t.caption.copyWith(color: t.textMuted, fontWeight: FontWeight.w600)),
          const Spacer(),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
