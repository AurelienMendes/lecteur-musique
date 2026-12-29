import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Color;

import 'carnet.dart';

enum Mode {
  auto('Comme le téléphone'),
  clair('Clair'),
  sombre('Sombre');

  const Mode(this.nom);
  final String nom;
}

enum Palette {
  aubergine('Aubergine', 296, Color(0xFF6FD3CB), Color(0xFF0B7A75)),
  ocean('Océan', 212, Color(0xFFFFC46B), Color(0xFF8A5200)),
  sapin('Sapin', 158, Color(0xFFF2B8A0), Color(0xFF9A3F1F)),
  brique('Brique', 12, Color(0xFF9CCBF0), Color(0xFF1F5F92)),
  ardoise('Ardoise', 230, Color(0xFFC9D36B), Color(0xFF5B6300));

  const Palette(this.nom, this.teinte, this.accentSombre, this.accentClair);
  final String nom;
  final double teinte;
  final Color accentSombre;
  final Color accentClair;
}

const frequences10 = [31.0, 62.0, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0];
const frequences5 = [60.0, 230.0, 910.0, 3600.0, 14000.0];

/// Courbes en dB sur les 10 bandes.
const prereglages = <String, List<double>>{
  'Plat': [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
  'Rock': [4, 3, 2, 0, -1, 0, 1.5, 3, 4, 4],
  'Pop': [-1, 0, 1, 2.5, 3.5, 3, 1.5, 0, -0.5, -1],
  'Électro': [5, 4, 1.5, 0, -1.5, 1, 0.5, 1.5, 4, 4.5],
  'Hip-hop': [5, 4.5, 2, 2.5, -1, -0.5, 1, 0, 1.5, 2.5],
  'Jazz': [3, 2, 1, 2, -1, -1, 0, 1, 2.5, 3],
  'Classique': [3.5, 3, 2, 1, -0.5, -0.5, 0, 1.5, 2.5, 3],
  'Voix': [-2, -2, -1, 1, 3, 4, 3.5, 2, 0.5, -1],
  'Casque': [3.5, 2.5, 1, 0, 0, 0.5, 1, 2, 2.5, 2],
};

const salles = ['Aucune', 'Petite pièce', 'Pièce moyenne', 'Grande pièce', 'Salle moyenne', 'Grande salle', 'Plaque'];

/// Passe une courbe de 10 à 5 bandes, ou l'inverse, au plus proche en fréquence.
List<double> convertirBandes(List<double> gains, int nombre) {
  if (gains.length == nombre) return gains;
  final de = gains.length == 10 ? frequences10 : frequences5;
  final vers = nombre == 10 ? frequences10 : frequences5;
  return [
    for (final f in vers)
      gains[Iterable<int>.generate(de.length)
          .reduce((a, b) => (de[a] / f - 1).abs() <= (de[b] / f - 1).abs() ? a : b)],
  ];
}

/// Volume, de 0 à 1, pendant un fondu de [secondes] au début et à la fin.
double volumeFondu(Duration position, Duration duree, int secondes) {
  if (secondes == 0 || duree.inSeconds < secondes * 3) return 1;
  final ms = secondes * 1000;
  final entree = position.inMilliseconds / ms;
  final sortie = (duree - position).inMilliseconds / ms;
  // Jamais tout à fait muet au départ : on entend que le morceau a commencé.
  return (entree < sortie ? entree.clamp(.1, 1) : sortie.clamp(0, 1)).toDouble();
}

/// Les préférences de l'utilisateur.
class Reglages extends ChangeNotifier {
  Reglages(this._carnet) {
    _lire();
    _carnet.addListener(_surCarnet);
  }

  final Carnet _carnet;
  Object? _lu;

  Mode mode = Mode.auto;
  Palette palette = Palette.aubergine;

  /// Image de fond de l'appli.
  String? image;

  bool egaliseur = false;
  List<double> gains = List.filled(10, 0);
  int graves = 0;
  int espace = 0;
  int salle = 0;
  bool homogene = false;
  double vitesse = 1;
  int fondu = 0;

  /// null : la question n'a pas encore été posée.
  bool? enLigne;

  void _lire() {
    _lu = _carnet.lireEtat('reglages');
    final r = _lu is Map ? _lu! as Map : const <String, Object?>{};
    mode = Mode.values.asNameMap()[r['mode']] ?? Mode.auto;
    palette = Palette.values.asNameMap()[r['palette']] ?? Palette.aubergine;
    image = r['image'] as String?;
    egaliseur = r['egaliseur'] == true;
    final g = (r['gains'] as List?)?.map((v) => (v as num).toDouble()).toList();
    gains = g != null && (g.length == 5 || g.length == 10) ? g : List.filled(10, 0);
    graves = r['graves'] as int? ?? 0;
    espace = r['espace'] as int? ?? 0;
    salle = r['salle'] as int? ?? 0;
    homogene = r['homogene'] == true;
    vitesse = (r['vitesse'] as num?)?.toDouble() ?? 1;
    fondu = r['fondu'] as int? ?? 0;
    enLigne = r['enLigne'] as bool?;
  }

  /// Une sauvegarde restaurée remplace les réglages.
  void _surCarnet() {
    if (_versionLue == _carnet.versionInfos) return;
    _versionLue = _carnet.versionInfos;
    if ('${_carnet.lireEtat('reglages')}' == '$_lu') return;
    _lire();
    notifyListeners();
  }

  int _versionLue = 0;

  /// Applique [changement], prévient l'affichage et enregistre.
  void changer(VoidCallback changement) {
    changement();
    notifyListeners();
    final r = {
      'mode': mode.name,
      'palette': palette.name,
      'image': image,
      'egaliseur': egaliseur,
      'gains': gains,
      'graves': graves,
      'espace': espace,
      'salle': salle,
      'homogene': homogene,
      'vitesse': vitesse,
      'fondu': fondu,
      'enLigne': enLigne,
    };
    _lu = r;
    _carnet.ecrireEtat('reglages', r);
  }

  @override
  void dispose() {
    _carnet.removeListener(_surCarnet);
    super.dispose();
  }
}
