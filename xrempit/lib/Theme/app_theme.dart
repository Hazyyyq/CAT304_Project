import 'package:flutter/material.dart';

import '../Components/smooth_motion.dart';

final ValueNotifier<ThemeMode> appThemeMode = ValueNotifier<ThemeMode>(
  ThemeMode.system,
);

void toggleAppTheme(BuildContext context) {
  final isCurrentlyDark = Theme.of(context).brightness == Brightness.dark;
  appThemeMode.value = isCurrentlyDark ? ThemeMode.light : ThemeMode.dark;
}

class ThemeToggleButton extends StatelessWidget {
  final Color? color;

  const ThemeToggleButton({super.key, this.color});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      onPressed: () => toggleAppTheme(context),
      tooltip: isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
      icon: Icon(
        isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
        color: color,
      ),
    );
  }
}

@immutable
class XRempitStatusColors extends ThemeExtension<XRempitStatusColors> {
  final Color pending;
  final Color inProgress;
  final Color unresolved;
  final Color solved;
  final Color radarAccent;
  final Color mutedText;
  final Color cardBorder;
  final Color inputFill;
  final Color chromeNavy;

  const XRempitStatusColors({
    required this.pending,
    required this.inProgress,
    required this.unresolved,
    required this.solved,
    required this.radarAccent,
    required this.mutedText,
    required this.cardBorder,
    required this.inputFill,
    required this.chromeNavy,
  });

  static const XRempitStatusColors lightDefaults = XRempitStatusColors(
    pending: Color(0xFFB45309),
    inProgress: Color(0xFF1D4ED8),
    unresolved: Color(0xFFC81E1E),
    solved: Color(0xFF047857),
    radarAccent: Color(0xFF1D4ED8),
    mutedText: Color(0xFF526075),
    cardBorder: Color(0xFFD7DFE9),
    inputFill: Color(0xFFEBF0F6),
    chromeNavy: Color(0xFF0F172A),
  );

  static const XRempitStatusColors darkDefaults = XRempitStatusColors(
    pending: Color(0xFFFBBF24),
    inProgress: Color(0xFF60A5FA),
    unresolved: Color(0xFFF87171),
    solved: Color(0xFF34D399),
    radarAccent: Color(0xFF60A5FA),
    mutedText: Color(0xFF96A5BC),
    cardBorder: Color(0xFF2D3B52),
    inputFill: Color(0xFF1E2A3E),
    chromeNavy: Color(0xFF090E18),
  );

  static XRempitStatusColors of(BuildContext context) {
    final ext = Theme.of(context).extension<XRempitStatusColors>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark
        ? darkDefaults
        : lightDefaults;
  }

  Color colorForStatus(String status, {String type = ''}) {
    final normalizedStatus = status.trim().toLowerCase();
    if (normalizedStatus == 'solved' || normalizedStatus == 'resolved') {
      return solved;
    }
    if (normalizedStatus == 'in progress') {
      return inProgress;
    }
    if (normalizedStatus == 'unresolved') {
      return unresolved;
    }
    return pending;
  }

  @override
  XRempitStatusColors copyWith({
    Color? pending,
    Color? inProgress,
    Color? unresolved,
    Color? solved,
    Color? radarAccent,
    Color? mutedText,
    Color? cardBorder,
    Color? inputFill,
    Color? chromeNavy,
  }) {
    return XRempitStatusColors(
      pending: pending ?? this.pending,
      inProgress: inProgress ?? this.inProgress,
      unresolved: unresolved ?? this.unresolved,
      solved: solved ?? this.solved,
      radarAccent: radarAccent ?? this.radarAccent,
      mutedText: mutedText ?? this.mutedText,
      cardBorder: cardBorder ?? this.cardBorder,
      inputFill: inputFill ?? this.inputFill,
      chromeNavy: chromeNavy ?? this.chromeNavy,
    );
  }

  @override
  XRempitStatusColors lerp(
    covariant ThemeExtension<XRempitStatusColors>? other,
    double t,
  ) {
    if (other is! XRempitStatusColors) return this;
    return XRempitStatusColors(
      pending: Color.lerp(pending, other.pending, t)!,
      inProgress: Color.lerp(inProgress, other.inProgress, t)!,
      unresolved: Color.lerp(unresolved, other.unresolved, t)!,
      solved: Color.lerp(solved, other.solved, t)!,
      radarAccent: Color.lerp(radarAccent, other.radarAccent, t)!,
      mutedText: Color.lerp(mutedText, other.mutedText, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      inputFill: Color.lerp(inputFill, other.inputFill, t)!,
      chromeNavy: Color.lerp(chromeNavy, other.chromeNavy, t)!,
    );
  }
}

class AppTheme {
  AppTheme._();

  static ThemeData light() => _buildTheme(
        brightness: Brightness.light,
        scaffoldBg: const Color(0xFFF1F4F8),
        surface: const Color(0xFFFFFFFF),
        onSurface: const Color(0xFF111827),
        primary: const Color(0xFFC81E1E),
        onPrimary: Colors.white,
        secondary: const Color(0xFF1D4ED8),
        onSecondary: Colors.white,
        statusColors: XRempitStatusColors.lightDefaults,
      );

  static ThemeData dark() => _buildTheme(
        brightness: Brightness.dark,
        scaffoldBg: const Color(0xFF0D131F),
        surface: const Color(0xFF161F30),
        onSurface: const Color(0xFFE6EDF6),
        primary: const Color(0xFFE03131),
        onPrimary: Colors.white,
        secondary: const Color(0xFF60A5FA),
        onSecondary: const Color(0xFF090E18),
        statusColors: XRempitStatusColors.darkDefaults,
      );

  static ThemeData _buildTheme({
    required Brightness brightness,
    required Color scaffoldBg,
    required Color surface,
    required Color onSurface,
    required Color primary,
    required Color onPrimary,
    required Color secondary,
    required Color onSecondary,
    required XRempitStatusColors statusColors,
  }) {
    final isDark = brightness == Brightness.dark;
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: primary,
      onPrimary: onPrimary,
      secondary: secondary,
      onSecondary: onSecondary,
      error: primary,
      onError: onPrimary,
      surface: surface,
      onSurface: onSurface,
      onSurfaceVariant: statusColors.mutedText,
      outline: statusColors.cardBorder,
      outlineVariant: statusColors.cardBorder.withValues(alpha: 0.6),
      surfaceContainerLow: isDark ? const Color(0xFF111927) : const Color(0xFFF8FAFC),
      surfaceContainerHighest: statusColors.inputFill,
    );

    final baseTextTheme = ThemeData(brightness: brightness).textTheme.apply(
          bodyColor: onSurface,
          displayColor: onSurface,
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldBg,
      textTheme: baseTextTheme.copyWith(
        headlineSmall: baseTextTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleLarge: baseTextTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
        titleMedium: baseTextTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.1,
        ),
        bodyMedium: baseTextTheme.bodyMedium?.copyWith(height: 1.4),
        bodySmall: baseTextTheme.bodySmall?.copyWith(
          color: statusColors.mutedText,
          height: 1.35,
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: secondary,
        selectionColor: secondary.withValues(alpha: isDark ? 0.32 : 0.22),
        selectionHandleColor: secondary,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: statusColors.chromeNavy,
        foregroundColor: const Color(0xFFF1F5F9),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: const TextStyle(
          color: Color(0xFFF1F5F9),
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      tabBarTheme: TabBarThemeData(
        indicatorColor: statusColors.radarAccent,
        indicatorSize: TabBarIndicatorSize.label,
        labelColor: const Color(0xFFF8FAFC),
        unselectedLabelColor: const Color(0xFF94A3B8),
        dividerColor: Colors.transparent,
        labelStyle: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: statusColors.cardBorder),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: statusColors.cardBorder),
        ),
        titleTextStyle: TextStyle(
          color: onSurface,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: statusColors.cardBorder,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: statusColors.cardBorder,
        thickness: 1,
        space: 1,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: statusColors.inputFill,
        selectedColor: secondary.withValues(alpha: isDark ? 0.22 : 0.14),
        checkmarkColor: isDark ? Colors.white : Colors.black,
        side: BorderSide(color: statusColors.cardBorder),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        labelStyle: TextStyle(
          color: onSurface,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
          disabledBackgroundColor: statusColors.inputFill,
          disabledForegroundColor: statusColors.mutedText,
          elevation: 0,
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14.5,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: onSurface,
          disabledForegroundColor: statusColors.mutedText,
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          side: BorderSide(color: statusColors.cardBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: secondary,
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return onSecondary;
          return statusColors.mutedText;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return secondary;
          return statusColors.inputFill;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.transparent;
          return statusColors.cardBorder;
        }),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: secondary,
        linearTrackColor: statusColors.inputFill,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: statusColors.inputFill,
        hintStyle: TextStyle(color: statusColors.mutedText),
        labelStyle: TextStyle(color: statusColors.mutedText),
        prefixIconColor: statusColors.mutedText,
        suffixIconColor: statusColors.mutedText,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: statusColors.cardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: statusColors.cardBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: secondary, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primary, width: 1.4),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primary, width: 1.8),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: statusColors.chromeNavy,
        contentTextStyle: const TextStyle(color: Color(0xFFF1F5F9)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: statusColors.cardBorder.withValues(alpha: isDark ? 0.8 : 0.2),
          ),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: XRempitPageTransitionsBuilder(),
          TargetPlatform.iOS: XRempitPageTransitionsBuilder(),
          TargetPlatform.windows: XRempitPageTransitionsBuilder(),
          TargetPlatform.macOS: XRempitPageTransitionsBuilder(),
          TargetPlatform.linux: XRempitPageTransitionsBuilder(),
        },
      ),
      extensions: [statusColors],
    );
  }
}
