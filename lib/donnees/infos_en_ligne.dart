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
/// l'album et la pochette ; LRCLIB prend le relais sur les titres mal rangés, ou quand
/// MusicBrainz ne répond pas.
class InfosEnLigne extends ChangeNotifier {
  InfosEnLigne(this._bibliotheque, this._carnet, this._reglages, this._web) {
    _bibliotheque.addListener(lancer);
    _reglages.addListener(lancer);
  }

  final Bibliotheque _bibliotheque;
  final Carnet _carnet;
  final Reglages _reglages;
  final Web _web;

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
      if (_reportes.isNotEmpty) throw const HorsLigne();
      await _chercherPochettes();
      horsLigne = false;
    } on HorsLigne {
      // Repris dans 5 minutes, ou au retour dans l'appli.
      horsLigne = true;
      _reessayer = DateTime.now().add(const Duration(minutes: 1));
      _relance?.cancel();
      _relance = Timer(const Duration(minutes: 5), lancer);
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
    String? image;
    var imageAChercher = sansImage && !complet;
    if (sansImage && complet) {
      try {
        image = await telechargerPochette(c);
      } on HorsLigne {
        imageAChercher = true;
      }
    }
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
        album: sansAlbum ? c.album : null,
        annee: m.annee == 0 ? c.annee : null,
        piste: sansAlbum ? c.piste : null,
        pochette: image,
      ),
    );
    if (imageAChercher) await _carnet.ecrireEtat(_sansPochette, [..._aIllustrer, m.cle]);
  }

  static const _sansPochette = 'sansPochette';

  List<String> get _aIllustrer => (_carnet.lireEtat(_sansPochette) as List? ?? const []).cast<String>();

  /// Morceaux reconnus pendant que MusicBrainz ne répondait pas : leur pochette, leur
  /// album et leur année restent à trouver.
  Future<void> _chercherPochettes() async {
    for (final cle in _aIllustrer) {
      final i = _carnet.infos[cle];
      final m = _bibliotheque.parCle(cle);
      if (i != null && m != null && i.origine == OrigineInfos.web && i.pochette == null) {
        final c = classer(await _musicBrainz((titre: m.titre, artiste: m.artiste)), m.titre, m.artiste, m.duree)
            .where((n) => n.sur)
            .firstOrNull
            ?.candidat;
        final image = c == null ? null : await telechargerPochette(c);
        if (c != null && _carnet.infos[cle] == i) {
          final sansAlbum = m.album == Morceau.albumInconnu || _estDossier(m);
          await _carnet.noterInfos(
            cle,
            InfosMorceau(
              origine: OrigineInfos.web,
              titre: i.titre,
              artiste: i.artiste,
              album: i.album ?? (sansAlbum ? c.album : null),
              annee: i.annee ?? (m.annee == 0 ? c.annee : null),
              piste: i.piste ?? (sansAlbum ? c.piste : null),
              pochette: image,
            ),
          );
        }
      }
      await _carnet.ecrireEtat(_sansPochette, _aIllustrer.where((c) => c != cle).toList());
    }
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
    final attente = _derniereRequete.add(const Duration(milliseconds: 1100)).difference(DateTime.now());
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
      _musicBrainzEnPanne = DateTime.now().add(const Duration(minutes: 4));
      rethrow;
    }
    return lireMusicBrainz(json);
  }

  /// Chemin de l'image enregistrée, ou null s'il n'y en a pas.
  Future<String?> telechargerPochette(Candidat c) async {
    for (final chemin in [
      if (c.sortie != null) '/release/${c.sortie}/front-500',
      if (c.groupe != null) '/release-group/${c.groupe}/front-500',
    ]) {
      final image = await _web.octets(Uri.https('coverartarchive.org', chemin));
      if (image == null) continue;
      final fichier = File(p.join(await getDatabasesPath(), 'pochettes', '${c.sortie ?? c.groupe}.jpg'));
      await fichier.parent.create(recursive: true);
      await fichier.writeAsBytes(image);
      return fichier.path;
    }
    return null;
  }

  @override
  void dispose() {
    _relance?.cancel();
    _bibliotheque.removeListener(lancer);
    _reglages.removeListener(lancer);
    super.dispose();
  }
}
