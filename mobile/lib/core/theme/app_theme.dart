import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Semantic colors for dynamic light/dark mode adaptation across widgets
class AppColors {
  final Color bg;
  final Color surface;
  final Color surfaceElevated;
  final Color border;
  final Color borderSubtle;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color primary;
  final Color primaryLight;
  final Color primaryGlow;
  final Color cardTrack;
  final List<BoxShadow> cardShadow;

  const AppColors({
    required this.bg,
    required this.surface,
    required this.surfaceElevated,
    required this.border,
    required this.borderSubtle,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.primary,
    required this.primaryLight,
    required this.primaryGlow,
    required this.cardTrack,
    required this.cardShadow,
  });

  static const dark = AppColors(
    bg: Color(0xFF090A0F),
    surface: Color(0xFF121520),
    surfaceElevated: Color(0xFF151926),
    border: Color(0xFF23283A),
    borderSubtle: Color(0xFF1E2336),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFF94A3B8),
    textMuted: Color(0xFF64748B),
    primary: Color(0xFF8B5CF6),
    primaryLight: Color(0xFFA78BFA),
    primaryGlow: Color(0x338B5CF6),
    cardTrack: Color(0x1FFFFFFF),
    cardShadow: [
      BoxShadow(color: Colors.black45, blurRadius: 12, offset: Offset(0, 4)),
    ],
  );

  static const light = AppColors(
    bg: Color(0xFFF8FAFC), // Soft Slate 50
    surface: Color(0xFFFFFFFF), // Pure White
    surfaceElevated: Color(0xFFF1F5F9), // Slate 100
    border: Color(0xFFE2E8F0), // Hairline Slate 200
    borderSubtle: Color(0xFFF1F5F9),
    textPrimary: Color(0xFF0F172A), // High-contrast Slate 900
    textSecondary: Color(0xFF475569), // Slate 600
    textMuted: Color(0xFF94A3B8), // Slate 400
    primary: Color(0xFF7C3AED), // Rich Violet 600
    primaryLight: Color(0xFF8B5CF6),
    primaryGlow: Color(0x1F7C3AED),
    cardTrack: Color(0x0F0F172A),
    cardShadow: [
      BoxShadow(color: Color(0x0A0F172A), blurRadius: 14, offset: Offset(0, 4)),
      BoxShadow(color: Color(0x050F172A), blurRadius: 4, offset: Offset(0, 1)),
    ],
  );
}

class AppTheme {
  AppTheme._();

  // ── Executive Palette Constants ───────────────────────────────────────────
  static const primary       = Color(0xFF8B5CF6);
  static const primaryLight  = Color(0xFFA78BFA);
  static const primaryDark   = Color(0xFF6D28D9);

  // MNC Light Primary
  static const lightPrimary      = Color(0xFF7C3AED);
  static const lightPrimaryLight = Color(0xFF8B5CF6);
  static const lightPrimaryDark  = Color(0xFF6D28D9);
  
  static const slate         = Color(0xFF090A0F); // Deep Obsidian Background
  static const slateLight    = Color(0xFF121520); // Card Surface
  static const slateCard     = Color(0xFF151926); // Elevated Card Surface
  static const slateBorder   = Color(0xFF23283A); // Subtle Hairline Border
  
  static const textDark      = Color(0xFFF8FAFC); // Clean Pure White
  static const textMedium    = Color(0xFF94A3B8); // Slate 400
  static const textMuted     = Color(0xFF64748B); // Slate 500
  
  static const borderColor   = Color(0xFF2D3247);
  static const surface       = Color(0xFF111420);

  static const Color success         = Color(0xFF10B981);
  static const Color successBg       = Color(0x1F10B981);
  static const Color error           = Color(0xFFEF4444);
  static const Color errorBg         = Color(0x1FEF4444);
  static const Color warning         = Color(0xFFF59E0B);
  static const Color warningBg       = Color(0x1FF59E0B);
  static const Color info            = Color(0xFF06B6D4);
  static const Color infoBg          = Color(0x1F06B6D4);
  
  static const Color primaryBlue     = primary;
  static const Color primaryBlueDark = primaryDark;

  // Institutional theme aliases
  static const Color bgDark          = slate;
  static const Color cardDark        = slateLight;
  static const Color cardDarker      = slateCard;
  static const Color surfaceLight    = Color(0xFF1E2336);
  static const Color borderHairline  = slateBorder;
  static const Color borderLight     = Color(0xFF38405A);
  static const Color textPrimary     = textDark;
  static const Color textSecondary   = textMedium;

  /// Quick helper to get current theme colors from BuildContext
  static AppColors colors(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? AppColors.dark : AppColors.light;
  }

  // ── Text Theme ────────────────────────────────────────────────────────────
  static TextTheme _buildTextTheme(Color primary, Color secondary) {
    return GoogleFonts.interTextTheme().copyWith(
      displayLarge:  GoogleFonts.inter(fontSize: 30, fontWeight: FontWeight.w800, color: primary, letterSpacing: -0.6),
      displayMedium: GoogleFonts.inter(fontSize: 24, fontWeight: FontWeight.w700, color: primary, letterSpacing: -0.4),
      headlineLarge: GoogleFonts.inter(fontSize: 20, fontWeight: FontWeight.w700, color: primary, letterSpacing: -0.3),
      headlineMedium:GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w600, color: primary, letterSpacing: -0.2),
      titleLarge:    GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w600, color: primary),
      titleMedium:   GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600, color: primary),
      bodyLarge:     GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w400, color: primary),
      bodyMedium:    GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w400, color: secondary),
      bodySmall:     GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w500, color: secondary),
      labelLarge:    GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 0.5),
    );
  }

  // ── MNC Minimal Light Theme ───────────────────────────────────────────────
  static ThemeData get lightTheme {
    const colorScheme = ColorScheme.light(
      primary:     lightPrimary,
      secondary:   lightPrimaryDark,
      error:       Color(0xFFE11D48),
      surface:     Colors.white,
      onPrimary:   Colors.white,
      onSecondary: Colors.white,
      onSurface:   Color(0xFF0F172A),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: const Color(0xFFF8FAFC),
      textTheme: _buildTextTheme(const Color(0xFF0F172A), const Color(0xFF475569)),
      appBarTheme: AppBarTheme(
        backgroundColor: const Color(0xFFF8FAFC),
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: Color(0xFF0F172A)),
        titleTextStyle: GoogleFonts.inter(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: const Color(0xFF0F172A),
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFFE2E8F0), width: 1),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: lightPrimary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          elevation: 0,
          textStyle: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 0.3),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: lightPrimary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE11D48)),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        hintStyle: GoogleFonts.inter(color: const Color(0xFF94A3B8), fontSize: 13),
      ),
    );
  }

  // ── Executive Dark Theme (Institutional Obsidian) ─────────────────────────
  static ThemeData get darkTheme {
    const colorScheme = ColorScheme.dark(
      primary:     primary,
      secondary:   primaryLight,
      error:       error,
      surface:     surface,
      onPrimary:   Colors.white,
      onSecondary: Colors.white,
      onSurface:   textDark,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: slate,
      textTheme: _buildTextTheme(textDark, textMedium),
      appBarTheme: AppBarTheme(
        backgroundColor: slate,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: textDark),
        titleTextStyle: GoogleFonts.inter(fontSize: 17, fontWeight: FontWeight.w700, color: textDark, letterSpacing: -0.2),
      ),
      cardTheme: CardThemeData(
        color: slateLight,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: slateBorder, width: 1),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          elevation: 0,
          textStyle: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 0.3),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF131724),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: slateBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: slateBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: error),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        hintStyle: GoogleFonts.inter(color: textMuted, fontSize: 13),
      ),
    );
  }
}
