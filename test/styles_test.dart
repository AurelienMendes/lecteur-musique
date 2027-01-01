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
    expect(styles, hasLength(17));
    expect(styles.toSet(), hasLength(17));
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
    expect(lireStyleMusicBrainz(json, 'Les Aiglons'), 'Zouk et kompa');
    expect(lireStyleMusicBrainz(json, 'Kassav'), isNull);
    expect(lireStyleMusicBrainz(null, 'Kassav'), isNull);
    expect(lireStyleAudioDb({'track': [{'strGenre': 'House', 'strStyle': 'Electronic'}]}), 'Électro');
    expect(lireStyleAudioDb({'track': null}), isNull);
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
