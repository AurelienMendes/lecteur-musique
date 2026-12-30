import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' show getDatabasesPath;

import '../modeles.dart';
import 'bibliotheque.dart';
import 'carnet.dart';
import 'identification.dart';
import 'reglages.dart';
import 'web.dart';

/// Complète les morceaux mal renseignés. MusicBrainz et le Cover Art Archive donnent
/// l'album et la pochette ; TheAudioDB fournit la pochette quand MusicBrainz est
/// saturé, ce qui est fréquent ; LRCLIB prend le relais sur les titres mal rangés, ou quand
/// MusicBrainz ne répond pas.
class InfosEnLigne extends ChangeNotifier {
  InfosEnLigne(this._bibliotheque, this._carnet, this._reglages, this._web, {Future<String> Function()? dossierImages})
      : _dossierImages = dossierImages ?? (() async => p.join(await getDatabasesPath(), 'pochettes')) {
    _bibliotheque.addListener(lancer);
    _reglages.addListener(lancer);
  }

  final Bibliotheque _bibliotheque;
  final Carnet _carnet;
  final Reglages _reglages;
  final Web _web;
  final Future<String> Function() _dossierImages;

  bool _enCours = false;
  Timer? _relance;
  DateTime _derniereRequete = DateTime(0);
  DateTime _reessayer = DateTime(0);
  final _complets = <String>{};

  /// Pas reconnus alors que MusicBrainz ne répondait pas : mis de côté pour ne pas
  /// bloquer les autres, et repris au passage suivant.
  final _reportes = <String>{};

  /// Après une panne de MusicBrainz, on s'en passe quelques minutes.
  DateTime _musicBrainzEnPanne = DateTime(0);
  DateTime _audioDbEnPanne = DateTime(0);
  DateTime _derniereAudioDb = DateTime(0);

  /// Morceaux encore à chercher ; 0 quand rien ne tourne.
  int restants = 0;
  bool horsLigne = false;

  /// Cherche ce qui manque, un morceau à la fois. Sans effet si l'utilisateur n'a pas
  /// accepté ou si une recherche tourne déjà.
  Future<void> lancer() async {
    if (_enCours || _reglages.enLigne != true || DateTime.now().isBefore(_reessayer)) return;
    _enCours = true;
    try {
      await _oublierAnciensEchecs();
      while (_reglages.enLigne ?? false) {
        final aFaire = _bibliotheque.bruts
            .where((m) => !_carnet.infos.containsKey(m.cle) && !_complets.contains(m.cle) && !_reportes.contains(m.cle))
            .toList();
        if (aFaire.isEmpty) break;
        restants = aFaire.length;
        notifyListeners();
        await _completer(aFaire.first);
      }
      await _chercherPochettes();
      if (_reportes.isNotEmpty || _aIllustrer.isNotEmpty) throw const HorsLigne();
      horsLigne = false;
    } on HorsLigne {
      // Repris dans 3 minutes, ou au retour dans l'appli.
      horsLigne = true;
      _reessayer = DateTime.now().add(const Duration(minutes: 1));
      _relance?.cancel();
      _relance = Timer(const Duration(minutes: 3), lancer);
    } finally {
      _reportes.clear();
      _enCours = false;
      restants = 0;
      notifyListeners();
    }
  }

  Future<void> _completer(Morceau m) async {
    final sansArtiste = m.artiste == Morceau.artisteInconnu;
    final sansAlbum = m.album == Morceau.albumInconnu || _estDossier(m);
    final sansImage = await _bibliotheque.android.pochette(m.id, 180) == null;
    if (!sansArtiste && !sansAlbum && !sansImage) {
      _complets.add(m.cle);
      return;
    }
    final artiste = sansArtiste ? null : m.artiste;
    final (:notes, :complet) = await identifier(m.titre, artiste, m.duree);
    // L'utilisateur a pu remplir la fiche pendant la recherche.
    if (_carnet.infos.containsKey(m.cle)) return;
    final meilleur = notes.firstOrNull;
    if (meilleur == null || !meilleur.sur) {
      // MusicBrainz n'a pas répondu : on ne conclut rien, on réessaiera.
      if (!complet) {
        _reportes.add(m.cle);
        return;
      }
      await _carnet.noterInfos(
        m.cle,
        InfosMorceau(origine: meilleur == null ? OrigineInfos.rien : OrigineInfos.aVerifier),
      );
      return;
    }
    final c = meilleur.candidat;
    ({String chemin, Edition edition})? image;
    var imageAChercher = false;
    if (sansImage) {
      try {
        final surs = notes.where((n) => n.sur).map((n) => n.candidat);
        image = await _pochetteVoisine(m.cle, c.artiste, sansAlbum ? c.album : m.album) ??
            await telechargerPochette(editionsAEssayer(surs, c.album)) ??
            await chercherPochette(c.titre, c.artiste, m.duree, c.album);
      } on HorsLigne {
        imageAChercher = true;
      }
    }
    // L'album dont on montre la pochette, sinon le premier trouvé.
    final album = image?.edition.album ?? c.album;
    final annee = image?.edition.annee ?? c.annee;
    final piste = image == null ? c.piste : image.edition.piste;
    if (_carnet.infos.containsKey(m.cle)) return;
    // Le nom du fichier contenait autre chose que le titre : on le remplace.
    final titre = titreFinal(c, m.titre);
    final titreSale = simplifier(m.titre) != simplifier(titre);
    final mauvaisArtiste = artiste == null || ressemblanceArtistes(artiste, c.artiste) < .85;
    await _carnet.noterInfos(
      m.cle,
      InfosMorceau(
        origine: OrigineInfos.web,
        titre: titreSale ? titre : null,
        artiste: mauvaisArtiste ? c.artiste : null,
        album: sansAlbum ? album : null,
        annee: m.annee == 0 ? annee : null,
        piste: sansAlbum ? piste : null,
        pochette: image?.chemin,
      ),
    );
    if (imageAChercher) await _carnet.ecrireEtat(_sansPochette, [..._aIllustrer, m.cle]);
  }

  static const _sansPochette = 'sansPochette';

  List<String> get _aIllustrer => (_carnet.lireEtat(_sansPochette) as List? ?? const []).cast<String>();

  /// Un morceau rempli à la main, sans image : sa pochette suivra dès que possible.
  Future<void> illustrerPlusTard(String cle) async {
    await _carnet.ecrireEtat(_sansPochette, {..._aIllustrer, cle}.toList());
    await lancer();
  }

  /// Pochettes restées à trouver, parce qu'un service ne répondait pas. Un morceau n'est
  /// rayé de la liste qu'après une vraie réponse.
  Future<void> _chercherPochettes() async {
    await _reprendreSansPochette();
    var pannes = 0;
    for (final cle in _aIllustrer) {
      final i = _carnet.infos[cle];
      final m = _bibliotheque.parCle(cle);
      final brut = _bibliotheque.brut(cle);
      if (i != null &&
          m != null &&
          brut != null &&
          i.pochette == null &&
          m.artiste != Morceau.artisteInconnu &&
          await _bibliotheque.android.pochette(m.id, 180) == null) {
        final ({String chemin, Edition edition})? image;
        try {
          image = await _pochetteVoisine(cle, m.artiste, m.album) ??
              await chercherPochette(m.titre, m.artiste, m.duree, m.album);
        } on HorsLigne {
          // Une image qui résiste ne bloque pas les autres, sauf si plus rien ne répond.
          final maintenant = DateTime.now();
          if (maintenant.isBefore(_musicBrainzEnPanne) && maintenant.isBefore(_audioDbEnPanne) || ++pannes >= 40) return;
          continue;
        }
        if (image != null && identical(_carnet.infos[cle], i)) {
          final e = image.edition;
          // Ce que l'utilisateur a saisi ne bouge pas.
          final libre = i.origine == OrigineInfos.web;
          final sansAlbum = libre && (brut.album == Morceau.albumInconnu || _estDossier(brut));
          await _carnet.noterInfos(
            cle,
            InfosMorceau(
              origine: i.origine,
              titre: i.titre,
              artiste: i.artiste,
              album: sansAlbum ? e.album ?? i.album : i.album,
              annee: libre && brut.annee == 0 ? e.annee ?? i.annee : i.annee,
              piste: sansAlbum ? e.piste ?? i.piste : i.piste,
              pochette: image.chemin,
            ),
          );
        }
      }
      await _carnet.ecrireEtat(_sansPochette, _aIllustrer.where((c) => c != cle).toList());
    }
  }

  /// Les versions précédentes abandonnaient trop tôt : on remet tous les morceaux
  /// reconnus sans pochette dans la liste, une fois.
  Future<void> _reprendreSansPochette() async {
    const version = 2;
    if (_carnet.lireEtat('versionPochettes') == version) return;
    await _carnet.ecrireEtat(_sansPochette, {
      ..._aIllustrer,
      for (final MapEntry(:key, :value) in _carnet.infos.entries)
        if (value.pochette == null && (value.titre ?? value.artiste ?? value.album) != null) key,
    }.toList());
    await _carnet.ecrireEtat('versionPochettes', version);
  }

  /// La recherche a progressé : on redonne leur chance aux morceaux non trouvés avant.
  Future<void> _oublierAnciensEchecs() async {
    const version = 3;
    if (_carnet.lireEtat('versionRecherche') == version) return;
    final echecs = [
      for (final MapEntry(:key, :value) in _carnet.infos.entries)
        if (value.origine == OrigineInfos.rien || value.origine == OrigineInfos.aVerifier) key,
    ];
    for (final cle in echecs) {
      await _carnet.noterInfos(cle, null);
    }
    await _carnet.ecrireEtat('versionRecherche', version);
  }

  /// Sans album, Android met le nom du dossier.
  static bool _estDossier(Morceau m) => m.album == m.dossier.split('/').last;

  /// Cherche un morceau à partir de ce qu'on a, même mal rangé. Les réponses sont
  /// classées. `complet` est faux si MusicBrainz n'a pas répondu.
  Future<({List<Note> notes, bool complet})> identifier(String titre, String? artiste, Duration duree) async {
    final candidats = <Candidat>[];
    final faites = <String>{};
    var complet = true;
    List<Note> notes({bool fini = false}) => classer(candidats, titre, artiste, duree, complet: fini && complet);
    bool trouve() => notes().firstOrNull?.sur ?? false;
    String repere(Hypothese h) => simplifier('${h.titre} | ${h.artiste ?? ''}');

    final pistes = hypotheses(titre, artiste);
    try {
      for (final h in pistes.take(6)) {
        faites.add(repere(h));
        candidats.addAll(await _musicBrainz(h, duree));
        if (trouve()) return (notes: notes(), complet: true);
      }
    } on HorsLigne {
      complet = false;
    }

    try {
      for (final question in questionsLrclib(pistes)) {
        candidats.addAll(lireLrclib(await _web.json(question)));
        if (trouve()) break;
      }
    } on HorsLigne {
      // Sans aucune des deux sources, il n'y a rien à montrer.
      if (!complet) rethrow;
    }

    // LRCLIB a donné les vrais noms : MusicBrainz peut maintenant trouver l'album.
    final sur = notes().where((n) => n.sur).firstOrNull?.candidat;
    if (complet && sur != null) {
      final h = (titre: sur.titre, artiste: sur.artiste);
      try {
        if (faites.add(repere(h))) candidats.addAll(await _musicBrainz(h));
      } on HorsLigne {
        complet = false;
      }
    }
    return (notes: notes(fini: true), complet: complet);
  }

  Future<List<Candidat>> _musicBrainz(Hypothese h, [Duration duree = Duration.zero]) async {
    if (DateTime.now().isBefore(_musicBrainzEnPanne)) throw const HorsLigne();
    // Une requête par seconde au plus.
    final attente = _derniereRequete.add(const Duration(milliseconds: 1300)).difference(DateTime.now());
    if (attente > Duration.zero) await Future<void>.delayed(attente);
    _derniereRequete = DateTime.now();
    // Tous les mots, dans n'importe quel ordre ; [simplifier] retire les signes que la
    // recherche interpréterait.
    String champ(String nom, String v) => '$nom:(${simplifier(v).split(' ').map((m) => '"$m"').join(' AND ')})';
    final Object? json;
    try {
      json = await _web.json(Uri.https('musicbrainz.org', '/ws/2/recording', {
        'query': [
          champ('recording', h.titre),
          if (h.artiste case final a?)
            champ('artist', a)
          // Un titre seul : la durée évite d'être noyé sous les homonymes.
          else if (duree > Duration.zero)
            'dur:[${duree.inMilliseconds - 4000} TO ${duree.inMilliseconds + 4000}]',
        ].join(' AND '),
        'fmt': 'json',
        'limit': '40',
      }));
    } on HorsLigne {
      _musicBrainzEnPanne = DateTime.now().add(const Duration(minutes: 3));
      rethrow;
    }
    return lireMusicBrainz(json);
  }

  /// La pochette d'un autre morceau du même album, déjà sur le téléphone.
  Future<({String chemin, Edition edition})?> _pochetteVoisine(String cle, String artiste, String? album) async {
    if (album == null || album == Morceau.albumInconnu) return null;
    final voulu = simplifier(album);
    for (final v in _bibliotheque.morceaux) {
      if (v.cle == cle || _estDossier(v) || simplifier(v.album) != voulu) continue;
      if (ressemblanceArtistes(v.artiste, artiste) < .85) continue;
      final edition = Edition(album: v.album, annee: v.annee == 0 ? null : v.annee);
      final chemin = v.pochette;
      if (chemin != null && File(chemin).existsSync()) return (chemin: chemin, edition: edition);
      final image = await _bibliotheque.android.pochette(v.id, 800);
      if (image != null) return (chemin: await _enregistrer('voisin-${v.id}', image), edition: edition);
    }
    return null;
  }

  /// Cherche la pochette d'un morceau dont on connaît le titre et l'artiste. null : toutes
  /// les sources ont répondu, aucune n'a d'image.
  Future<({String chemin, Edition edition})?> chercherPochette(
    String titre,
    String artiste,
    Duration duree, [
    String? album,
  ]) async {
    var panne = false;
    for (final source in <Future<List<Candidat>> Function(Hypothese)>[_audioDb, _musicBrainz]) {
      try {
        for (final h in hypotheses(titre, artiste).take(4)) {
          if (h.artiste == null) continue;
          final surs = classer(await source(h), titre, artiste, duree).where((n) => n.sur).map((n) => n.candidat);
          final image = await telechargerPochette(editionsAEssayer(surs, album));
          if (image != null) return image;
        }
      } on HorsLigne {
        panne = true;
      }
    }
    if (panne) throw const HorsLigne();
    return null;
  }

  Future<List<Candidat>> _audioDb(Hypothese h) async {
    if (DateTime.now().isBefore(_audioDbEnPanne)) throw const HorsLigne();
    // 30 requêtes par minute au plus.
    final attente = _derniereAudioDb.add(const Duration(milliseconds: 2100)).difference(DateTime.now());
    if (attente > Duration.zero) await Future<void>.delayed(attente);
    _derniereAudioDb = DateTime.now();
    try {
      return lireAudioDb(await _web.json(Uri.https(_hoteAudioDb, '$_cheminAudioDb/searchtrack.php', {
        's': h.artiste,
        't': h.titre,
      })));
    } on HorsLigne {
      _audioDbEnPanne = DateTime.now().add(const Duration(minutes: 3));
      rethrow;
    }
  }

  // Clé publique de développement. Ses conditions demandent un abonnement avant toute
  // publication sur un magasin d'applications (docs/play-store.md).
  static const _hoteAudioDb = 'www.theaudiodb.com';
  static const _cheminAudioDb = '/api/v1/json/123';

  /// Essaie les éditions dans l'ordre jusqu'à trouver une image.
  Future<({String chemin, Edition edition})?> telechargerPochette(List<Edition> editions) async {
    var panne = false;
    for (final e in editions.take(8)) {
      for (final adresse in [
        if (e.groupe != null) Uri.https('coverartarchive.org', '/release-group/${e.groupe}/front-500'),
        if (e.sortie != null) Uri.https('coverartarchive.org', '/release/${e.sortie}/front-500'),
        if (e.audioDb != null)
          Uri.https(_hoteAudioDb, '$_cheminAudioDb/album.php', {'m': e.audioDb}),
      ]) {
        try {
          Uint8List? image;
          if (adresse.host == _hoteAudioDb) {
            final fiche = await _web.json(adresse);
            final album = fiche is Map ? (fiche['album'] as List?)?.firstOrNull as Map? : null;
            final lien = Uri.tryParse(album?['strAlbumThumb'] as String? ?? '');
            if (lien != null && lien.isScheme('https')) image = await _web.octets(lien);
          } else {
            image = await _web.octets(adresse);
          }
          if (image == null) continue;
          debugPrint('Pochette : trouvée chez ${adresse.host} (${e.album})');
          return (chemin: await _enregistrer(e.groupe ?? e.sortie ?? 'audiodb-${e.audioDb}', image), edition: e);
        } on HorsLigne {
          panne = true;
        }
      }
    }
    if (panne) throw const HorsLigne();
    return null;
  }

  Future<String> _enregistrer(String nom, Uint8List image) async {
    final fichier = File(p.join(await _dossierImages(), '$nom.jpg'));
    await fichier.parent.create(recursive: true);
    await fichier.writeAsBytes(image);
    return fichier.path;
  }

  @visibleForTesting
  void oublierPannes() => _reessayer = _musicBrainzEnPanne = _audioDbEnPanne = DateTime(0);

  @override
  void dispose() {
    _relance?.cancel();
    _bibliotheque.removeListener(lancer);
    _reglages.removeListener(lancer);
    super.dispose();
  }
}
