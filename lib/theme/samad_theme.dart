import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Design tokens derived from Samad `frontend/src/styles/workspace.css`.
///
/// Solid, grounded surfaces with 1px structural rules and emerald action ink —
/// no glassmorphism, backdrop blur, neon glow, or decorative gradients.
@immutable
class SamadColors extends ThemeExtension<SamadColors> {
  const SamadColors({
    required this.paper,
    required this.paper2,
    required this.paper3,
    required this.rule,
    required this.rule2,
    required this.field,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.action,
    required this.actionHover,
    required this.onAction,
    required this.wash,
    required this.washLine,
    required this.brass,
    required this.brassInk,
    required this.ok,
    required this.okInk,
    required this.okBg,
    required this.bad,
    required this.badInk,
    required this.badBg,
  });

  /// Light theme palette matching `/crm` (`workspace.css:22-50`).
  static const SamadColors light = SamadColors(
    paper: Color(0xFFF4F6F8),
    paper2: Color(0xFFFEFEFF),
    paper3: Color(0xFFEDF0F4),
    rule: Color(0xFFE4E6EA),
    rule2: Color(0xFFD1D4DB),
    field: Color(0xFF8A8F98),
    ink: Color(0xFF1C222C),
    ink2: Color(0xFF4D535E),
    ink3: Color(0xFF666C77),
    action: Color(0xFF007B53),
    actionHover: Color(0xFF006344),
    onAction: Color(0xFFFBFCFD),
    wash: Color(0xFFDCF8EA),
    washLine: Color(0xFF9FDEC2),
    brass: Color(0xFFD79628),
    brassInk: Color(0xFF8B5500),
    ok: Color(0xFF2C965D),
    okInk: Color(0xFF005E31),
    okBg: Color(0xFFD8F8E2),
    bad: Color(0xFFCC3430),
    badInk: Color(0xFFA51F1E),
    badBg: Color(0xFFFFE9E6),
  );

  /// Dark theme palette matching `/crm` (`workspace.css:80-109`).
  static const SamadColors dark = SamadColors(
    paper: Color(0xFF0E131C),
    paper2: Color(0xFF161B25),
    paper3: Color(0xFF212631),
    rule: Color(0xFF282D37),
    rule2: Color(0xFF3D424E),
    field: Color(0xFF6E7581),
    ink: Color(0xFFECEEF3),
    ink2: Color(0xFFBCC1CA),
    ink3: Color(0xFF999FA9),
    action: Color(0xFF3AD198),
    actionHover: Color(0xFF6CE2AF),
    onAction: Color(0xFF0E131C),
    wash: Color(0xFF0B3627),
    washLine: Color(0xFF0E6549),
    brass: Color(0xFFE6B55D),
    brassInk: Color(0xFFEBC57D),
    ok: Color(0xFF60BB83),
    okInk: Color(0xFF8ED8A8),
    okBg: Color(0xFF193825),
    bad: Color(0xFFE66F64),
    badInk: Color(0xFFFDB1A8),
    badBg: Color(0xFF4D2622),
  );

  final Color paper;
  final Color paper2;
  final Color paper3;
  final Color rule;
  final Color rule2;
  final Color field;
  final Color ink;
  final Color ink2;
  final Color ink3;
  final Color action;
  final Color actionHover;
  final Color onAction;
  final Color wash;
  final Color washLine;
  final Color brass;
  final Color brassInk;
  final Color ok;
  final Color okInk;
  final Color okBg;
  final Color bad;
  final Color badInk;
  final Color badBg;

  @override
  SamadColors copyWith({
    Color? paper,
    Color? paper2,
    Color? paper3,
    Color? rule,
    Color? rule2,
    Color? field,
    Color? ink,
    Color? ink2,
    Color? ink3,
    Color? action,
    Color? actionHover,
    Color? onAction,
    Color? wash,
    Color? washLine,
    Color? brass,
    Color? brassInk,
    Color? ok,
    Color? okInk,
    Color? okBg,
    Color? bad,
    Color? badInk,
    Color? badBg,
  }) {
    return SamadColors(
      paper: paper ?? this.paper,
      paper2: paper2 ?? this.paper2,
      paper3: paper3 ?? this.paper3,
      rule: rule ?? this.rule,
      rule2: rule2 ?? this.rule2,
      field: field ?? this.field,
      ink: ink ?? this.ink,
      ink2: ink2 ?? this.ink2,
      ink3: ink3 ?? this.ink3,
      action: action ?? this.action,
      actionHover: actionHover ?? this.actionHover,
      onAction: onAction ?? this.onAction,
      wash: wash ?? this.wash,
      washLine: washLine ?? this.washLine,
      brass: brass ?? this.brass,
      brassInk: brassInk ?? this.brassInk,
      ok: ok ?? this.ok,
      okInk: okInk ?? this.okInk,
      okBg: okBg ?? this.okBg,
      bad: bad ?? this.bad,
      badInk: badInk ?? this.badInk,
      badBg: badBg ?? this.badBg,
    );
  }

  @override
  SamadColors lerp(covariant ThemeExtension<SamadColors>? other, double t) {
    if (other is! SamadColors) {
      return this;
    }
    return SamadColors(
      paper: Color.lerp(paper, other.paper, t) ?? paper,
      paper2: Color.lerp(paper2, other.paper2, t) ?? paper2,
      paper3: Color.lerp(paper3, other.paper3, t) ?? paper3,
      rule: Color.lerp(rule, other.rule, t) ?? rule,
      rule2: Color.lerp(rule2, other.rule2, t) ?? rule2,
      field: Color.lerp(field, other.field, t) ?? field,
      ink: Color.lerp(ink, other.ink, t) ?? ink,
      ink2: Color.lerp(ink2, other.ink2, t) ?? ink2,
      ink3: Color.lerp(ink3, other.ink3, t) ?? ink3,
      action: Color.lerp(action, other.action, t) ?? action,
      actionHover: Color.lerp(actionHover, other.actionHover, t) ?? actionHover,
      onAction: Color.lerp(onAction, other.onAction, t) ?? onAction,
      wash: Color.lerp(wash, other.wash, t) ?? wash,
      washLine: Color.lerp(washLine, other.washLine, t) ?? washLine,
      brass: Color.lerp(brass, other.brass, t) ?? brass,
      brassInk: Color.lerp(brassInk, other.brassInk, t) ?? brassInk,
      ok: Color.lerp(ok, other.ok, t) ?? ok,
      okInk: Color.lerp(okInk, other.okInk, t) ?? okInk,
      okBg: Color.lerp(okBg, other.okBg, t) ?? okBg,
      bad: Color.lerp(bad, other.bad, t) ?? bad,
      badInk: Color.lerp(badInk, other.badInk, t) ?? badInk,
      badBg: Color.lerp(badBg, other.badBg, t) ?? badBg,
    );
  }
}

/// Radius constants mirroring `workspace.css:14-19`.
abstract final class SamadRadius {
  static const double cell = 6;
  static const double control = 8;
  static const double panel = 12;
  static const double pill = 999;

  static const BorderRadius controlBorder = BorderRadius.all(
    Radius.circular(control),
  );
  static const BorderRadius panelBorder = BorderRadius.all(
    Radius.circular(panel),
  );
  static const BorderRadius sheetTopBorder = BorderRadius.vertical(
    top: Radius.circular(panel),
  );
}

/// Convenience accessor for Samad design tokens from a [BuildContext].
extension SamadThemeContext on BuildContext {
  SamadColors get samadColors {
    final extension = Theme.of(this).extension<SamadColors>();
    if (extension != null) {
      return extension;
    }
    return Theme.of(this).brightness == Brightness.dark
        ? SamadColors.dark
        : SamadColors.light;
  }
}

/// Material 3 light & dark themes built strictly from Samad workspace tokens.
abstract final class SamadTheme {
  static ThemeData get light =>
      _build(brightness: Brightness.light, colors: SamadColors.light);

  static ThemeData get dark =>
      _build(brightness: Brightness.dark, colors: SamadColors.dark);

  /// Returns status & navigation bar overlay styling synced to [brightness].
  static SystemUiOverlayStyle overlayStyleFor(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final colors = isDark ? SamadColors.dark : SamadColors.light;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: colors.paper2,
      systemNavigationBarDividerColor: colors.rule,
      systemNavigationBarIconBrightness: isDark
          ? Brightness.light
          : Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    );
  }

  /// Resolves the active `paper` canvas color for initial WebView paint.
  static Color paperColorFor(Brightness brightness) =>
      brightness == Brightness.dark
      ? SamadColors.dark.paper
      : SamadColors.light.paper;

  static ThemeData _build({
    required Brightness brightness,
    required SamadColors colors,
  }) {
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: colors.action,
      onPrimary: colors.onAction,
      primaryContainer: colors.wash,
      onPrimaryContainer: colors.ink,
      secondary: colors.ink2,
      onSecondary: colors.paper2,
      secondaryContainer: colors.paper3,
      onSecondaryContainer: colors.ink,
      tertiary: colors.brass,
      onTertiary: brightness == Brightness.dark ? colors.paper : Colors.white,
      error: colors.bad,
      onError: Colors.white,
      errorContainer: colors.badBg,
      onErrorContainer: colors.badInk,
      surface: colors.paper2,
      onSurface: colors.ink,
      onSurfaceVariant: colors.ink2,
      outline: colors.rule2,
      outlineVariant: colors.rule,
      surfaceContainerLowest: colors.paper2,
      surfaceContainerLow: colors.paper,
      surfaceContainer: colors.paper2,
      surfaceContainerHigh: colors.paper3,
      surfaceContainerHighest: colors.paper3,
    );

    final baseTextTheme = brightness == Brightness.dark
        ? Typography.material2021().white
        : Typography.material2021().black;

    final textTheme = baseTextTheme
        .copyWith(
          headlineSmall: TextStyle(
            fontSize: 20,
            height: 1.25,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            color: colors.ink,
          ),
          titleMedium: TextStyle(
            fontSize: 16,
            height: 1.3,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
            color: colors.ink,
          ),
          titleSmall: TextStyle(
            fontSize: 14,
            height: 1.3,
            fontWeight: FontWeight.w600,
            color: colors.ink,
          ),
          bodyMedium: TextStyle(
            fontSize: 14,
            height: 1.45,
            fontWeight: FontWeight.w400,
            color: colors.ink,
          ),
          bodySmall: TextStyle(
            fontSize: 13,
            height: 1.4,
            fontWeight: FontWeight.w400,
            color: colors.ink2,
          ),
          labelLarge: TextStyle(
            fontSize: 14,
            height: 1.2,
            fontWeight: FontWeight.w600,
            color: colors.ink,
          ),
          labelMedium: TextStyle(
            fontSize: 12,
            height: 1.2,
            fontWeight: FontWeight.w500,
            color: colors.ink2,
          ),
          labelSmall: TextStyle(
            fontSize: 12,
            height: 1.2,
            fontWeight: FontWeight.w500,
            color: colors.ink3,
          ),
        )
        .apply(bodyColor: colors.ink, displayColor: colors.ink);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colors.paper,
      canvasColor: colors.paper2,
      dividerColor: colors.rule,
      textTheme: textTheme,
      splashFactory: InkRipple.splashFactory,
      extensions: <ThemeExtension<dynamic>>[colors],
      dividerTheme: DividerThemeData(
        color: colors.rule,
        thickness: 1,
        space: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colors.action,
          foregroundColor: colors.onAction,
          minimumSize: const Size(0, 48),
          elevation: 0,
          shape: const RoundedRectangleBorder(
            borderRadius: SamadRadius.controlBorder,
          ),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.ink,
          minimumSize: const Size(0, 48),
          elevation: 0,
          side: BorderSide(color: colors.rule2),
          shape: const RoundedRectangleBorder(
            borderRadius: SamadRadius.controlBorder,
          ),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors.action,
          minimumSize: const Size(44, 44),
          shape: const RoundedRectangleBorder(
            borderRadius: SamadRadius.controlBorder,
          ),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: colors.ink2,
          minimumSize: const Size(44, 44),
          shape: const RoundedRectangleBorder(
            borderRadius: SamadRadius.controlBorder,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.paper2,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: colors.paper2,
        elevation: 0,
        modalElevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: SamadRadius.sheetTopBorder,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.paper2,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: SamadRadius.panelBorder,
          side: BorderSide(color: colors.rule),
        ),
        titleTextStyle: textTheme.titleMedium,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: colors.ink2),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: brightness == Brightness.dark
            ? colors.paper3
            : colors.ink,
        contentTextStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: brightness == Brightness.dark ? colors.ink : colors.paper2,
        ),
        actionTextColor: colors.action,
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: SamadRadius.controlBorder,
          side: BorderSide(
            color: brightness == Brightness.dark ? colors.rule2 : colors.ink,
          ),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.action,
        linearTrackColor: colors.rule,
      ),
    );
  }
}
