import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:shimmer/shimmer.dart';

import '../../core/theme/mavis_controls.dart';
import '../../core/theme/mavis_theme.dart';
import '../../core/theme/mavis_window.dart';

enum GallerySection { foundations, controls, glass, motion }

/// The internal catalogue.
///
/// Every component of the design system, on one screen, in isolation: tokens,
/// buttons, inputs, glass, motion. If a widget is not here it does not exist
/// in Mavis, and if it looks wrong here it is wrong everywhere.
class GalleryWindow extends StatefulWidget {
  const GalleryWindow({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  State<GalleryWindow> createState() => _GalleryWindowState();
}

class _GalleryWindowState extends State<GalleryWindow> {
  GallerySection _section = GallerySection.foundations;
  bool _switch = true;
  double _slider = 0.4;
  int _glassSegment = 0;
  final TextEditingController _field = TextEditingController();

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.mavis;
    return MavisWindow(
      title: 'Gallery',
      subtitle: 'Design system',
      onClose: widget.onClose,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: MavisSegmented<GallerySection>(
              value: _section,
              onChanged: (s) => setState(() => _section = s),
              segments: const <GallerySection, String>{
                GallerySection.foundations: 'Foundations',
                GallerySection.controls: 'Controls',
                GallerySection.glass: 'Glass',
                GallerySection.motion: 'Motion',
              },
            ),
          ),
          SizedBox(height: t.spaceSm),
          Expanded(
            child: AnimatedSwitcher(
              duration: MavisMotion.base,
              switchInCurve: MavisMotion.glide,
              child: KeyedSubtree(key: ValueKey<GallerySection>(_section), child: _sectionView()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionView() {
    switch (_section) {
      case GallerySection.foundations:
        return _foundations();
      case GallerySection.controls:
        return _controls();
      case GallerySection.glass:
        return _glass();
      case GallerySection.motion:
        return const _MotionDemo();
    }
  }

  Widget _foundations() {
    final t = context.mavis;
    final swatches = <String, Color>{
      'canvas': t.canvas,
      'glass': t.glass,
      'glassStrong': t.glassStrong,
      'fill': t.fill,
      'fillActive': t.fillActive,
      'accent': t.accent,
      'success': t.success,
      'danger': t.danger,
      'warning': t.warning,
      'violet': t.violet,
      'cyan': t.cyan,
    };
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        const MavisSectionLabel('Colour'),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final e in swatches.entries)
              Column(
                children: [
                  Container(
                    width: 64,
                    height: 44,
                    decoration: BoxDecoration(
                      color: e.value,
                      borderRadius: BorderRadius.circular(t.radiusSm),
                      border: Border.all(color: t.hairline, width: 0.5),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(e.key, style: t.caption.copyWith(color: t.textMuted)),
                ],
              ),
          ],
        ),
        SizedBox(height: t.spaceLg),
        const MavisSectionLabel('Type'),
        _typeRow('display', t.display),
        _typeRow('title', t.title),
        _typeRow('headline', t.headline),
        _typeRow('body', t.body),
        _typeRow('callout', t.callout),
        _typeRow('caption', t.caption),
        SizedBox(height: t.spaceLg),
        const MavisSectionLabel('Radii and spacing'),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final r in <String, double>{'sm': t.radiusSm, 'md': t.radiusMd, 'lg': t.radiusLg, 'xl': t.radiusXl}.entries)
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(r.value),
                  border: Border.all(color: t.rim, width: 0.5),
                  color: t.fill,
                ),
                alignment: Alignment.center,
                child: Text(r.key, style: t.caption),
              ),
          ],
        ),
        SizedBox(height: t.spaceMd),
        Row(
          children: [
            for (final s in <String, double>{'xs': t.spaceXs, 'sm': t.spaceSm, 'md': t.spaceMd, 'lg': t.spaceLg, 'xl': t.spaceXl}.entries)
              Padding(
                padding: EdgeInsets.only(right: t.spaceSm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(width: s.value, height: 14, color: t.accent.withValues(alpha: 0.5)),
                    const SizedBox(height: 4),
                    Text(s.key, style: t.caption.copyWith(color: t.textMuted)),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _typeRow(String name, TextStyle style) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            SizedBox(width: 78, child: Text(name, style: context.mavis.caption.copyWith(color: context.mavis.textMuted))),
            Expanded(child: Text('The quick brown fox', style: style, maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
        ),
      );

  Widget _controls() {
    final t = context.mavis;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        const MavisSectionLabel('Buttons'),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            MavisGlassButton(label: 'Neutral', icon: Icons.circle_outlined, onPressed: () {}),
            MavisGlassButton(label: 'Prominent', icon: Icons.bolt_rounded, tone: MavisButtonTone.prominent, onPressed: () {}),
            MavisGlassButton(label: 'Destructive', icon: Icons.delete_outline_rounded, tone: MavisButtonTone.destructive, onPressed: () {}),
            MavisGlassButton(label: 'Plain', tone: MavisButtonTone.plain, onPressed: () {}),
            MavisGlassButton(label: 'Busy', busy: true, onPressed: () {}),
            const MavisGlassButton(label: 'Disabled', onPressed: null),
            MavisGlassButton(label: 'Compact', compact: true, onPressed: () {}),
            MavisGlassIconButton(icon: Icons.close_rounded, tooltip: 'Close', onPressed: () {}),
          ],
        ),
        SizedBox(height: t.spaceLg),
        const MavisSectionLabel('Cupertino behaviour, Mavis material'),
        Wrap(
          spacing: 16,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            MavisSwitch(value: _switch, onChanged: (v) => setState(() => _switch = v), semanticLabel: 'Gallery switch'),
            SizedBox(width: 180, child: MavisSlider(value: _slider, onChanged: (v) => setState(() => _slider = v))),
            MavisActivity(radius: 11),
            MavisSegmented<int>(
              value: _glassSegment,
              onChanged: (v) => setState(() => _glassSegment = v),
              segments: const <int, String>{0: 'Day', 1: 'Week', 2: 'Month'},
            ),
          ],
        ),
        SizedBox(height: t.spaceLg),
        const MavisSectionLabel('Input'),
        MavisField(controller: _field, placeholder: 'A field on glass, never a white box'),
        SizedBox(height: t.spaceLg),
        const MavisSectionLabel('Liquid glass package'),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            GlassButton(icon: const Icon(Icons.favorite_rounded, color: Colors.white), label: 'Like', onTap: () {}),
            GlassChip(label: 'chip', selected: _switch, onTap: () => setState(() => _switch = !_switch)),
            GlassSwitch(value: _switch, onChanged: (v) => setState(() => _switch = v)),
            SizedBox(width: 180, child: GlassSlider(value: _slider, onChanged: (v) => setState(() => _slider = v))),
            // No GlassSegmentedControl here: on web (CanvasKit) its segment
            // labels do not paint, so the pill ships blank. MavisSegmented
            // above covers the role until the package fixes it.
          ],
        ),
        SizedBox(height: t.spaceLg),
        const MavisSectionLabel('Overlays'),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            MavisGlassButton(
              label: 'Action sheet',
              onPressed: () => showMavisActionSheet<void>(
                context: context,
                title: 'Action sheet',
                message: 'Cupertino behaviour on a glass platter.',
                actions: <MavisSheetAction>[
                  MavisSheetAction(label: 'Keep', icon: Icons.bookmark_outline_rounded, primary: true, onPressed: () {}),
                  MavisSheetAction(label: 'Share', icon: Icons.ios_share_rounded, onPressed: () {}),
                  MavisSheetAction(label: 'Delete', icon: Icons.delete_outline_rounded, destructive: true, onPressed: () {}),
                ],
              ),
            ),
            MavisGlassButton(
              label: 'Confirm',
              onPressed: () => showMavisConfirm(context: context, title: 'Delete this?', message: 'This cannot be undone.', confirmLabel: 'Delete', destructive: true),
            ),
            MavisGlassButton(
              label: 'Picker',
              onPressed: () => showMavisPicker(context: context, title: 'Pick one', items: const <String>['One', 'Two', 'Three']),
            ),
          ],
        ),
      ],
    );
  }

  Widget _glass() {
    final t = context.mavis;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        const MavisSectionLabel('Panels'),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            MavisGlassPanel(radius: t.radiusMd, tint: t.fill, padding: EdgeInsets.all(t.spaceMd), child: Text('Resting', style: t.callout)),
            MavisGlassPanel(radius: t.radiusLg, tint: t.glass, padding: EdgeInsets.all(t.spaceMd), child: Text('Elevated', style: t.callout)),
            MavisGlassPanel(radius: t.radiusXl, tint: t.glassStrong, padding: EdgeInsets.all(t.spaceMd), child: Text('Modal', style: t.callout)),
            MavisGlassPanel(
              radius: t.radiusMd,
              tint: t.accent.withValues(alpha: 0.22),
              rim: t.accent.withValues(alpha: 0.5),
              padding: EdgeInsets.all(t.spaceMd),
              child: Text('Tinted', style: t.callout),
            ),
          ],
        ),
        SizedBox(height: t.spaceLg),
        const MavisSectionLabel('Liquid glass containers'),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: 220,
              child: GlassCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('GlassCard', style: t.callout.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text('Shader glass where the engine allows it, backdrop glass everywhere else.', style: t.caption.copyWith(color: t.textMuted)),
                  ],
                ),
              ),
            ),
            SizedBox(
              width: 220,
              child: GlassContainer(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('GlassContainer', style: t.callout.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text('The same material, without the card chrome.', style: t.caption.copyWith(color: t.textMuted)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _MotionDemo extends StatefulWidget {
  const _MotionDemo();

  @override
  State<_MotionDemo> createState() => _MotionDemoState();
}

class _MotionDemoState extends State<_MotionDemo> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: MavisMotion.slow, value: 1);
  int _tick = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _replay() {
    setState(() => _tick++);
    _controller.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.mavis;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        const MavisSectionLabel('Entrance'),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (int i = 0; i < 4; i++)
              MavisGlassPanel(
                radius: t.radiusMd,
                tint: t.fill,
                padding: EdgeInsets.all(t.spaceMd),
                child: Text('Item ${i + 1}', style: t.callout),
              )
                  .animate(key: ValueKey<int>(_tick * 10 + i), delay: (i * 60).ms)
                  .fadeIn(duration: MavisMotion.base, curve: MavisMotion.glide)
                  .slideY(begin: 0.12, duration: MavisMotion.base, curve: MavisMotion.glide),
          ],
        ),
        SizedBox(height: t.spaceMd),
        Row(
          children: [
            MavisGlassButton(label: 'Replay', icon: Icons.replay_rounded, onPressed: _replay),
            const SizedBox(width: 10),
            MavisGlassButton(label: 'Shared axis', icon: Icons.swap_horiz_rounded, onPressed: _replay),
          ],
        ),
        SizedBox(height: t.spaceMd),
        const MavisSectionLabel('Shared axis transition'),
        SizedBox(
          height: 90,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(t.radiusMd),
            child: SharedAxisTransition(
              animation: _controller,
              secondaryAnimation: kAlwaysDismissedAnimation,
              transitionType: SharedAxisTransitionType.horizontal,
              fillColor: t.fill,
              child: Container(
                color: t.fill,
                alignment: Alignment.center,
                child: Text('Mavis motion', style: t.headline),
              ),
            ),
          ),
        ),
        SizedBox(height: t.spaceLg),
        const MavisSectionLabel('Container transform'),
        OpenContainer<void>(
          transitionDuration: MavisMotion.slow,
          closedElevation: 0,
          openElevation: 0,
          closedColor: t.fill,
          openColor: t.glassStrong,
          closedShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.radiusMd), side: BorderSide(color: t.hairline, width: 0.5)),
          closedBuilder: (context, open) => Padding(
            padding: EdgeInsets.all(t.spaceMd),
            child: Row(children: [Icon(Icons.open_in_full_rounded, size: 18, color: t.textSecondary), const SizedBox(width: 8), Text('Open', style: t.callout)]),
          ),
          openBuilder: (context, close) => Padding(
            padding: EdgeInsets.all(t.spaceLg),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('The surface grows out of its source.', style: t.headline, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                MavisGlassButton(label: 'Close', onPressed: close),
              ],
            ),
          ),
        ),
        SizedBox(height: t.spaceLg),
        const MavisSectionLabel('Loading'),
        Shimmer.fromColors(
          baseColor: t.fill,
          highlightColor: t.fillActive,
          child: Column(
            children: [
              for (int i = 0; i < 3; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Container(width: 34, height: 34, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999))),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(height: 10, width: 160, color: Colors.white),
                            const SizedBox(height: 6),
                            Container(height: 8, width: 220, color: Colors.white),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
