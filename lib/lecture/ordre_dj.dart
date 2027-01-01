import 'dart:math';

import 'rythme.dart';

/// Ce que coûte à l'oreille de passer de [a] à [b] : tempo à déformer, puis tonalités qui
/// ne s'accordent pas. 0 : rien.
double coutPassage(Rythme a, Rythme b) {
  if (!a.sortie.nette || !b.entree.nette) return 3;
  // 6 % de tempo gênent autant qu'un pas de trop sur la roue des tonalités.
  final tempo = ecartTempo(a.sortie, b.entree).abs() / .06;
  final tons = switch ((a.tonalite, b.tonalite)) {
    (final x?, final y?) => max(0, x.ecart(y) - 1).toDouble(),
    _ => 1.0,
  };
  return tempo + tons;
}

/// Range les morceaux pour que chacun s'enchaîne bien avec le suivant ; renvoie leurs rangs
/// dans [morceaux]. Ceux qui ne sont pas mesurés (null) restent à la fin, dans leur ordre.
List<int> ordreDj(List<Rythme?> morceaux) {
  final connus = [for (var i = 0; i < morceaux.length; i++) if (morceaux[i] != null) i];
  final reste = [for (var i = 0; i < morceaux.length; i++) if (morceaux[i] == null) i];
  final n = connus.length;
  if (n < 3) return [...connus, ...reste];
  final cout = [
    for (final i in connus)
      [for (final j in connus) (coutPassage(morceaux[i]!, morceaux[j]!) + coutPassage(morceaux[j]!, morceaux[i]!)) / 2],
  ];

  // Un premier chemin : toujours vers le plus proche, depuis plusieurs départs.
  var chemin = <int>[], total = double.infinity;
  for (var depart = 0; depart < n; depart += max(1, n ~/ 12)) {
    final libres = {for (var i = 0; i < n; i++) i}..remove(depart);
    final essai = [depart];
    var somme = 0.0;
    while (libres.isNotEmpty) {
      final prix = cout[essai.last];
      final suivant = libres.reduce((a, b) => prix[b] < prix[a] ? b : a);
      somme += prix[suivant];
      essai.add(suivant);
      libres.remove(suivant);
    }
    if (somme < total) (chemin, total) = (essai, somme);
  }

  // Puis on retourne des portions tant que ça améliore.
  for (var mieux = true, passes = 0; mieux && passes < 30; passes++) {
    mieux = false;
    for (var i = 0; i < n - 1; i++) {
      for (var j = i + 1; j < n; j++) {
        final avant = (i > 0 ? cout[chemin[i - 1]][chemin[i]] : 0) + (j < n - 1 ? cout[chemin[j]][chemin[j + 1]] : 0);
        final apres = (i > 0 ? cout[chemin[i - 1]][chemin[j]] : 0) + (j < n - 1 ? cout[chemin[i]][chemin[j + 1]] : 0);
        if (apres < avant - 1e-9) {
          chemin.setRange(i, j + 1, chemin.sublist(i, j + 1).reversed.toList());
          mieux = true;
        }
      }
    }
  }
  // Du plus calme au plus rapide.
  double bpm(int i) => morceaux[connus[i]]!.entree.bpm;
  if (bpm(chemin.first) > bpm(chemin.last)) chemin = chemin.reversed.toList();
  return [for (final i in chemin) connus[i], ...reste];
}
