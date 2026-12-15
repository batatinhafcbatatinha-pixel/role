// Rolê's look: a gig poster / paper ticket. Paper and ink, one sunset orange (the Guaíba at the end of
// the day), Archivo condensed and heavy for dates, prices and headings, Archivo for reading.
import 'package:flutter/material.dart';

const display = 'ArchivoCondensed';

/// The few colors the app uses, light and dark.
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.paper,
    required this.card,
    required this.ink,
    required this.muted,
    required this.line,
    required this.accent,
    required this.onAccent,
    required this.tag,
  });

  final Color paper; // background
  final Color card; // ticket body
  final Color ink; // text
  final Color muted; // secondary text
  final Color line; // hairlines, perforation
  final Color accent; // sunset orange
  final Color onAccent;
  final Color tag; // discount tags (deep green of the Redenção park)

  static const light = Palette(
    paper: Color(0xFFF2ECE2),
    card: Color(0xFFFBF8F3),
    ink: Color(0xFF1A1612),
    muted: Color(0xFF6E665C),
    line: Color(0xFFD9D0C2),
    accent: Color(0xFFF2541B),
    onAccent: Color(0xFF1A1612),
    tag: Color(0xFF1F5A47),
  );

  static const dark = Palette(
    paper: Color(0xFF121010),
    card: Color(0xFF1D1A17),
    ink: Color(0xFFF1EADF),
    muted: Color(0xFFA0968A),
    line: Color(0xFF34302B),
    accent: Color(0xFFFF6A36),
    onAccent: Color(0xFF121010),
    tag: Color(0xFF7CC4A8),
  );

  static Palette of(BuildContext context) => Theme.of(context).extension<Palette>()!;

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(Palette? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return Palette(
      paper: l(paper, other.paper),
      card: l(card, other.card),
      ink: l(ink, other.ink),
      muted: l(muted, other.muted),
      line: l(line, other.line),
      accent: l(accent, other.accent),
      onAccent: l(onAccent, other.onAccent),
      tag: l(tag, other.tag),
    );
  }
}

/// Heavy condensed caps, for dates, prices and headings.
TextStyle poster(double size, Color color, {FontWeight weight = FontWeight.w900, double spacing = 0}) =>
    TextStyle(fontFamily: display, fontSize: size, fontWeight: weight, color: color, height: 1, letterSpacing: spacing);

ThemeData buildTheme(Brightness b) {
  final p = b == Brightness.dark ? Palette.dark : Palette.light;
  final scheme = ColorScheme(
    brightness: b,
    primary: p.accent,
    onPrimary: p.onAccent,
    secondary: p.tag,
    onSecondary: p.paper,
    error: const Color(0xFFC62828),
    onError: Colors.white,
    surface: p.paper,
    onSurface: p.ink,
    onSurfaceVariant: p.muted,
    outline: p.line,
    outlineVariant: p.line,
    surfaceContainerLowest: p.card,
    surfaceContainerLow: p.card,
    surfaceContainer: p.card,
    surfaceContainerHigh: p.card,
    surfaceContainerHighest: p.line,
    secondaryContainer: p.line,
    onSecondaryContainer: p.ink,
  );
  final base = ThemeData(brightness: b, colorScheme: scheme, useMaterial3: true, fontFamily: 'Archivo');
  return base.copyWith(
    extensions: [p],
    scaffoldBackgroundColor: p.paper,
    splashFactory: InkSparkle.splashFactory,
    textTheme: base.textTheme.apply(bodyColor: p.ink, displayColor: p.ink),
    appBarTheme: AppBarTheme(
      backgroundColor: p.paper,
      surfaceTintColor: Colors.transparent,
      foregroundColor: p.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: poster(24, p.ink, spacing: 0.2),
    ),
    dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: p.line,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    ),
    dialogTheme: DialogThemeData(backgroundColor: p.card, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: poster(19, p.onAccent, weight: FontWeight.w700, spacing: 0.6),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: p.ink, textStyle: const TextStyle(fontFamily: 'Archivo', fontWeight: FontWeight.w600))),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.paper : p.muted),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.ink : p.line),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    radioTheme: RadioThemeData(fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.accent : p.muted)),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.accent, linearTrackColor: p.line),
    listTileTheme: ListTileThemeData(iconColor: p.muted, textColor: p.ink),
    snackBarTheme: SnackBarThemeData(backgroundColor: p.ink, contentTextStyle: TextStyle(color: p.paper), behavior: SnackBarBehavior.floating),
  );
}
