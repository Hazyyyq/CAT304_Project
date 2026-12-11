import 'package:flutter/material.dart';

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
    pending: Color(0xFFD97706),
    inProgress: Color(0xFF2563EB),
    unresolved: Color(0xFFEA580C),
    solved: Color(0xFF059669),
    radarAccent: Color(0xFF2563EB),
    mutedText: Color(0xFF64748B),
    cardBorder: Color(0xFFE2E8F0),
    inputFill: Color(0xFFF1F5F9),
    chromeNavy: Color(0xFF0F172A),
  );

  static const XRempitStatusColors darkDefaults = XRempitStatusColors(
    pending: Color(0xFFF59E0B),
    inProgress: Color(0xFF3B82F6),
    unresolved: Color(0xFFFB923C),
    solved: Color(0xFF10B981),
    radarAccent: Color(0xFF3B82F6),
    mutedText: Color(0xFF94A3B8),
    cardBorder: Color(0xFF334155),
    inputFill: Color(0xFF334155),
    chromeNavy: Color(0xFF0B1120),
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
        scaffoldBg: const Color(0xFFF8FAFC),
        surface: const Color(0xFFFFFFFF),
        onSurface: const Color(0xFF0F172A),
        primary: const Color(0xFFDC2626),
        secondary: const Color(0xFF2563EB),
        statusColors: XRempitStatusColors.lightDefaults,
      );

  static ThemeData dark() => _buildTheme(
        brightness: Brightness.dark,
        scaffoldBg: const Color(0xFF0F172A),
        surface: const Color(0xFF1E293B),
        onSurface: const Color(0xFFF8FAFC),
        primary: const Color(0xFFEF4444),
        secondary: const Color(0xFF3B82F6),
        statusColors: XRempitStatusColors.darkDefaults,
      );

  static ThemeData _buildTheme({
    required Brightness brightness,
    required Color scaffoldBg,
    required Color surface,
    required Color onSurface,
    required Color primary,
    required Color secondary,
    required XRempitStatusColors statusColors,
  }) {
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: primary,
      onPrimary: Colors.white,
      secondary: secondary,
      onSecondary: Colors.white,
      error: primary,
      onError: Colors.white,
      surface: surface,
      onSurface: onSurface,
      outline: statusColors.cardBorder,
      surfaceContainerHighest: statusColors.inputFill,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldBg,
      appBarTheme: AppBarTheme(
        backgroundColor: statusColors.chromeNavy,
        foregroundColor: const Color(0xFFF8FAFC),
        elevation: 0,
        centerTitle: false,
        titleTextStyle: const TextStyle(
          color: Color(0xFFF8FAFC),
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: statusColors.cardBorder),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: statusColors.cardBorder),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: onSurface,
          minimumSize: const Size(0, 48),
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
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: statusColors.inputFill,
        hintStyle: TextStyle(color: statusColors.mutedText),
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
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: statusColors.chromeNavy,
        contentTextStyle: const TextStyle(color: Color(0xFFF8FAFC)),
      ),
      extensions: [statusColors],
    );
  }
}
