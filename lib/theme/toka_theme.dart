import 'package:flutter/material.dart';

/// Bundled font families matching the Sketch design system reference:
/// - [display]: Caveat (whimsical handwritten headlines & sticky-note titles)
/// - [handwritten]: Patrick Hand (friendly labels, buttons, tags & notes)
/// - [body]: Nunito (clean, warm, highly readable body text & form inputs)
class TokaFonts {
  const TokaFonts._();

  static const String display = 'Caveat';
  static const String handwritten = 'PatrickHand';
  static const String body = 'Nunito';
}

/// Toka's Sketch Notebook visual identity — faithful to the Sketch design
/// system (ruled notebook paper, Caveat + Patrick Hand + Nunito typography,
/// sticky-note cards with soft translucent shadows, marker highlights, and
/// crayon accents) harmonized with the Toka app icon's warm tangerine orange.
class TokaColors {
  const TokaColors._();

  // Notebook Paper
  static const Color paper = Color(0xFFFDF8F3);
  static const Color paperLines = Color(0xFFC5D4E8);
  static const Color paperMargin = Color(0xFFF5C6C6);
  static const Color paperDark = Color(0xFFF0E6D8);

  // Ink & Pencil
  static const Color ink = Color(0xFF2D3436);
  static const Color inkMedium = Color(0xFF4A5568);
  static const Color inkMuted = Color(0xFF718096);
  /// Low-saturation ink used for completed chore words so the independent
  /// strikethrough line remains visually distinct and crisp.
  static const Color inkDesaturated = Color(0xFF838B92);
  static const Color inkOutlineSoft = Color(0x472D3436); // ~28% ink

  // Marker / Highlighter Colors
  static const Color markerYellow = Color(0xFFFFF176);
  static const Color markerOrange = Color(0xFFFFCC80);
  static const Color markerGreen = Color(0xFFC5E1A5);
  static const Color markerBlue = Color(0xFF81D4FA);
  static const Color markerPink = Color(0xFFF8BBD9);
  static const Color markerPurple = Color(0xFFE1BEE7);

  // Crayon Colors (exact reference tokens)
  static const Color crayonRed = Color(0xFFE74C3C);
  static const Color crayonBlue = Color(0xFF3498DB);
  static const Color crayonGreen = Color(0xFF27AE60);
  static const Color crayonPurple = Color(0xFF9B59B6);
  static const Color crayonOrange = Color(0xFFE67E22);
  static const Color crayonTeal = Color(0xFF1ABC9C);

  // Sticky Note Colors (exact reference tokens)
  static const Color stickyYellow = Color(0xFFFFF9C4);
  static const Color stickyPink = Color(0xFFFCE4EC);
  static const Color stickyBlue = Color(0xFFE3F2FD);
  static const Color stickyGreen = Color(0xFFE8F5E9);

  static const List<Color> stickyPalette = [
    stickyYellow,
    stickyPink,
    stickyBlue,
    stickyGreen,
  ];

  // Brand Accents (harmonized with assets/icon/toka_icon.png)
  static const Color marigold = Color(0xFFFFB300);
  static const Color tangerine = Color(0xFFF57C00);
  static const Color deepOrange = crayonOrange;
  static const Color primary = Color(0xFFD96500);

  // Semantic Surface Aliases (kept compatible with all screens)
  static const Color surface = paper;
  static const Color surfaceContainer = paperDark;
  static const Color surfaceContainerHigh = markerOrange;
  static const Color cardSurface = Color(0xFFFFFFFF);
  static const Color border = inkOutlineSoft;

  // Semantic Accents
  static const Color success = crayonGreen;
  static const Color successContainer = stickyGreen;
  static const Color info = crayonBlue;
  static const Color infoContainer = stickyBlue;
  static const Color warning = crayonOrange;
  static const Color warningContainer = stickyYellow;
  static const Color danger = crayonRed;
  static const Color dangerContainer = stickyPink;

  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [markerYellow, markerOrange],
  );

  /// Organic slightly asymmetric hand-drawn corner radius.
  static const BorderRadius sketchRadius = BorderRadius.only(
    topLeft: Radius.circular(8),
    topRight: Radius.circular(12),
    bottomLeft: Radius.circular(13),
    bottomRight: Radius.circular(9),
  );

  static const BorderRadius sketchPillRadius = BorderRadius.only(
    topLeft: Radius.circular(12),
    topRight: Radius.circular(9),
    bottomLeft: Radius.circular(10),
    bottomRight: Radius.circular(14),
  );

  /// Soft paper shadow for sticky notes (`5px 5px 0 rgba(0,0,0,0.14)`).
  static List<BoxShadow> stickyShadow({double offset = 4.5}) => [
        BoxShadow(
          color: const Color(0x24000000),
          offset: Offset(offset, offset),
          blurRadius: 0,
        ),
        BoxShadow(
          color: const Color(0x0D000000),
          offset: Offset(0, offset * 0.6),
          blurRadius: 6,
        ),
      ];

  /// Gentle hand-drawn offset shadow for buttons and framed panels.
  static List<BoxShadow> sketchShadow({double offset = 3, Color? color}) => [
        BoxShadow(
          color: color ?? const Color(0x2B2D3436),
          offset: Offset(offset, offset),
          blurRadius: 0,
        ),
      ];
}

class TokaTheme {
  const TokaTheme._();

  static ThemeData light() {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: TokaColors.tangerine,
      brightness: Brightness.light,
    );

    final colorScheme = baseScheme.copyWith(
      primary: TokaColors.primary,
      onPrimary: Colors.white,
      primaryContainer: TokaColors.markerOrange,
      onPrimaryContainer: TokaColors.ink,
      secondary: TokaColors.success,
      onSecondary: Colors.white,
      secondaryContainer: TokaColors.stickyGreen,
      onSecondaryContainer: TokaColors.ink,
      tertiary: TokaColors.info,
      onTertiary: Colors.white,
      tertiaryContainer: TokaColors.stickyBlue,
      onTertiaryContainer: TokaColors.ink,
      error: TokaColors.danger,
      onError: Colors.white,
      errorContainer: TokaColors.stickyPink,
      onErrorContainer: TokaColors.ink,
      surface: TokaColors.paper,
      onSurface: TokaColors.ink,
      onSurfaceVariant: TokaColors.inkMedium,
      surfaceContainerLowest: TokaColors.cardSurface,
      surfaceContainerLow: TokaColors.paper,
      surfaceContainer: TokaColors.paperDark,
      surfaceContainerHigh: TokaColors.markerOrange,
      outline: TokaColors.inkOutlineSoft,
      outlineVariant: TokaColors.paperLines,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: TokaFonts.body,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: TokaColors.paper,
      appBarTheme: const AppBarTheme(
        backgroundColor: TokaColors.paper,
        foregroundColor: TokaColors.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: TokaFonts.display,
          color: TokaColors.ink,
          fontSize: 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: const CardThemeData(
        color: TokaColors.cardSurface,
        elevation: 0,
        margin: EdgeInsets.only(bottom: 12),
        shape: RoundedRectangleBorder(
          borderRadius: TokaColors.sketchRadius,
          side: BorderSide(color: TokaColors.inkOutlineSoft, width: 1.4),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: TokaColors.paper,
        indicatorColor: TokaColors.markerYellow,
        indicatorShape: const RoundedRectangleBorder(
          borderRadius: TokaColors.sketchPillRadius,
          side: BorderSide(color: Color(0x662D3436), width: 1.4),
        ),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 70,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: TokaFonts.handwritten,
            fontSize: 14,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? TokaColors.ink : TokaColors.inkMedium,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? TokaColors.ink : TokaColors.inkMedium,
            size: 22,
          );
        }),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: TokaColors.markerYellow,
        foregroundColor: TokaColors.ink,
        elevation: 2,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: TokaColors.sketchRadius,
          side: BorderSide(color: TokaColors.ink, width: 2),
        ),
        extendedTextStyle: TextStyle(
          fontFamily: TokaFonts.handwritten,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: TokaColors.markerYellow,
          foregroundColor: TokaColors.ink,
          disabledBackgroundColor: TokaColors.paperDark,
          disabledForegroundColor: TokaColors.inkMuted,
          elevation: 0,
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
          side: const BorderSide(color: TokaColors.ink, width: 1.8),
          shape: const RoundedRectangleBorder(
            borderRadius: TokaColors.sketchRadius,
          ),
          textStyle: const TextStyle(
            fontFamily: TokaFonts.handwritten,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: TokaColors.ink,
          backgroundColor: TokaColors.paper,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          side: const BorderSide(color: Color(0x992D3436), width: 1.6),
          shape: const RoundedRectangleBorder(
            borderRadius: TokaColors.sketchRadius,
          ),
          textStyle: const TextStyle(
            fontFamily: TokaFonts.handwritten,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: TokaColors.primary,
          textStyle: const TextStyle(
            fontFamily: TokaFonts.handwritten,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return TokaColors.markerYellow;
            }
            return TokaColors.cardSurface;
          }),
          foregroundColor: WidgetStateProperty.all(TokaColors.ink),
          side: WidgetStateProperty.all(
            const BorderSide(color: Color(0x882D3436), width: 1.5),
          ),
          shape: WidgetStateProperty.all(
            const RoundedRectangleBorder(borderRadius: TokaColors.sketchRadius),
          ),
          textStyle: WidgetStateProperty.all(
            const TextStyle(
              fontFamily: TokaFonts.handwritten,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TokaColors.markerGreen;
          }
          return TokaColors.cardSurface;
        }),
        checkColor: WidgetStateProperty.all(TokaColors.ink),
        side: const BorderSide(color: TokaColors.ink, width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: TokaColors.cardSurface,
        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        labelStyle: TextStyle(
          fontFamily: TokaFonts.handwritten,
          fontSize: 16,
          color: TokaColors.inkMedium,
        ),
        hintStyle: TextStyle(
          fontFamily: TokaFonts.handwritten,
          fontSize: 15,
          color: TokaColors.inkMuted,
        ),
        border: OutlineInputBorder(
          borderRadius: TokaColors.sketchRadius,
          borderSide: BorderSide(color: Color(0x992D3436), width: 1.6),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: TokaColors.sketchRadius,
          borderSide: BorderSide(color: Color(0x992D3436), width: 1.6),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: TokaColors.sketchRadius,
          borderSide: BorderSide(color: TokaColors.ink, width: 2),
        ),
      ),
      chipTheme: const ChipThemeData(
        backgroundColor: TokaColors.paper,
        selectedColor: TokaColors.markerYellow,
        labelStyle: TextStyle(
          fontFamily: TokaFonts.handwritten,
          fontSize: 14,
          color: TokaColors.ink,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: TokaColors.sketchPillRadius,
        ),
        side: BorderSide(color: Color(0x882D3436), width: 1.4),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: TokaColors.paper,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: TokaColors.sketchRadius,
          side: BorderSide(color: Color(0x882D3436), width: 1.6),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: TokaColors.paper,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          side: BorderSide(color: Color(0x662D3436), width: 1.4),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: TokaColors.ink,
        contentTextStyle: TextStyle(
          fontFamily: TokaFonts.body,
          color: TokaColors.paper,
          fontWeight: FontWeight.w600,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: TokaColors.sketchRadius,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: TokaColors.paperLines,
        thickness: 1.2,
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          fontFamily: TokaFonts.display,
          fontSize: 34,
          fontWeight: FontWeight.w700,
          color: TokaColors.ink,
          height: 1.15,
        ),
        headlineSmall: TextStyle(
          fontFamily: TokaFonts.display,
          fontSize: 28,
          fontWeight: FontWeight.w700,
          color: TokaColors.ink,
          height: 1.2,
        ),
        titleLarge: TextStyle(
          fontFamily: TokaFonts.display,
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: TokaColors.ink,
          height: 1.2,
        ),
        titleMedium: TextStyle(
          fontFamily: TokaFonts.handwritten,
          fontSize: 19,
          fontWeight: FontWeight.w500,
          color: TokaColors.ink,
          height: 1.25,
        ),
        titleSmall: TextStyle(
          fontFamily: TokaFonts.handwritten,
          fontSize: 17,
          fontWeight: FontWeight.w500,
          color: TokaColors.ink,
          height: 1.25,
        ),
        bodyLarge: TextStyle(
          fontFamily: TokaFonts.body,
          fontSize: 15,
          color: TokaColors.ink,
          height: 1.5,
        ),
        bodyMedium: TextStyle(
          fontFamily: TokaFonts.body,
          fontSize: 14,
          color: TokaColors.ink,
          height: 1.45,
        ),
        bodySmall: TextStyle(
          fontFamily: TokaFonts.body,
          fontSize: 12.5,
          color: TokaColors.inkMedium,
          height: 1.4,
        ),
        labelLarge: TextStyle(
          fontFamily: TokaFonts.handwritten,
          fontSize: 16,
          color: TokaColors.ink,
        ),
        labelSmall: TextStyle(
          fontFamily: TokaFonts.body,
          fontSize: 11.5,
          color: TokaColors.inkMedium,
        ),
      ),
    );
  }
}
