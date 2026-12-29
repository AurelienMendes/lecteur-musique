import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillon/donnees/bibliotheque.dart';
import 'package:sillon/donnees/carnet.dart';
import 'package:sillon/donnees/android.dart';
import 'package:sillon/lecture/ordre.dart';

import 'modeles_test.dart' show morceau;

void main() {
  test('playlists : pas de doublon, ordre modifiable', () async {
    final carnet = Carnet(null);
    final pl = await carnet.creerPlaylist('Route');
    final [a, b, c] = [morceau(1, 'a'), morceau(2, 'b'), morceau(3, 'c')];
    expect(await carnet.ajouterAPlaylist(pl, [a, b]), 2);
    expect(await carnet.ajouterAPlaylist(pl, [b, c]), 1);
    await carnet.deplacerDansPlaylist(pl, c.cle, a.cle);
    expect(pl.cles, [c.cle, a.cle, b.cle]);
    await carnet.deplacerDansPlaylist(pl, c.cle, null);
    expect(pl.cles, [a.cle, b.cle, c.cle]);
    await carnet.retirerDePlaylist(pl, {b.cle});
    expect(pl.cles, [a.cle, c.cle]);
  });

  test('un dossier masqué disparaît, puis revient', () async {
    final carnet = Carnet(null);
    final b = Bibliotheque(Android(), carnet)
      ..charger([morceau(1, 'a'), morceau(2, 'note vocale', dossier: 'WhatsApp')]);
    await carnet.masquer('WhatsApp', masque: true);
    expect(b.morceaux.single.titre, 'a');
    expect(b.dossiersMasques.single.nom, 'WhatsApp');
    await carnet.masquer('WhatsApp', masque: false);
    expect(b.morceaux, hasLength(2));
  });

  test('un morceau retiré ne revient pas au scan suivant, même déplacé', () async {
    final carnet = Carnet(null);
    final a = morceau(1, 'a');
    final b = Bibliotheque(Android(), carnet)..charger([a, morceau(2, 'b')]);
    await carnet.retirer({a.cle});
    expect(b.morceaux.single.titre, 'b');
    b.charger([morceau(1, 'a', dossier: 'Ailleurs'), morceau(2, 'b')]);
    expect(b.morceaux.single.titre, 'b');
    expect(b.bruts.single.titre, 'b');
    expect(b.retrouver([a.cle]), isEmpty);
    expect(b.retires.single.titre, 'a');
    await carnet.remettre({a.cle});
    expect(b.morceaux, hasLength(2));
  });

  test("un album suit l'ordre des pistes", () {
    final b = Bibliotheque(Android(), Carnet(null))
      ..charger([morceau(1, 'a', piste: 2), morceau(2, 'b', piste: 1), morceau(3, 'c', album: 2)]);
    expect(b.albums, hasLength(2));
    expect(b.albums.first.morceaux.map((m) => m.titre), ['b', 'a']);
  });

  test('le mélange garde le morceau en cours en tête et ne perd rien', () {
    final file = List.generate(50, (i) => i);
    final m = melanger(file, 17, Random(1));
    expect(m.first, 17);
    expect([...m]..sort(), file);
    expect(m, isNot(file));
  });

  test('écoute comptée à la moitié, 30 secondes au plus', () {
    expect(seuilEcoute(const Duration(seconds: 20)), const Duration(seconds: 10));
    expect(seuilEcoute(const Duration(minutes: 5)), const Duration(seconds: 30));
  });
}
