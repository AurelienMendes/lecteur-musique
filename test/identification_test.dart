import 'package:flutter_test/flutter_test.dart';
import 'package:sillon/donnees/identification.dart';

const duree = Duration(minutes: 4);

Candidat c(String titre, String artiste, {int ecart = 0, String? album, String? sortie}) =>
    Candidat(titre: titre, artiste: artiste, album: album, sortie: sortie, duree: duree + Duration(seconds: ecart));

void main() {
  group('nettoyage du titre', () {
    const cas = {
      'Matin clair (Official Video)': 'Matin clair',
      'Matin clair [Official Music Video] [HD]': 'Matin clair',
      'Matin clair (Clip Officiel)': 'Matin clair',
      'Matin clair Official Video HD': 'Matin clair',
      'Matin clair - 2011 Remaster': 'Matin clair',
      'Matin clair (Remastered 2009)': 'Matin clair',
      'Matin clair (feat. Max)': 'Matin clair',
      'Matin clair ft. Max & Léa': 'Matin clair',
      'Zoé ft. Max - Matin clair (Audio)': 'Zoé - Matin clair',
      'Matin_clair_320kbps.mp3': 'Matin clair',
      'Matin clair [dQw4w9WgXcQ]': 'Matin clair',
      // Ce qui fait partie du titre reste.
      "(I Can't Get No) Satisfaction": "(I Can't Get No) Satisfaction",
      'Matin clair (Live)': 'Matin clair (Live)',
      'Matin clair (Max Remix)': 'Matin clair (Max Remix)',
      'Matin clair [Zoé Records]': 'Matin clair',
      'Matin clair (From Now On)': 'Matin clair (From Now On)',
      'Left Behind': 'Left Behind',
      'Video Games': 'Video Games',
      'New York': 'New York',
      'Lyrics': 'Lyrics',
    };
    for (final MapEntry(key: brut, value: attendu) in cas.entries) {
      test(brut, () => expect(nettoyerTitre(brut), attendu));
    }
  });

  group('première lecture', () {
    const cas = [
      ('Zoé Lune - Matin clair (Official Video)', null, 'Matin clair', 'Zoé Lune'),
      ('03 - Zoé Lune - Matin clair', null, 'Matin clair', 'Zoé Lune'),
      ('03. Matin clair', 'Zoé Lune', 'Matin clair', 'Zoé Lune'),
      // L'artiste est connu, et répété dans le titre.
      ('Zoé Lune - Matin clair', 'Zoé Lune', 'Matin clair', 'Zoé Lune'),
      ('Matin clair - Zoe Lune', 'Zoé Lune', 'Matin clair', 'Zoé Lune'),
      ('Zoé Lune Matin clair', 'Zoé Lune', 'Matin clair', 'Zoé Lune'),
      ('Zoé Lune - Matin clair', 'ZoeLuneVEVO', 'Matin clair', 'ZoeLune'),
      ('Matin clair', 'Zoé Lune - Topic', 'Matin clair', 'Zoé Lune'),
      ('Zoe_Lune-Matin_clair', null, 'Matin clair', 'Zoe Lune'),
      ('99 Luftballons', 'Nena', '99 Luftballons', 'Nena'),
    ];
    for (final (brut, artiste, titre, nom) in cas) {
      test('$brut / $artiste', () {
        final h = hypotheses(brut, artiste).first;
        expect((h.titre, h.artiste), (titre, nom));
      });
    }

    test("l'ordre inverse fait partie des lectures", () {
      expect(hypotheses('Matin clair - Zoé Lune', null), contains((titre: 'Matin clair', artiste: 'Zoé Lune')));
    });

    test('une chaîne sans rapport ne bloque pas « Artiste - Titre »', () {
      expect(hypotheses('Zoé Lune - Matin clair', 'Ma Chaîne'), contains((titre: 'Matin clair', artiste: 'Zoé Lune')));
    });
  });

  group('réponse sûre', () {
    void sur(String brut, String? artiste, Candidat candidat, {required bool attendu}) {
      test('$brut / $artiste → ${candidat.titre}, ${candidat.artiste}', () {
        final n = noter(candidat, brut, artiste, duree);
        expect(n.sur, attendu, reason: 'note ${n.valeur}');
      });
    }

    sur('Zoé Lune - Matin clair (Official Video)', null, c('Matin clair', 'Zoé Lune', ecart: 2), attendu: true);
    sur('Matin clair - Zoé Lune', null, c('Matin clair', 'Zoé Lune'), attendu: true);
    sur('zoe lune matin clair', null, c('Matin clair', 'Zoé Lune'), attendu: true);
    sur('Matin clair (Official Audio) ft. Max', 'Zoé Lune', c('Matin clair', 'Zoé Lune feat. Max'), attendu: true);
    sur('Matin claire', 'Zoe Lune', c('Matin clair', 'Zoé Lune'), attendu: true);
    // Un clip avec une longue intro.
    sur('Zoé Lune - Matin clair [Clip officiel]', null, c('Matin clair', 'Zoé Lune', ecart: -22), attendu: true);

    // Titre et artiste exacts, autre édition.
    sur('Zoé Lune - Matin clair', null, c('Matin clair', 'Zoé Lune', ecart: 90), attendu: true);
    sur('Matin claire', 'Zoe Lune', c('Matin clair', 'Zoé Lune', ecart: 90), attendu: false);
    sur('Zoé Lune - Matin clair', null, c('Matin clair (Live)', 'Zoé Lune'), attendu: false);
    sur('Zoé Lune - Matin clair (Max Remix)', null, c('Matin clair', 'Zoé Lune'), attendu: false);
    sur('Zoé Lune - Matin clair', null, c('Matin clair', 'Paul Roc'), attendu: false);
    sur('Zoé Lune - Matin clair', null, c('Soir gris', 'Zoé Lune'), attendu: false);
    sur('Matin clair', null, c('Matin clair', 'Zoé Lune'), attendu: false);
  });

  group('cas signalés par des utilisateurs', () {
    void cas(String brut, String? artiste, Candidat attendu, {String? titre, String? artisteCherche}) {
      test('$brut / $artiste', () {
        final n = noter(attendu, brut, artiste, duree);
        expect(n.sur, isTrue, reason: 'note ${n.valeur}');
        expect(titreFinal(attendu, brut), titre ?? attendu.titre);
        // La bonne question est posée parmi les premières.
        final pistes = hypotheses(brut, artiste).take(6).map((h) => (simplifier(h.titre), simplifier(h.artiste ?? '')));
        expect(pistes, contains((simplifier(attendu.titre), simplifier(artisteCherche ?? attendu.artiste))));
      });
    }

    cas('Alley Oop (From the Movie GOAT)', 'Chris Patrick', c('Alley Oop', 'Chris Patrick'));
    cas('Chris Patrick - Alley Oop (From The Movie "GOAT")', null, c('Alley Oop', 'Chris Patrick'));
    cas('Britney Spears - Toxic (Extended Version)', null, c('Toxic', 'Britney Spears', ecart: 120),
        titre: 'Toxic (Extended Version)');
    cas('CUISSE LA  -  WIPITIPITI  - Les Aiglons', null, c('Cuisse la', 'Les Aiglons', ecart: 60));
    cas('John Noseda - Climax [Moustache Records]', null, c('Climax', 'John Noseda'));

    const pochy = Candidat(
      titre: 'Ya se me olvidó tu nombre',
      artiste: 'Pochy y su Cocoband',
      alias: ['Cocoband', 'Pochy Familia y su Coco Band'],
      duree: Duration(seconds: 218),
    );
    cas('Pochy Familia Y Su Coco Band - Ya Se Me Olvido Tu Nombre (1995) [OficialMusicRD]', null, pochy,
        artisteCherche: 'Pochy Familia Y Su Coco Band');

    test("la question à MusicBrainz n'exige qu'un mot de l'artiste", () {
      final q = questionMusicBrainz(
        hypotheses('Pochy Familia Y Su Coco Band - Ya Se Me Olvido Tu Nombre (1995) [OficialMusicRD]', null)
            .take(1)
            .toList(),
        duree,
      );
      expect(
        q,
        '(recording:("ya" AND "se" AND "me" AND "olvido" AND "tu" AND "nombre") '
        'AND artist:("pochy" OR "familia" OR "coco" OR "band"))',
      );
      expect(questionMusicBrainz([(titre: 'Seul', artiste: null)], const Duration(seconds: 100)),
          '(recording:("seul") AND dur:[96000 TO 104000])');
    });

    Candidat angel(String artiste, int secondes, [String titre = 'Sorry Angel']) =>
        Candidat(titre: titre, artiste: artiste, album: 'Love on the Beat', duree: Duration(seconds: secondes));
    const quatreMinutes = Duration(seconds: 238);
    final reponses = [
      angel('Gainsbourg, Serge', 238),
      angel('SERGE GAINSBOURG', 238, 'SORRY ANGEL'),
      angel('Serge Gainsbourg', 237),
      angel('Serge Gainsbourg', 312),
      angel('Jane Birkin', 253),
    ];

    test('Sorry Angel, sans artiste : tous ceux de cette durée sont de Gainsbourg', () {
      final n = classer(reponses, 'Sorry Angel', null, quatreMinutes, complet: true).first;
      expect((n.sur, n.candidat.titre, n.candidat.artiste), (true, 'Sorry Angel', 'Serge Gainsbourg'));
    });

    test("sans artiste, on demande si un autre artiste a la même durée ou s'il manque une source", () {
      final doute = [...reponses, angel('Paul Roc', 239)];
      expect(classer(doute, 'Sorry Angel', null, quatreMinutes, complet: true).any((n) => n.sur), isFalse);
      expect(classer(reponses, 'Sorry Angel', null, quatreMinutes).any((n) => n.sur), isFalse);
    });
  });

  test('le classement met la réponse sûre et illustrée en tête, sans doublons', () {
    final notes = classer([
      c('Matin clair (Live)', 'Zoé Lune', sortie: 'live'),
      c('Matin clair', 'Zoé Lune', album: 'Saisons'),
      c('Matin clair', 'Zoé Lune', album: 'Saisons', sortie: 'album'),
      c('Rien à voir', 'Personne', ecart: 200),
    ], 'Zoé Lune - Matin clair', null, duree);
    expect(notes.map((n) => n.candidat.sortie), ['album', 'live']);
  });

  test("entre réponses sûres, l'album le plus cité l'emporte", () {
    final notes = classer([
      c('Matin clair', 'Zoé Lune', album: 'Tubes 2013'),
      c('Matin clair', 'Zoé Lune', album: 'Saisons'),
      c('Matin clair', 'Zoé Lune', album: 'Saisons'),
    ], 'Zoé Lune - Matin clair', null, duree);
    expect(notes.first.candidat.album, 'Saisons');
  });

  test('LRCLIB est interrogé par champs avant la recherche libre', () {
    final q = questionsLrclib(hypotheses('Zoé Lune - Matin clair (Official Audio)', null));
    expect(q.first.queryParameters, {'track_name': 'matin clair', 'artist_name': 'zoe lune'});
    expect(q.last.queryParameters, {'q': 'zoe lune matin clair'});
  });

  test('fiches LRCLIB nettoyées', () {
    final l = lireLrclib([
      {
        'trackName': 'Zoé Lune - Matin clair (Official Video)',
        'artistName': 'Zoé Lune, ',
        'albumName': 'Zoé Lune - Matin clair (Official Video)',
        'duration': 235.0,
      },
      {'trackName': 'Matin clair', 'artistName': 'Zoé Lune', 'albumName': 'Matin clair - Single', 'duration': 204},
      {'trackName': 'Matin clair', 'artistName': 'Zoé Lune', 'albumName': 'Saisons (10th Anniversary Edition)'},
    ]);
    expect((l[0].titre, l[0].artiste, l[0].album), ('Matin clair', 'Zoé Lune', null));
    expect(l[1].album, 'Matin clair');
    expect(l[2].album, 'Saisons');
  });

  test('inconnu partout : le nom du fichier propose titre et artiste, dans les deux sens', () {
    final l = lecturesDuNom("Descarga '73 - Daniel Diaz y Jafet Murguia");
    expect([for (final c in l) (c.titre, c.artiste)], [
      ('Daniel Diaz y Jafet Murguia', "Descarga '73"),
      ("Descarga '73", 'Daniel Diaz y Jafet Murguia'),
    ]);
    expect(lecturesDuNom('Sans séparateur'), isEmpty);
  });
}
