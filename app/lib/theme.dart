// Rolê's look: out of the way. White (or black), the phone's own font, and the events' pictures
// as the only color, the way event apps people already use look.
import 'package:flutter/material.dart';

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
    required this.field,
  });

  final Color paper; // background
  final Color card; // sheets, raised things
  final Color ink; // text
  final Color muted; // secondary text
  final Color line; // hairlines
  final Color accent; // the one action color: ink itself
  final Color onAccent;
  final Color tag; // "has it" marks
  final Color field; // search box and other wells

  static const light = Palette(
    paper: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    ink: Color(0xFF111111),
    muted: Color(0xFF707070),
    line: Color(0xFFE6E6E6),
    accent: Color(0xFF111111),
    onAccent: Color(0xFFFFFFFF),
    tag: Color(0xFF1B7F4B),
    field: Color(0xFFF2F2F2),
  );

  static const dark = Palette(
    paper: Color(0xFF000000),
    card: Color(0xFF141414),
    ink: Color(0xFFF2F2F2),
    muted: Color(0xFF9B9B9B),
    line: Color(0xFF262626),
    accent: Color(0xFFF2F2F2),
    onAccent: Color(0xFF000000),
    tag: Color(0xFF5BD08F),
    field: Color(0xFF1A1A1A),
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
      field: l(field, other.field),
    );
  }
}

/// Bold text in the phone's font, for titles and prices.
TextStyle bold(double size, Color color, {FontWeight weight = FontWeight.w700}) =>
    TextStyle(fontSize: size, fontWeight: weight, color: color, height: 1.2, letterSpacing: size >= 22 ? -0.4 : 0);

ThemeData buildTheme(Brightness b) {
  final p = b == Brightness.dark ? Palette.dark : Palette.light;
  final scheme = ColorScheme(
    brightness: b,
    primary: p.ink,
    onPrimary: p.paper,
    secondary: p.ink,
    onSecondary: p.paper,
    error: const Color(0xFFD32F2F),
    onError: Colors.white,
    surface: p.paper,
    onSurface: p.ink,
    onSurfaceVariant: p.muted,
    outline: p.line,
    outlineVariant: p.line,
    surfaceContainerLowest: p.paper,
    surfaceContainerLow: p.card,
    surfaceContainer: p.card,
    surfaceContainerHigh: p.card,
    surfaceContainerHighest: p.field,
    secondaryContainer: p.field,
    onSecondaryContainer: p.ink,
  );
  final base = ThemeData(brightness: b, colorScheme: scheme, useMaterial3: true);
  return base.copyWith(
    extensions: [p],
    scaffoldBackgroundColor: p.paper,
    textTheme: base.textTheme.apply(bodyColor: p.ink, displayColor: p.ink),
    appBarTheme: AppBarTheme(
      backgroundColor: p.paper,
      surfaceTintColor: Colors.transparent,
      foregroundColor: p.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: bold(22, p.ink),
    ),
    dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: p.line,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    ),
    dialogTheme: DialogThemeData(backgroundColor: p.card, surfaceTintColor: Colors.transparent),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.ink,
        foregroundColor: p.paper,
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: p.ink)),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.paper : p.muted),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.ink : p.field),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.transparent : p.line),
    ),
    radioTheme: RadioThemeData(fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.ink : p.muted)),
    chipTheme: ChipThemeData(
      showCheckmark: false,
      color: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.ink : p.field),
      labelStyle: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: WidgetStateColor.resolveWith((s) => s.contains(WidgetState.selected) ? p.paper : p.ink),
      ),
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.ink, linearTrackColor: p.line),
    listTileTheme: ListTileThemeData(iconColor: p.muted, textColor: p.ink),
    snackBarTheme: SnackBarThemeData(backgroundColor: p.ink, contentTextStyle: TextStyle(color: p.paper), behavior: SnackBarBehavior.floating),
  );
}
