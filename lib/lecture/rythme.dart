import 'dart:math';
import 'dart:typed_data';

/// Le tempo d'un morceau à ses deux bouts, et où sa musique commence et finit vraiment.
/// Positions en secondes dans le fichier.
class Rythme {
  const Rythme({required this.debutSon, required this.finSon, required this.entree, required this.sortie});

  factory Rythme.depuis(Map<String, Object?> j) => Rythme(
        debutSon: (j['debut']! as num).toDouble(),
        finSon: (j['fin']! as num).toDouble(),
        entree: Pulsation.depuis(j['entree']! as List),
        sortie: Pulsation.depuis(j['sortie']! as List),
      );

  final double debutSon;
  final double finSon;
  final Pulsation entree;
  final Pulsation sortie;

  Map<String, Object?> enJson() =>
      {'debut': debutSon, 'fin': finSon, 'entree': entree.enJson(), 'sortie': sortie.enJson()};
}

class Pulsation {
  const Pulsation(this.bpm, this.tempsFort, this.force);

  Pulsation.depuis(List<Object?> l)
      : bpm = (l[0]! as num).toDouble(),
        tempsFort = (l[1]! as num).toDouble(),
        force = (l[2]! as num).toDouble();

  final double bpm;

  /// Position d'un premier temps de mesure ; les autres s'en déduisent.
  final double tempsFort;

  /// Régularité, de 0 à 1. Mesuré sur de vrais morceaux : moins de 0,13 sans pulsation
  /// nette (voix, orchestre), plus de 0,25 pour une musique rythmée.
  final double force;

  bool get nette => force >= .15;

  List<double> enJson() => [bpm, tempsFort, force];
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

  /// Volumes du sortant et de l'entrant, [temps] secondes après le début du passage.
  (double, double) volumes(double temps) {
    final x = (temps / duree).clamp(0.0, 1.0);
    // Puissance constante : pas de creux au milieu.
    if (!superpose) return (cos(x * pi / 2), sin(x * pi / 2));
    // À deux, un peu moins fort, pour ne pas saturer.
    const ensemble = .8;
    final bord = min(max(1.5, duree * .15), duree / 2);
    final montee = sin((temps / bord).clamp(0, 1) * pi / 2);
    final descente = sin(((duree - temps) / bord).clamp(0, 1) * pi / 2);
    return (
      descente * (1 - (1 - ensemble) * montee),
      montee * (1 - (1 - ensemble) * descente),
    );
  }

  /// Le même passage commencé plus tard, quand on a avancé à la main au-delà du départ.
  /// Il finit au même endroit, donc dure moins ; null s'il n'en reste pas assez.
  Enchainement? apres(double position) {
    if (position <= depart) return this;
    final retard = mesure == 0 ? position - depart : ((position - depart) / mesure).ceil() * mesure;
    final reste = duree - retard / vitesseSortant;
    if (reste < 1.5) return null;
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

/// Croisement calé : les deux morceaux jouent au même tempo et leurs temps tombent
/// ensemble. Un petit écart est comblé par le suivant seul ; au-delà, les deux se partagent
/// le reste du chemin. null : pas de pulsation nette.
Enchainement? caler(Rythme a, Rythme b, double dureeA, int secondes) {
  final s = a.sortie, e = b.entree;
  if (!s.nette || !e.nette) return null;
  // 75 et 150 battements par minute battent ensemble.
  final bpmB = [e.bpm / 2, e.bpm, e.bpm * 2]
      .reduce((x, y) => log(x / s.bpm).abs() <= log(y / s.bpm).abs() ? x : y);
  final ecart = log(s.bpm / bpmB);
  final discret = ecart.clamp(-_ecartDiscret, _ecartDiscret);
  final vB = exp(discret + (ecart - discret) / 2);
  final vA = vB * bpmB / s.bpm;

  final tempsA = 60 / s.bpm, tempsB = 60 / bpmB;
  final battement = tempsA / vA;
  final nombre = max(2, (secondes / battement / 4).round()) * 4;
  final fin = min(a.finSon, dureeA);

  // On entre sur le premier temps audible du suivant, quel que soit son rang dans la
  // mesure, et on le pose sur le temps de même rang du morceau qui finit.
  final rang = ((b.debutSon - .05 - e.tempsFort) / tempsB).ceil();
  final entree = e.tempsFort + rang * tempsB;
  final limite = fin - nombre * tempsA;
  final tours = ((limite - s.tempsFort) / tempsA - rang % 4) / 4;
  final depart = s.tempsFort + (tours.floor() * 4 + rang % 4) * tempsA;
  if (entree < 0 || depart < dureeA / 2 || depart < 10) return null;
  return Enchainement(
    depart: depart,
    entree: entree,
    duree: nombre * battement,
    vitesseSortant: vA,
    vitesseEntrant: vB,
    rapport: tempsB / tempsA,
    cale: true,
    superpose: true,
    mesure: 4 * tempsA,
  );
}

/// Calcule le rythme à partir des mesures d'Android (Rythme.kt) : force des attaques,
/// dans tout le son et dans les basses, et volume, [cadence] fois par seconde.
Rythme? analyser(double cadence, Float32List attaques, Float32List graves, Float32List volumes) {
  final n = volumes.length;
  if (n < cadence * 15) return null;
  final tries = Float32List.fromList(volumes)..sort();
  final repere = tries[(n * .9).floor()];
  if (repere <= 0) return null;
  final debut = volumes.indexWhere((v) => v > repere * .02);
  final fin = volumes.lastIndexWhere((v) => v > repere * .05);
  if (fin - debut < cadence * 10) return null;
  final fenetre = (45 * cadence).round();
  return Rythme(
    debutSon: debut / cadence,
    finSon: min(n, fin + 51) / cadence,
    entree: _pulsation(cadence, attaques, graves, debut, min(fin, debut + fenetre), auDebut: true),
    sortie: _pulsation(cadence, attaques, graves, max(debut, fin - fenetre), fin, auDebut: false),
  );
}

/// Une attaque est vue un peu avant d'avoir lieu, parce que la fenêtre de mesure la
/// précède. Écart constant, mesuré sur des rythmes fabriqués.
const _avance = .026;

Pulsation _pulsation(double cadence, Float32List attaques, Float32List graves, int de, int a, {required bool auDebut}) {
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
  // Premier temps de la mesure : celui où les basses frappent le plus.
  var fort = 0, appui = -1.0;
  phase %= periode;
  for (var k = 0; k < 4; k++) {
    final v = _peigne(basses, periode * 4, phase + k * periode);
    if (v > appui + 1e-9) (fort, appui) = (k, v);
  }
  return Pulsation(60 * cadence / periode, (de + phase + fort * periode) / cadence + _avance, force);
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
