import 'package:flutter/material.dart';

/// Kira's "pocket ledger" colours, taken from the app icon.
///
/// Bars mean money: [mint] (or [moneyIn] as text) is money in, [ink] is money out, [kunyit] is
/// what is left. Teal ([header], the main button, the selected tab) is used sparingly.
@immutable
class KiraColors extends ThemeExtension<KiraColors> {
  /// The Record header.
  final Color header;

  /// Money in, on the teal header.
  final Color mint;

  /// Money in, as text on the page.
  final Color moneyIn;

  /// Text and money out.
  final Color ink;

  /// What is left; check-this notes.
  final Color kunyit;

  /// Over budget, more than usual.
  final Color cili;

  /// Over budget, on the teal header.
  final Color coral;

  /// Screen background.
  final Color paper;

  /// Slips, the ledger and the nav bar.
  final Color sheet;

  /// Slip borders and row lines.
  final Color rule;

  /// Secondary text.
  final Color muted;

  /// Category tile and its icon.
  final Color tile;
  final Color tileIcon;

  /// Money-in tile.
  final Color tileIn;

  /// Check-this note background and text.
  final Color note;
  final Color onNote;

  /// Unselected Stats bars.
  final Color barIdle;

  const KiraColors({
    required this.header,
    required this.mint,
    required this.moneyIn,
    required this.ink,
    required this.kunyit,
    required this.cili,
    required this.coral,
    required this.paper,
    required this.sheet,
    required this.rule,
    required this.muted,
    required this.tile,
    required this.tileIcon,
    required this.tileIn,
    required this.note,
    required this.onNote,
    required this.barIdle,
  });

  static const light = KiraColors(
    header: Color(0xFF0D7A62),
    mint: Color(0xFF8EF0B8),
    moneyIn: Color(0xFF1E7A45),
    ink: Color(0xFF1C2723),
    kunyit: Color(0xFFF4C447),
    cili: Color(0xFFB8322A),
    coral: Color(0xFFFF9B8A),
    paper: Color(0xFFF4F7F6),
    sheet: Color(0xFFFFFFFF),
    rule: Color(0xFFD5E0DB),
    muted: Color(0xFF56645E),
    tile: Color(0xFFEAF1EE),
    tileIcon: Color(0xFF2C5B4F),
    tileIn: Color(0xFFD9F7E6),
    note: Color(0xFFFCEFC7),
    onNote: Color(0xFF4A3B0C),
    barIdle: Color(0xFFB9D4CA),
  );

  static const dark = KiraColors(
    header: Color(0xFF0C4537),
    mint: Color(0xFF8EF0B8),
    moneyIn: Color(0xFF7FDCA4),
    ink: Color(0xFFE4ECE8),
    kunyit: Color(0xFFF4C447),
    cili: Color(0xFFFF8A7E),
    coral: Color(0xFFFF9B8A),
    paper: Color(0xFF101614),
    sheet: Color(0xFF19211E),
    rule: Color(0xFF2E3A36),
    muted: Color(0xFFA3B1AB),
    tile: Color(0xFF24302C),
    tileIcon: Color(0xFFA9D2C3),
    tileIn: Color(0xFF1D3A2B),
    note: Color(0xFF3A3220),
    onNote: Color(0xFFF4E2A8),
    barIdle: Color(0xFF35514A),
  );

  static KiraColors of(BuildContext context) => Theme.of(context).extension<KiraColors>() ?? light;

  @override
  KiraColors copyWith() => this;

  @override
  KiraColors lerp(KiraColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return KiraColors(
      header: l(header, other.header),
      mint: l(mint, other.mint),
      moneyIn: l(moneyIn, other.moneyIn),
      ink: l(ink, other.ink),
      kunyit: l(kunyit, other.kunyit),
      cili: l(cili, other.cili),
      coral: l(coral, other.coral),
      paper: l(paper, other.paper),
      sheet: l(sheet, other.sheet),
      rule: l(rule, other.rule),
      muted: l(muted, other.muted),
      tile: l(tile, other.tile),
      tileIcon: l(tileIcon, other.tileIcon),
      tileIn: l(tileIn, other.tileIn),
      note: l(note, other.note),
      onNote: l(onNote, other.onNote),
      barIdle: l(barIdle, other.barIdle),
    );
  }
}

/// Amounts: Archivo at 75% width, bold, with figures that line up.
TextStyle amountStyle(double size, {Color? color, FontWeight weight = FontWeight.w700}) => TextStyle(
  fontFamily: 'ArchivoCondensed',
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: 1.1,
  fontFeatures: const [FontFeature.tabularFigures()],
);

/// Amount without "RM", as in History rows: `1,234.50`.
String plainMoney(String formatted) => formatted.replaceFirst('RM ', '');

ThemeData kiraTheme(Brightness b) {
  final k = b == Brightness.light ? KiraColors.light : KiraColors.dark;
  final light = b == Brightness.light;
  final base = ColorScheme.fromSeed(seedColor: const Color(0xFF0D7A62), brightness: b);
  final scheme = base.copyWith(
    primary: light ? const Color(0xFF0D7A62) : const Color(0xFF5FD0AE),
    onPrimary: light ? Colors.white : const Color(0xFF00382B),
    secondaryContainer: light ? const Color(0xFFCDEBDF) : const Color(0xFF1F4A3D),
    onSecondaryContainer: k.ink,
    surface: k.paper,
    onSurface: k.ink,
    onSurfaceVariant: k.muted,
    surfaceContainerLowest: k.sheet,
    surfaceContainerLow: k.sheet,
    outlineVariant: k.rule,
    error: k.cili,
  );
  final text = ThemeData(brightness: b).textTheme.apply(fontFamily: 'Archivo', bodyColor: k.ink, displayColor: k.ink);
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    fontFamily: 'Archivo',
    textTheme: text,
    scaffoldBackgroundColor: k.paper,
    extensions: [k],
    // Pages such as the capture log slide in the way Android's own settings do, and follow
    // the back gesture.
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
    }),
    appBarTheme: AppBarTheme(
      backgroundColor: k.paper,
      surfaceTintColor: Colors.transparent,
      foregroundColor: k.ink,
      titleTextStyle: TextStyle(fontFamily: 'Archivo', fontSize: 21, fontWeight: FontWeight.w700, color: k.ink),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
      isDense: true,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: k.sheet,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: k.rule),
      ),
      margin: EdgeInsets.zero,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 44),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontFamily: 'Archivo', fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 44),
        foregroundColor: light ? k.ink : scheme.primary,
        textStyle: const TextStyle(fontFamily: 'Archivo', fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    badgeTheme: BadgeThemeData(backgroundColor: k.ink, textColor: k.sheet),
    dividerTheme: DividerThemeData(color: k.rule, space: 1, thickness: 1),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: k.sheet,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.secondaryContainer,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: 'Archivo',
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w600,
          color: s.contains(WidgetState.selected) ? k.ink : k.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(color: s.contains(WidgetState.selected) ? k.ink : k.muted),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
