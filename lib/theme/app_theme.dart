import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

import 'tokens.dart';

/// Extra colours that don't map cleanly onto Material's ColorScheme.
@immutable
class PulseColors extends ThemeExtension<PulseColors> {
  const PulseColors({
    required this.accent,
    required this.accentText,
    required this.sentBubble,
    required this.sentText,
    required this.receivedBubble,
    required this.receivedText,
    required this.muted,
    required this.online,
    required this.tickRead,
  });

  final Color accent;

  /// Accent variant with AA contrast for small text on the page background.
  final Color accentText;
  final Color sentBubble;
  final Color sentText;
  final Color receivedBubble;
  final Color receivedText;
  final Color muted;
  final Color online;
  final Color tickRead;

  static const light = PulseColors(
    accent: Color(0xFF4F46E5),
    accentText: Color(0xFF4F46E5),
    sentBubble: Color(0xFF4F46E5),
    sentText: Colors.white,
    receivedBubble: Color(0xFFE5E7EB),
    receivedText: Color(0xFF111827),
    muted: Color(0xFF5B6270),
    online: Color(0xFF22C55E),
    tickRead: Color(0xFF7DD3FC),
  );

  static const dark = PulseColors(
    accent: Color(0xFF5B5FEF),
    accentText: Color(0xFF9DA0FF),
    sentBubble: Color(0xFF5B5FEF),
    sentText: Colors.white,
    receivedBubble: Color(0xFF262A33),
    receivedText: Color(0xFFE5E7EB),
    muted: Color(0xFF9CA3AF),
    online: Color(0xFF22C55E),
    tickRead: Color(0xFF7DD3FC),
  );

  @override
  PulseColors copyWith() => this;

  @override
  PulseColors lerp(ThemeExtension<PulseColors>? other, double t) =>
      t < 0.5 ? this : (other as PulseColors? ?? this);
}

extension PulseTheme on BuildContext {
  PulseColors get pulse => Theme.of(this).extension<PulseColors>()!;
}

class AppTheme {
  static ThemeData get light => _build(
    brightness: Brightness.light,
    bg: const Color(0xFFFFFFFF),
    surface: const Color(0xFFF3F4F6),
    text: const Color(0xFF111827),
    colors: PulseColors.light,
  );

  static ThemeData get dark => _build(
    brightness: Brightness.dark,
    bg: const Color(0xFF0F1115),
    surface: const Color(0xFF1A1D24),
    text: const Color(0xFFF3F4F6),
    colors: PulseColors.dark,
  );

  static ThemeData _build({
    required Brightness brightness,
    required Color bg,
    required Color surface,
    required Color text,
    required PulseColors colors,
  }) {
    final base = ThemeData(brightness: brightness, useMaterial3: true);
    final textTheme = GoogleFonts.interTextTheme(base.textTheme)
        .apply(bodyColor: text, displayColor: text);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(24),
      borderSide: BorderSide.none,
    );
    return base.copyWith(
      scaffoldBackgroundColor: bg,
      colorScheme:
          ColorScheme.fromSeed(
            seedColor: colors.accent,
            brightness: brightness,
          ).copyWith(
            primary: colors.accent,
            onPrimary: Colors.white,
            surface: bg,
            onSurface: text,
            surfaceContainerHighest: surface,
          ),
      textTheme: textTheme,
      extensions: [colors],
      dividerColor: surface,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(color: colors.accent, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 14,
        ),
        hintStyle: TextStyle(color: colors.muted),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colors.accent,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors.accentText,
          minimumSize: const Size(Sizes.tap, Sizes.tap),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          minimumSize: const Size.fromHeight(52),
          side: BorderSide(color: surface, width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        indicatorColor: colors.accent.withValues(alpha: 0.14),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            color: s.contains(WidgetState.selected)
                ? colors.accent
                : colors.muted,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: s.contains(WidgetState.selected)
                ? colors.accent
                : colors.muted,
          ),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
