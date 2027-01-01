import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillon/donnees/android.dart';
import 'package:sillon/donnees/bibliotheque.dart';
import 'package:sillon/donnees/carnet.dart';
import 'package:sillon/donnees/identification.dart';
import 'package:sillon/donnees/infos_en_ligne.dart';
import 'package:sillon/donnees/reglages.dart';
import 'package:sillon/donnees/web.dart';
import 'package:sillon/modeles.dart';

class _SansImage extends Android {
  @override
  Future<Uint8List?> pochette(int id, int taille) async => null;
}

/// Répond comme les vrais services. Seul l'album « groupe-origine » a une image.
class _FauxWeb extends Web {
  bool musicBrainzOccupe = false;

  /// Refus « réessayez dans 1 seconde » avant la première réponse.
  int refus = 0;

  /// TheAudioDB connaît « Toxic » ; sinon il ne connaît rien.
  bool audioDb = false;
  String groupeAudioDb = 'groupe-origine';
  final adresses = <Uri>[];

  @override
  Future<Uint8List?> octets(Uri adresse, {bool insister = true}) async {
    adresses.add(adresse);
    final Object json;
    switch (adresse.host) {
      case 'coverartarchive.org':
        return adresse.path.contains('groupe-origine') ? Uint8List.fromList([1, 2, 3]) : null;
      case 'images.exemple':
        return Uint8List.fromList([4, 5, 6]);
      case 'www.theaudiodb.com':
        json = adresse.path.endsWith('album.php')
            ? {
                'album': [
                  {'strAlbumThumb': 'https://images.exemple/toxic.jpg'},
                ],
              }
            : {
                'track': audioDb && adresse.queryParameters['t'] == 'Toxic'
                    ? [
                        {
                          'strTrack': 'Toxic',
                          'strArtist': 'Britney Spears',
                          'strAlbum': 'In the Zone',
                          'intDuration': '199573',
                          'intTrackNumber': '6',
                          'idAlbum': '42',
                          'strMusicBrainzAlbumID': groupeAudioDb,
                        },
                      ]
                    : null,
              };
      case 'www.wikidata.org':
        json = {'search': <Object>[]};
      case 'lrclib.net':
        json = adresse.queryParameters['track_name'] == 'toxic'
            ? [
                {
                  'trackName': 'Toxic',
                  'artistName': 'Britney Spears',
                  'albumName': 'Greatest Hits: My Prerogative',
                  'duration': 199.0,
                },
              ]
            : <Object>[];
      default:
        if (musicBrainzOccupe) throw const HorsLigne();
        if (refus-- > 0) throw const Sature(Duration.zero);
        // MusicBrainz ne connaît pas de « Toxic (Extended Version) ».
        json = {
          'recordings': [
            if (adresse.queryParameters['query']!.contains('recording:("toxic") AND artist:'))
              {
                'title': 'Toxic',
                'length': 199000,
                'artist-credit': [
                  {'name': 'Britney Spears'},
                ],
                'releases': [
                  {
                    'id': 'compil',
                    'title': 'Greatest Hits: My Prerogative',
                    'status': 'Official',
                    'date': '2004',
                    'release-group': {
                      'id': 'groupe-compil',
                      'primary-type': 'Album',
                      'secondary-types': ['Compilation'],
                    },
                  },
                  {
                    'id': 'origine',
                    'title': 'In the Zone',
                    'status': 'Official',
                    'date': '2003',
                    'release-group': {'id': 'groupe-origine', 'primary-type': 'Album'},
                  },
                ],
              },
          ],
        };
    }
    return utf8.encode(jsonEncode(json));
  }
}

void main() {
  final toxic = Morceau(
    id: 1,
    titre: 'Britney Spears - Toxic (Extended Version)',
    artiste: Morceau.artisteInconnu,
    album: 'Download',
    albumId: 1,
    duree: const Duration(seconds: 330),
    fichier: 'toxic.mp3',
    taille: 10,
    dossier: 'Download',
    ajoute: DateTime(2026),
  );

  late Carnet carnet;
  late Bibliotheque bibliotheque;
  late _FauxWeb web;
  late InfosEnLigne infos;
  late Directory dossier;

  setUp(() async {
    dossier = await Directory.systemTemp.createTemp('pochettes');
    carnet = Carnet(null);
    bibliotheque = Bibliotheque(_SansImage(), carnet)..charger([toxic]);
    web = _FauxWeb();
  });

  /// À appeler une fois les données prêtes : ensuite, tout changement lance la recherche.
  Future<void> chercher() {
    final reglages = Reglages(carnet)..enLigne = true;
    infos = InfosEnLigne(bibliotheque, carnet, reglages, web,
        dossierImages: () async => dossier.path, rythme: const Duration(milliseconds: 1));
    return infos.lancer();
  }

  tearDown(() async {
    infos.dispose();
    await dossier.delete(recursive: true);
  });

  void verifier() {
    final m = bibliotheque.morceaux.single;
    expect(m.titre, 'Toxic (Extended Version)');
    expect(m.artiste, 'Britney Spears');
    expect(m.album, 'In the Zone');
    expect(m.pochette, isNotNull);
    expect(File(m.pochette!).existsSync(), isTrue);
  }

  test('une version longue reçoit la pochette de son album', () async {
    await chercher();
    verifier();
  });

  test('MusicBrainz occupé : la pochette arrive dès qu’il répond', () async {
    web.musicBrainzOccupe = true;
    await chercher();
    final attente = bibliotheque.morceaux.single;
    expect((attente.artiste, attente.album), ('Britney Spears', 'Greatest Hits: My Prerogative'));
    expect(attente.pochette, isNull);
    expect(infos.horsLigne, isTrue);

    // Toujours occupé : rien n'est abandonné.
    infos.oublierPannes();
    await infos.lancer();
    expect(bibliotheque.morceaux.single.pochette, isNull);

    web.musicBrainzOccupe = false;
    infos.oublierPannes();
    await infos.lancer();
    verifier();
    expect(infos.horsLigne, isFalse);
  });

  test('MusicBrainz refuse douze fois puis répond : on a insisté', () async {
    web.refus = 12;
    await chercher();
    verifier();
    expect(infos.horsLigne, isFalse);
  });

  test('une pochette en attente passe avant un morceau introuvable', () async {
    final inconnu = Morceau(
      id: 3,
      titre: 'Aaa introuvable',
      artiste: Morceau.artisteInconnu,
      album: 'Download',
      albumId: 1,
      duree: const Duration(minutes: 3),
      fichier: 'aaa.mp3',
      taille: 30,
      dossier: 'Download',
      ajoute: DateTime(2026),
    );
    bibliotheque.charger([inconnu, toxic]);
    web.musicBrainzOccupe = true;
    await chercher();
    expect(infos.pochettesEnAttente, 1);

    // MusicBrainz ne répond qu'une fois : c'est la pochette qui en profite.
    web.musicBrainzOccupe = false;
    infos.oublierPannes();
    await infos.lancer();
    expect(infos.pochettesEnAttente, 0);
    expect(bibliotheque.morceaux.firstWhere((m) => m.cle == toxic.cle).pochette, isNotNull);
  });

  test('MusicBrainz occupé : TheAudioDB donne la pochette tout de suite', () async {
    web
      ..musicBrainzOccupe = true
      ..audioDb = true;
    await chercher();
    verifier();
    expect(infos.horsLigne, isFalse);
  });

  test("sans image ailleurs, celle de TheAudioDB sert", () async {
    web
      ..musicBrainzOccupe = true
      ..audioDb = true
      ..groupeAudioDb = 'groupe-sans-image';
    await chercher();
    verifier();
    expect(File(bibliotheque.morceaux.single.pochette!).readAsBytesSync(), [4, 5, 6]);
  });

  test('la pochette vient d’abord d’un autre morceau du même album', () async {
    final voisine = File('${dossier.path}/voisine.jpg')..writeAsBytesSync([9]);
    final voisin = Morceau(
      id: 2,
      titre: 'Everytime',
      artiste: 'Britney Spears',
      album: 'Greatest Hits: My Prerogative',
      albumId: 2,
      duree: const Duration(minutes: 3),
      fichier: 'everytime.mp3',
      taille: 20,
      dossier: 'Music',
      ajoute: DateTime(2026),
    );
    await carnet.noterInfos(
      voisin.cle,
      InfosMorceau(origine: OrigineInfos.manuel, pochette: voisine.path),
    );
    bibliotheque.charger([toxic, voisin]);
    web.musicBrainzOccupe = true;
    await chercher();
    final m = bibliotheque.morceaux.firstWhere((m) => m.cle == toxic.cle);
    expect((m.album, m.pochette), ('Greatest Hits: My Prerogative', voisine.path));
    expect(web.adresses.where((a) => a.host == 'coverartarchive.org'), isEmpty);
  });

  test('un morceau reconnu sans pochette par une version précédente est repris', () async {
    await carnet.noterInfos(
      toxic.cle,
      const InfosMorceau(
        origine: OrigineInfos.web,
        titre: 'Toxic (Extended Version)',
        artiste: 'Britney Spears',
        album: 'Greatest Hits: My Prerogative',
      ),
    );
    await chercher();
    verifier();
  });

  test("les infos saisies à la main ne changent pas, seule l'image s'ajoute", () async {
    await carnet.noterInfos(
      toxic.cle,
      const InfosMorceau(
        origine: OrigineInfos.manuel,
        titre: 'Toxic',
        artiste: 'Britney Spears',
        album: 'Mon album',
      ),
    );
    await chercher();
    final m = bibliotheque.morceaux.single;
    expect((m.titre, m.album), ('Toxic', 'Mon album'));
    expect(m.pochette, isNotNull);
  });

  test('un choix fait à la main sans image reçoit sa pochette plus tard', () async {
    web.musicBrainzOccupe = true;
    await chercher();
    await carnet.noterInfos(
      toxic.cle,
      const InfosMorceau(origine: OrigineInfos.manuel, titre: 'Toxic', artiste: 'Britney Spears', album: 'Mon album'),
    );
    await infos.illustrerPlusTard(toxic.cle);
    expect(bibliotheque.morceaux.single.pochette, isNull);

    web.musicBrainzOccupe = false;
    infos.oublierPannes();
    await infos.lancer();
    final m = bibliotheque.morceaux.single;
    expect((m.titre, m.album), ('Toxic', 'Mon album'));
    expect(m.pochette, isNotNull);
  });

  test("l'album affiché passe d'abord, puis les albums d'origine", () {
    infos = InfosEnLigne(bibliotheque, carnet, Reglages(carnet), web);
    const c = Candidat(
      titre: 't',
      artiste: 'a',
      editions: [
        Edition(album: 'Origine', groupe: 'o'),
        Edition(album: 'Origine, réédition', groupe: 'o'),
        Edition(album: 'Single', groupe: 's', rang: 1),
        Edition(album: 'Tubes', groupe: 't', rang: 2),
      ],
    );
    expect(editionsAEssayer([c], 'tubes').map((e) => e.groupe), ['t', 'o', 's']);
    expect(editionsAEssayer([c], null).map((e) => e.groupe), ['o', 's', 't']);
  });
}
