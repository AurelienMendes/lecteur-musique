import 'dart:math';

/// Morceau placé dans la file. Le même fichier peut y être deux fois : chaque
/// place est un objet distinct.
class Place<T> {
  Place(this.contenu);
  final T contenu;
}

/// Ordre aléatoire : [courant] en tête, le reste mélangé.
List<T> melanger<T>(List<T> file, T courant, [Random? hasard]) =>
    [courant, ...[...file]..remove(courant)..shuffle(hasard)];

/// Position d'arrivée après un glisser-déposer donné en « avant l'élément n ».
int arrivee(int depart, int avant) => avant > depart ? avant - 1 : avant;

/// Durée au bout de laquelle un morceau compte comme écouté : la moitié, ou 30 s.
Duration seuilEcoute(Duration duree) {
  final moitie = duree ~/ 2;
  return moitie < const Duration(seconds: 30) ? moitie : const Duration(seconds: 30);
}
