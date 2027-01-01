import 'dart:math';
import 'dart:typed_data';

/// Le tempo d'un morceau à ses deux bouts, et où sa musique commence et finit vraiment.
/// Positions en secondes dans le fichier.
class Rythme {
  const Rythme({required this.debutSon, required this.finSon, required this.entree, required this.sortie, this.tonalite});

  factory Rythme.depuis(Map<String, Object?> j) => Rythme(
        debutSon: (j['debut']! as num).toDouble(),
        finSon: (j['fin']! as num).toDouble(),
        entree: Pulsation.depuis(j['entree']! as List),
        sortie: Pulsation.depuis(j['sortie']! as List),
        tonalite: switch (j['tonalite']) { final int t => Tonalite(t), _ => null },
      );

  final double debutSon;
  final double finSon;
  final Pulsation entree;
  final Pulsation sortie;

  /// null : pas de tonalité claire (rap parlé, percussions…).
  final Tonalite? tonalite;

  Map<String, Object?> enJson() => {
        'debut': debutSon,
        'fin': finSon,
        'entree': entree.enJson(),
        'sortie': sortie.enJson(),
        'tonalite': tonalite?.rang,
      };
}

/// Une des 24 tonalités : 0 à 11, do majeur à si majeur ; 12 à 23, do mineur à si mineur.
class Tonalite {
  const Tonalite(this.rang);

  final int rang;

  static const _notes = ['do', 'do♯', 'ré', 'mi♭', 'mi', 'fa', 'fa♯', 'sol', 'la♭', 'la', 'si♭', 'si'];

  String get nom => '${_notes[rang % 12]} ${rang < 12 ? 'majeur' : 'mineur'}';

  /// Distance sur la roue des quintes, celle que les DJ appellent « Camelot ». 0 ou 1 : les
  /// deux morceaux s'accordent ; 3 et plus : ils jurent.
  int ecart(Tonalite autre) {
    // Un ton mineur est à la place de son relatif majeur : la mineur avec do majeur.
    int place(int r) => (r < 12 ? r : r + 3) % 12 * 7 % 12;
    final d = (place(rang) - place(autre.rang)).abs();
    return min(d, 12 - d) + ((rang < 12) == (autre.rang < 12) ? 0 : 1);
  }
}

class Pulsation {
  const Pulsation(this.bpm, this.tempsFort, this.force, [this.phrase]);

  Pulsation.depuis(List<Object?> l)
      : bpm = (l[0]! as num).toDouble(),
        tempsFort = (l[1]! as num).toDouble(),
        force = (l[2]! as num).toDouble(),
        phrase = l.length > 3 ? (l[3] as num?)?.toInt() : null;

  final double bpm;

  /// Position d'un premier temps de mesure ; les autres s'en déduisent.
  final double tempsFort;

  /// Régularité, de 0 à 1. Mesuré sur de vrais morceaux : moins de 0,13 sans pulsation
  /// nette (voix, orchestre), plus de 0,25 pour une musique rythmée.
  final double force;

  bool get nette => force >= .15;

  /// La musique change par blocs de 8 mesures : rang de la mesure, de 0 à 7 après
  /// [tempsFort], où un bloc commence. null : blocs pas assez nets.
  final int? phrase;

  double get mesure => 240 / bpm;

  List<num?> enJson() => [bpm, tempsFort, force, phrase];
}

/// Comment passer d'un morceau au suivant.
class Enchainement {
  const Enchainement({
    required this.depart,
    required this.entree,
    required this.duree,
    this.vitesseSortant = 1,
    this.vitesseEntrant = 1,
    this.rapport = 1,
    this.cale = false,
    this.superpose = false,
    this.mesure = 0,
    this.nombre = 0,
    this.ecourte,
  });

  /// Position, en secondes dans le morceau qui finit, où le suivant démarre.
  final double depart;

  /// Position où l'on entre dans le suivant.
  final double entree;

  /// Durée du croisement, en secondes réelles.
  final double duree;
  final double vitesseSortant;
  final double vitesseEntrant;

  /// Secondes du suivant qui passent pendant une seconde du sortant.
  final double rapport;

  /// Les temps des deux morceaux tombent ensemble.
  final bool cale;

  /// Les deux morceaux s'entendent pleinement pendant presque tout le passage, au lieu de
  /// se croiser.
  final bool superpose;

  /// Durée d'une mesure du sortant, s'il faut rester calé dessus.
  final double mesure;

  /// Nombre de mesures du passage ; 0 s'il n'est pas calé.
  final int nombre;

  /// Pourquoi le passage est plus court que demandé.
  final String? ecourte;

  /// Instant où les basses changent de morceau, sur un premier temps si c'est calé. Deux
  /// lignes de basse ensemble font de la bouillie : il n'y en a jamais qu'une.
  double get echange => nombre < 2 ? duree / 2 : duree * (nombre ~/ 2) / nombre;

  /// Part des basses du sortant et de l'entrant, de 0 à 1.
  (double, double) basses(double temps) {
    if (!superpose) return (1, 1);
    final x = ((temps - echange) / .12 + 1).clamp(0.0, 1.0);
    return (1 - x, x);
  }

  /// Volumes du sortant et de l'entrant, [temps] secondes après le début du passage.
  (double, double) volumes(double temps) {
    final x = (temps / duree).clamp(0.0, 1.0);
    // Puissance constante : pas de creux au milieu.
    if (!superpose) return (cos(x * pi / 2), sin(x * pi / 2));
    // Le suivant s'installe sans ses basses, prend le dessus à l'échange, puis le premier
    // s'efface. À deux, un peu moins fort, pour ne pas saturer.
    const ensemble = .85;
    final montee = sin((temps / (echange * .6)).clamp(0, 1) * pi / 2);
    final bascule = ((temps - echange) / .12 + 1).clamp(0.0, 1.0);
    final sortie = cos(((temps - echange) / (duree - echange)).clamp(0, 1) * pi / 2);
    return (
      (1 - (1 - ensemble) * montee) * (temps <= echange ? 1 : sortie),
      montee * (ensemble + (1 - ensemble) * bascule),
    );
  }

  /// Le même passage commencé plus tard, quand on a avancé à la main au-delà du départ.
  /// Il finit au même endroit, donc dure moins ; null s'il n'en reste pas assez.
  Enchainement? apres(double position) {
    if (position <= depart) return this;
    final retard = mesure == 0 ? position - depart : ((position - depart) / mesure).ceil() * mesure;
    final reste = duree - retard / vitesseSortant;
    if (reste < 1.5) return null;
    final manquantes = mesure == 0 ? 0 : (retard / mesure).round();
    return Enchainement(
      depart: depart + retard,
      entree: entree,
      duree: reste,
      vitesseSortant: vitesseSortant,
      vitesseEntrant: vitesseEntrant,
      rapport: rapport,
      cale: cale,
      superpose: superpose,
      mesure: mesure,
      nombre: nombre - manquantes,
      ecourte: 'on a avancé dans le morceau',
    );
  }

  /// Où doit être le suivant quand le sortant est à [position].
  double attendu(double position) => entree + (position - depart) * rapport;
}

/// Jusque-là, l'oreille n'entend guère que le morceau est ralenti ou accéléré.
const _ecartDiscret = .08;

/// Passage sans calage : le suivant monte pendant que le premier baisse ou, avec
/// [superpose], les deux jouent ensemble.
Enchainement? croiser(Rythme? a, Rythme? b, double dureeA, double dureeB, int secondes, {bool superpose = false}) {
  final fin = min(a?.finSon ?? dureeA, dureeA);
  // Un morceau court ne se réduit pas à ses fondus.
  final d = min(secondes.toDouble(), min(fin, dureeB) / 4);
  if (d < 1) return null;
  return Enchainement(depart: fin - d, entree: b?.debutSon ?? 0, duree: d, superpose: superpose);
}

/// Ce qu'il faut changer au tempo pour aller de [a] à [b], en logarithme. 75 et 150
/// battements par minute battent ensemble.
double ecartTempo(Pulsation a, Pulsation b) => log(a.bpm / _ramener(a.bpm, b.bpm));

double _ramener(double modele, double bpm) =>
    [bpm / 2, bpm, bpm * 2].reduce((x, y) => log(x / modele).abs() <= log(y / modele).abs() ? x : y);

/// Passage de DJ : les deux morceaux jouent au même tempo, mesure sur mesure et, quand on
/// les connaît, bloc sur bloc. Un petit écart de tempo est comblé par le suivant seul ;
/// au-delà, les deux se partagent le chemin. Plus court si les morceaux s'accordent mal.
/// null : pas de pulsation nette, ou morceau trop court.
Enchainement? caler(Rythme a, Rythme b, double dureeA, double dureeB, int mesures) {
  final s = a.sortie, e = b.entree;
  if (!s.nette || !e.nette) return null;
  final bpmB = _ramener(s.bpm, e.bpm);
  final ecart = log(s.bpm / bpmB);
  final discret = ecart.clamp(-_ecartDiscret, _ecartDiscret);
  final vB = exp(discret + (ecart - discret) / 2);
  final vA = vB * bpmB / s.bpm;
  final tempsA = 60 / s.bpm, tempsB = 60 / bpmB;
  final mesureA = 4 * tempsA;

  // Mieux vaut quatre mesures propres que seize qui se marchent dessus.
  final jure = switch ((a.tonalite, b.tonalite)) { (final x?, final y?) => x.ecart(y) >= 3, _ => false };
  final loin = ecart.abs() > .12;
  var nombre = min(mesures, jure && loin ? 2 : (jure || loin ? 4 : mesures));
  String? ecourte;
  if (nombre < mesures) {
    ecourte = [if (loin) 'tempos éloignés', if (jure) 'tonalités éloignées'].join(' et ');
  }
  final fin = min(a.finSon, dureeA);

  // Comme un DJ, on entre sur le premier temps d'une mesure.
  final rangB = ((max(0, b.debutSon - .1) - e.tempsFort) / e.mesure).ceil();
  final entree = e.tempsFort + rangB * e.mesure;
  // Mesures du sortant qui passent avant que le suivant entame un bloc.
  final avantBloc = e.phrase == null ? 0.0 : (e.phrase! - rangB) % 8 * e.mesure * (tempsA / tempsB) / mesureA;
  final blocs = s.phrase != null && (avantBloc - avantBloc.round()).abs() < .01;

  for (; nombre >= 2; nombre ~/= 2) {
    final limite = ((fin - nombre * mesureA - s.tempsFort) / mesureA).floor();
    // On accepte de perdre jusqu'à trois mesures à la fin pour tomber sur un demi-bloc.
    final recul = blocs ? (limite + avantBloc.round() - s.phrase!) % 4 : 0;
    final depart = s.tempsFort + (limite - recul) * mesureA;
    if (depart < 10 || depart < dureeA / 2 || entree + nombre * mesureA * tempsB / tempsA > dureeB / 2) {
      ecourte = 'morceau court';
      continue;
    }
    return Enchainement(
      depart: depart,
      entree: entree,
      duree: nombre * mesureA / vA,
      vitesseSortant: vA,
      vitesseEntrant: vB,
      rapport: tempsB / tempsA,
      cale: true,
      superpose: true,
      mesure: mesureA,
      nombre: nombre,
      ecourte: ecourte,
    );
  }
  return null;
}

/// Calcule le rythme à partir des mesures d'Android (Rythme.kt) : force des attaques,
/// dans tout le son et dans les basses, et volume, [cadence] fois par seconde.
/// [hauteurs] : poids des douze notes sur tout le morceau, à partir de do.
Rythme? analyser(double cadence, Float32List attaques, Float32List graves, Float32List volumes, List<double> hauteurs) {
  final n = volumes.length;
  if (n < cadence * 15) return null;
  final tries = Float32List.fromList(volumes)..sort();
  final repere = tries[(n * .9).floor()];
  if (repere <= 0) return null;
  final debut = volumes.indexWhere((v) => v > repere * .02);
  final fin = volumes.lastIndexWhere((v) => v > repere * .05);
  if (fin - debut < cadence * 10) return null;
  return Rythme(
    debutSon: debut / cadence,
    finSon: min(n, fin + 51) / cadence,
    entree: _pulsation(cadence, attaques, graves, volumes, debut, fin, auDebut: true),
    sortie: _pulsation(cadence, attaques, graves, volumes, debut, fin, auDebut: false),
    tonalite: trouverTonalite(hauteurs),
  );
}

/// Une attaque est vue un peu avant d'avoir lieu, parce que la fenêtre de mesure la
/// précède. Écart constant, mesuré sur des rythmes fabriqués.
const _avance = .026;

Pulsation _pulsation(
  double cadence,
  Float32List attaques,
  Float32List graves,
  Float32List volumes,
  int debut,
  int fin, {
  required bool auDebut,
}) {
  final fenetre = (45 * cadence).round();
  final de = auDebut ? debut : max(debut, fin - fenetre);
  final a = auDebut ? min(fin, debut + fenetre) : fin;
  final (toutes, relief) = _preparer(attaques, de, a, cadence);
  final (basses, _) = _preparer(graves, de, a, cadence);
  // Note tenue, silence : rien ne frappe (la musique la plus douce essayée donne 0,03).
  if (relief < .01) return Pulsation(120, de / cadence, 0);
  final e = Float64List(toutes.length);
  for (var i = 0; i < e.length; i++) {
    e[i] = toutes[i] + .5 * basses[i];
  }
  final (bpm, force) = _tempo(e, cadence);
  var (periode, phase) = _affiner(e, 60 * cadence / bpm);

  // Le tempo peut bouger un peu dans un morceau joué : on recale près du raccord.
  final pres = (20 * cadence).round();
  if (e.length > pres * 1.5) {
    final coupe = auDebut ? 0 : e.length - pres;
    final bout = Float64List.sublistView(e, coupe, coupe + pres);
    final attendue = (phase - coupe) % periode;
    var meilleur = attendue, valeur = 0.0;
    for (var d = -.15; d <= .15; d += .01) {
      final v = _peigne(bout, periode, (attendue + d * periode) % periode);
      if (v > valeur) (meilleur, valeur) = ((attendue + d * periode) % periode, v);
    }
    // Une intro sans batterie n'apprend rien : on garde alors la grille du morceau.
    if (valeur > .6 * _peigne(e, periode, phase)) phase = meilleur + coupe;
  }

  // Sur le temps ou à contretemps : ce sont les basses qui le disent.
  final demi = phase + periode / 2;
  if (_peigne(basses, periode, demi) > 1.6 * _peigne(basses, periode, phase) &&
      _peigne(toutes, periode, demi) > .5 * _peigne(toutes, periode, phase)) {
    phase = demi;
  }
  phase %= periode;
  final origine = de + phase;
  final appuis = [for (var k = 0; k < 4; k++) _peigne(basses, periode * 4, phase + k * periode)];
  final (fort, phrase) = _blocs(attaques, graves, volumes, debut, fin, origine, periode, appuis, auDebut: auDebut);
  return Pulsation(60 * cadence / periode, (origine + fort * periode) / cadence + _avance, force, phrase);
}

/// Premier temps de la mesure (0 à 3) et début des blocs de 8 mesures (0 à 7, ou null).
/// Un arrangement change au début d'un bloc, donc d'une mesure : on cherche le découpage où
/// les changements tombent le mieux. Les basses, seules, hésitent entre le 1er et le 3e temps.
(int, int?) _blocs(
  Float32List attaques,
  Float32List graves,
  Float32List volumes,
  int debut,
  int fin,
  double origine,
  double periode,
  List<double> appuis, {
  required bool auDebut,
}) {
  const plage = 52;
  final mesure = periode * 4;
  final notes = [for (var k = 0; k < 4; k++) List.filled(8, 0.0)];
  for (var k = 0; k < 4; k++) {
    final base = origine + k * periode;
    final premiere = ((debut - base) / mesure).ceil(), derniere = ((fin - base) / mesure).floor();
    final de = auDebut ? premiere : max(premiere, derniere - plage);
    final a = auDebut ? min(derniere, premiere + plage) : derniere;
    final n = a - de;
    if (n < 12) return (_plusGrand(appuis), null);
    // Chaque mesure, décrite par son volume et la force de ses attaques.
    final traits = [
      for (final source in [volumes, attaques, graves]) _centrer([
        for (var m = de; m < a; m++) _niveau(source, (base + m * mesure).floor(), (base + (m + 1) * mesure).floor()),
      ]),
    ];
    final sommes = List.filled(8, 0.0), comptes = List.filled(8, 0);
    for (var i = 2; i < n - 1; i++) {
      var large = 0.0, net = 0.0;
      for (final t in traits) {
        final avant = _moyenne(t, max(0, i - 4), i), apres = _moyenne(t, i, min(n, i + 4));
        large += (avant - apres) * (avant - apres);
        net += (t[i - 1] - t[i]) * (t[i - 1] - t[i]);
      }
      sommes[(de + i) % 8] += sqrt(large) + sqrt(net);
      comptes[(de + i) % 8]++;
    }
    for (var z = 0; z < 8; z++) {
      if (comptes[z] > 0) notes[k][z] = sommes[z] / comptes[z];
    }
  }
  final sommets = [for (final n in notes) n.reduce(max)];
  final plusHaut = sommets.reduce(max) + 1e-9, plusFort = appuis.reduce(max) + 1e-9;
  final fort = _plusGrand([for (var k = 0; k < 4; k++) appuis[k] / plusFort + 2 * sommets[k] / plusHaut]);
  final milieu = ([...notes[fort]]..sort());
  final net = sommets[fort] > 1.5 * (milieu[3] + milieu[4]) / 2 && sommets[fort] > .5;
  return (fort, net ? _plusGrand(notes[fort]) : null);
}

int _plusGrand(List<double> l) {
  var m = 0;
  for (var i = 1; i < l.length; i++) {
    if (l[i] > l[m] + 1e-9) m = i;
  }
  return m;
}

double _moyenne(List<double> l, int de, int a) {
  var s = 0.0;
  for (var i = de; i < a; i++) {
    s += l[i];
  }
  return s / (a - de);
}

double _niveau(Float32List l, int de, int a) {
  var s = 0.0;
  for (var i = max(0, de); i < min(a, l.length); i++) {
    s += l[i];
  }
  return 1.5 * log(s / (a - de) + 1e-3);
}

List<double> _centrer(List<double> l) {
  final m = _moyenne(l, 0, l.length);
  final ecart = sqrt(l.fold(0.0, (s, v) => s + (v - m) * (v - m)) / l.length) + .15;
  return [for (final v in l) (v - m) / ecart];
}

/// La tonalité dont les notes ressemblent le plus à celles du morceau. Poids de chaque
/// degré : David Temperley, « What's Key for Key? » (1999).
Tonalite? trouverTonalite(List<double> hauteurs) {
  const majeur = [.748, .06, .488, .082, .67, .46, .096, .715, .104, .366, .057, .4];
  const mineur = [.712, .084, .474, .618, .049, .46, .105, .747, .404, .067, .133, .33];
  final moyenne = hauteurs.reduce((a, b) => a + b) / 12;
  final norme = sqrt(hauteurs.fold(0.0, (s, v) => s + (v - moyenne) * (v - moyenne)));
  if (moyenne <= 0 || norme < moyenne * .1) return null;
  var rang = 0, mieux = -1.0;
  for (final (mode, profil) in [majeur, mineur].indexed) {
    final m = profil.reduce((a, b) => a + b) / 12;
    final n = sqrt(profil.fold(0.0, (s, v) => s + (v - m) * (v - m)));
    for (var t = 0; t < 12; t++) {
      var s = 0.0;
      for (var i = 0; i < 12; i++) {
        s += (hauteurs[(i + t) % 12] - moyenne) * (profil[i] - m);
      }
      if (s / (norme * n) > mieux) (rang, mieux) = (mode * 12 + t, s / (norme * n));
    }
  }
  return mieux < .6 ? null : Tonalite(rang);
}

/// Garde les pointes qui dépassent la moyenne des environs, à une échelle commune.
(Float64List, double) _preparer(Float32List source, int de, int a, double cadence) {
  final n = a - de;
  final cumul = Float64List(n + 1);
  for (var i = 0; i < n; i++) {
    cumul[i + 1] = cumul[i] + source[de + i];
  }
  final large = (cadence * .5).toInt();
  final z = Float64List(n);
  var somme = 0.0, carres = 0.0;
  for (var i = 0; i < n; i++) {
    final g = max(0, i - large), d = min(n, i + large + 1);
    z[i] = max(0, source[de + i] - (cumul[d] - cumul[g]) / (d - g));
    somme += z[i];
    carres += z[i] * z[i];
  }
  final ecart = sqrt(max(0, carres / n - pow(somme / n, 2))) + 1e-9;
  const poids = [.25, .5, .75, 1.0, .75, .5, .25];
  final lisse = Float64List(n);
  for (var i = 0; i < n; i++) {
    var v = 0.0;
    for (var k = 0; k < 7; k++) {
      final j = i + k - 3;
      if (j >= 0 && j < n) v += poids[k] * min(6, z[j] / ecart);
    }
    lisse[i] = v / 4;
  }
  return (lisse, ecart);
}

double _lire(Float64List t, double x) {
  final i = x.floor();
  if (i < 0 || i + 1 >= t.length) return 0;
  final f = x - i;
  return t[i] * (1 - f) + t[i + 1] * f;
}

/// Cherche l'écart qui se répète le mieux sur 1, 2, 4 et 8 temps : un temps et demi se
/// répète aussi, mais ne retombe pas sur la mesure.
(double, double) _tempo(Float64List e, double cadence) {
  final n = e.length;
  final moyenne = e.reduce((a, b) => a + b) / n;
  final c = Float64List.fromList([for (final v in e) v - moyenne]);
  final plusLong = min(n - 1, (8 * cadence).ceil() + 2);
  final repete = Float64List(plusLong + 1);
  for (var r = 0; r <= plusLong; r++) {
    var s = 0.0;
    for (var i = r; i < n; i++) {
      s += c[i] * c[i - r];
    }
    repete[r] = s / (n - r);
  }
  final base = repete[0] + 1e-12;
  const multiples = [1, 2, 4, 8], poids = [1, 1, 2, 2];
  var (bpm, note, force) = (120.0, -1.0, 0.0);
  for (var b = 60.0; b < 190; b += .25) {
    var cubes = 0.0, simple = 0.0;
    for (var k = 0; k < 4; k++) {
      final v = max(0, _lire(repete, multiples[k] * 60 * cadence / b) / base);
      cubes += poids[k] * v * v * v;
      simple += poids[k] * v;
    }
    final s = pow(cubes / 6, 1 / 3) * exp(-.5 * pow(log(b / 115) / ln2 / 1.4, 2));
    if (s > note) (bpm, note, force) = (b, s.toDouble(), simple / 6);
  }
  return (bpm, force);
}

/// Valeur moyenne de [e] tous les [periode], à partir de [depart].
double _peigne(Float64List e, double periode, double depart) {
  var s = 0.0, n = 0;
  for (var x = depart % periode; x + 1 < e.length; x += periode) {
    s += _lire(e, x);
    n++;
  }
  return n == 0 ? 0 : s / n;
}

/// Période et décalage au plus juste, en partant de [periode].
(double, double) _affiner(Float64List e, double periode) {
  var (p, o, v) = (periode, 0.0, -1.0);
  for (var r = -.02; r <= .0201; r += .0005) {
    final essai = periode * (1 + r);
    for (var d = 0.0; d < essai; d += 2) {
      final s = _peigne(e, essai, d);
      if (s > v) (p, o, v) = (essai, d, s);
    }
  }
  final (p0, o0) = (p, o);
  for (var r = -.0005; r <= .00051; r += .0001) {
    for (var d = -2.0; d <= 2; d += .5) {
      final essai = p0 * (1 + r);
      final s = _peigne(e, essai, (o0 + d) % essai);
      if (s > v) (p, o, v) = (essai, (o0 + d) % essai, s);
    }
  }
  return (p, o);
}
