import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../donnees/reglages.dart';

/// Une teinte de fond et un accent opposé, avec une couleur réservée aux favoris.
/// [image] : fond choisi par l'utilisateur, posé derrière chaque page.
ThemeData themeSillon(Brightness clarte, Palette palette, {String? image}) {
  final sombre = clarte == Brightness.dark;
  Color ton(double saturation, double clair) => HSLColor.fromAHSL(1, palette.teinte, saturation, clair).toColor();

  final fond = sombre ? ton(.25, .11) : ton(.27, .957);
  final releve = sombre ? ton(.25, .168) : ton(.23, .898);
  final haut = sombre ? ton(.24, .228) : ton(.21, .841);
  final texte = sombre ? ton(.41, .947) : ton(.27, .14);
  final discret = sombre ? ton(.15, .706) : ton(.11, .396);
  final accent = sombre ? palette.accentSombre : palette.accentClair;
  final surAccent = sombre ? ton(.35, .1) : Colors.white;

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
    inversePrimary: sombre ? palette.accentClair : palette.accentSombre,
  );

  final base = ThemeData(
    colorScheme: couleurs,
    fontFamily: 'Bricolage',
    fontFamilyFallback: const ['BricolageEtendu'],
  );
  final page = image == null ? fond : Colors.transparent;
  return base.copyWith(
    scaffoldBackgroundColor: page,
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {TargetPlatform.android: _AvecFond(image)},
    ),
    textTheme: base.textTheme.copyWith(
      headlineMedium: police(28, 700, texte),
      titleLarge: police(22, 700, texte),
      bodyLarge: police(16, 500, texte),
      bodyMedium: police(14, 400, discret),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: page,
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
      letterSpacing: 0,
      height: 1.25,
    );

/// Le fond de l'appli : couleur unie, ou image voilée pour que le texte reste lisible.
class Fond extends StatelessWidget {
  const Fond({super.key, required this.image, required this.child});

  final String? image;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final couleur = Theme.of(context).colorScheme.surface;
    final chemin = image;
    if (chemin == null) return ColoredBox(color: couleur, child: child);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: couleur,
        image: DecorationImage(
          image: ResizeImage(FileImage(File(chemin)), width: 1080),
          fit: BoxFit.cover,
          colorFilter: ColorFilter.mode(couleur.withValues(alpha: .78), BlendMode.srcOver),
          onError: (_, _) {},
        ),
      ),
      child: child,
    );
  }
}

/// Transition habituelle, avec le fond peint sous chaque page.
class _AvecFond extends PageTransitionsBuilder {
  const _AvecFond(this.image);

  final String? image;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) =>
      const FadeForwardsPageTransitionsBuilder().buildTransitions(
        route,
        context,
        animation,
        secondaryAnimation,
        Fond(image: image, child: child),
      );
}
