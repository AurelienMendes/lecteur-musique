import 'package:flutter_test/flutter_test.dart';
import 'package:sillon/donnees/bilan.dart';
import 'package:sillon/donnees/carnet.dart';
import 'package:sillon/donnees/infos_en_ligne.dart';
import 'package:sillon/donnees/paroles.dart';
import 'package:sillon/donnees/reglages.dart';
import 'package:sillon/modeles.dart';

import 'modeles_test.dart' show morceau;

void main() {
  group('infos en ligne', () {
    test('devine artiste et titre depuis le nom du fichier', () {
      final m = morceau(1, '03 - Zoé Lune - Matin_clair (Official Video)', artiste: Morceau.artisteInconnu);
      expect(deviner(m), ('Matin clair', 'Zoé Lune'));
      expect(deviner(morceau(2, 'A - B', artiste: 'Connu')), ('A - B', 'Connu'));
    });

    test("n'applique que les réponses sûres", () {
      const duree = Duration(minutes: 3);
      Candidat c({String titre = 'Été', String artiste = 'Zoé', int score = 100, int ecart = 1}) => Candidat(
            titre: titre,
            artiste: artiste,
            score: score,
            duree: duree + Duration(seconds: ecart),
          );
      expect(correspond(c(), 'ete', 'ZOE', duree), isTrue);
      expect(correspond(c(artiste: 'Zoé feat. Max'), 'Été', 'Zoé', duree), isTrue);
      expect(correspond(c(titre: 'Été (live)'), 'Été', 'Zoé', duree), isFalse);
      expect(correspond(c(ecart: 20), 'Été', 'Zoé', duree), isFalse);
      expect(correspond(c(score: 60), 'Été', 'Zoé', duree), isFalse);
      expect(correspond(c(), 'Été', null, duree), isFalse);
    });

    test("préfère l'album officiel d'origine à une compilation", () {
      final candidats = lireCandidats({
        'recordings': [
          {
            'score': '100',
            'title': 'Été',
            'length': 180000,
            'artist-credit': [
              {'name': 'Zoé', 'joinphrase': ' & '},
              {'name': 'Max'},
            ],
            'releases': [
              {
                'id': 'compil',
                'title': 'Tubes',
                'status': 'Official',
                'date': '1990',
                'release-group': {'primary-type': 'Album', 'secondary-types': ['Compilation']},
              },
              {
                'id': 'album',
                'title': 'Saisons',
                'status': 'Official',
                'date': '1995-06-01',
                'release-group': {'id': 'groupe', 'primary-type': 'Album'},
                'media': [
                  {'track': [{'number': '4'}]},
                ],
              },
            ],
          },
        ],
      });
      final c = candidats.single;
      expect((c.artiste, c.album, c.annee, c.piste, c.sortie), ('Zoé & Max', 'Saisons', 1995, 4, 'album'));
      expect(lireCandidats(null), isEmpty);
    });

    test('les infos ajoutées complètent celles du fichier', () {
      final m = morceau(1, 'a').avec(const InfosMorceau(origine: OrigineInfos.web, album: 'Trouvé'));
      expect((m.titre, m.album, m.cle), ('a', 'Trouvé', morceau(1, 'a').cle));
    });
  });

  test('paroles synchronisées : repères multiples, en-têtes ignorés', () {
    final l = lireParoles('[ar:Zoé]\n[00:10.50]un\n[00:05.2][00:20.000]deux');
    expect(l.map((x) => x.texte), ['deux', 'un', 'deux']);
    expect(l.first.debut, const Duration(seconds: 5, milliseconds: 200));
    expect(ligneEnCours(l, const Duration(seconds: 11)), 1);
    expect(ligneEnCours(l, Duration.zero), -1);
  });

  test('paroles simples', () {
    final l = lireParoles('un\n\ndeux\n');
    expect(l.map((x) => x.texte), ['un', '', 'deux']);
    expect(l.every((x) => x.debut == null), isTrue);
  });

  test('bilan du mois', () {
    Ecoute e(String titre, int jour, [String artiste = 'A']) => Ecoute(
          cle: titre,
          date: DateTime(2026, 5, jour),
          titre: titre,
          artiste: artiste,
          album: Morceau.albumInconnu,
          duree: const Duration(minutes: 30),
        );
    final b = Bilan([e('x', 1), e('y', 1, 'B'), e('x', 2)]);
    expect((b.nombre, b.jours, formatTemps(b.temps)), (3, 2, '1 h 30'));
    expect((b.titres.first.nom, b.titres.first.ecoutes), ('x', 2));
    expect(b.albums, isEmpty);
    expect(nomMois(DateTime(2026, 8)), 'août 2026');
  });

  test('fondu au début et à la fin', () {
    const duree = Duration(minutes: 3);
    expect(volumeFondu(const Duration(minutes: 1), duree, 4), 1);
    expect(volumeFondu(const Duration(seconds: 2), duree, 4), .5);
    expect(volumeFondu(duree - const Duration(seconds: 1), duree, 4), .25);
    expect(volumeFondu(Duration.zero, duree, 0), 1);
    expect(volumeFondu(Duration.zero, const Duration(seconds: 5), 4), 1);
  });

  test("changer de nombre de bandes garde l'allure de la courbe", () {
    expect(convertirBandes(prereglages['Rock']!, 5), hasLength(5));
    expect(convertirBandes(prereglages['Rock']!, 5).first, 3);
    expect(prereglages.values.every((c) => c.length == 10), isTrue);
  });

  test('les réglages sont relus au lancement suivant', () {
    final carnet = Carnet(null);
    final r = Reglages(carnet);
    r.changer(() => r
      ..vitesse = 1.25
      ..palette = Palette.ocean
      ..enLigne = true);
    final relu = Reglages(carnet);
    expect((relu.vitesse, relu.palette, relu.enLigne), (1.25, Palette.ocean, true));
  });
}
