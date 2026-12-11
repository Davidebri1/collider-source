import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../vision/vision_kit.dart';
import 'mavis_theme.dart';
import './app_blur.dart';

/// Glass + Cupertino, meshed.
///
/// The rule the app follows: Cupertino supplies *behaviour* (springs, sheets,
/// pickers, selection), glass supplies *material*. A Cupertino control is
/// never painted with a flat colour fill; it sits on [MavisGlassPanel] or
/// takes a tinted, depth-carrying gradient. That is why there is no flat blue
/// button anywhere in here.
class MavisGlassPanel extends StatelessWidget {
  const MavisGlassPanel({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.radius,
    this.tint,
    this.tintTop,
    this.blurSigma,
    this.shadow,
    this.rim,
    this.width,
    this.height,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double? radius;
  final Color? tint;
  final Color? tintTop;
  final double? blurSigma;
  final List<BoxShadow>? shadow;
  final Color? rim;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final t = context.mavis;
    final r = BorderRadius.circular(radius ?? t.radiusLg);
    final base = tint ?? t.glass;
    final top = tintTop ?? Color.lerp(base, Colors.white, 0.07) ?? base;
    final sigma = blurSigma ?? t.blurMedium;

    final body = Container(
      width: width,
      height: height,
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: r,
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, base]),
        border: Border.all(color: rim ?? t.hairline, width: 0.5),
      ),
      child: child,
    );

    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: r, boxShadow: shadow ?? VElev.e12),
      child: ClipRRect(
        borderRadius: r,
        child: Stack(
          // passthrough, not the default loose: with loose the glass body
          // shrink-wraps to its child while the clip and the shadow span the
          // whole panel, which paints a black band beside the glass.
          fit: StackFit.passthrough,
          children: [
            BackdropFilter(filter: AppBlur.filter(sigmaX: sigma, sigmaY: sigma), child: body),
            // Lit top edge: the specular line that makes glass read as glass.
            Positioned(
              left: r.topLeft.x,
              right: r.topRight.x,
              top: 0,
              child: IgnorePointer(
                child: Container(
                  height: 1.2,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 0.34), Colors.white.withValues(alpha: 0)],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum MavisButtonTone { neutral, prominent, destructive, plain }

/// The button. Replaces the flat blue Cupertino button everywhere: a tinted
/// gradient body, a hairline rim, a lit top edge and press physics.
class MavisGlassButton extends StatelessWidget {
  const MavisGlassButton({
    super.key,
    this.label,
    this.icon,
    this.onPressed,
    this.tone = MavisButtonTone.neutral,
    this.compact = false,
    this.busy = false,
    this.radius,
    this.padding,
    this.expand = false,
  });

  final String? label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final MavisButtonTone tone;
  final bool compact;
  final bool busy;
  final double? radius;
  final EdgeInsetsGeometry? padding;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final t = context.mavis;
    final enabled = onPressed != null && !busy;
    final (Color body, Color rim, Color fg) = switch (tone) {
      MavisButtonTone.prominent => (t.accent.withValues(alpha: 0.30), t.accent.withValues(alpha: 0.65), Colors.white),
      MavisButtonTone.destructive => (t.danger.withValues(alpha: 0.26), t.danger.withValues(alpha: 0.6), Colors.white),
      MavisButtonTone.plain => (t.fill, t.hairline, t.textSecondary),
      MavisButtonTone.neutral => (t.fillActive, t.rim, t.textPrimary),
    };

    final pad = padding ??
        (compact
            ? EdgeInsets.symmetric(horizontal: t.spaceSm, vertical: t.spaceXs)
            : EdgeInsets.symmetric(horizontal: t.spaceMd, vertical: t.spaceSm));

    Widget content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (busy)
          Padding(
            padding: EdgeInsets.only(right: label == null ? 0 : t.spaceXs),
            child: MavisActivity(radius: compact ? 7 : 9, color: fg),
          )
        else if (icon != null)
          Padding(
            padding: EdgeInsets.only(right: label == null ? 0 : t.spaceXs),
            child: Icon(icon, size: compact ? 15 : 17, color: enabled ? fg : t.textMuted),
          ),
        if (label != null)
          Flexible(
            child: Text(
              label!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.callout.copyWith(color: enabled ? fg : t.textMuted, fontWeight: FontWeight.w600),
            ),
          ),
      ],
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: VPress(
        onTap: enabled ? onPressed : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.55,
          child: MavisGlassPanel(
            padding: pad,
            radius: radius ?? (compact ? t.radiusSm + 2 : t.radiusMd),
            tint: body,
            tintTop: Color.lerp(body, Colors.white, 0.10),
            rim: rim,
            blurSigma: t.blurLight,
            shadow: VElev.e2,
            child: content,
          ),
        ),
      ),
    );
  }
}

/// Glass circle icon button for window chrome (close, back, more).
class MavisGlassIconButton extends StatelessWidget {
  const MavisGlassIconButton({super.key, required this.icon, this.onPressed, this.size = 32, this.tooltip, this.tone = MavisButtonTone.neutral});

  final IconData icon;
  final VoidCallback? onPressed;
  final double size;
  final String? tooltip;
  final MavisButtonTone tone;

  @override
  Widget build(BuildContext context) {
    final t = context.mavis;
    final body = switch (tone) {
      MavisButtonTone.prominent => t.accent.withValues(alpha: 0.28),
      MavisButtonTone.destructive => t.danger.withValues(alpha: 0.24),
      _ => t.fillActive,
    };
    return VPress(
      onTap: onPressed,
      tooltip: tooltip,
      child: MavisGlassPanel(
        radius: size,
        width: size,
        height: size,
        tint: body,
        tintTop: Color.lerp(body, Colors.white, 0.10),
        blurSigma: t.blurLight,
        shadow: VElev.e2,
        child: Center(child: Icon(icon, size: size * 0.5, color: t.textPrimary)),
      ),
    );
  }
}

/// Cupertino switch, tinted. Behaviour from Cupertino, colour from tokens.
class MavisSwitch extends StatelessWidget {
  const MavisSwitch({super.key, required this.value, required this.onChanged, this.semanticLabel});

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.mavis;
    return CupertinoTheme(
      data: MavisTheme.cupertino(),
      child: Semantics(
        label: semanticLabel,
        child: CupertinoSwitch(
          value: value,
          onChanged: onChanged,
          activeTrackColor: t.accent.withValues(alpha: 0.78),
          inactiveTrackColor: t.fill,
          thumbColor: CupertinoColors.white,
        ),
      ),
    );
  }
}

class MavisSlider extends StatelessWidget {
  const MavisSlider({super.key, required this.value, required this.onChanged, this.min = 0, this.max = 1, this.divisions});

  final double value;
  final ValueChanged<double>? onChanged;
  final double min;
  final double max;
  final int? divisions;

  @override
  Widget build(BuildContext context) {
    final t = context.mavis;
    return CupertinoTheme(
      data: MavisTheme.cupertino(),
      child: CupertinoSlider(
        value: value.clamp(min, max),
        min: min,
        max: max,
        divisions: divisions,
        onChanged: onChanged,
        activeColor: t.accent.withValues(alpha: 0.85),
        thumbColor: CupertinoColors.white,
      ),
    );
  }
}

class MavisActivity extends StatelessWidget {
  const MavisActivity({super.key, this.radius = 10, this.color});

  final double radius;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.mavis;
    return CupertinoTheme(
      data: MavisTheme.cupertino(),
      child: CupertinoActivityIndicator(radius: radius, color: color ?? t.textSecondary),
    );
  }
}

/// Cupertino text field on glass. Never a flat white box.
class MavisField extends StatelessWidget {
  const MavisField({
    super.key,
    this.controller,
    this.focusNode,
    this.placeholder,
    this.onChanged,
    this.onSubmitted,
    this.maxLines = 1,
    this.minLines,
    this.obscureText = false,
    this.autofocus = false,
    this.readOnly = false,
    this.keyboardType,
    this.textInputAction,
    this.prefix,
    this.suffix,
    this.padding,
    this.style,
    this.textAlign = TextAlign.start,
  });

  final TextStyle? style;
  final TextAlign textAlign;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? placeholder;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final int? maxLines;
  final int? minLines;
  final bool obscureText;
  final bool autofocus;
  final bool readOnly;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Widget? prefix;
  final Widget? suffix;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final t = context.mavis;
    return CupertinoTheme(
      data: MavisTheme.cupertino(),
      child: CupertinoTextField(
        controller: controller,
        focusNode: focusNode,
        placeholder: placeholder,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        maxLines: maxLines,
        minLines: minLines,
        obscureText: obscureText,
        autofocus: autofocus,
        readOnly: readOnly,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        prefix: prefix,
        suffix: suffix,
        padding: padding ?? EdgeInsets.symmetric(horizontal: t.spaceMd, vertical: t.spaceSm),
        style: style ?? t.body,
        textAlign: textAlign,
        placeholderStyle: t.callout.copyWith(color: t.textMuted),
        cursorColor: t.accent,
        decoration: BoxDecoration(
          color: t.fill,
          borderRadius: BorderRadius.circular(t.radiusMd),
          border: Border.all(color: t.hairline, width: 0.5),
        ),
      ),
    );
  }
}

/// Sliding segmented control on glass (the Cupertino behaviour, our material).
class MavisSegmented<T extends Object> extends StatelessWidget {
  const MavisSegmented({super.key, required this.segments, required this.value, required this.onChanged});

  final Map<T, String> segments;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.mavis;
    return MavisGlassPanel(
      radius: 999,
      padding: const EdgeInsets.all(3),
      tint: t.fill,
      blurSigma: t.blurLight,
      shadow: VElev.e2,
      child: CupertinoTheme(
        data: MavisTheme.cupertino(),
        child: CupertinoSlidingSegmentedControl<T>(
          groupValue: value,
          onValueChanged: (v) {
            if (v != null) onChanged(v);
          },
          backgroundColor: const Color(0x00000000),
          thumbColor: t.fillActive,
          children: {
            for (final e in segments.entries)
              e.key: Padding(
                padding: EdgeInsets.symmetric(horizontal: t.spaceSm, vertical: 6),
                child: Text(e.value, style: t.callout.copyWith(fontWeight: FontWeight.w600, color: t.textPrimary)),
              ),
          },
        ),
      ),
    );
  }
}

/// Action sheet: Cupertino behaviour, glass platter.
Future<T?> showMavisActionSheet<T>({
  required BuildContext context,
  String? title,
  String? message,
  required List<MavisSheetAction> actions,
  String cancelLabel = 'Cancel',
}) {
  return showCupertinoModalPopup<T>(
    context: context,
    barrierColor: const Color(0x66000000),
    builder: (ctx) {
      final t = ctx.mavis;
      return CupertinoTheme(
        data: MavisTheme.cupertino(),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.all(t.spaceMd),
            child: MavisGlassPanel(
              radius: t.radiusXl,
              tint: t.glassStrong,
              child: CupertinoActionSheet(
                title: title == null ? null : Text(title, style: t.headline),
                message: message == null ? null : Text(message, style: t.footnote),
                cancelButton: CupertinoActionSheetAction(
                  isDefaultAction: true,
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text(cancelLabel, style: t.body.copyWith(fontWeight: FontWeight.w600)),
                ),
                actions: [
                  for (final a in actions)
                    CupertinoActionSheetAction(
                      isDestructiveAction: a.destructive,
                      isDefaultAction: a.primary,
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        a.onPressed();
                      },
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (a.icon != null) ...[Icon(a.icon, size: 18, color: a.destructive ? t.danger : t.accent), const SizedBox(width: 8)],
                          Text(a.label),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class MavisSheetAction {
  const MavisSheetAction({required this.label, required this.onPressed, this.icon, this.destructive = false, this.primary = false});

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final bool destructive;
  final bool primary;
}

/// Alert: Cupertino dialog on glass, with a tinted (never flat) confirm button.
Future<bool> showMavisConfirm({
  required BuildContext context,
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
  bool destructive = false,
}) async {
  final result = await showCupertinoDialog<bool>(
    context: context,
    builder: (ctx) {
      final t = ctx.mavis;
      return CupertinoTheme(
        data: MavisTheme.cupertino(),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: MavisGlassPanel(
              radius: t.radiusXl,
              tint: t.glassStrong,
              padding: EdgeInsets.all(t.spaceLg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title, textAlign: TextAlign.center, style: t.headline),
                  SizedBox(height: t.spaceSm),
                  Text(message, textAlign: TextAlign.center, style: t.footnote.copyWith(color: t.textSecondary)),
                  SizedBox(height: t.spaceLg),
                  Row(
                    children: [
                      Expanded(
                        child: MavisGlassButton(
                          label: cancelLabel,
                          tone: MavisButtonTone.plain,
                          onPressed: () => Navigator.of(ctx).pop(false),
                        ),
                      ),
                      SizedBox(width: t.spaceSm),
                      Expanded(
                        child: MavisGlassButton(
                          label: confirmLabel,
                          tone: destructive ? MavisButtonTone.destructive : MavisButtonTone.prominent,
                          onPressed: () => Navigator.of(ctx).pop(true),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
  return result ?? false;
}

/// Wheel picker on glass.
Future<int?> showMavisPicker({
  required BuildContext context,
  required List<String> items,
  int initialItem = 0,
  String? title,
}) {
  return showCupertinoModalPopup<int>(
    context: context,
    barrierColor: const Color(0x66000000),
    builder: (ctx) {
      final t = ctx.mavis;
      var selected = initialItem;
      return CupertinoTheme(
        data: MavisTheme.cupertino(),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.all(t.spaceMd),
            child: MavisGlassPanel(
              radius: t.radiusXl,
              tint: t.glassStrong,
              padding: EdgeInsets.symmetric(vertical: t.spaceSm),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (title != null) ...[
                    Text(title, style: t.callout.copyWith(color: t.textSecondary)),
                    SizedBox(height: t.spaceXs),
                  ],
                  SizedBox(
                    height: 190,
                    child: CupertinoPicker(
                      itemExtent: 34,
                      scrollController: FixedExtentScrollController(initialItem: initialItem),
                      backgroundColor: const Color(0x00000000),
                      onSelectedItemChanged: (i) => selected = i,
                      children: [for (final s in items) Center(child: Text(s, style: t.body))],
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: t.spaceMd, vertical: t.spaceXs),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        MavisGlassButton(label: 'Done', tone: MavisButtonTone.prominent, compact: true, onPressed: () => Navigator.of(ctx).pop(selected)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
