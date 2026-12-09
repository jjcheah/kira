import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

/// Kira's colours, in the style of Apple's system colours: a light grey page, white grouped
/// sections, near-black text and one grey for secondary text. Kira teal is the tint, kept for
/// main actions and the selected tab.
///
/// Bars mean money: [moneyIn] is money in, [ink] is money out, [kunyit] is what is left.
/// These are the icon's colours, and live in the content, not on controls.
@immutable
class KiraColors extends ThemeExtension<KiraColors> {
  /// Money in, as text and dots.
  final Color moneyIn;

  /// Text, and money out in bars.
  final Color ink;

  /// What is left; check-this notes.
  final Color kunyit;

  /// Over budget, more than usual, destructive actions.
  final Color cili;

  /// The page behind the grouped sections.
  final Color paper;

  /// Grouped sections: slips, the ledger, cards.
  final Color sheet;

  /// Separators between rows.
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

  /// Neutral fill behind text boxes, quiet buttons and the segmented control.
  final Color fill;

  /// Tint for quiet buttons and the "Auto on" pill, and the text on it.
  final Color accentSoft;
  final Color accentInk;

  /// The floating tab bar and quick entry: a see-through fill over a blur, and its edge.
  final Color glass;
  final Color glassEdge;

  /// Chevrons at the end of a row.
  final Color chevron;

  const KiraColors({
    required this.moneyIn,
    required this.ink,
    required this.kunyit,
    required this.cili,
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
    required this.fill,
    required this.accentSoft,
    required this.accentInk,
    required this.glass,
    required this.glassEdge,
    required this.chevron,
  });

  // Contrast: muted #6C6C70 is 5.2:1 on white and 4.7:1 on the page; teal #0D7A62 is 5.3:1
  // on white; teal-ink #0A6450 is 6:1 on the soft tint.
  static const light = KiraColors(
    moneyIn: Color(0xFF1E7A45),
    ink: Color(0xFF1C1C1E),
    kunyit: Color(0xFFF4C447),
    cili: Color(0xFFD70015),
    paper: Color(0xFFF2F2F7),
    sheet: Color(0xFFFFFFFF),
    rule: Color(0x293C3C43),
    muted: Color(0xFF6C6C70),
    tile: Color(0xFFE3F1EC),
    tileIcon: Color(0xFF0D7A62),
    tileIn: Color(0xFFDDF3E5),
    note: Color(0xFFFFF2CF),
    onNote: Color(0xFF4A3B0C),
    barIdle: Color(0xFFB9D4CA),
    fill: Color(0xFFEEEEF0),
    accentSoft: Color(0x1C0D7A62),
    accentInk: Color(0xFF0A6450),
    glass: Color(0xB8FFFFFF),
    glassEdge: Color(0x14000000),
    chevron: Color(0xFFC4C4C7),
  );

  static const dark = KiraColors(
    moneyIn: Color(0xFF7FDCA4),
    ink: Color(0xFFF2F2F7),
    kunyit: Color(0xFFF4C447),
    cili: Color(0xFFFF6961),
    paper: Color(0xFF000000),
    sheet: Color(0xFF1C1C1E),
    rule: Color(0x99545458),
    muted: Color(0xFF98989F),
    tile: Color(0xFF123A30),
    tileIcon: Color(0xFF5FD0AE),
    tileIn: Color(0xFF16382A),
    note: Color(0xFF3A3220),
    onNote: Color(0xFFF4E2A8),
    barIdle: Color(0xFF35514A),
    fill: Color(0xFF2C2C2E),
    accentSoft: Color(0x295FD0AE),
    accentInk: Color(0xFF7FE0C2),
    glass: Color(0xB828282C),
    glassEdge: Color(0x1AFFFFFF),
    chevron: Color(0xFF5A5A5F),
  );

  static KiraColors of(BuildContext context) => Theme.of(context).extension<KiraColors>() ?? light;

  @override
  KiraColors copyWith() => this;

  @override
  KiraColors lerp(KiraColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return KiraColors(
      moneyIn: l(moneyIn, other.moneyIn),
      ink: l(ink, other.ink),
      kunyit: l(kunyit, other.kunyit),
      cili: l(cili, other.cili),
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
      fill: l(fill, other.fill),
      accentSoft: l(accentSoft, other.accentSoft),
      accentInk: l(accentInk, other.accentInk),
      glass: l(glass, other.glass),
      glassEdge: l(glassEdge, other.glassEdge),
      chevron: l(chevron, other.chevron),
    );
  }
}

/// Amounts: Inter with figures that line up. Large ones use Inter Display, cut for big sizes.
TextStyle amountStyle(double size, {Color? color, FontWeight weight = FontWeight.w600}) => TextStyle(
  fontFamily: size >= 28 ? 'InterDisplay' : 'Inter',
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: 1.15,
  letterSpacing: size >= 28 ? -size * 0.02 : -0.2,
  fontFeatures: const [FontFeature.tabularFigures()],
);

/// Amount without "RM", as in History rows: `1,234.50`.
String plainMoney(String formatted) => formatted.replaceFirst('RM ', '');

/// The size of a screen's large title, as on Apple's platforms.
const largeTitle = TextStyle(fontSize: 34, height: 41 / 34, fontWeight: FontWeight.w700, letterSpacing: -0.6);

/// A section's heading above its grouped rows.
const sectionTitle = TextStyle(fontSize: 22, height: 28 / 22, fontWeight: FontWeight.w700, letterSpacing: -0.3);

/// A white, rounded group of rows on the grey page.
class Grouped extends StatelessWidget {
  final List<Widget> children;

  /// How far the separator between rows starts from the left edge.
  final double indent;
  final EdgeInsetsGeometry? padding;
  const Grouped({super.key, required this.children, this.indent = 16, this.padding});

  @override
  Widget build(BuildContext context) {
    final k = KiraColors.of(context);
    return Material(
      color: k.sheet,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: Padding(
        padding: padding ?? EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, c) in children.indexed) ...[
              if (i > 0) Divider(height: 1, thickness: 1, indent: indent, color: k.rule),
              c,
            ],
          ],
        ),
      ),
    );
  }
}

/// The frosted glass behind the floating tab bar and quick entry. With high contrast on it is
/// a solid surface instead, since see-through controls are harder to read.
class Glass extends StatelessWidget {
  final Widget child;
  final double radius;
  const Glass({super.key, required this.child, required this.radius});

  @override
  Widget build(BuildContext context) {
    final k = KiraColors.of(context);
    final solid = MediaQuery.highContrastOf(context);
    final shape = BorderRadius.circular(radius);
    final box = DecoratedBox(
      decoration: BoxDecoration(
        color: solid ? k.sheet : k.glass,
        borderRadius: shape,
        border: Border.all(color: solid ? k.muted : k.glassEdge),
      ),
      child: child,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 30, offset: Offset(0, 10))],
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: solid ? box : BackdropFilter(filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20), child: box),
      ),
    );
  }
}

ThemeData kiraTheme(Brightness b) {
  final k = b == Brightness.light ? KiraColors.light : KiraColors.dark;
  final light = b == Brightness.light;
  final primary = light ? const Color(0xFF0D7A62) : const Color(0xFF5FD0AE);
  final base = ColorScheme.fromSeed(seedColor: const Color(0xFF0D7A62), brightness: b);
  final scheme = base.copyWith(
    primary: primary,
    onPrimary: light ? Colors.white : const Color(0xFF00382B),
    secondaryContainer: k.accentSoft,
    onSecondaryContainer: k.accentInk,
    surface: k.paper,
    onSurface: k.ink,
    onSurfaceVariant: k.muted,
    surfaceContainerLowest: k.sheet,
    surfaceContainerLow: k.sheet,
    surfaceContainer: k.sheet,
    surfaceContainerHigh: k.sheet,
    surfaceContainerHighest: k.fill,
    outlineVariant: k.rule,
    error: k.cili,
  );
  const family = 'Inter';
  final text = ThemeData(brightness: b).textTheme.apply(fontFamily: family, bodyColor: k.ink, displayColor: k.ink);
  const label = TextStyle(fontFamily: family, fontSize: 17, fontWeight: FontWeight.w600);
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    fontFamily: family,
    textTheme: text,
    scaffoldBackgroundColor: k.paper,
    canvasColor: k.paper,
    extensions: [k],
    // Pages such as the capture log slide in the way Android's own settings do, and follow
    // the back gesture.
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
    }),
    appBarTheme: AppBarTheme(
      backgroundColor: k.paper,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      foregroundColor: k.ink,
      centerTitle: true,
      titleTextStyle: TextStyle(fontFamily: family, fontSize: 17, fontWeight: FontWeight.w600, color: k.ink),
    ),
    // Text boxes are filled, without outlines, like Apple's.
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: k.fill,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12)), borderSide: BorderSide.none),
      enabledBorder: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12)), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        borderSide: BorderSide(color: primary, width: 1.5),
      ),
      labelStyle: TextStyle(color: k.muted),
      floatingLabelStyle: TextStyle(color: k.muted),
      hintStyle: TextStyle(color: k.muted),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: k.sheet,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      margin: EdgeInsets.zero,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 44),
        shape: const StadiumBorder(),
        textStyle: label,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 44),
        foregroundColor: primary,
        textStyle: label,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(minimumSize: const Size(44, 44))),
    // The segmented control: a grey track with the chosen segment raised in white.
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? k.sheet : k.fill),
        foregroundColor: WidgetStatePropertyAll(k.ink),
        side: WidgetStatePropertyAll(BorderSide(color: k.fill, width: 2)),
        shape: const WidgetStatePropertyAll(StadiumBorder()),
        textStyle: const WidgetStatePropertyAll(TextStyle(fontFamily: family, fontSize: 15, fontWeight: FontWeight.w600)),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: k.sheet,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      labelStyle: TextStyle(fontFamily: family, fontSize: 15, color: k.ink),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: primary,
      titleTextStyle: TextStyle(fontFamily: family, fontSize: 17, color: k.ink),
      subtitleTextStyle: TextStyle(fontFamily: family, fontSize: 15, height: 1.3, color: k.muted),
      minVerticalPadding: 12,
    ),
    // Off, the track is Apple's system fill (grey at 16% light, 36% dark) so it shows on the
    // card in both themes. Unavailable, the whole switch is dimmed rather than the track lost.
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.disabled) ? Colors.white.withValues(alpha: light ? 0.7 : 0.35) : Colors.white,
      ),
      trackColor: WidgetStateProperty.resolveWith((s) {
        final off = Color(light ? 0x29787880 : 0x5C787880);
        if (s.contains(WidgetState.disabled)) return off.withValues(alpha: off.a * 0.6);
        return s.contains(WidgetState.selected) ? primary : off;
      }),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: k.paper,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: k.chevron,
      dragHandleSize: const Size(36, 5),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(34))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: k.sheet,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: k.sheet,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    badgeTheme: BadgeThemeData(backgroundColor: k.cili, textColor: Colors.white),
    dividerTheme: DividerThemeData(color: k.rule, space: 1, thickness: 1),
    // The tab bar floats on glass (see the shell); here only its items are styled.
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      height: 62,
      indicatorColor: light ? const Color(0x0F000000) : const Color(0x1AFFFFFF),
      indicatorShape: const StadiumBorder(),
      labelPadding: const EdgeInsets.only(top: 2),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: family,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: s.contains(WidgetState.selected) ? primary : k.ink,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(size: 24, color: s.contains(WidgetState.selected) ? primary : k.ink),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}

/// A bar of two parts: [value] (0 to 1) of it in [first], the rest in [rest], with rounded ends.
class SplitBar extends StatelessWidget {
  final double value;
  final Color first, rest;
  final double gap;
  const SplitBar({super.key, required this.value, required this.first, required this.rest, this.gap = 0});

  @override
  Widget build(BuildContext context) {
    const r = Radius.circular(5);
    return SizedBox(
      height: 10,
      child: LayoutBuilder(builder: (context, c) {
        final v = value.clamp(0.0, 1.0);
        final both = v > 0 && v < 1;
        final firstW = both ? (c.maxWidth - gap) * v : c.maxWidth * v;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (v > 0)
              SizedBox(
                width: firstW,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: first,
                    borderRadius: BorderRadius.horizontal(left: r, right: v >= 1 ? r : Radius.zero),
                  ),
                ),
              ),
            if (both) SizedBox(width: gap),
            if (v < 1)
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: rest,
                    borderRadius: BorderRadius.horizontal(right: r, left: v <= 0 ? r : Radius.zero),
                  ),
                ),
              ),
          ],
        );
      }),
    );
  }
}
