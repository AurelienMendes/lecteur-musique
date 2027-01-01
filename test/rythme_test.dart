import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillon/lecture/ordre_dj.dart';
import 'package:sillon/lecture/rythme.dart';

const _cadence = 11025 / 55;

/// Mesures d'un morceau fabriqué : grosse caisse et percussions aux doubles-croches
/// données, chant au hasard, silence avant [debut] et après [fin].
Rythme? _morceau(double bpm, List<int> basses, List<int> percussions, {double debut = .4, double fin = 80, int graine = 1}) {
  final hasard = Random(graine);
  final n = (_cadence * (fin + 3)).round();
  final (attaques, graves, volumes) = (Float32List(n), Float32List(n), Float32List(n));
  void frapper(Float32List t, double instant, double force) {
    // Android voit l'attaque 26 ms plus tôt.
    final x = (instant - .026 + (hasard.nextDouble() - .5) * .008) * _cadence;
    for (var i = (x - 3).ceil(); i <= x + 3; i++) {
      if (i >= 0 && i < n) t[i] += force * (1 - (i - x).abs() / 4);
    }
  }

  for (var i = 0; i < n; i++) {
    final t = i / _cadence;
    volumes[i] = t < debut || t > fin ? 0 : .2;
    attaques[i] = volumes[i] * .1 * hasard.nextDouble();
    graves[i] = volumes[i] * .1 * hasard.nextDouble();
  }
  final pas = 60 / bpm / 4;
  for (var k = 0; debut + k * pas < fin; k++) {
    final t = debut + k * pas;
    if (basses.contains(k % 16)) {
      frapper(graves, t, k % 16 == 0 ? 1.2 : 1);
      frapper(attaques, t, .6);
    }
    if (percussions.contains(k % 16)) frapper(attaques, t, .5);
    if (k.isEven && hasard.nextInt(4) == 0) frapper(attaques, t, .4);
  }
  return analyser(_cadence, attaques, graves, volumes, List.filled(12, 1));
}

double _decalage(double position, double reference, double periode) {
  final d = (position - reference) % periode;
  return min(d, periode - d);
}

void main() {
  final rythmes = {
    'rock': (118.3, [0, 8, 10], [0, 2, 4, 6, 8, 10, 12, 14]),
    'rap': (88.7, [0, 3, 10], [0, 2, 4, 6, 8, 10, 12, 14]),
    'house': (124.0, [0, 4, 8, 12], [2, 4, 6, 10, 12, 14]),
    'zouk': (96.4, [0, 8], [0, 3, 6, 8, 11, 14]),
    'afro': (108.6, [0, 4, 8, 12], [0, 3, 6, 10, 12]),
    'merengue': (140.0, [0, 4, 8, 12], [0, 2, 4, 6, 8, 10, 12, 13, 14, 15]),
  };
  for (final MapEntry(key: style, value: (bpm, basses, percussions)) in rythmes.entries) {
    test('tempo et temps trouvés : $style', () {
      final r = _morceau(bpm, basses, percussions)!;
      expect(r.debutSon, closeTo(.4, .02));
      expect(r.finSon, closeTo(80.25, .1));
      for (final p in [r.entree, r.sortie]) {
        final rapport = [.5, 1, 2].map((x) => (p.bpm / bpm / x - 1).abs()).reduce(min);
        expect(rapport, lessThan(.002), reason: '${p.bpm}');
        expect(p.nette, isTrue, reason: '${p.force}');
        expect(_decalage(p.tempsFort, .4, 60 / bpm), lessThan(.02), reason: '${p.tempsFort}');
      }
    });
  }

  test('sans pulsation, rien de net', () {
    final hasard = Random(4);
    final n = (_cadence * 80).round();
    Float32List bruit() => Float32List.fromList([for (var i = 0; i < n; i++) .1 + pow(hasard.nextDouble(), 8).toDouble()]);
    final r = analyser(_cadence, bruit(), bruit(), bruit(), List.filled(12, 1))!;
    expect(r.entree.nette, isFalse);
    expect(r.sortie.nette, isFalse);
  });

  test('une note tenue n’a pas de rythme, même si sa mesure ondule', () {
    final n = (_cadence * 80).round();
    final onde = Float32List.fromList([for (var i = 0; i < n; i++) .001 * (1 + sin(i * 2 * pi / 120))]);
    final r = analyser(_cadence, onde, onde, Float32List(n)..fillRange(0, n, .2), List.filled(12, 1))!;
    expect(r.entree.nette, isFalse);
  });

  Rythme fiche(double bpm, {double fort = .5, double fin = 200, int? phrase, int? ton}) => Rythme(
        debutSon: .3,
        finSon: fin,
        entree: Pulsation(bpm, fort, .6, phrase),
        sortie: Pulsation(bpm, fort, .6, phrase),
        tonalite: ton == null ? null : Tonalite(ton),
      );

  test('blocs de 8 mesures : premier temps et début de bloc retrouvés', () {
    // La batterie change tous les 8 mesures, après 3 mesures d'intro. La caisse frappe aussi
    // fort sur le 3e temps que sur le premier.
    const bpm = 108.0, debut = .4, mesure = 240 / bpm;
    final n = (_cadence * 110).round();
    final (attaques, graves, volumes) = (Float32List(n), Float32List(n), Float32List(n));
    final hasard = Random(3);
    for (var k = 0; debut + k * mesure / 16 < 105; k++) {
      final t = debut + k * mesure / 16, bloc = ((k ~/ 16) - 3) ~/ 8 + (k < 48 ? 9 : 0), pas = k % 16;
      final x = ((t - .026) * _cadence).round();
      if (x < 0 || x + 1 >= n) continue;
      if (pas.isEven) attaques[x] += .5;
      if (bloc.isOdd && pas % 4 == 2) attaques[x] += .5;
      if (pas == 0 || pas == 8) graves[x] += 1;
      if (pas == 0 || pas == 8) attaques[x] += .5;
      for (var i = x; i < min(n, x + mesure / 16 * _cadence + 1); i++) {
        volumes[i] = (bloc.isOdd ? .3 : .15) + hasard.nextDouble() * .01;
      }
    }
    final r = analyser(_cadence, attaques, graves, volumes, List.filled(12, 1))!;
    for (final p in [r.entree, r.sortie]) {
      expect(_decalage(p.tempsFort, debut, p.mesure), lessThan(.03), reason: 'premier temps : ${p.tempsFort}');
      expect(p.phrase, isNotNull);
      final bloc = p.tempsFort + p.phrase! * p.mesure;
      expect(_decalage(bloc, debut + 3 * mesure, 8 * mesure), lessThan(.2), reason: 'bloc : $bloc');
    }
  });

  test('tonalités : reconnues, et leur distance est celle de la roue des DJ', () {
    // Do majeur : do, mi, sol dominent ; la gamme complète, rien d'autre.
    const gamme = <double>[9, 0, 4, 0, 7, 4, 0, 8, 0, 4, 0, 3];
    expect(trouverTonalite(gamme)!.nom, 'do majeur');
    expect(trouverTonalite([for (var i = 0; i < 12; i++) gamme[(i - 7) % 12]])!.nom, 'sol majeur');
    expect(trouverTonalite(List.filled(12, 1)), isNull);
    const domaj = Tonalite(0), lamin = Tonalite(21), solmaj = Tonalite(7), famaj = Tonalite(5), faDiese = Tonalite(6);
    expect(lamin.nom, 'la mineur');
    expect([domaj.ecart(domaj), domaj.ecart(lamin), domaj.ecart(solmaj), famaj.ecart(domaj)], [0, 1, 1, 1]);
    expect(faDiese.ecart(domaj), 6);
  });

  test('passage de DJ : même tempo, mesure sur mesure', () {
    final t = caler(fiche(100), fiche(106, fort: 1.2), 200, 200, 8)!;
    expect((t.cale, t.nombre, t.ecourte), (true, 8, null));
    expect(100 * t.vitesseSortant, closeTo(106 * t.vitesseEntrant, 1e-9));
    expect(t.vitesseSortant, closeTo(1, 1e-9));
    expect(t.duree, closeTo(8 * 2.4, 1e-9));
    expect((t.depart - .5) / 2.4, closeTo(((t.depart - .5) / 2.4).round(), 1e-9));
    expect(t.entree, closeTo(1.2, 1e-9));
    expect(t.attendu(t.depart + 2.4) - t.entree, closeTo(240 / 106, 1e-9));
    expect(t.depart + t.duree, inInclusiveRange(200 - 2.4, 200));
  });

  test('les blocs tombent ensemble quand on les connaît', () {
    for (final (pa, pb) in [(0, 0), (3, 0), (5, 2), (1, 7)]) {
      final t = caler(fiche(100, phrase: pa), fiche(104, phrase: pb), 200, 200, 8)!;
      final blocB = ((pb - (t.entree - .5) / (240 / 104)).round()) % 8;
      final mesureA = ((t.depart - .5) / 2.4).round();
      expect((mesureA + blocB - pa) % 4, 0, reason: '$pa $pb');
      expect(t.depart + t.duree, greaterThan(200 - 4 * 2.4));
    }
  });

  test('plus court quand les morceaux jurent', () {
    final ton = caler(fiche(100, ton: 0), fiche(100, ton: 6), 200, 200, 16)!;
    expect((ton.nombre, ton.ecourte), (4, 'tonalités éloignées'));
    final tempo = caler(fiche(100), fiche(120), 200, 200, 16)!;
    expect((tempo.nombre, tempo.ecourte), (4, 'tempos éloignés'));
    expect(caler(fiche(100, ton: 0), fiche(120, ton: 6), 200, 200, 8)!.nombre, 2);
    expect(caler(fiche(100, ton: 0), fiche(100, ton: 21), 200, 200, 16)!.nombre, 16);
    // 60 s de musique : 16 mesures en prendraient 38.
    expect(caler(fiche(100, fin: 60), fiche(100), 60, 200, 16)!.nombre, 8);
  });

  test('double tempo reconnu, pas de calage sans pulsation', () {
    final t = caler(fiche(75), fiche(150), 200, 200, 8)!;
    expect((t.vitesseSortant, t.vitesseEntrant, t.nombre), (1, 1, 8));
    final loin = caler(fiche(100), fiche(130), 200, 200, 8)!;
    expect(100 * loin.vitesseSortant, closeTo(130 * loin.vitesseEntrant, 1e-9));
    const flou = Rythme(debutSon: 0, finSon: 200, entree: Pulsation(100, 0, .05), sortie: Pulsation(100, 0, .05));
    expect(caler(flou, fiche(100), 200, 200, 8), isNull);
  });

  test('jamais deux lignes de basse à la fois, et pas de trou', () {
    for (final t in [
      caler(fiche(100), fiche(106), 200, 200, 8)!,
      croiser(null, null, 200, 200, 12, superpose: true)!,
    ]) {
      expect(t.basses(0), (1, 0));
      expect(t.basses(t.duree), (0, 1));
      expect(t.basses(t.echange), (0, 1));
      expect(t.basses(t.echange - .2), (1, 0));
      for (var s = 0.0; s <= t.duree; s += .01) {
        final (a, b) = t.basses(s);
        expect(a + b, closeTo(1, 1e-9));
        final (va, vb) = t.volumes(s);
        expect(max(va, vb), greaterThan(.84));
      }
      expect(t.volumes(0), (1, 0));
      expect(t.volumes(t.duree).$1, closeTo(0, 1e-6));
      expect(t.volumes(t.duree).$2, closeTo(1, 1e-6));
    }
    // L'échange tombe sur un premier temps.
    final t = caler(fiche(100), fiche(106), 200, 200, 8)!;
    expect(t.echange / 2.4, closeTo(4, 1e-9));
    // Le fondu simple n'y touche pas.
    expect(croiser(null, null, 200, 200, 8)!.basses(4), (1, 1));
  });

  test('fondu simple : finit avec le son, pas avec le fichier', () {
    final t = croiser(fiche(100, fin: 190), fiche(100), 200, 200, 8)!;
    expect((t.depart, t.entree, t.duree), (182, .3, 8));
    expect(croiser(null, null, 200, 200, 8)!.depart, 192);
    expect(croiser(null, null, 3, 200, 8), isNull);
  });

  test('avancer au-delà du départ : le passage est plus court, toujours calé', () {
    final t = caler(fiche(100), fiche(106), 200, 200, 8)!;
    final tard = t.apres(t.depart + 5)!;
    expect((tard.depart - t.depart) / 2.4, closeTo(3, 1e-9));
    expect((tard.entree, tard.nombre), (t.entree, 5));
    expect(tard.echange, closeTo(2 * 2.4, 1e-9));
    expect(tard.depart + tard.duree, closeTo(t.depart + t.duree, 1e-9));
    expect(t.apres(t.depart + 18), isNull);
    expect(t.apres(t.depart - 3), same(t));
    final simple = croiser(null, null, 200, 200, 12, superpose: true)!.apres(195)!;
    expect((simple.depart, simple.duree), (195, 5));
  });

  test('ordre DJ : tempos et tonalités voisins se suivent', () {
    final tempos = [140.0, 92, 120, 100, 131, 110];
    expect(ordreDj([for (final b in tempos) fiche(b.toDouble(), ton: 0)]), [1, 3, 5, 2, 4, 0]);
    // À tempo égal, on suit la roue des tonalités : do, sol, ré, la.
    final tons = ordreDj([for (final t in [0, 2, 7, 9]) fiche(100, ton: t)]);
    expect(tons, anyOf(equals([0, 2, 1, 3]), equals([3, 1, 2, 0])));
    // Les morceaux pas encore mesurés vont à la fin, sans en perdre un seul.
    expect(ordreDj([null, fiche(120), null, fiche(100), fiche(110)]), [3, 4, 1, 0, 2]);
    expect(ordreDj([]), isEmpty);
    final hasard = Random(5);
    final grand = ordreDj([for (var i = 0; i < 300; i++) fiche(70 + hasard.nextDouble() * 90, ton: hasard.nextInt(24))]);
    expect(grand.toSet(), hasLength(300));
  });

  test('une mesure gardée se relit à l’identique', () {
    final r = fiche(97.3, phrase: 5, ton: 14);
    expect(Rythme.depuis(r.enJson()).enJson(), r.enJson());
    expect(Rythme.depuis(fiche(97.3).enJson()).tonalite, isNull);
  });
}
