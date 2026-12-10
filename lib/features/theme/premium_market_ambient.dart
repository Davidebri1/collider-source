import 'package:flutter/widgets.dart';

import '../../models/theme_def.dart';
import 'premium_market_ambient_io.dart'
    if (dart.library.js_interop) 'premium_market_ambient_web.dart' as impl;

/// One export backdrop-blur element (header `backdrop-blur-md`, search input
/// `backdrop-blur-sm`) in viewport coordinates.
@immutable
class AmbientGlass {
  final Rect rect;
  final double radius;
  final double sigma;
  const AmbientGlass(this.rect, this.radius, this.sigma);

  @override
  bool operator ==(Object other) =>
      other is AmbientGlass &&
      other.rect == rect &&
      other.radius == radius &&
      other.sigma == sigma;

  @override
  int get hashCode => Object.hash(rect, radius, sigma);
}

/// Port of Builder export `src/app/components/SimpleBackgroundVideo.tsx`
/// (the background Player.tsx:100 mounts), only the source swapped
/// (YouTube embed -> the selected theme's live wallpaper loop).
///
///   container (:39-50)  position fixed, 100vw x 100vh, z-index -10,
///                       overflow hidden, pointer-events none
///   media     (:52-74)  200vw x 200vh, centred (translate(-50%, -50%)),
///                       filter: blur(20px) brightness(0.5) contrast(1.2),
///                       opacity: isLoading ? 0.3 : 0.7,
///                       transition: opacity 1s ease-in-out
///   overlay   (:93-103) background: rgba(0, 0, 0, 0.2)
///
/// What the export does and what this port does now (David, Dec 10): the
/// export dimmed the ambient twice - brightness(0.5) with opacity 0.7 on the
/// media, then a 0.2 black overlay on top. Together they put the market's
/// background at roughly a fifth of its own brightness, so the live video was
/// playing behind the covers and nobody could see it: the background read as
/// a dead black screen. The dim is gone. The ambient is the market's
/// background and it is shown at full strength - the only treatments left are
/// the export's 20px backdrop blur and the market's own 15% scrim, which is
/// what the UI text sits on.
///
/// The optional WebGL / 2D path (COLLIDER_AMBIENT_BLUR=gl|2d) still draws the
/// blurred loop at quarter resolution; the shipped build uses the CSS filter
/// path (COLLIDER_AMBIENT_BLUR=css), which is full resolution.
///
/// Web hosts the ambient and the export's backdrop-blur elements in the same
/// DOM container, so the whole ambient is a single platform view (see
/// premium_market_ambient_web.dart).
class SimpleBackgroundVideoAmbient extends StatelessWidget {
  final WallpaperTheme theme;
  final bool owned;
  final List<AmbientGlass> glass;

  const SimpleBackgroundVideoAmbient({
    super.key,
    required this.theme,
    this.owned = false,
    this.glass = const [],
  });

  /// The export's :100 overlay rgba(0, 0, 0, 0.2). It is off: with the
  /// brightness / opacity dim gone as well, it was a third darkening on top
  /// of the same background.
  static const Color overlay = Color(0x00000000);

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth, h = c.maxHeight;
        return Stack(
          clipBehavior: Clip.hardEdge, // overflow: hidden
          children: [
            // 200vw x 200vh, top/left 50% + translate(-50%, -50%)
            Positioned(
              left: -w / 2,
              top: -h / 2,
              width: w * 2,
              height: h * 2,
              child: impl.AmbientMedia(
                // No per-theme key. Keying this by theme tore the whole
                // platform view down and rebuilt it on every selection, so the
                // owner saw the ambient freeze on its poster, come back dim at
                // brightness 0.5 and then start playing (the WebGL context, the
                // <video> and its decoder all restarted). The renderer now
                // swaps its own source in place; the ambient object must
                // survive so there is something to swap into.
                theme: theme,
                owned: owned,
                viewport: Size(w, h),
                glass: glass,
              ),
            ),
            // The export's 0.2 black overlay: off (see above).
            const Positioned.fill(child: ColoredBox(color: overlay)),
          ],
        );
      }),
    );
  }
}
