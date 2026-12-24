import 'package:material_ui/material_ui.dart';

class ThemeChoice {
  final String id, name;
  final Color preview, accent;
  const ThemeChoice(this.id, this.name, this.preview, this.accent);
}

const themeChoices = [
  ThemeChoice(
    'white-orange',
    'White & Orange',
    Color(0xffffffff),
    Color(0xffbf5b24),
  ),
  ThemeChoice(
    'cream-brown',
    'Cream & Brown',
    Color(0xfffff8ef),
    Color(0xff8a4b1f),
  ),
  ThemeChoice(
    'teal-white',
    'Teal & White',
    Color(0xffffffff),
    Color(0xff176a70),
  ),
  ThemeChoice('dark', 'Dark', Color(0xff1b1512), Color(0xfff08a4b)),
];

class JposPalette extends ThemeExtension<JposPalette> {
  final Color board,
      slipBoard,
      slipHeader,
      slipPaper,
      tintCard,
      tintBorder,
      cashIn,
      cashOut,
      paidSurface,
      refundSurface,
      cancelledSurface,
      disabledSurface,
      occupied,
      available;

  const JposPalette({
    required this.board,
    required this.slipBoard,
    required this.slipHeader,
    required this.slipPaper,
    required this.tintCard,
    required this.tintBorder,
    required this.cashIn,
    required this.cashOut,
    required this.paidSurface,
    required this.refundSurface,
    required this.cancelledSurface,
    required this.disabledSurface,
    required this.occupied,
    required this.available,
  });

  @override
  JposPalette copyWith({
    Color? board,
    Color? slipBoard,
    Color? slipHeader,
    Color? slipPaper,
    Color? tintCard,
    Color? tintBorder,
    Color? cashIn,
    Color? cashOut,
    Color? paidSurface,
    Color? refundSurface,
    Color? cancelledSurface,
    Color? disabledSurface,
    Color? occupied,
    Color? available,
  }) => JposPalette(
    board: board ?? this.board,
    slipBoard: slipBoard ?? this.slipBoard,
    slipHeader: slipHeader ?? this.slipHeader,
    slipPaper: slipPaper ?? this.slipPaper,
    tintCard: tintCard ?? this.tintCard,
    tintBorder: tintBorder ?? this.tintBorder,
    cashIn: cashIn ?? this.cashIn,
    cashOut: cashOut ?? this.cashOut,
    paidSurface: paidSurface ?? this.paidSurface,
    refundSurface: refundSurface ?? this.refundSurface,
    cancelledSurface: cancelledSurface ?? this.cancelledSurface,
    disabledSurface: disabledSurface ?? this.disabledSurface,
    occupied: occupied ?? this.occupied,
    available: available ?? this.available,
  );

  @override
  JposPalette lerp(covariant ThemeExtension<JposPalette>? other, double t) {
    if (other is! JposPalette) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t) ?? a;
    return JposPalette(
      board: mix(board, other.board),
      slipBoard: mix(slipBoard, other.slipBoard),
      slipHeader: mix(slipHeader, other.slipHeader),
      slipPaper: mix(slipPaper, other.slipPaper),
      tintCard: mix(tintCard, other.tintCard),
      tintBorder: mix(tintBorder, other.tintBorder),
      cashIn: mix(cashIn, other.cashIn),
      cashOut: mix(cashOut, other.cashOut),
      paidSurface: mix(paidSurface, other.paidSurface),
      refundSurface: mix(refundSurface, other.refundSurface),
      cancelledSurface: mix(cancelledSurface, other.cancelledSurface),
      disabledSurface: mix(disabledSurface, other.disabledSurface),
      occupied: mix(occupied, other.occupied),
      available: mix(available, other.available),
    );
  }

  static const fallback = JposPalette(
    board: Color(0xfff6eee6),
    slipBoard: Color(0xfff1e5d9),
    slipHeader: Color(0xfff9e8d8),
    slipPaper: Color(0xffffffff),
    tintCard: Color(0xfffdf1e5),
    tintBorder: Color(0xffefd6bf),
    cashIn: Color(0xff1f7a68),
    cashOut: Color(0xffb5471e),
    paidSurface: Color(0xffe8f3e8),
    refundSurface: Color(0xfffce7df),
    cancelledSurface: Color(0xfff1eeea),
    disabledSurface: Color(0xffefebe7),
    occupied: Color(0xfff5c5bf),
    available: Color(0xffc6e5c7),
  );
}

extension JposThemeContext on BuildContext {
  JposPalette get jpos =>
      Theme.of(this).extension<JposPalette>() ?? JposPalette.fallback;
}

const _whiteOrange = JposPalette(
  board: Color(0xfff6eee6),
  slipBoard: Color(0xfff1e5d9),
  slipHeader: Color(0xfff9e8d8),
  slipPaper: Color(0xffffffff),
  tintCard: Color(0xfffdf1e5),
  tintBorder: Color(0xffefd6bf),
  cashIn: Color(0xff1f7a68),
  cashOut: Color(0xffb5471e),
  paidSurface: Color(0xffe8f3e8),
  refundSurface: Color(0xfffce7df),
  cancelledSurface: Color(0xfff1eeea),
  disabledSurface: Color(0xffefebe7),
  occupied: Color(0xfff5c5bf),
  available: Color(0xffc6e5c7),
);

const _creamBrown = JposPalette(
  board: Color(0xfff2e5d4),
  slipBoard: Color(0xffe9d8c0),
  slipHeader: Color(0xfff2e0c8),
  slipPaper: Color(0xfffffdf8),
  tintCard: Color(0xfffaefdf),
  tintBorder: Color(0xffe5ccab),
  cashIn: Color(0xff2a6f5c),
  cashOut: Color(0xffa8431c),
  paidSurface: Color(0xffeaf1e3),
  refundSurface: Color(0xfffbe9de),
  cancelledSurface: Color(0xfff0ece6),
  disabledSurface: Color(0xfff0ebe5),
  occupied: Color(0xfff2c4bd),
  available: Color(0xffc5dfbf),
);

const _tealWhite = JposPalette(
  board: Color(0xffe9f2f1),
  slipBoard: Color(0xffdfecea),
  slipHeader: Color(0xffd9ecea),
  slipPaper: Color(0xffffffff),
  tintCard: Color(0xffeaf5f3),
  tintBorder: Color(0xffc6e0dc),
  cashIn: Color(0xff176a70),
  cashOut: Color(0xffb04a20),
  paidSurface: Color(0xffe3f2ec),
  refundSurface: Color(0xfffbe8df),
  cancelledSurface: Color(0xffefefef),
  disabledSurface: Color(0xffeceff0),
  occupied: Color(0xfff3c6c0),
  available: Color(0xffc5e3cd),
);

const _dark = JposPalette(
  board: Color(0xff231c17),
  slipBoard: Color(0xff1e1814),
  slipHeader: Color(0xff3a2a1e),
  slipPaper: Color(0xff2a211b),
  tintCard: Color(0xff30251d),
  tintBorder: Color(0xff584231),
  cashIn: Color(0xff6cc7b0),
  cashOut: Color(0xfff08a4b),
  paidSurface: Color(0xff1f3326),
  refundSurface: Color(0xff3b2520),
  cancelledSurface: Color(0xff292420),
  disabledSurface: Color(0xff241f1c),
  occupied: Color(0xff6e352f),
  available: Color(0xff2f5a3a),
);

ThemeData buildJposTheme(String? id) {
  final themeId = themeChoices.any((c) => c.id == id)
      ? id!
      : themeChoices.first.id;
  switch (themeId) {
    case 'cream-brown':
      return _buildTheme(
        brightness: Brightness.light,
        primary: const Color(0xff8a4b1f),
        onPrimary: Colors.white,
        primaryContainer: const Color(0xfff3dfc9),
        onPrimaryContainer: const Color(0xff3a1e0a),
        secondary: const Color(0xffb06a32),
        onSecondary: Colors.white,
        secondaryContainer: const Color(0xfff3e0cd),
        onSecondaryContainer: const Color(0xff3c2210),
        surface: const Color(0xfffff8ef),
        onSurface: const Color(0xff2e2118),
        onSurfaceVariant: const Color(0xff6e5a4b),
        outline: const Color(0xffd8c3ad),
        outlineVariant: const Color(0xffeadbc9),
        containerLowest: Colors.white,
        containerLow: const Color(0xfffffdf8),
        container: const Color(0xfffdf6ec),
        containerHigh: const Color(0xfff6e8d6),
        containerHighest: const Color(0xffefdcc4),
        palette: _creamBrown,
      );
    case 'teal-white':
      return _buildTheme(
        brightness: Brightness.light,
        primary: const Color(0xff176a70),
        onPrimary: Colors.white,
        primaryContainer: const Color(0xffd6ecea),
        onPrimaryContainer: const Color(0xff073538),
        secondary: const Color(0xff8a5a3b),
        onSecondary: Colors.white,
        secondaryContainer: const Color(0xfff1e3d6),
        onSecondaryContainer: const Color(0xff3b2415),
        surface: Colors.white,
        onSurface: const Color(0xff1e2a2b),
        onSurfaceVariant: const Color(0xff566666),
        outline: const Color(0xffc2d2d1),
        outlineVariant: const Color(0xffdfeae9),
        containerLowest: Colors.white,
        containerLow: const Color(0xfff7fbfa),
        container: const Color(0xfff0f7f6),
        containerHigh: const Color(0xffe4f1f0),
        containerHighest: const Color(0xffd8eae8),
        palette: _tealWhite,
      );
    case 'dark':
      return _buildTheme(
        brightness: Brightness.dark,
        primary: const Color(0xfff08a4b),
        onPrimary: const Color(0xff2b1407),
        primaryContainer: const Color(0xff55301a),
        onPrimaryContainer: const Color(0xffffdcc4),
        secondary: const Color(0xffd7a47c),
        onSecondary: const Color(0xff2e1a0c),
        secondaryContainer: const Color(0xff463022),
        onSecondaryContainer: const Color(0xfff7dcc5),
        surface: const Color(0xff171310),
        onSurface: const Color(0xfff3e8df),
        onSurfaceVariant: const Color(0xffc8b7aa),
        outline: const Color(0xff8a7769),
        outlineVariant: const Color(0xff3e352f),
        containerLowest: const Color(0xff1b1613),
        containerLow: const Color(0xff231d19),
        container: const Color(0xff2a231e),
        containerHigh: const Color(0xff332a24),
        containerHighest: const Color(0xff3d332c),
        palette: _dark,
      );
    default:
      return _buildTheme(
        brightness: Brightness.light,
        primary: const Color(0xffbf5b24),
        onPrimary: Colors.white,
        primaryContainer: const Color(0xfffbe3d0),
        onPrimaryContainer: const Color(0xff4a230c),
        secondary: const Color(0xff8a5a3b),
        onSecondary: Colors.white,
        secondaryContainer: const Color(0xfff2e2d3),
        onSecondaryContainer: const Color(0xff3b2415),
        surface: Colors.white,
        onSurface: const Color(0xff2b1b12),
        onSurfaceVariant: const Color(0xff6f5b4d),
        outline: const Color(0xffd9c8b9),
        outlineVariant: const Color(0xffefe4da),
        containerLowest: Colors.white,
        containerLow: const Color(0xfffff9f4),
        container: const Color(0xfffff4ea),
        containerHigh: const Color(0xfffcebdc),
        containerHighest: const Color(0xfff7e2cf),
        palette: _whiteOrange,
      );
  }
}

ThemeData _buildTheme({
  required Brightness brightness,
  required Color primary,
  required Color onPrimary,
  required Color primaryContainer,
  required Color onPrimaryContainer,
  required Color secondary,
  required Color onSecondary,
  required Color secondaryContainer,
  required Color onSecondaryContainer,
  required Color surface,
  required Color onSurface,
  required Color onSurfaceVariant,
  required Color outline,
  required Color outlineVariant,
  required Color containerLowest,
  required Color containerLow,
  required Color container,
  required Color containerHigh,
  required Color containerHighest,
  required JposPalette palette,
}) {
  final dark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(seedColor: primary, brightness: brightness).copyWith(
        primary: primary,
        onPrimary: onPrimary,
        primaryContainer: primaryContainer,
        onPrimaryContainer: onPrimaryContainer,
        secondary: secondary,
        onSecondary: onSecondary,
        secondaryContainer: secondaryContainer,
        onSecondaryContainer: onSecondaryContainer,
        surface: surface,
        onSurface: onSurface,
        onSurfaceVariant: onSurfaceVariant,
        outline: outline,
        outlineVariant: outlineVariant,
        surfaceContainerLowest: containerLowest,
        surfaceContainerLow: containerLow,
        surfaceContainer: container,
        surfaceContainerHigh: containerHigh,
        surfaceContainerHighest: containerHighest,
      );
  final inputRadius = BorderRadius.circular(10);
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: surface,
    appBarTheme: AppBarTheme(
      backgroundColor: surface,
      foregroundColor: onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      color: dark ? containerLow : Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: outlineVariant),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: inputRadius,
        borderSide: BorderSide(color: outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: inputRadius,
        borderSide: BorderSide(color: outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: inputRadius,
        borderSide: BorderSide(color: primary, width: 2),
      ),
      filled: true,
      fillColor: dark ? container : Colors.white,
      isDense: true,
      labelStyle: TextStyle(color: onSurfaceVariant),
      helperStyle: TextStyle(color: onSurfaceVariant),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: onPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: primary,
        side: BorderSide(color: outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: primary),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: dark ? containerHigh : containerLowest,
      selectedColor: primaryContainer,
      checkmarkColor: primary,
      side: BorderSide(color: outlineVariant),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      labelStyle: TextStyle(color: onSurface),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      indicatorColor: primaryContainer,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    dividerTheme: DividerThemeData(
      color: outlineVariant,
      space: 1,
      thickness: 1,
    ),
    extensions: [palette],
  );
}
