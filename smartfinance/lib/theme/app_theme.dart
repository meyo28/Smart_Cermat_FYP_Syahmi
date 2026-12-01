import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// The app's colours. SmartCermat is a dark, neon-accent app: use these names
/// instead of raw colours so every screen stays consistent.
class AppColors {
  AppColors._();

  // Surfaces, darkest to lightest.
  static const bg = Color(0xFF070B11); // page background
  static const surface = Color(0xFF0F1622); // cards, sheets, dialogs
  static const surfaceHigh = Color(0xFF162030); // inputs, chips, fills
  static const surfaceTop = Color(0xFF1F2B3F); // raised or pressed

  static const border = Color(0xFF24324A);

  // Text.
  static const text = Color(0xFFE9EFF8);
  static const textMuted = Color(0xFF93A2BA);
  static const textFaint = Color(0xFF5F6E87);

  // Neon accents.
  static const accent = Color(0xFF22D3B6); // teal
  static const accent2 = Color(0xFF38BDF8); // cyan-blue
  static const onAccent = Color(0xFF03130F); // text/icons on an accent fill
  static const accentSoft = Color(0x2622D3B6); // accent at 15%: tinted fills

  // Meaning.
  static const success = Color(0xFF34D399); // income, done
  static const danger = Color(0xFFFF5C7A); // expense, errors
  static const warning = Color(0xFFFFB84D);

  /// Hero cards (big numbers on a deep teal-to-navy glow).
  static const hero = LinearGradient(
    colors: [Color(0xFF0C6B73), Color(0xFF0A2540)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const gradient = LinearGradient(
    colors: [accent, accent2],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  /// A soft coloured glow to put behind accent elements.
  static List<BoxShadow> glow([Color color = accent, double alpha = 0.35]) => [
        BoxShadow(
          color: color.withValues(alpha: alpha),
          blurRadius: 22,
          spreadRadius: -4,
        ),
      ];
}

/// The app theme. [textTheme] is for tests, so they do not load fonts; the app
/// leaves it null and gets Poppins.
ThemeData buildAppTheme({TextTheme? textTheme}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.accent,
    brightness: Brightness.dark,
  ).copyWith(
    primary: AppColors.accent,
    onPrimary: AppColors.onAccent,
    secondary: AppColors.accent2,
    onSecondary: AppColors.onAccent,
    secondaryContainer: const Color(0xFF0F3A3F), // tonal buttons: deep teal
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
          GoogleFonts.poppinsTextTheme(ThemeData.dark().textTheme))
      .apply(bodyColor: AppColors.text, displayColor: AppColors.text);

  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: width),
      );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    primaryColor: AppColors.accent,
    scaffoldBackgroundColor: AppColors.bg,
    canvasColor: AppColors.surface,
    textTheme: baseText,
    dividerColor: AppColors.border,
    dividerTheme: const DividerThemeData(color: AppColors.border, space: 1),
    splashFactory: InkSparkle.splashFactory,

    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: AppColors.text,
      iconTheme: const IconThemeData(color: AppColors.text),
      titleTextStyle: baseText.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        color: AppColors.text,
      ),
      systemOverlayStyle: SystemUiOverlayStyle.light.copyWith(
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
        side: const BorderSide(color: AppColors.border),
      ),
    ),

    // ---- inputs: filled, rounded, neon ring when focused ----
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
      labelStyle: const TextStyle(color: AppColors.textMuted),
      floatingLabelStyle: const TextStyle(color: AppColors.accent),
      hintStyle: const TextStyle(color: AppColors.textFaint),
      prefixIconColor: AppColors.textMuted,
      suffixIconColor: AppColors.textMuted,
      prefixStyle: const TextStyle(color: AppColors.textMuted),
      helperStyle: const TextStyle(color: AppColors.textMuted),
      errorStyle: const TextStyle(color: AppColors.danger),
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
        elevation: 6,
        shadowColor: AppColors.accent.withValues(alpha: 0.55),
        minimumSize: const Size(64, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    // No fixed fill colour here: plain FilledButtons use the scheme's primary
    // (neon accent, dark text) and FilledButton.tonal uses secondaryContainer.
    // A fixed fill would make tonal buttons accent-on-accent and unreadable.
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
        side: const BorderSide(color: AppColors.border),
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
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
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
        side: const BorderSide(color: AppColors.border),
      ),
    ),

    // ---- chips, switches, progress ----
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.surfaceHigh,
      selectedColor: AppColors.accent.withValues(alpha: 0.18),
      disabledColor: AppColors.surfaceHigh,
      side: const BorderSide(color: AppColors.border),
      labelStyle: const TextStyle(color: AppColors.text),
      secondaryLabelStyle: const TextStyle(color: AppColors.accent),
      iconTheme: const IconThemeData(color: AppColors.textMuted),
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
      valueIndicatorTextStyle: const TextStyle(color: AppColors.onAccent),
    ),

    // ---- sheets, dialogs, menus, snackbars ----
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: AppColors.surface,
      modalBarrierColor: Color(0xB3000000),
      showDragHandle: false,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        side: BorderSide(color: AppColors.border),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: AppColors.border),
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
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      menuStyle: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(AppColors.surfaceHigh),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.surfaceTop,
      contentTextStyle: const TextStyle(color: AppColors.text),
      actionTextColor: AppColors.accent,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: AppColors.surfaceTop,
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: const TextStyle(color: AppColors.text, fontSize: 12),
    ),
    listTileTheme: const ListTileThemeData(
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
