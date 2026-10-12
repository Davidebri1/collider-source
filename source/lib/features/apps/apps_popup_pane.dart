import 'package:flutter/material.dart';
<<<<<<< C:\Users\D\Documents\mavis\.mergework\m
import '../../core/figma/figma_stage.dart';
=======
import '../../core/audio/music_player.dart';
>>>>>>> C:\Users\D\Documents\mavis\.mergework\t
import '../../core/vision/vision_kit.dart';

/// REQ-01 App Grid (Vision OS Design System 2:6774, visionOS Home 97:34752):
/// circular app icons float directly over the dimmed environment in offset
/// rows — no platter. Escapes: scrim tap and the floating close circle.
class AppsPopupPane extends StatelessWidget {
  final VoidCallback onClose;
  final VoidCallback onOpenSmartGen;
  final VoidCallback onOpenDiscoverMarket;
  final VoidCallback onOpenThemeGallery;
  final VoidCallback onOpenPremiumMarketplace;
  final VoidCallback onOpenFiles;
  final VoidCallback onOpenMusicPlayer;
  final VoidCallback onOpenBrowser;
<<<<<<< C:\Users\D\Documents\mavis\.mergework\m
  /// The tab bar's Account tab (People in 97:34752).
  final VoidCallback? onOpenAccount;
=======
  final VoidCallback onOpenSettings;
>>>>>>> C:\Users\D\Documents\mavis\.mergework\t

  const AppsPopupPane({
    super.key,
    required this.onClose,
    required this.onOpenSmartGen,
    required this.onOpenDiscoverMarket,
    required this.onOpenThemeGallery,
    required this.onOpenPremiumMarketplace,
    required this.onOpenFiles,
    required this.onOpenMusicPlayer,
    required this.onOpenBrowser,
  });

  @override
  Widget build(BuildContext context) {
    // Seven apps (R13 / Surfaces). Settings is deliberately absent: it is a
    // Dock surface (R11 — Compose, Settings, Apps), not an app. An app's
    // place in the launcher never depends on transient content, so Music is
    // always present (v8.4 supersedes D46); the surface degrades cleanly.
    final apps = [
      _App('Smart Gen', Icons.auto_awesome_mosaic_rounded, const [Color(0xFFC4B5FD), Color(0xFF7C3AED)], onOpenSmartGen),
      _App('Market', Icons.explore_rounded, const [Color(0xFFFDBA74), Color(0xFFEA580C)], onOpenDiscoverMarket),
      _App('Themes', Icons.landscape_rounded, const [Color(0xFF6EE7B7), Color(0xFF059669)], onOpenThemeGallery),
      _App('Premium', Icons.diamond_rounded, const [Color(0xFFFDE68A), Color(0xFFD97706)], onOpenPremiumMarketplace),
      _App('Files', Icons.folder_rounded, const [Color(0xFF93C5FD), Color(0xFF2563EB)], onOpenFiles),
      _App('Music', Icons.music_note_rounded, const [Color(0xFFFF7A90), Color(0xFFF2213B)], onOpenMusicPlayer),
      _App('Browser', Icons.explore_outlined, const [Color(0xFF7DD3FC), Color(0xFF0369A1)], onOpenBrowser),
    ];

    final width = MediaQuery.of(context).size.width;
    final perRow = width < 480 ? 4 : 4;
    final iconSize = width < 480 ? 58.0 : 72.0;
    final cell = iconSize + 22;

    final rows = <List<_App>>[];
    for (int i = 0; i < apps.length; i += perRow) {
      rows.add(apps.sublist(i, (i + perRow).clamp(0, apps.length)));
    }

    return Stack(
      fit: StackFit.expand,
      children: [
<<<<<<< C:\Users\D\Documents\mavis\.mergework\m
        // R13: the platter dims the environment, and a covering layer
        // separates planes with blur (user directive, 2026-10-10). The scrim
        // is also the click-away escape.
        Positioned.fill(child: VScrim(onTap: onClose)),
        FigmaStage(
          frame: frame,
          cropWidth: cropWidth,
          center: center,
          children: [
            ...cells,
            // Tab bar 97:34752 at left 510, vertically centred.
            Positioned(
              left: 510,
              top: 540 - tabBarHeight / 2,
              child: FGlass(
                radius: BorderRadius.circular(34),
                stroke: const Color(0x66FFFFFF),
                strokeWidth: 1.4,
                padding: const EdgeInsets.all(12),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _tab(Icons.apps_rounded, 'Apps', true, onClose),
                  const SizedBox(height: 8),
                  _tab(Icons.person_rounded, 'Account', false, () {
                    onClose();
                    onOpenAccount?.call();
                  }),
                  const SizedBox(height: 8),
                  _tab(Icons.landscape_rounded, 'Environments', false, () {
                    onClose();
                    onOpenThemeGallery();
                  }),
                ]),
              ),
            ),
          ],
=======
        VScrim(onTap: onClose, blur: true),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (int r = 0; r < rows.length; r++) ...[
                if (r > 0) const SizedBox(height: VSpace.md),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final a in rows[r])
                      SizedBox(
                        width: cell,
                        child: _AppIcon(
                          index: apps.indexOf(a),
                          app: a,
                          size: iconSize,
                          onTap: () {
                            onClose();
                            a.onTap();
                          },
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        Positioned(
          top: VSpace.md,
          right: VSpace.md,
          child: SafeArea(
            child: VCircleButton(icon: Icons.close_rounded, tooltip: 'Close Apps', floating: true, onTap: onClose),
          ),
>>>>>>> C:\Users\D\Documents\mavis\.mergework\t
        ),
      ],
    );
  }
}

class _App {
  final String label;
  final IconData icon;
  /// Top and bottom of the icon's colour fill.
  final List<Color> colors;
  final VoidCallback onTap;
  const _App(this.label, this.icon, this.colors, this.onTap);
}

class _AppIcon extends StatelessWidget {
  final _App app;
  final double size;
  final int index;
  final VoidCallback onTap;
  const _AppIcon({required this.app, required this.size, required this.onTap, this.index = 0});

  @override
  Widget build(BuildContext context) {
    // Icons rise into place one after another when the overlay is summoned.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 360 + index * 45),
      curve: Curves.easeOutBack,
      builder: (_, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, (1 - t) * 18), child: Transform.scale(scale: 0.85 + 0.15 * t, child: child)),
      ),
      child: VPress(
        onTap: onTap,
        tooltip: app.label,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // visionOS home icon: an opaque full-colour disc, a soft top
            // highlight and a drop shadow (Figma 97-34752).
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: app.colors),
                boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 14, offset: Offset(0, 6))],
              ),
              foregroundDecoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.center,
                  colors: [Colors.white.withValues(alpha: 0.28), Colors.white.withValues(alpha: 0)],
                ),
              ),
              child: Icon(app.icon, size: size * 0.5, color: Colors.white),
            ),
            const SizedBox(height: VSpace.xs - 2),
            Text(
              app.label,
              maxLines: 2,
              textAlign: TextAlign.center,
              style: VType.caption(color: VColors.textPrimary, weight: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }
}
