import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

// =============================================================================
// Palettes: the looks the user can choose from (Appearance in More)
// =============================================================================

/// The overall look.
enum ThemeId {
  neon('Neon Dark', 'Near-black with glowing accents'),
  midnight('Midnight', 'A softer, lighter dark'),
  light('Light', 'Bright and clean');

  final String label;
  final String blurb;
  const ThemeId(this.label, this.blurb);
}

/// The accent colour used for buttons, highlights and glows.
enum AccentId {
  teal('Teal', Color(0xFF22D3B6), Color(0xFF38BDF8), Color(0xFF00796B), Color(0xFF0369A1)),
  blue('Blue', Color(0xFF4DA3FF), Color(0xFF22D3EE), Color(0xFF1D5FD1), Color(0xFF0E7490)),
  purple('Purple', Color(0xFFA78BFA), Color(0xFFF472B6), Color(0xFF6D3FD6), Color(0xFFBE185D)),
  pink('Pink', Color(0xFFF472B6), Color(0xFFFB923C), Color(0xFFC2185B), Color(0xFFC2410C)),
  orange('Orange', Color(0xFFFB923C), Color(0xFFFACC15), Color(0xFFC2410C), Color(0xFFA16207)),
  green('Green', Color(0xFF4ADE80), Color(0xFF2DD4BF), Color(0xFF15803D), Color(0xFF0F766E));

  final String label;

  /// Used on dark looks.
  final Color onDark;
  final Color onDark2;

  /// Deeper versions used on the light look, so they stay readable on white.
  final Color onLight;
  final Color onLight2;
  const AccentId(this.label, this.onDark, this.onDark2, this.onLight, this.onLight2);
}

/// Every colour the app uses for one look + accent choice.
@immutable
class AppPalette {
  final bool dark;
  final Color bg, surface, surfaceHigh, surfaceTop, border;
  final Color text, textMuted, textFaint;
  final Color accent, accent2, onAccent;
  final Color success, danger, warning;

  const AppPalette({
    required this.dark,
    required this.bg,
    required this.surface,
    required this.surfaceHigh,
    required this.surfaceTop,
    required this.border,
    required this.text,
    required this.textMuted,
    required this.textFaint,
    required this.accent,
    required this.accent2,
    required this.onAccent,
    required this.success,
    required this.danger,
    required this.warning,
  });

  factory AppPalette.of(ThemeId theme, AccentId accent) {
    switch (theme) {
      case ThemeId.neon:
        return AppPalette(
          dark: true,
          bg: const Color(0xFF070B11),
          surface: const Color(0xFF0F1622),
          surfaceHigh: const Color(0xFF162030),
          surfaceTop: const Color(0xFF1F2B3F),
          border: const Color(0xFF24324A),
          text: const Color(0xFFE9EFF8),
          textMuted: const Color(0xFF93A2BA),
          textFaint: const Color(0xFF6B7A94),
          accent: accent.onDark,
          accent2: accent.onDark2,
          onAccent: const Color(0xFF03130F),
          success: const Color(0xFF34D399),
          danger: const Color(0xFFFF5C7A),
          warning: const Color(0xFFFFB84D),
        );
      case ThemeId.midnight:
        return AppPalette(
          dark: true,
          bg: const Color(0xFF141C2B),
          surface: const Color(0xFF1D283B),
          surfaceHigh: const Color(0xFF263450),
          surfaceTop: const Color(0xFF31415F),
          border: const Color(0xFF3C4E6E),
          text: const Color(0xFFF2F6FC),
          textMuted: const Color(0xFFB4C1D6),
          textFaint: const Color(0xFF8D9BB5),
          accent: accent.onDark,
          accent2: accent.onDark2,
          onAccent: const Color(0xFF03130F),
          success: const Color(0xFF3FE0A5),
          danger: const Color(0xFFFF6B88),
          warning: const Color(0xFFFFC15C),
        );
      case ThemeId.light:
        return AppPalette(
          dark: false,
          bg: const Color(0xFFF2F5F9),
          surface: const Color(0xFFFFFFFF),
          surfaceHigh: const Color(0xFFEAEFF5),
          surfaceTop: const Color(0xFFDDE5EE),
          border: const Color(0xFFCFD8E3),
          text: const Color(0xFF0E1726),
          textMuted: const Color(0xFF4F6079),
          textFaint: const Color(0xFF6E7E96),
          accent: accent.onLight,
          accent2: accent.onLight2,
          onAccent: const Color(0xFFFFFFFF),
          success: const Color(0xFF0B7A52),
          danger: const Color(0xFFC81E45),
          warning: const Color(0xFF9A5200),
        );
    }
  }
}

// =============================================================================
// AppColors: what screens use. Always go through these names, never raw colours.
// =============================================================================

/// The current colours. Screens read these when they build, so they follow the
/// look the user picked. Call [use] (via `ThemeController`) to switch.
class AppColors {
  AppColors._();

  static AppPalette _p = AppPalette.of(ThemeId.midnight, AccentId.teal);

  static AppPalette get current => _p;
  static void use(AppPalette palette) => _p = palette;

  static bool get isDark => _p.dark;

  // Surfaces, from the page background up to raised elements.
  static Color get bg => _p.bg; // page background
  static Color get surface => _p.surface; // cards, sheets, dialogs
  static Color get surfaceHigh => _p.surfaceHigh; // inputs, chips, fills
  static Color get surfaceTop => _p.surfaceTop; // raised or pressed
  static Color get border => _p.border;

  // Text.
  static Color get text => _p.text;
  static Color get textMuted => _p.textMuted;
  static Color get textFaint => _p.textFaint;

  // Accent.
  static Color get accent => _p.accent;
  static Color get accent2 => _p.accent2;
  static Color get onAccent => _p.onAccent; // text/icons on an accent fill
  static Color get accentSoft => _p.accent.withValues(alpha: 0.15); // tinted fills

  // Meaning.
  static Color get success => _p.success; // income, done
  static Color get danger => _p.danger; // expense, errors
  static Color get warning => _p.warning;

  /// The dark base that hero cards fade to. Hero cards stay dark in every look,
  /// so the white text on them is always readable.
  static const _heroBase = Color(0xFF06101C);

  /// Hero cards: big numbers on a deep, accent-tinted glow.
  static LinearGradient get hero => LinearGradient(
        colors: [
          Color.lerp(_p.accent, _heroBase, _p.dark ? 0.55 : 0.5)!,
          Color.lerp(_p.accent2, _heroBase, 0.8)!,
        ],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  static LinearGradient get gradient => LinearGradient(
        colors: [_p.accent, _p.accent2],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  /// A soft coloured glow behind accent elements (gentler on the light look).
  static List<BoxShadow> glow([Color? color, double alpha = 0.35]) => [
        BoxShadow(
          color: (color ?? _p.accent).withValues(alpha: _p.dark ? alpha : alpha * 0.45),
          blurRadius: 22,
          spreadRadius: -4,
        ),
      ];
}

// =============================================================================
// ThemeData
// =============================================================================

/// The app theme for the current [AppColors]. [textTheme] is for tests, so they
/// do not load fonts; the app leaves it null and gets Poppins.
ThemeData buildAppTheme({TextTheme? textTheme}) {
  final dark = AppColors.isDark;
  final brightness = dark ? Brightness.dark : Brightness.light;

  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.accent,
    brightness: brightness,
  ).copyWith(
    primary: AppColors.accent,
    onPrimary: AppColors.onAccent,
    secondary: AppColors.accent2,
    onSecondary: AppColors.onAccent,
    // Tonal buttons: a quiet tint of the accent, with accent text.
    secondaryContainer:
        Color.lerp(AppColors.accent, AppColors.bg, dark ? 0.8 : 0.9),
    onSecondaryContainer: AppColors.accent,
    surface: AppColors.surface,
    onSurface: AppColors.text,
    onSurfaceVariant: AppColors.textMuted,
    error: AppColors.danger,
    outline: AppColors.border,
    outlineVariant: AppColors.border,
    surfaceContainerLowest: AppColors.bg,
    surfaceContainerLow: AppColors.surface,
    surfaceContainer: AppColors.surface,
    surfaceContainerHigh: AppColors.surfaceHigh,
    surfaceContainerHighest: AppColors.surfaceTop,
  );

  final baseText = (textTheme ??
          GoogleFonts.poppinsTextTheme(ThemeData(brightness: brightness).textTheme))
      .apply(bodyColor: AppColors.text, displayColor: AppColors.text);

  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: width),
      );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    primaryColor: AppColors.accent,
    scaffoldBackgroundColor: AppColors.bg,
    canvasColor: AppColors.surface,
    textTheme: baseText,
    dividerColor: AppColors.border,
    dividerTheme: DividerThemeData(color: AppColors.border, space: 1),
    splashFactory: InkSparkle.splashFactory,

    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: AppColors.text,
      iconTheme: IconThemeData(color: AppColors.text),
      titleTextStyle: baseText.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        color: AppColors.text,
      ),
      systemOverlayStyle:
          (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
              .copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: AppColors.bg,
      ),
    ),

    cardTheme: CardThemeData(
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: AppColors.border),
      ),
    ),

    // ---- inputs: filled, rounded, accent ring when focused ----
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surfaceHigh,
      isDense: false,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: border(AppColors.border),
      enabledBorder: border(AppColors.border),
      disabledBorder: border(AppColors.border.withValues(alpha: 0.5)),
      focusedBorder: border(AppColors.accent, 1.6),
      errorBorder: border(AppColors.danger),
      focusedErrorBorder: border(AppColors.danger, 1.6),
      labelStyle: TextStyle(color: AppColors.textMuted),
      floatingLabelStyle: TextStyle(color: AppColors.accent),
      hintStyle: TextStyle(color: AppColors.textFaint),
      prefixIconColor: AppColors.textMuted,
      suffixIconColor: AppColors.textMuted,
      prefixStyle: TextStyle(color: AppColors.textMuted),
      helperStyle: TextStyle(color: AppColors.textMuted),
      errorStyle: TextStyle(color: AppColors.danger),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: AppColors.accent,
      selectionColor: AppColors.accent.withValues(alpha: 0.3),
      selectionHandleColor: AppColors.accent,
    ),

    // ---- buttons ----
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.accent,
        foregroundColor: AppColors.onAccent,
        disabledBackgroundColor: AppColors.surfaceTop,
        disabledForegroundColor: AppColors.textFaint,
        elevation: dark ? 6 : 2,
        shadowColor: AppColors.accent.withValues(alpha: dark ? 0.55 : 0.35),
        minimumSize: const Size(64, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    // No fixed fill colour here: plain FilledButtons use the scheme's primary
    // (accent, with onAccent text) and FilledButton.tonal uses
    // secondaryContainer. A fixed fill would make tonal buttons unreadable.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        disabledBackgroundColor: AppColors.surfaceTop,
        disabledForegroundColor: AppColors.textFaint,
        minimumSize: const Size(64, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        side: BorderSide(color: AppColors.border),
        minimumSize: const Size(64, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.accent,
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: AppColors.accent,
      foregroundColor: AppColors.onAccent,
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: AppColors.text),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: AppColors.surfaceHigh,
        foregroundColor: AppColors.textMuted,
        selectedBackgroundColor: AppColors.accent.withValues(alpha: 0.18),
        selectedForegroundColor: AppColors.accent,
        side: BorderSide(color: AppColors.border),
      ),
    ),

    // ---- chips, switches, progress ----
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.surfaceHigh,
      selectedColor: AppColors.accent.withValues(alpha: 0.18),
      disabledColor: AppColors.surfaceHigh,
      side: BorderSide(color: AppColors.border),
      labelStyle: TextStyle(color: AppColors.text),
      secondaryLabelStyle: TextStyle(color: AppColors.accent),
      iconTheme: IconThemeData(color: AppColors.textMuted),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      showCheckmark: false,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected)
              ? AppColors.onAccent
              : AppColors.textMuted),
      trackColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected)
              ? AppColors.accent
              : AppColors.surfaceTop),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected)
              ? AppColors.accent
              : AppColors.border),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: AppColors.accent,
      linearTrackColor: AppColors.surfaceTop,
      circularTrackColor: AppColors.surfaceTop,
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: AppColors.accent,
      inactiveTrackColor: AppColors.surfaceTop,
      thumbColor: AppColors.accent,
      overlayColor: AppColors.accent.withValues(alpha: 0.18),
      valueIndicatorColor: AppColors.accent,
      valueIndicatorTextStyle: TextStyle(color: AppColors.onAccent),
    ),

    // ---- sheets, dialogs, menus, snackbars ----
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: AppColors.surface,
      modalBarrierColor: const Color(0xB3000000),
      showDragHandle: false,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        side: BorderSide(color: AppColors.border),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: AppColors.border),
      ),
      titleTextStyle: baseText.titleLarge
          ?.copyWith(fontWeight: FontWeight.w700, color: AppColors.text),
      contentTextStyle:
          baseText.bodyMedium?.copyWith(color: AppColors.textMuted),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: AppColors.surfaceHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.border),
      ),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(AppColors.surfaceHigh),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.surfaceTop,
      contentTextStyle: TextStyle(color: AppColors.text),
      actionTextColor: AppColors.accent,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.border),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: AppColors.surfaceTop,
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: TextStyle(color: AppColors.text, fontSize: 12),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: AppColors.textMuted,
      textColor: AppColors.text,
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: AppColors.surfaceHigh,
      headerForegroundColor: AppColors.text,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
  );
}
