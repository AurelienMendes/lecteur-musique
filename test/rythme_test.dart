import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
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
  return analyser(_cadence, attaques, graves, volumes);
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
    final r = analyser(_cadence, bruit(), bruit(), bruit())!;
    expect(r.entree.nette, isFalse);
    expect(r.sortie.nette, isFalse);
  });

  test('une note tenue n’a pas de rythme, même si sa mesure ondule', () {
    final n = (_cadence * 80).round();
    final onde = Float32List.fromList([for (var i = 0; i < n; i++) .001 * (1 + sin(i * 2 * pi / 120))]);
    final r = analyser(_cadence, onde, onde, Float32List(n)..fillRange(0, n, .2))!;
    expect(r.entree.nette, isFalse);
  });

  Rythme fiche(double bpm, {double fort = .5, double fin = 200}) =>
      Rythme(debutSon: .3, finSon: fin, entree: Pulsation(bpm, fort, .6), sortie: Pulsation(bpm, fort, .6));

  test('transition au tempo : même vitesse, temps sur temps', () {
    final (a, b) = (fiche(100), fiche(106, fort: 1.2));
    final t = caler(a, b, 200, 8)!;
    expect(t.cale, isTrue);
    expect(100 * t.vitesseSortant, closeTo(106 * t.vitesseEntrant, 1e-9));
    expect(t.vitesseSortant, closeTo(1, 1e-9));
    // À n'importe quel temps du sortant, le suivant est aussi sur un temps, du même rang.
    for (final k in [0, 3, 7]) {
      final ici = t.depart + k * .6;
      final rangA = ((ici - .5) / .6).round(), rangB = ((t.attendu(ici) - 1.2) / (60 / 106)).round();
      expect(ici, closeTo(.5 + rangA * .6, 1e-6));
      expect(t.attendu(ici), closeTo(1.2 + rangB * 60 / 106, 1e-6));
      expect((rangA - rangB) % 4, 0);
    }
    expect(t.entree, greaterThanOrEqualTo(.25));
    expect(t.entree, lessThan(.3 + 60 / 106));
    expect(t.depart + t.duree * t.vitesseSortant, lessThanOrEqualTo(200));
    expect(t.depart + t.duree * t.vitesseSortant, greaterThan(200 - 2.5));
  });

  test('grand écart partagé, double tempo reconnu', () {
    final partage = caler(fiche(100), fiche(115), 200, 8)!;
    expect(partage.vitesseEntrant, closeTo(exp(-.08 - (log(1.15) - .08) / 2), 1e-9));
    expect(100 * partage.vitesseSortant, closeTo(115 * partage.vitesseEntrant, 1e-9));
    final double_ = caler(fiche(75), fiche(150), 200, 8)!;
    expect((double_.vitesseSortant, double_.vitesseEntrant), (1, 1));
    final loin = caler(fiche(100), fiche(130), 200, 12)!;
    expect(100 * loin.vitesseSortant, closeTo(130 * loin.vitesseEntrant, 1e-9));
    expect(log(loin.vitesseSortant).abs(), lessThan(.1));
    expect(log(loin.vitesseEntrant).abs(), lessThan(.18));
    const flou = Rythme(debutSon: 0, finSon: 200, entree: Pulsation(100, 0, .05), sortie: Pulsation(100, 0, .05));
    expect(caler(flou, fiche(100), 200, 8), isNull);
  });

  test('fondu simple : finit avec le son, pas avec le fichier', () {
    final t = croiser(fiche(100, fin: 190), fiche(100), 200, 200, 8)!;
    expect((t.depart, t.entree, t.duree), (182, .3, 8));
    expect(croiser(null, null, 200, 200, 8)!.depart, 192);
    expect(croiser(null, null, 3, 200, 8), isNull);
  });

  test('12 secondes réglées : 12 secondes ensemble, les deux bien audibles', () {
    final t = caler(fiche(100), fiche(106), 200, 12)!;
    expect(t.duree, closeTo(12, .01));
    for (var s = 2.0; s <= 10; s += 1) {
      final (a, b) = t.volumes(s);
      expect(a, closeTo(.8, .01));
      expect(b, closeTo(.8, .01));
    }
    expect(t.volumes(0), (1, 0));
    expect(t.volumes(12).$1, closeTo(0, 1e-6));
    expect(t.volumes(12).$2, closeTo(1, 1e-6));
  });

  test('avancer au-delà du départ : le passage est plus court, toujours calé', () {
    final t = caler(fiche(100), fiche(106), 200, 12)!;
    final tard = t.apres(t.depart + 5)!;
    expect((tard.depart - t.depart) / 2.4, closeTo(3, 1e-9));
    expect(tard.entree, t.entree);
    expect(tard.depart + tard.duree, closeTo(t.depart + t.duree, 1e-9));
    expect(t.apres(t.depart + 11.5), isNull);
    expect(t.apres(t.depart - 3), same(t));
    final simple = croiser(null, null, 200, 200, 12, superpose: true)!.apres(195)!;
    expect((simple.depart, simple.duree), (195, 5));
  });

  test('une mesure gardée se relit à l’identique', () {
    final r = fiche(97.3);
    expect(Rythme.depuis(r.enJson()).enJson(), r.enJson());
  });
}
