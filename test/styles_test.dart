import 'package:flutter_test/flutter_test.dart';
import 'package:sillon/donnees/android.dart';
import 'package:sillon/donnees/bibliotheque.dart';
import 'package:sillon/donnees/carnet.dart';
import 'package:sillon/donnees/styles.dart';

import 'modeles_test.dart' show morceau;

void main() {
  test('les genres libres sont ramenés à une poignée de styles', () {
    const attendus = {
      'Hip-Hop/Rap': 'Rap',
      'French Rap': 'Rap',
      'pop rap': 'Rap',
      'Reggaeton': 'Latino',
      'Merengue': 'Latino',
      'latin pop': 'Latino',
      'Zouk': 'Zouk et kompa',
      'Kompa': 'Zouk et kompa',
      'Afrobeats': 'Afro',
      'Afro House': 'Afro',
      'Coupé-décalé': 'Afro',
      'Dancehall': 'Reggae et dancehall',
      'dub': 'Reggae et dancehall',
      'dubstep': 'Électro',
      'Dance & DJ': 'Électro',
      'dance-pop': 'Pop',
      'R&B/Soul': 'R&B et soul',
      'Alternative Rock': 'Rock',
      'pop rock': 'Rock',
      'Heavy Metal': 'Metal',
      'Variété française': 'Chanson française',
      'Music': null,
      'Other': null,
      'african american': null,
    };
    for (final MapEntry(:key, :value) in attendus.entries) {
      expect(styleDuGenre(key), value, reason: key);
    }
  });

  test('chaque style proposé mène à lui-même ou est au moins connu', () {
    expect(styles, hasLength(18));
    expect(styles.toSet(), hasLength(18));
  });

  test('les votes des auditeurs : pop ne l’emporte pas par défaut', () {
    expect(styleDesVotes([('pop', 5), ('hip hop', 3), ('rap', 2)]), 'Rap');
    expect(styleDesVotes([('pop', 9), ('french', 4)]), 'Pop');
    expect(styleDesVotes([('seen live', 9)]), isNull);
  });

  test('réponse de MusicBrainz : le bon artiste, pas un homonyme', () {
    final json = {
      'artists': [
        {'name': 'Les Aiglons Noirs de Paris', 'tags': [{'name': 'rock', 'count': 4}]},
        {'name': 'Les Aiglons', 'tags': [{'name': 'cadence', 'count': 1}, {'name': 'pop', 'count': 1}]},
      ],
    };
    expect(lireStyleMusicBrainz(json, ['Les Aiglons']), 'Zouk et kompa');
    expect(lireStyleMusicBrainz(json, ['Kassav']), isNull);
    expect(lireStyleMusicBrainz(null, ['Kassav']), isNull);
    expect(lireStyleAudioDb({'track': [{'strGenre': 'House', 'strStyle': 'Electronic'}]}), 'Électro');
    expect(lireStyleAudioDb({'track': null}), isNull);
  });

  test('titre collectif : chacun des artistes est cherché', () {
    expect(artistesSepares('SCH, Kofs, Jul & Naps'), ['SCH, Kofs, Jul & Naps', 'SCH', 'Kofs', 'Jul', 'Naps']);
    expect(artistesSepares('Zoé feat. Max'), ['Zoé', 'Max']);
    final json = {
      'artists': [
        {'name': 'SCH', 'tags': <Object>[]},
        {'name': 'JuL', 'tags': <Object>[]},
        {'name': 'JuL', 'tags': [{'name': 'french rap', 'count': 2}]},
      ],
    };
    expect(lireStyleMusicBrainz(json, artistesSepares('SCH, Kofs, Jul & Naps')), 'Rap');
  });

  test('Wikidata : genres, sinon description', () {
    final recherche = {
      'search': [
        {'id': 'Q1', 'label': 'François Valéry', 'match': {'text': 'François Valéry'}},
        {'id': 'Q2', 'label': 'Paul Valéry', 'match': {'text': 'Paul Valéry'}},
      ],
    };
    expect(lireFichesWikidata(recherche, 'François Valery'), ['Q1']);
    final fiches = {
      'entities': {
        'Q0': {'descriptions': {'fr': {'value': 'commune de France'}}},
        'Q1': {
          'descriptions': {'fr': {'value': 'chanteur français'}},
          'claims': {
            'P136': [
              {'mainsnak': {'datavalue': {'value': {'id': 'Q37073'}}}},
            ],
          },
        },
      },
    };
    final a = lireArtisteWikidata(fiches, ['Q0', 'Q1'])!;
    expect(a.genres, ['Q37073']);
    expect(styleWikidata({'entities': {'Q37073': {'labels': {'en': {'value': 'pop music'}}}}}, a.description), 'Chanson française');
    expect(styleWikidata(null, 'rappeur francais'), 'Rap');
    expect(styleWikidata(null, 'american singer'), isNull);
    expect(lireArtisteWikidata(fiches, ['Q0']), isNull);
  });

  test('dessins animés et comptines vont dans Enfants', () {
    for (final titre in [
      'Anaïs Delva - Libérée, délivrée',
      "L'histoire de la vie (Le Roi Lion)",
      'How Far I\'ll Go (From "Moana")',
      'Comptines - Une souris verte',
      'Disney - Ce rêve bleu',
    ]) {
      expect(styleEvident(morceau(1, titre)), 'Enfants', reason: titre);
    }
    for (final titre in ['Coco Jambo', 'Frozen', 'Alley Oop (From the Movie GOAT)', 'Enfants du monde', 'Hercule']) {
      expect(styleEvident(morceau(1, titre)), isNull, reason: titre);
    }
    expect(styleDuTitre(morceau(1, "Descarga '73 - Daniel Diaz y Jafet Murguia")), 'Latino');
    expect(styleDuTitre(morceau(1, 'Soul Man')), isNull);
  });

  test('playlists par style : le choix fait à la main passe avant tout', () async {
    final carnet = Carnet(null);
    final (a, b, c) = (morceau(1, 'a', artiste: 'Zoé'), morceau(2, 'b', artiste: 'Zoé feat. Max'), morceau(3, 'c'));
    final biblio = Bibliotheque(Android(), carnet)..charger([a, b, c]);
    expect(biblio.parStyle.single.nom, '');
    await carnet.noterStyle([cleArtiste('Zoé')], 'Rap');
    expect([for (final g in biblio.parStyle) (g.nom, g.morceaux.length)], [('Rap', 2), ('', 1)]);
    await carnet.noterStyle([b.cle], 'Afro');
    expect(biblio.styleDe(b), 'Afro');
    expect(biblio.styleDe(a), 'Rap');
    await carnet.noterStyle([b.cle], null);
    expect(biblio.styleDe(b), 'Rap');
  });
}
