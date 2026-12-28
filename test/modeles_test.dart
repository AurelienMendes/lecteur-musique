import 'package:flutter_test/flutter_test.dart';
import 'package:sillon/modeles.dart';

Morceau morceau(int id, String titre, {String artiste = 'A', String dossier = 'Music', int album = 1, int piste = 0}) =>
    Morceau(
      id: id,
      titre: titre,
      artiste: artiste,
      album: 'Album $album',
      albumId: album,
      duree: const Duration(minutes: 3),
      fichier: '$titre.mp3',
      taille: 1000 + id,
      dossier: dossier,
      piste: piste,
      ajoute: DateTime(2026, 1, id),
    );

void main() {
  test('la recherche ignore accents, majuscules et ordre des mots', () {
    final liste = [morceau(1, 'Été indien', artiste: 'Zoé'), morceau(2, 'Hiver')];
    expect(chercher(liste, 'ZOE ete').single.id, 1);
    expect(chercher(liste, '  '), isEmpty);
  });

  test('tri par titre, accents compris', () {
    final liste = [morceau(1, 'Zèbre'), morceau(2, 'Écume'), morceau(3, 'aube')];
    expect(trier(liste, Tri.titre).map((m) => m.id), [3, 2, 1]);
    expect(trier(liste, Tri.ajout).map((m) => m.id), [3, 2, 1]);
  });

  test('un fichier sans informations garde un nom lisible', () {
    final m = Morceau.depuisAndroid({
      'id': 1, 'titre': null, 'artiste': '<unknown>', 'fichier': 'x.mp3', 'taille': 5, 'dossier': 'Music/Jazz/',
    });
    expect((m.titre, m.artiste, m.dossier), ('x.mp3', Morceau.artisteInconnu, 'Music/Jazz'));
  });

  test("déplacer un fichier ne change pas son identité", () {
    expect(morceau(1, 'a', dossier: 'Music').cle, morceau(1, 'a', dossier: 'Ailleurs').cle);
  });

  test('durées', () {
    expect(formatDuree(const Duration(seconds: 65)), '1:05');
    expect(formatDuree(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
  });
}
