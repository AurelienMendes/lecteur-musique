import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' show getDatabasesPath;

import '../modeles.dart';
import 'bibliotheque.dart';
import 'carnet.dart';
import 'reglages.dart';
import 'web.dart';

/// Une réponse possible de MusicBrainz.
class Candidat {
  const Candidat({
    required this.titre,
    required this.artiste,
    required this.score,
    this.album,
    this.sortie,
    this.groupe,
    this.annee,
    this.piste,
    this.duree,
  });

  final String titre;
  final String artiste;

  /// Pertinence donnée par MusicBrainz, sur 100.
  final int score;
  final String? album;

  /// Identifiants de l'édition et de l'album, pour la pochette.
  final String? sortie;
  final String? groupe;
  final int? annee;
  final int? piste;
  final Duration? duree;
}

/// Titre et artiste probables. Sans artiste dans le fichier, on lit « Artiste - Titre »
/// dans son nom.
(String, String?) deviner(Morceau m) {
  var titre = m.titre;
  String? artiste = m.artiste == Morceau.artisteInconnu ? null : m.artiste;
  // Android met parfois le nom du fichier, extension comprise.
  titre = titre.replaceFirst(RegExp(r'\.(mp3|m4a|flac|ogg|opus|wav|aac)$', caseSensitive: false), '');
  if (artiste == null) {
    titre = titre.replaceAll('_', ' ').replaceFirst(RegExp(r'^\d{1,3}\s*[-.)]\s*'), '');
    final coupe = titre.split(RegExp(r'\s+[-–]\s+'));
    if (coupe.length >= 2) {
      artiste = coupe.first.trim();
      titre = coupe.sublist(1).join(' - ');
    }
  }
  // « (Official Video) », « [HD] »… n'existent pas dans les bases musicales.
  titre = titre
      .replaceAll(
        RegExp(r'[(\[][^)\]]*(official|officiel|lyric|paroles|audio|video|vidéo|clip|\bhd\b|\bhq\b|\d+ ?kbps)[^)\]]*[)\]]',
            caseSensitive: false),
        '',
      )
      .trim();
  return (titre.isEmpty ? m.titre : titre, artiste);
}

String _simplifier(String s) => normaliser(s).replaceAll(RegExp('[^a-z0-9]+'), ' ').trim();

/// La réponse est-elle assez sûre pour être appliquée sans demander ?
bool correspond(Candidat c, String titre, String? artiste, Duration duree) {
  final ecart = c.duree == null ? null : (c.duree! - duree).inSeconds.abs();
  if (artiste == null || c.score < 85 || ecart == null || ecart > 5) return false;
  final (a, b) = (_simplifier(c.artiste), _simplifier(artiste));
  if (a.isEmpty || b.isEmpty) return false;
  return _simplifier(c.titre) == _simplifier(titre) && (a == b || a.startsWith('$b ') || b.startsWith('$a '));
}

/// Lit la réponse de MusicBrainz et choisit, pour chaque enregistrement, l'album
/// d'origine plutôt qu'une compilation.
List<Candidat> lireCandidats(Object? json) {
  final liste = json is Map ? json['recordings'] : null;
  if (liste is! List) return const [];
  return [
    for (final r in liste.whereType<Map<String, dynamic>>()) _candidat(r),
  ];
}

Candidat _candidat(Map<String, dynamic> r) {
  final sorties = (r['releases'] as List? ?? const []).whereType<Map<String, dynamic>>().toList();
  int rang(Map<String, dynamic> s) {
    final g = s['release-group'] as Map? ?? const {};
    return (s['status'] == 'Official' ? 0 : 4) +
        ((g['secondary-types'] as List? ?? const []).isEmpty ? 0 : 2) +
        (g['primary-type'] == 'Album' ? 0 : 1);
  }

  String date(Map<String, dynamic> s) => s['date'] as String? ?? '9999';
  sorties.sort((a, b) => rang(a) != rang(b) ? rang(a).compareTo(rang(b)) : date(a).compareTo(date(b)));
  final s = sorties.firstOrNull;
  final pistes = ((s?['media'] as List?)?.firstOrNull as Map?)?['track'] as List?;
  final annee = date(s ?? const {'date': ''});
  return Candidat(
    titre: r['title'] as String? ?? '',
    artiste: (r['artist-credit'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map((a) => '${a['name']}${a['joinphrase'] ?? ''}')
        .join(),
    score: int.tryParse('${r['score']}') ?? 0,
    album: s?['title'] as String?,
    sortie: s?['id'] as String?,
    groupe: (s?['release-group'] as Map?)?['id'] as String?,
    annee: annee.length >= 4 && annee != '9999' ? int.tryParse(annee.substring(0, 4)) : null,
    piste: int.tryParse('${(pistes?.firstOrNull as Map?)?['number']}'),
    duree: r['length'] is int ? Duration(milliseconds: r['length'] as int) : null,
  );
}

/// Complète les morceaux mal renseignés grâce à MusicBrainz et au Cover Art Archive.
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

  /// Morceaux encore à chercher ; 0 quand rien ne tourne.
  int restants = 0;
  bool horsLigne = false;

  /// Cherche ce qui manque, un morceau à la fois. Sans effet si l'utilisateur n'a pas
  /// accepté ou si une recherche tourne déjà.
  Future<void> lancer() async {
    if (_enCours || _reglages.enLigne != true || DateTime.now().isBefore(_reessayer)) return;
    _enCours = true;
    try {
      while (_reglages.enLigne ?? false) {
        final aFaire = _bibliotheque.bruts
            .where((m) => !_carnet.infos.containsKey(m.cle) && !_complets.contains(m.cle))
            .toList();
        if (aFaire.isEmpty) break;
        restants = aFaire.length;
        notifyListeners();
        await _completer(aFaire.first);
      }
      horsLigne = false;
    } on HorsLigne {
      // Repris dans 5 minutes, ou au retour dans l'appli.
      horsLigne = true;
      _reessayer = DateTime.now().add(const Duration(minutes: 1));
      _relance?.cancel();
      _relance = Timer(const Duration(minutes: 5), lancer);
    } finally {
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
    final (titre, artiste) = deviner(m);
    final candidats = await chercher(titre, artiste, m.duree);
    final sur = candidats.where((c) => correspond(c, titre, artiste, m.duree)).firstOrNull;
    // L'utilisateur a pu remplir la fiche pendant la recherche.
    if (_carnet.infos.containsKey(m.cle)) return;
    if (sur == null) {
      await _carnet.noterInfos(
        m.cle,
        InfosMorceau(origine: candidats.isEmpty ? OrigineInfos.rien : OrigineInfos.aVerifier),
      );
      return;
    }
    final image = sansImage ? await telechargerPochette(sur) : null;
    if (_carnet.infos.containsKey(m.cle)) return;
    await _carnet.noterInfos(
      m.cle,
      // On ne remplace que ce qui manque dans le fichier.
      InfosMorceau(
        origine: OrigineInfos.web,
        titre: sansArtiste ? sur.titre : null,
        artiste: sansArtiste ? sur.artiste : null,
        album: sansAlbum ? sur.album : null,
        annee: m.annee == 0 ? sur.annee : null,
        piste: sansAlbum ? sur.piste : null,
        pochette: image,
      ),
    );
  }

  /// Sans album, Android met le nom du dossier.
  static bool _estDossier(Morceau m) => m.album == m.dossier.split('/').last;

  Future<List<Candidat>> chercher(String titre, String? artiste, [Duration? duree]) async {
    // MusicBrainz : une requête par seconde au plus.
    final attente = _derniereRequete.add(const Duration(milliseconds: 1100)).difference(DateTime.now());
    if (attente > Duration.zero) await Future<void>.delayed(attente);
    _derniereRequete = DateTime.now();
    String champ(String nom, String v) => '$nom:"${v.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';
    final ms = duree?.inMilliseconds;
    final json = await _web.json(Uri.https('musicbrainz.org', '/ws/2/recording', {
      'query': [
        champ('recording', titre),
        if (artiste != null) champ('artist', artiste),
        if (ms != null && ms > 0) 'dur:[${(ms - 8000).clamp(0, ms)} TO ${ms + 8000}]',
      ].join(' AND '),
      'fmt': 'json',
      'limit': '10',
    }));
    return lireCandidats(json);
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
