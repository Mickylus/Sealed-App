import 'package:flutter/material.dart';

/// Palette dell'app. I cinque colori base sono quelli scelti per il progetto;
/// gli altri sono loro miscele, usate per sfondi, linee e testi secondari.
abstract final class SealedColors {
  static const cream = Color(0xFFFFFCF2);
  static const dust = Color(0xFFCCC5B9);
  static const charcoal = Color(0xFF403D39);
  static const ink = Color(0xFF252422);
  static const accent = Color(0xFFEB5E28);

  static const surface = cream;
  static const background = Color(0xFFEEEAE0);
  static const line = Color(0xFFDDD7CB);
  static const muted = Color(0xFF716D66);
  static const label = Color(0xFF857E73);
  static const taupe = Color(0xFFA19A8E);
  static const shade = Color(0xFF6B665F);
}

const sealedFont = 'Jost';

/// Arrotondamento di schede e pannelli, e di campi e riquadri più piccoli.
const cardRadius = 20.0;
const controlRadius = 14.0;

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: SealedColors.accent,
    primary: SealedColors.accent,
    onPrimary: SealedColors.cream,
    secondary: SealedColors.charcoal,
    onSecondary: SealedColors.cream,
    surface: SealedColors.surface,
    onSurface: SealedColors.ink,
    onSurfaceVariant: SealedColors.muted,
    outline: SealedColors.taupe,
    outlineVariant: SealedColors.line,
    error: SealedColors.accent,
  ).copyWith(
    surfaceContainerLowest: SealedColors.cream,
    surfaceContainerLow: SealedColors.cream,
    surfaceContainer: SealedColors.cream,
    surfaceContainerHigh: SealedColors.cream,
    surfaceContainerHighest: SealedColors.background,
    surfaceTint: Colors.transparent,
  );
  final base = ThemeData(colorScheme: scheme, useMaterial3: true, fontFamily: sealedFont);
  OutlineInputBorder border(Color color) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(controlRadius), borderSide: BorderSide(color: color));
  const buttonShape = StadiumBorder();
  const buttonText = TextStyle(fontFamily: sealedFont, fontWeight: FontWeight.w600, letterSpacing: 0.2, fontSize: 16);
  return base.copyWith(
    scaffoldBackgroundColor: SealedColors.background,
    textTheme: base.textTheme.apply(bodyColor: SealedColors.ink, displayColor: SealedColors.ink).merge(const TextTheme(
          bodyLarge: TextStyle(letterSpacing: 0),
          bodyMedium: TextStyle(letterSpacing: 0),
        )),
    dividerTheme: const DividerThemeData(color: SealedColors.line, thickness: 1, space: 1),
    appBarTheme: const AppBarTheme(
      backgroundColor: SealedColors.background,
      foregroundColor: SealedColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      toolbarHeight: 64,
      titleTextStyle:
          TextStyle(fontFamily: sealedFont, fontSize: 19, fontWeight: FontWeight.w600, color: SealedColors.ink),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: SealedColors.accent,
        foregroundColor: SealedColors.cream,
        disabledBackgroundColor: SealedColors.dust,
        disabledForegroundColor: SealedColors.cream,
        minimumSize: const Size.fromHeight(58),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: SealedColors.accent,
        minimumSize: const Size.fromHeight(54),
        side: const BorderSide(color: SealedColors.taupe),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: SealedColors.accent, textStyle: buttonText),
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? SealedColors.accent : SealedColors.dust,
      ),
      thumbColor: const WidgetStatePropertyAll(SealedColors.cream),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: SealedColors.cream,
      dragHandleColor: SealedColors.taupe,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: SealedColors.cream,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: SealedColors.charcoal,
      contentTextStyle: TextStyle(fontFamily: sealedFont, color: SealedColors.cream, fontSize: 15),
      actionTextColor: SealedColors.dust,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: SealedColors.cream,
      hintStyle: const TextStyle(color: SealedColors.taupe),
      border: border(SealedColors.line),
      enabledBorder: border(SealedColors.line),
      focusedBorder: border(SealedColors.accent),
    ),
  );
}

/// Titolo di sezione.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.bottom = 12});

  final String text;
  final double bottom;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: Text(
          text,
          style: const TextStyle(color: SealedColors.ink, fontWeight: FontWeight.w600, fontSize: 19),
        ),
      );
}
