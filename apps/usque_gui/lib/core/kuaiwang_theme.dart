import 'package:flutter/material.dart';

import 'kuaiwang_motion.dart';

/// Typeface roles.
///
/// Space Grotesk carries display copy and readouts, Manrope carries the
/// interface, IBM Plex Mono carries machine values such as addresses, ports,
/// and keys. CJK, Hangul, and Arabic-script glyphs fall through to platform
/// families.
class KuaiwangFonts {
  const KuaiwangFonts._();

  static const String display = 'SpaceGrotesk';
  static const String body = 'Manrope';
  static const String mono = 'IBMPlexMono';

  static const List<String> fallback = <String>[
    'Microsoft YaHei UI',
    'Microsoft YaHei',
    'Microsoft JhengHei UI',
    'Microsoft JhengHei',
    'Yu Gothic UI',
    'Malgun Gothic',
    'Segoe UI',
    'Tahoma',
    'Noto Sans CJK SC',
    'Noto Sans SC',
    'Noto Sans CJK TC',
    'Noto Sans TC',
    'Noto Sans JP',
    'Noto Sans KR',
    'Noto Naskh Arabic',
    'Noto Sans Arabic',
    'Leelawadee UI',
    'Noto Sans Thai',
    'Thonburi',
    'Source Han Sans SC',
    'PingFang SC',
    'PingFang TC',
    'PingFang HK',
    'Hiragino Sans',
    'Apple SD Gothic Neo',
    'Geeza Pro',
  ];

  static const List<String> monoFallback = <String>[
    'Cascadia Mono',
    'Consolas',
    'Roboto Mono',
    'monospace',
  ];
}

/// Corner radii. Tighter than Material defaults so panels read as instrument
/// plates rather than pill-shaped cards.
class KuaiwangRadii {
  const KuaiwangRadii._();

  static const double card = 18;
  static const double control = 12;
  static const double chip = 10;
  static const double pill = 999;
}

/// Spacing steps on a 4-pixel grid. Layouts pick a step rather than a value,
/// so neighbouring sections keep one rhythm.
class KuaiwangSpace {
  const KuaiwangSpace._();

  static const double xxs = 4;
  static const double xs = 8;
  static const double s = 12;
  static const double m = 16;
  static const double l = 24;
  static const double xl = 32;
  static const double xxl = 40;
}

class KuaiwangColors {
  const KuaiwangColors._();

  /// Legacy alias for the light brand accent; themed decoration uses tokens.
  static const Color orange = ember;

  /// Interactive accent, light theme. Reaches 4.5:1 on white.
  static const Color ember = Color(0xFFFF4D8D);

  /// Interactive accent, dark theme.
  static const Color emberLight = Color(0xFFFF7EB3);

  static const Color ink = Color(0xFF1C1B18);
  static const Color canvas = Color(0xFFF5F4F1);
  static const Color canvasDark = Color(0xFF0E0E10);

  static const Color success = Color(0xFF128257);
  static const Color successLight = Color(0xFF4ADE9C);
  static const Color caution = Color(0xFFA15C00);
  static const Color cautionLight = Color(0xFFF2B24C);
  static const Color danger = Color(0xFFB3261E);
  static const Color dangerLight = Color(0xFFFFB4AB);

  static const Color inbound = Color(0xFF17708C);
  static const Color inboundLight = Color(0xFF7FCEE8);

  /// Upload traffic. A violet hue keeps data apart from the orange interactive
  /// accent; contrast on each canvas matches [inbound].
  static const Color outbound = Color(0xFF7A4CC9);
  static const Color outboundLight = Color(0xFFC4A5FF);

  /// Legacy alias; new code should use [caution].
  static const Color warning = caution;
}

/// Semantic colours that Material's [ColorScheme] has no slot for.
@immutable
class KuaiwangTokens extends ThemeExtension<KuaiwangTokens> {
  const KuaiwangTokens({
    required this.canvas,
    required this.hairline,
    required this.hairlineStrong,
    required this.brand,
    required this.brandSoft,
    required this.success,
    required this.caution,
    required this.danger,
    required this.inbound,
    required this.outbound,
    required this.ringTrack,
    required this.tint,
  });

  /// Page background behind every panel.
  final Color canvas;

  /// Default 1px separator and panel border.
  final Color hairline;

  /// Border for hovered panels and outlined controls.
  final Color hairlineStrong;

  /// The Kuaiwang orange, unchanged across themes.
  final Color brand;

  /// Brand wash for decorative fills.
  final Color brandSoft;

  final Color success;
  final Color caution;
  final Color danger;

  /// Download metric.
  final Color inbound;

  /// Upload metric.
  final Color outbound;

  /// Unlit bezel ticks on the connection ring.
  final Color ringTrack;

  /// Alpha used for soft status fills, so tints stay consistent app-wide.
  final double tint;

  static KuaiwangTokens of(BuildContext context) {
    final KuaiwangTokens? tokens = Theme.of(context).extension<KuaiwangTokens>();
    assert(
      tokens != null,
      'KuaiwangTokens missing from Theme; use KuaiwangTheme.light/dark',
    );
    return tokens ?? _light;
  }

  @override
  KuaiwangTokens copyWith({
    Color? canvas,
    Color? hairline,
    Color? hairlineStrong,
    Color? brand,
    Color? brandSoft,
    Color? success,
    Color? caution,
    Color? danger,
    Color? inbound,
    Color? outbound,
    Color? ringTrack,
    double? tint,
  }) {
    return KuaiwangTokens(
      canvas: canvas ?? this.canvas,
      hairline: hairline ?? this.hairline,
      hairlineStrong: hairlineStrong ?? this.hairlineStrong,
      brand: brand ?? this.brand,
      brandSoft: brandSoft ?? this.brandSoft,
      success: success ?? this.success,
      caution: caution ?? this.caution,
      danger: danger ?? this.danger,
      inbound: inbound ?? this.inbound,
      outbound: outbound ?? this.outbound,
      ringTrack: ringTrack ?? this.ringTrack,
      tint: tint ?? this.tint,
    );
  }

  @override
  KuaiwangTokens lerp(covariant KuaiwangTokens? other, double t) {
    if (other == null) return this;
    return KuaiwangTokens(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      hairlineStrong: Color.lerp(hairlineStrong, other.hairlineStrong, t)!,
      brand: Color.lerp(brand, other.brand, t)!,
      brandSoft: Color.lerp(brandSoft, other.brandSoft, t)!,
      success: Color.lerp(success, other.success, t)!,
      caution: Color.lerp(caution, other.caution, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      inbound: Color.lerp(inbound, other.inbound, t)!,
      outbound: Color.lerp(outbound, other.outbound, t)!,
      ringTrack: Color.lerp(ringTrack, other.ringTrack, t)!,
      tint: t < 0.5 ? tint : other.tint,
    );
  }

  static const KuaiwangTokens _light = KuaiwangTokens(
    canvas: KuaiwangColors.canvas,
    hairline: Color(0xFFE4E1DA),
    hairlineStrong: Color(0xFFCFCABF),
    brand: KuaiwangColors.ember,
    brandSoft: Color(0xFFFFE4EC),
    success: KuaiwangColors.success,
    caution: KuaiwangColors.caution,
    danger: KuaiwangColors.danger,
    inbound: KuaiwangColors.inbound,
    outbound: KuaiwangColors.outbound,
    ringTrack: Color(0xFFD8D4CB),
    tint: 0.12,
  );

  static const KuaiwangTokens _dark = KuaiwangTokens(
    canvas: KuaiwangColors.canvasDark,
    hairline: Color(0xFF2A2A2F),
    hairlineStrong: Color(0xFF3C3C43),
    brand: KuaiwangColors.emberLight,
    brandSoft: Color(0xFF3A1226),
    success: KuaiwangColors.successLight,
    caution: KuaiwangColors.cautionLight,
    danger: KuaiwangColors.dangerLight,
    inbound: KuaiwangColors.inboundLight,
    outbound: KuaiwangColors.outboundLight,
    ringTrack: Color(0xFF35353B),
    tint: 0.16,
  );
}

class KuaiwangTheme {
  const KuaiwangTheme._();

  static ThemeData light() => _build(_lightScheme, KuaiwangTokens._light);

  static ThemeData dark() => _build(_darkScheme, KuaiwangTokens._dark);

  static const ColorScheme _lightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: KuaiwangColors.ember,
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFFFE4EC),
    onPrimaryContainer: Color(0xFF8A1645),
    secondary: Color(0xFFB3456B),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFFFE4EC),
    onSecondaryContainer: Color(0xFF4A0D26),
    tertiary: KuaiwangColors.inbound,
    onTertiary: Color(0xFFFFFFFF),
    tertiaryContainer: Color(0xFFD5EAF2),
    onTertiaryContainer: Color(0xFF06364A),
    error: KuaiwangColors.danger,
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFFBE6E4),
    onErrorContainer: Color(0xFF7A1710),
    surface: Color(0xFFFFFFFF),
    onSurface: KuaiwangColors.ink,
    onSurfaceVariant: Color(0xFF5D5A52),
    surfaceDim: Color(0xFFE7E4DD),
    surfaceBright: Color(0xFFFFFFFF),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFFAF9F6),
    surfaceContainer: Color(0xFFF3F1EC),
    surfaceContainerHigh: Color(0xFFEDEBE4),
    surfaceContainerHighest: Color(0xFFE7E4DC),
    outline: Color(0xFF8E8A80),
    outlineVariant: Color(0xFFE4E1DA),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: Color(0xFF31302C),
    onInverseSurface: Color(0xFFF5F3EE),
    inversePrimary: Color(0xFFFF7EB3),
    surfaceTint: Color(0x00000000),
  );

  static const ColorScheme _darkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: KuaiwangColors.emberLight,
    onPrimary: Color(0xFF4A0D26),
    primaryContainer: Color(0xFF6B1C3D),
    onPrimaryContainer: Color(0xFFFFD9E6),
    secondary: Color(0xFFFFB3CE),
    onSecondary: Color(0xFF3B2712),
    secondaryContainer: Color(0xFF3A1226),
    onSecondaryContainer: Color(0xFFFFE4EC),
    tertiary: KuaiwangColors.inboundLight,
    onTertiary: Color(0xFF00363F),
    tertiaryContainer: Color(0xFF124E5F),
    onTertiaryContainer: Color(0xFFCDEBF6),
    error: KuaiwangColors.dangerLight,
    onError: Color(0xFF690005),
    errorContainer: Color(0xFF6B1F1A),
    onErrorContainer: Color(0xFFFFDAD6),
    surface: Color(0xFF18181A),
    onSurface: Color(0xFFECEAE6),
    onSurfaceVariant: Color(0xFFA5A29B),
    surfaceDim: Color(0xFF0E0E10),
    surfaceBright: Color(0xFF2A2A2E),
    surfaceContainerLowest: Color(0xFF121213),
    surfaceContainerLow: Color(0xFF1A1A1D),
    surfaceContainer: Color(0xFF1F1F23),
    surfaceContainerHigh: Color(0xFF26262A),
    surfaceContainerHighest: Color(0xFF2D2D32),
    outline: Color(0xFF6E6B65),
    outlineVariant: Color(0xFF2A2A2F),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: Color(0xFFECEAE6),
    onInverseSurface: Color(0xFF1C1B18),
    inversePrimary: KuaiwangColors.ember,
    surfaceTint: Color(0x00000000),
  );

  /// Digits share one advance width in every bundled face that supports it.
  static const List<FontFeature> tabularFigures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  /// Opaque machine text: keys, hashes, identifiers, package names,
  /// configuration and logs. Addresses and counts use [address].
  static TextStyle mono(
    BuildContext context, {
    double? size,
    FontWeight weight = FontWeight.w400,
    Color? color,
  }) {
    return TextStyle(
      fontFamily: KuaiwangFonts.mono,
      fontFamilyFallback: KuaiwangFonts.monoFallback,
      fontSize: size ?? 13,
      fontWeight: weight,
      height: 1.35,
      letterSpacing: 0,
      color: color ?? Theme.of(context).colorScheme.onSurface,
    );
  }

  /// Addresses, ports, versions and counts. The body face with tabular figures
  /// keeps digits aligned without a typewriter texture beside the UI text.
  static TextStyle address(
    BuildContext context, {
    double? size,
    FontWeight weight = FontWeight.w400,
    Color? color,
  }) {
    return TextStyle(
      fontFamily: KuaiwangFonts.body,
      fontFamilyFallback: KuaiwangFonts.fallback,
      fontSize: size ?? 13,
      fontWeight: weight,
      height: 1.35,
      letterSpacing: 0,
      fontFeatures: tabularFigures,
      color: color ?? Theme.of(context).colorScheme.onSurface,
    );
  }

  /// Live readouts such as rates, protocols and durations. Tabular figures
  /// keep changing digits from shifting adjacent text.
  static TextStyle readout(
    BuildContext context, {
    double? size,
    FontWeight weight = FontWeight.w600,
    Color? color,
  }) {
    return TextStyle(
      fontFamily: KuaiwangFonts.display,
      fontFamilyFallback: KuaiwangFonts.fallback,
      fontSize: size ?? 13.5,
      fontWeight: weight,
      height: 1.3,
      letterSpacing: 0,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      color: color ?? Theme.of(context).colorScheme.onSurface,
    );
  }

  static const TextTheme _textTheme = TextTheme(
    displayLarge: TextStyle(
      fontFamily: KuaiwangFonts.display,
      fontFamilyFallback: KuaiwangFonts.fallback,
      fontSize: 44,
      fontWeight: FontWeight.w600,
      letterSpacing: -1.6,
      height: 1.05,
    ),
    displayMedium: TextStyle(
      fontFamily: KuaiwangFonts.display,
      fontFamilyFallback: KuaiwangFonts.fallback,
      fontSize: 36,
      fontWeight: FontWeight.w600,
      letterSpacing: -1.2,
      height: 1.08,
    ),
    displaySmall: TextStyle(
      fontFamily: KuaiwangFonts.display,
      fontFamilyFallback: KuaiwangFonts.fallback,
      fontSize: 29,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.9,
      height: 1.1,
    ),
    headlineLarge: TextStyle(
      fontFamily: KuaiwangFonts.display,
      fontFamilyFallback: KuaiwangFonts.fallback,
      fontSize: 26,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.7,
      height: 1.14,
    ),
    headlineMedium: TextStyle(
      fontFamily: KuaiwangFonts.display,
      fontFamilyFallback: KuaiwangFonts.fallback,
      fontSize: 23,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.5,
      height: 1.18,
    ),
    headlineSmall: TextStyle(
      fontFamily: KuaiwangFonts.display,
      fontFamilyFallback: KuaiwangFonts.fallback,
      fontSize: 19,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.3,
      height: 1.2,
    ),
    titleLarge: TextStyle(
      fontFamily: KuaiwangFonts.display,
      fontFamilyFallback: KuaiwangFonts.fallback,
      fontSize: 17,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.2,
      height: 1.25,
    ),
    titleMedium: TextStyle(
      fontFamily: KuaiwangFonts.body,
      fontFamilyFallback: KuaiwangFonts.fallback,
      fontSize: 14.5,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.05,
      height: 1.3,
    ),
    titleSmall: TextStyle(
      fontFamily: KuaiwangFonts.body,
      fontFamilyFallback: KuaiwangFonts.fallback,
      fontSize: 13,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
      height: 1.3,
    ),
    bodyLarge: TextStyle(
      fontFamily: KuaiwangFonts.body,
      fontFamilyFallback: KuaiwangFonts.fallback,
      fontSize: 14.5,
      fontWeight: FontWeight.w400,
      height: 1.5,
    ),
    bodyMedium: TextStyle(
      fontFamily: KuaiwangFonts.body,
      fontFamilyFallback: KuaiwangFonts.fallback,
      fontSize: 13,
      fontWeight: FontWeight.w400,
      height: 1.45,
    ),
    bodySmall: TextStyle(
      fontFamily: KuaiwangFonts.body,
      fontFamilyFallback: KuaiwangFonts.fallback,
      fontSize: 12,
      fontWeight: FontWeight.w400,
      height: 1.4,
    ),
    labelLarge: TextStyle(
      fontFamily: KuaiwangFonts.body,
      fontFamilyFallback: KuaiwangFonts.fallback,
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.1,
      height: 1.2,
    ),
    labelMedium: TextStyle(
      fontFamily: KuaiwangFonts.body,
      fontFamilyFallback: KuaiwangFonts.fallback,
      fontSize: 12,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.2,
      height: 1.2,
    ),
    labelSmall: TextStyle(
      fontFamily: KuaiwangFonts.body,
      fontFamilyFallback: KuaiwangFonts.fallback,
      fontSize: 10.5,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.9,
      height: 1.2,
    ),
  );

  static ThemeData _build(ColorScheme scheme, KuaiwangTokens tokens) {
    final TextTheme text = _textTheme.apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: scheme.brightness,
      scaffoldBackgroundColor: tokens.canvas,
      canvasColor: tokens.canvas,
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
      textTheme: text,
      extensions: <ThemeExtension<dynamic>>[tokens],
      dividerColor: tokens.hairline,
      dividerTheme: DividerThemeData(
        color: tokens.hairline,
        thickness: 1,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KuaiwangRadii.card),
          side: BorderSide(color: tokens.hairline),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerLow,
        hintStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        labelStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        floatingLabelStyle: text.labelMedium?.copyWith(color: scheme.primary),
        helperStyle: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        errorStyle: text.bodySmall?.copyWith(color: scheme.error),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: _fieldBorder(tokens.hairline),
        enabledBorder: _fieldBorder(tokens.hairline),
        disabledBorder: _fieldBorder(tokens.hairline),
        focusedBorder: _fieldBorder(scheme.primary, width: 1.6),
        errorBorder: _fieldBorder(scheme.error),
        focusedErrorBorder: _fieldBorder(scheme.error, width: 1.6),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          textStyle: text.labelLarge,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KuaiwangRadii.control),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          textStyle: text.labelLarge,
          foregroundColor: scheme.onSurface,
          side: BorderSide(color: tokens.hairlineStrong),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KuaiwangRadii.control),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          textStyle: text.labelLarge,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KuaiwangRadii.chip),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KuaiwangRadii.chip),
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          textStyle: text.labelLarge,
          side: BorderSide(color: tokens.hairlineStrong),
          selectedBackgroundColor: scheme.primary.withValues(
            alpha: tokens.tint,
          ),
          selectedForegroundColor: scheme.primary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KuaiwangRadii.control),
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: tokens.canvas,
        indicatorColor: scheme.primary.withValues(alpha: tokens.tint),
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KuaiwangRadii.control),
        ),
        selectedIconTheme: IconThemeData(color: scheme.primary, size: 21),
        unselectedIconTheme: IconThemeData(
          color: scheme.onSurfaceVariant,
          size: 21,
        ),
        selectedLabelTextStyle: text.labelLarge?.copyWith(
          color: scheme.onSurface,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelTextStyle: text.labelLarge?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        useIndicator: true,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 66,
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        indicatorColor: scheme.primary.withValues(alpha: tokens.tint),
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KuaiwangRadii.chip),
        ),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? text.labelMedium?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w700,
                )
              : text.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 21,
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? scheme.onPrimary : null,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? scheme.primary : null,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.transparent
              : tokens.hairlineStrong,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        side: BorderSide(color: tokens.hairlineStrong, width: 1.6),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        titleTextStyle: text.bodyLarge,
        subtitleTextStyle: text.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KuaiwangRadii.chip),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleTextStyle: text.headlineSmall,
        contentTextStyle: text.bodyMedium,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KuaiwangRadii.card),
          side: BorderSide(color: tokens.hairline),
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll<Color>(scheme.surface),
          surfaceTintColor: const WidgetStatePropertyAll<Color>(
            Colors.transparent,
          ),
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(KuaiwangRadii.control),
              side: BorderSide(color: tokens.hairline),
            ),
          ),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KuaiwangRadii.control),
          side: BorderSide(color: tokens.hairline),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: text.bodyMedium?.copyWith(
          color: scheme.onInverseSurface,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KuaiwangRadii.control),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        textStyle: text.bodySmall?.copyWith(color: scheme.onInverseSurface),
        decoration: BoxDecoration(
          color: scheme.inverseSurface,
          borderRadius: BorderRadius.circular(8),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: tokens.canvas,
        surfaceTintColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.headlineSmall,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: tokens.hairline,
        circularTrackColor: Colors.transparent,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll<double>(8),
        radius: const Radius.circular(8),
        thumbColor: WidgetStatePropertyAll<Color>(
          scheme.onSurfaceVariant.withValues(alpha: 0.28),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: KuaiwangPageTransitionsBuilder(),
          TargetPlatform.windows: KuaiwangPageTransitionsBuilder(),
          TargetPlatform.linux: KuaiwangPageTransitionsBuilder(),
          TargetPlatform.macOS: KuaiwangPageTransitionsBuilder(),
          TargetPlatform.iOS: KuaiwangPageTransitionsBuilder(),
          TargetPlatform.fuchsia: KuaiwangPageTransitionsBuilder(),
        },
      ),
    );
  }

  static OutlineInputBorder _fieldBorder(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(KuaiwangRadii.control),
      borderSide: BorderSide(color: color, width: width),
    );
  }
}
