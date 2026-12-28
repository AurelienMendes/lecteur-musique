import 'package:material_ui/material_ui.dart';

/// Aubergine et turquoise, avec une pointe de mandarine réservée aux favoris.
ThemeData themeSillon(Brightness clarte) {
  final sombre = clarte == Brightness.dark;
  final fond = Color(sombre ? 0xFF221523 : 0xFFF6F1F7);
  final releve = Color(sombre ? 0xFF332036 : 0xFFE9DFEB);
  final haut = Color(sombre ? 0xFF442C48 : 0xFFDCCEDF);
  final texte = Color(sombre ? 0xFFF7ECF5 : 0xFF2B1A2D);
  final discret = Color(sombre ? 0xFFBFA9BD : 0xFF6F5A70);
  final accent = Color(sombre ? 0xFF6FD3CB : 0xFF0B7A75);
  final surAccent = Color(sombre ? 0xFF0F2E2C : 0xFFFFFFFF);

  final couleurs = ColorScheme(
    brightness: clarte,
    primary: accent,
    onPrimary: surAccent,
    primaryContainer: haut,
    onPrimaryContainer: texte,
    secondary: accent,
    onSecondary: surAccent,
    secondaryContainer: haut,
    onSecondaryContainer: texte,
    tertiary: Color(sombre ? 0xFFFFA45C : 0xFFC4501B),
    onTertiary: Color(sombre ? 0xFF3A1B05 : 0xFFFFFFFF),
    error: Color(sombre ? 0xFFFFB4AB : 0xFFB3261E),
    onError: Color(sombre ? 0xFF690005 : 0xFFFFFFFF),
    surface: fond,
    onSurface: texte,
    onSurfaceVariant: discret,
    surfaceContainerLowest: fond,
    surfaceContainerLow: releve,
    surfaceContainer: releve,
    surfaceContainerHigh: releve,
    surfaceContainerHighest: haut,
    outline: discret,
    outlineVariant: haut,
    inverseSurface: texte,
    onInverseSurface: fond,
    inversePrimary: Color(sombre ? 0xFF0B7A75 : 0xFF6FD3CB),
  );

  final base = ThemeData(
    colorScheme: couleurs,
    fontFamily: 'Bricolage',
    fontFamilyFallback: const ['BricolageEtendu'],
  );
  return base.copyWith(
    scaffoldBackgroundColor: fond,
    textTheme: base.textTheme.copyWith(
      headlineMedium: police(28, 700, texte),
      titleLarge: police(22, 700, texte),
      bodyLarge: police(16, 500, texte),
      bodyMedium: police(14, 400, discret),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: fond,
      foregroundColor: texte,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: police(24, 700, texte),
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: police(16, 500, texte),
      subtitleTextStyle: police(13.5, 400, discret),
      iconColor: discret,
      selectedColor: accent,
      selectedTileColor: releve,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: releve,
      indicatorColor: haut,
      height: 68,
      labelTextStyle: WidgetStatePropertyAll(police(13, 500, texte)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

/// La police est variable : le poids est aussi passé sur l'axe `wght`.
TextStyle police(double taille, double poids, Color couleur) => TextStyle(
      fontFamily: 'Bricolage',
      fontFamilyFallback: const ['BricolageEtendu'],
      fontSize: taille,
      fontWeight: FontWeight.values[(poids ~/ 100) - 1],
      fontVariations: [FontVariation('wght', poids)],
      color: couleur,
      height: 1.25,
    );
