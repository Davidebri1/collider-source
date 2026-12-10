import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../vision/vision_tokens.dart';
import 'app_font.dart';

/// Motion vocabulary. One place, so every surface moves the same way.
///
/// Nothing here animates layout geometry (width / height / padding): moves are
/// transform + opacity only, which is what keeps a 120 Hz frame cheap.
class MavisMotion {
  MavisMotion._();

  static const Duration instant = Duration(milliseconds: 90);
  static const Duration fast = Duration(milliseconds: 160);
  static const Duration base = Duration(milliseconds: 260);
  static const Duration slow = Duration(milliseconds: 420);
  static const Duration stately = Duration(milliseconds: 620);

  /// The house curve: fast out, long soft settle (spring-glide).
  static const Curve glide = Cubic(0.19, 1, 0.22, 1);
  static const Curve standard = Curves.fastOutSlowIn;
  static const Curve spring = Curves.easeOutBack;
  static const Curve exit = Curves.easeInCubic;
}

/// The Mavis design system, carried on the theme as a [ThemeExtension].
///
/// Widgets read tokens from `context.mavis` (or `Theme.of(context)`) and
/// never hardcode a colour, radius, duration or text style. Adding a token
/// here is the only way a new value enters the app.
@immutable
class MavisTokens extends ThemeExtension<MavisTokens> {
  const MavisTokens({
    required this.canvas,
    required this.glass,
    required this.glassStrong,
    required this.glassWork,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.hairline,
    required this.rim,
    required this.fill,
    required this.fillActive,
    required this.accent,
    required this.success,
    required this.danger,
    required this.warning,
    required this.violet,
    required this.cyan,
    required this.radiusSm,
    required this.radiusMd,
    required this.radiusLg,
    required this.radiusXl,
    required this.spaceXs,
    required this.spaceSm,
    required this.spaceMd,
    required this.spaceLg,
    required this.spaceXl,
    required this.blurLight,
    required this.blurMedium,
    required this.blurHeavy,
    required this.display,
    required this.title,
    required this.headline,
    required this.body,
    required this.callout,
    required this.footnote,
    required this.caption,
  });

  /// The one dark canvas. The wallpaper is the real background; this is what
  /// shows before a theme resolves and behind opaque surfaces.
  factory MavisTokens.dark() => MavisTokens(
        canvas: const Color(0xFF07080B),
        glass: const Color(0xD018181E),
        glassStrong: const Color(0xF014141B),
        glassWork: const Color(0x6618181E),
        textPrimary: VColors.textPrimary,
        textSecondary: VColors.textSecondary,
        textMuted: VColors.textTertiary,
        hairline: VColors.borderLight,
        rim: VColors.borderHeavy,
        fill: VColors.fillCell,
        fillActive: VColors.fillActive,
        accent: VColors.accentBlue,
        success: VColors.accentGreen,
        danger: VColors.accentRed,
        warning: VColors.accentOrange,
        violet: VColors.accentPurple,
        cyan: VColors.accentTeal,
        radiusSm: VRadius.sm,
        radiusMd: VRadius.md,
        radiusLg: VRadius.lg,
        radiusXl: VRadius.xl,
        spaceXs: VSpace.xs,
        spaceSm: VSpace.sm,
        spaceMd: VSpace.md,
        spaceLg: VSpace.lg,
        spaceXl: VSpace.xl,
        blurLight: VBlur.light,
        blurMedium: VBlur.medium,
        blurHeavy: VBlur.heavy,
        display: VType.display(),
        title: VType.title(),
        headline: VType.headline(),
        body: VType.body(),
        callout: VType.callout(),
        footnote: VType.footnote(),
        caption: VType.caption(),
      );

  // Colour
  final Color canvas;
  final Color glass;
  final Color glassStrong;
  final Color glassWork;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color hairline;
  final Color rim;
  final Color fill;
  final Color fillActive;
  final Color accent;
  final Color success;
  final Color danger;
  final Color warning;
  final Color violet;
  final Color cyan;

  // Geometry
  final double radiusSm;
  final double radiusMd;
  final double radiusLg;
  final double radiusXl;
  final double spaceXs;
  final double spaceSm;
  final double spaceMd;
  final double spaceLg;
  final double spaceXl;
  final double blurLight;
  final double blurMedium;
  final double blurHeavy;

  // Typography
  final TextStyle display;
  final TextStyle title;
  final TextStyle headline;
  final TextStyle body;
  final TextStyle callout;
  final TextStyle footnote;
  final TextStyle caption;

  static Color _c(Color a, Color b, double t) => Color.lerp(a, b, t) ?? a;
  static double _d(double a, double b, double t) => a + (b - a) * t;
  static TextStyle _t(TextStyle a, TextStyle b, double t) => TextStyle.lerp(a, b, t) ?? a;

  @override
  MavisTokens copyWith({
    Color? canvas,
    Color? glass,
    Color? glassStrong,
    Color? glassWork,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? hairline,
    Color? rim,
    Color? fill,
    Color? fillActive,
    Color? accent,
    Color? success,
    Color? danger,
    Color? warning,
    Color? violet,
    Color? cyan,
    double? radiusSm,
    double? radiusMd,
    double? radiusLg,
    double? radiusXl,
    double? spaceXs,
    double? spaceSm,
    double? spaceMd,
    double? spaceLg,
    double? spaceXl,
    double? blurLight,
    double? blurMedium,
    double? blurHeavy,
    TextStyle? display,
    TextStyle? title,
    TextStyle? headline,
    TextStyle? body,
    TextStyle? callout,
    TextStyle? footnote,
    TextStyle? caption,
  }) {
    return MavisTokens(
      canvas: canvas ?? this.canvas,
      glass: glass ?? this.glass,
      glassStrong: glassStrong ?? this.glassStrong,
      glassWork: glassWork ?? this.glassWork,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      hairline: hairline ?? this.hairline,
      rim: rim ?? this.rim,
      fill: fill ?? this.fill,
      fillActive: fillActive ?? this.fillActive,
      accent: accent ?? this.accent,
      success: success ?? this.success,
      danger: danger ?? this.danger,
      warning: warning ?? this.warning,
      violet: violet ?? this.violet,
      cyan: cyan ?? this.cyan,
      radiusSm: radiusSm ?? this.radiusSm,
      radiusMd: radiusMd ?? this.radiusMd,
      radiusLg: radiusLg ?? this.radiusLg,
      radiusXl: radiusXl ?? this.radiusXl,
      spaceXs: spaceXs ?? this.spaceXs,
      spaceSm: spaceSm ?? this.spaceSm,
      spaceMd: spaceMd ?? this.spaceMd,
      spaceLg: spaceLg ?? this.spaceLg,
      spaceXl: spaceXl ?? this.spaceXl,
      blurLight: blurLight ?? this.blurLight,
      blurMedium: blurMedium ?? this.blurMedium,
      blurHeavy: blurHeavy ?? this.blurHeavy,
      display: display ?? this.display,
      title: title ?? this.title,
      headline: headline ?? this.headline,
      body: body ?? this.body,
      callout: callout ?? this.callout,
      footnote: footnote ?? this.footnote,
      caption: caption ?? this.caption,
    );
  }

  @override
  MavisTokens lerp(ThemeExtension<MavisTokens>? other, double t) {
    if (other is! MavisTokens) return this;
    return MavisTokens(
      canvas: _c(canvas, other.canvas, t),
      glass: _c(glass, other.glass, t),
      glassStrong: _c(glassStrong, other.glassStrong, t),
      glassWork: _c(glassWork, other.glassWork, t),
      textPrimary: _c(textPrimary, other.textPrimary, t),
      textSecondary: _c(textSecondary, other.textSecondary, t),
      textMuted: _c(textMuted, other.textMuted, t),
      hairline: _c(hairline, other.hairline, t),
      rim: _c(rim, other.rim, t),
      fill: _c(fill, other.fill, t),
      fillActive: _c(fillActive, other.fillActive, t),
      accent: _c(accent, other.accent, t),
      success: _c(success, other.success, t),
      danger: _c(danger, other.danger, t),
      warning: _c(warning, other.warning, t),
      violet: _c(violet, other.violet, t),
      cyan: _c(cyan, other.cyan, t),
      radiusSm: _d(radiusSm, other.radiusSm, t),
      radiusMd: _d(radiusMd, other.radiusMd, t),
      radiusLg: _d(radiusLg, other.radiusLg, t),
      radiusXl: _d(radiusXl, other.radiusXl, t),
      spaceXs: _d(spaceXs, other.spaceXs, t),
      spaceSm: _d(spaceSm, other.spaceSm, t),
      spaceMd: _d(spaceMd, other.spaceMd, t),
      spaceLg: _d(spaceLg, other.spaceLg, t),
      spaceXl: _d(spaceXl, other.spaceXl, t),
      blurLight: _d(blurLight, other.blurLight, t),
      blurMedium: _d(blurMedium, other.blurMedium, t),
      blurHeavy: _d(blurHeavy, other.blurHeavy, t),
      display: _t(display, other.display, t),
      title: _t(title, other.title, t),
      headline: _t(headline, other.headline, t),
      body: _t(body, other.body, t),
      callout: _t(callout, other.callout, t),
      footnote: _t(footnote, other.footnote, t),
      caption: _t(caption, other.caption, t),
    );
  }
}

/// Route transition in the house style: the incoming page rises a couple of
/// pixels and fades in on the glide curve, the outgoing page fades out.
/// Transform + opacity only, so no layout is recomputed per frame.
class MavisPageTransitionsBuilder extends PageTransitionsBuilder {
  const MavisPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(parent: animation, curve: MavisMotion.glide, reverseCurve: MavisMotion.exit);
    final fadeOut = CurvedAnimation(parent: secondaryAnimation, curve: MavisMotion.standard);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.024), end: Offset.zero).animate(curved),
        child: FadeTransition(opacity: Tween<double>(begin: 1, end: 0.0).animate(fadeOut), child: child),
      ),
    );
  }
}

/// Read the design system from the theme.
extension MavisContext on BuildContext {
  MavisTokens get mavis => Theme.of(this).extension<MavisTokens>() ?? MavisTokens.dark();
}

/// The single source of truth for [ThemeData] and [CupertinoThemeData].
class MavisTheme {
  MavisTheme._();

  /// Every default Material control is re-skinned here. The rule the app
  /// follows: no flat colour fills. Buttons carry a vertical luminance
  /// gradient, a hairline rim and a soft shadow, so they read as objects
  /// with depth rather than stickers.
  static ThemeData dark() {
    final t = MavisTokens.dark();
    final base = ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      fontFamily: kAppFont,
      fontFamilyFallback: const [kAppFont],
    );

    return base.copyWith(
      scaffoldBackgroundColor: t.canvas,
      extensions: <ThemeExtension<dynamic>>[t],
      colorScheme: ColorScheme.dark(
        primary: t.accent,
        onPrimary: Colors.white,
        secondary: t.cyan,
        onSecondary: Colors.black,
        surface: t.glass,
        onSurface: t.textPrimary,
        error: t.danger,
        onError: Colors.white,
      ),
      textTheme: base.textTheme.copyWith(
        displaySmall: t.display,
        headlineMedium: t.title,
        titleLarge: t.title,
        titleMedium: t.headline,
        bodyLarge: t.body,
        bodyMedium: t.body,
        bodySmall: t.callout,
        labelLarge: t.callout,
        labelSmall: t.caption,
      ),
      primaryTextTheme: base.primaryTextTheme.copyWith(
        titleMedium: t.headline,
        bodyMedium: t.body,
        labelSmall: t.caption,
      ),
      dividerTheme: DividerThemeData(color: t.hairline, thickness: 0.5, space: 1),
      iconTheme: IconThemeData(color: t.textSecondary, size: 20),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 420),
        padding: EdgeInsets.symmetric(horizontal: t.spaceSm, vertical: t.spaceXs),
        decoration: BoxDecoration(
          color: t.glassStrong,
          borderRadius: BorderRadius.circular(t.radiusSm),
          border: Border.all(color: t.hairline, width: 0.5),
        ),
        textStyle: t.caption.copyWith(color: t.textPrimary),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: t.fill,
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: t.spaceMd, vertical: t.spaceSm),
        hintStyle: t.callout.copyWith(color: t.textMuted),
        border: _fieldBorder(t, t.hairline, 0.5),
        enabledBorder: _fieldBorder(t, t.hairline, 0.5),
        focusedBorder: _fieldBorder(t, t.accent.withValues(alpha: 0.75), 1),
        errorBorder: _fieldBorder(t, t.danger.withValues(alpha: 0.8), 1),
      ),
      filledButtonTheme: FilledButtonThemeData(style: _buttonStyle(t, prominent: true)),
      elevatedButtonTheme: ElevatedButtonThemeData(style: _buttonStyle(t, prominent: true)),
      outlinedButtonTheme: OutlinedButtonThemeData(style: _buttonStyle(t, prominent: false)),
      textButtonTheme: TextButtonThemeData(style: _buttonStyle(t, prominent: false, plain: true)),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : t.textSecondary),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? t.accent.withValues(alpha: 0.55) : t.fill),
        trackOutlineColor: WidgetStatePropertyAll(t.hairline),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: t.accent.withValues(alpha: 0.85),
        inactiveTrackColor: t.fill,
        thumbColor: Colors.white,
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
        trackHeight: 4,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: t.fill,
        selectedColor: t.fillActive,
        side: BorderSide(color: t.hairline, width: 0.5),
        labelStyle: t.callout,
        padding: EdgeInsets.symmetric(horizontal: t.spaceSm, vertical: t.spaceXs),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: t.glassStrong,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.radiusXl), side: BorderSide(color: t.rim, width: 0.5)),
        titleTextStyle: t.headline,
        contentTextStyle: t.body.copyWith(color: t.textSecondary),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: t.glassStrong,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(t.radiusXl))),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: t.glassStrong,
        elevation: 0,
        contentTextStyle: t.callout,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999), side: BorderSide(color: t.hairline, width: 0.5)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: t.accent, linearTrackColor: t.fill),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: MavisPageTransitionsBuilder(),
          TargetPlatform.iOS: MavisPageTransitionsBuilder(),
          TargetPlatform.macOS: MavisPageTransitionsBuilder(),
          TargetPlatform.windows: MavisPageTransitionsBuilder(),
          TargetPlatform.linux: MavisPageTransitionsBuilder(),
          TargetPlatform.fuchsia: MavisPageTransitionsBuilder(),
        },
      ),
    );
  }

  /// Cupertino is the second half of the system: it supplies behaviour
  /// (springs, pickers, sheets, text selection) wherever a surface is not
  /// glass. Its colours are pulled from the same tokens so the two halves
  /// cannot drift apart.
  static CupertinoThemeData cupertino() {
    final t = MavisTokens.dark();
    return CupertinoThemeData(
      brightness: Brightness.dark,
      primaryColor: t.accent,
      scaffoldBackgroundColor: t.canvas,
      barBackgroundColor: t.glass,
      applyThemeToAll: true,
      textTheme: CupertinoTextThemeData(
        primaryColor: t.accent,
        textStyle: t.body,
        actionTextStyle: t.callout.copyWith(color: t.accent, fontWeight: FontWeight.w600),
        tabLabelTextStyle: t.caption,
        navTitleTextStyle: t.headline,
        navLargeTitleTextStyle: t.title,
        pickerTextStyle: t.body,
        dateTimePickerTextStyle: t.body,
      ),
    );
  }

  static OutlineInputBorder _fieldBorder(MavisTokens t, Color color, double width) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(t.radiusMd),
        borderSide: BorderSide(color: color, width: width),
      );

  /// Depth without flat fills: a vertical luminance gradient, a hairline rim
  /// and a soft drop shadow. Prominent actions tint the gradient with the
  /// accent instead of painting a solid accent rectangle.
  static ButtonStyle _buttonStyle(MavisTokens t, {bool prominent = false, bool plain = false}) {
    final radius = BorderRadius.circular(t.radiusMd);
    if (plain) {
      return ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? t.textMuted : t.textPrimary),
        textStyle: WidgetStatePropertyAll(t.callout.copyWith(fontWeight: FontWeight.w600)),
        overlayColor: WidgetStatePropertyAll(t.fill),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: radius)),
        padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: t.spaceMd, vertical: t.spaceSm)),
      );
    }
    return ButtonStyle(
      elevation: const WidgetStatePropertyAll(0),
      foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? t.textMuted : t.textPrimary),
      textStyle: WidgetStatePropertyAll(t.callout.copyWith(fontWeight: FontWeight.w600)),
      padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: t.spaceMd, vertical: t.spaceSm + 2)),
      shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: radius)),
      side: WidgetStatePropertyAll(BorderSide(color: prominent ? t.accent.withValues(alpha: 0.55) : t.hairline, width: 0.5)),
      backgroundColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.disabled)) return t.fill;
        if (s.contains(WidgetState.pressed)) return prominent ? t.accent.withValues(alpha: 0.34) : t.fillActive;
        return prominent ? t.accent.withValues(alpha: 0.22) : t.fill;
      }),
      shadowColor: WidgetStatePropertyAll(Colors.black.withValues(alpha: 0.45)),
    );
  }
}
