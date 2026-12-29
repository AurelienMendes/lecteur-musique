import '../modeles.dart';
import 'carnet.dart';

/// Ce qu'on a écouté pendant un mois.
class Bilan {
  Bilan(List<Ecoute> ecoutes)
      : nombre = ecoutes.length,
        temps = ecoutes.fold(Duration.zero, (t, e) => t + e.duree),
        jours = ecoutes.map((e) => (e.date.year, e.date.month, e.date.day)).toSet().length,
        titres = _classer(ecoutes, (e) => e.cle, (e) => (e.titre, e.artiste)),
        artistes = _classer(
          ecoutes.where((e) => e.artiste != Morceau.artisteInconnu),
          (e) => e.artiste,
          (e) => (e.artiste, ''),
        ),
        albums = _classer(
          ecoutes.where((e) => e.album != Morceau.albumInconnu),
          (e) => '${e.album}\u0000${e.artiste}',
          (e) => (e.album, e.artiste),
        );

  final int nombre;

  /// Durée des morceaux écoutés : une estimation, un morceau coupé compte entier.
  final Duration temps;

  /// Jours avec au moins une écoute.
  final int jours;
  final List<Rang> titres;
  final List<Rang> artistes;
  final List<Rang> albums;

  /// Étapes franchies dans le mois.
  List<String> get badges => [
        for (final n in const [1000, 500, 100, 50])
          if (nombre >= n) '$n écoutes',
      ].take(1).toList()
        ..addAll([
          if (temps.inHours >= 24) 'Un jour entier de musique',
          if (jours >= 20) 'Fidèle : $jours jours sur le mois',
          if (artistes.length >= 25) 'Curieux : ${artistes.length} artistes',
        ]);

  static List<Rang> _classer(
    Iterable<Ecoute> ecoutes,
    String Function(Ecoute) cle,
    (String, String) Function(Ecoute) noms,
  ) {
    final compte = <String, int>{};
    final derniere = <String, Ecoute>{};
    for (final e in ecoutes) {
      final c = cle(e);
      compte[c] = (compte[c] ?? 0) + 1;
      derniere[c] = e;
    }
    final cles = compte.keys.toList()..sort((a, b) => compte[b]!.compareTo(compte[a]!));
    return [
      for (final c in cles)
        Rang(noms(derniere[c]!).$1, noms(derniere[c]!).$2, compte[c]!),
    ];
  }
}

class Rang {
  const Rang(this.nom, this.detail, this.ecoutes);

  final String nom;
  final String detail;
  final int ecoutes;
}

const _mois = [
  'janvier', 'février', 'mars', 'avril', 'mai', 'juin', //
  'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre',
];

String nomMois(DateTime d) => '${_mois[d.month - 1]} ${d.year}';

String formatTemps(Duration d) =>
    d.inHours == 0 ? '${d.inMinutes} min' : '${d.inHours} h ${(d.inMinutes % 60).toString().padLeft(2, '0')}';
