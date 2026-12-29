import 'dart:async';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../donnees/bibliotheque.dart';
import '../donnees/carnet.dart';
import '../donnees/reglages.dart';
import '../modeles.dart';
import 'ordre.dart';

typedef Entree = Place<Morceau>;

/// La lecture. Tourne dans le service audio d'Android : elle continue écran éteint,
/// dans une autre application ou une fois l'application fermée.
///
/// La file est toujours dans l'ordre réel de lecture. Le mode aléatoire la
/// réorganise et garde l'ordre d'origine pour y revenir.
class Lecteur extends BaseAudioHandler with SeekHandler {
  Lecteur(this._bibliotheque, this._carnet, this._reglages) {
    _initialiser();
  }

  final Bibliotheque _bibliotheque;
  final Carnet _carnet;
  final Reglages _reglages;
  // Un fichier illisible est sauté, sans boucler si toute la file l'est.
  final _audio = AudioPlayer(maxSkipsOnError: 5);

  final file = ValueNotifier<List<Entree>>(const []);
  final courant = ValueNotifier<Entree?>(null);
  final aleatoire = ValueNotifier<bool>(false);
  final repetition = ValueNotifier<LoopMode>(LoopMode.off);
  final enLecture = ValueNotifier<bool>(false);

  /// Heure d'arrêt de la minuterie.
  final arretPrevu = ValueNotifier<DateTime?>(null);

  /// Minuterie « à la fin du morceau ».
  final arretFinMorceau = ValueNotifier<bool>(false);

  final _erreurs = StreamController<String>.broadcast();
  Stream<String> get erreurs => _erreurs.stream;

  List<Entree> _origine = const [];
  Timer? _minuterie;
  bool _fileEnTravaux = false;
  bool _ecouteNotee = false;
  bool _restauree = false;
  int _derniereSauvegarde = 0;
  int _session = 0;
  Future<void>? _preparation;

  Stream<Duration> get positions => _audio.positionStream;
  Duration get position => _audio.position;
  Duration get duree => _audio.duration ?? courant.value?.contenu.duree ?? Duration.zero;

  Future<void> _initialiser() async {
    _audio.playbackEventStream.listen((_) => _diffuser());
    _audio.playingStream.listen((joue) {
      enLecture.value = joue;
      _diffuser();
      _montrerWidget();
      if (!joue) _garderPosition();
    });
    _audio.currentIndexStream.listen((_) => _suivreIndex());
    _audio.positionStream.listen(_surPosition);
    _audio.positionDiscontinuityStream.listen((d) {
      if (d.reason == PositionDiscontinuityReason.autoAdvance) {
        _ecouteNotee = false;
        if (arretFinMorceau.value) {
          annulerMinuterie();
          pause();
        }
      }
    });
    _audio.processingStateStream.listen((etat) {
      if (etat == ProcessingState.completed) {
        annulerMinuterie();
        pause();
        _audio.seek(Duration.zero, index: 0);
      }
    });
    _audio.errorStream.listen((e) {
      debugPrint('Lecture impossible : $e');
      _erreurs.add('Fichier illisible, passage au morceau suivant');
    });
    _audio.androidAudioSessionIdStream.listen((id) {
      _session = id ?? 0;
      _appliquerEffets();
    });
    _reglages.addListener(_surReglages);
    _bibliotheque.addListener(_surBibliotheque);
    _surReglages();
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
  }

  /// Lit la bibliothèque et reprend la dernière file. Appelé au démarrage, même sans
  /// écran : un bouton de casque ou le widget peut avoir réveillé l'appli.
  Future<void> preparer() => _preparation ??= () async {
        await _bibliotheque.actualiser();
        if (_bibliotheque.etat == EtatBibliotheque.prete) await restaurer();
      }();

  // Effets et réglages

  void _surReglages() {
    if (_audio.speed != _reglages.vitesse) _audio.setSpeed(_reglages.vitesse);
    if (_reglages.fondu == 0 && _audio.volume != 1) _audio.setVolume(1);
    _appliquerEffets();
  }

  Future<void> _appliquerEffets() async {
    final r = _reglages;
    if (_session == 0) return;
    try {
      await _bibliotheque.android.effets({
        'session': _session,
        'actif': r.egaliseur,
        'frequences': r.gains.length == 5 ? frequences5 : frequences10,
        'gains': r.gains,
        'graves': r.graves,
        'espace': r.espace,
        'salle': r.salle,
        'homogene': r.homogene,
      });
    } on Exception catch (e) {
      debugPrint('Effets impossibles : $e');
    }
  }

  /// Des infos ont changé : la file, la notification et le widget suivent.
  void _surBibliotheque() {
    for (final e in file.value) {
      e.contenu = _bibliotheque.parCle(e.contenu.cle) ?? e.contenu;
    }
    final m = courant.value?.contenu;
    if (m != null) _annoncer(m);
  }

  Morceau? _surWidget;
  bool? _widgetJoue;

  Future<void> _montrerWidget() async {
    final m = courant.value?.contenu;
    final joue = _audio.playing;
    if (identical(m, _surWidget) && joue == _widgetJoue) return;
    _surWidget = m;
    _widgetJoue = joue;
    try {
      final image = m == null ? null : await _bibliotheque.image(m, 180);
      if (!identical(m, courant.value?.contenu)) return;
      await _bibliotheque.android.widget(titre: m?.titre, artiste: m?.artiste, joue: joue, pochette: image);
    } on Exception catch (e) {
      debugPrint('Widget impossible : $e');
    }
  }

  // Lancer la lecture

  /// Remplace la file par [liste] et joue à partir de [debut].
  Future<void> jouer(List<Morceau> liste, {int? debut, bool? melange}) async {
    if (liste.isEmpty) return;
    aleatoire.value = melange ?? aleatoire.value;
    final entrees = liste.map(Entree.new).toList();
    // « Mélanger » sans morceau choisi : on en tire un au sort.
    final depart = debut ?? (aleatoire.value ? Random().nextInt(entrees.length) : 0);
    final premier = entrees[depart];
    _origine = entrees;
    await _installer(aleatoire.value ? melanger(entrees, premier) : [...entrees], premier);
    _garderPosition(depuisDebut: true);
    _garderModes();
    unawaited(play());
  }

  Future<void> _installer(List<Entree> nouvelle, Entree premier, [Duration position = Duration.zero]) async {
    _fileEnTravaux = true;
    file.value = nouvelle;
    _changerCourant(premier);
    try {
      await _audio.setAudioSources(
        nouvelle.map(_source).toList(),
        initialIndex: nouvelle.indexOf(premier),
        initialPosition: position,
      );
    } on PlayerException catch (e) {
      debugPrint('Chargement impossible : $e');
    } on PlayerInterruptedException {
      // Une autre file a été lancée entre-temps.
    } finally {
      _fileEnTravaux = false;
    }
    _suivreIndex();
    _garderFile();
  }

  /// Reprend la file de la dernière fois, en pause.
  Future<void> restaurer() async {
    if (_restauree || file.value.isNotEmpty) return;
    _restauree = true;
    final modes = _carnet.lireEtat('modes');
    if (modes is Map) {
      aleatoire.value = modes['aleatoire'] == true;
      await _appliquerRepetition(LoopMode.values.asNameMap()[modes['repetition']] ?? LoopMode.off);
    }
    final garde = _carnet.lireEtat('file');
    final repere = _carnet.lireEtat('position');
    if (garde is! Map || repere is! Map) return;
    final cles = (garde['cles'] as List).cast<String>();
    final entrees = {
      for (final m in _bibliotheque.retrouver(cles)) m.cle: Entree(m),
    };
    if (entrees.isEmpty) return;
    final nouvelle = [for (final c in cles.toSet()) ?entrees[c]];
    _origine = [for (final c in (garde['origine'] as List).cast<String>().toSet()) ?entrees[c]];
    final trouve = entrees[repere['cle']];
    await _installer(
      nouvelle,
      trouve ?? nouvelle.first,
      Duration(milliseconds: trouve == null ? 0 : repere['ms'] as int),
    );
  }

  // Modifier la file. Chaque opération passe par le lecteur sans couper le son.

  Future<void> lireEnsuite(List<Morceau> liste) => _inserer(liste, apresCourant: true);

  Future<void> ajouterALaFile(List<Morceau> liste) => _inserer(liste, apresCourant: false);

  Future<void> _inserer(List<Morceau> liste, {required bool apresCourant}) async {
    final ici = courant.value;
    if (ici == null) return jouer(liste, melange: false);
    final nouvelles = liste.map(Entree.new).toList();
    List<Entree> inserer(List<Entree> dans) {
      final i = apresCourant ? dans.indexOf(ici) + 1 : dans.length;
      return [...dans]..insertAll(i, nouvelles);
    }

    final i = apresCourant ? file.value.indexOf(ici) + 1 : file.value.length;
    await _modifier(inserer(file.value), () => _audio.insertAudioSources(i, nouvelles.map(_source).toList()));
    _origine = inserer(_origine);
    _garderFile();
  }

  Future<void> retirer(Entree e) async {
    final i = file.value.indexOf(e);
    if (i < 0) return;
    if (file.value.length == 1) return vider();
    final reste = [...file.value]..removeAt(i);
    _origine = [..._origine]..remove(e);
    if (e == courant.value) _changerCourant(reste[min(i, reste.length - 1)]);
    await _modifier(reste, () => _audio.removeAudioSourceAt(i));
    _garderFile();
  }

  /// Sort ces morceaux de la file, où qu'ils soient.
  Future<void> oublier(Set<String> cles) async {
    for (final e in [...file.value]) {
      if (cles.contains(e.contenu.cle)) await retirer(e);
    }
  }

  Future<void> deplacer(int depart, int arrivee) async {
    if (depart == arrivee) return;
    final nouvelle = [...file.value];
    nouvelle.insert(arrivee, nouvelle.removeAt(depart));
    await _modifier(nouvelle, () => _audio.moveAudioSource(depart, arrivee));
    if (!aleatoire.value) _origine = nouvelle;
    _garderFile();
  }

  Future<void> vider() async {
    await _audio.stop();
    _fileEnTravaux = true;
    file.value = const [];
    _origine = const [];
    _changerCourant(null);
    await _audio.clearAudioSources();
    _fileEnTravaux = false;
    _garderFile();
  }

  Future<void> _modifier(List<Entree> nouvelle, Future<void> Function() action) async {
    _fileEnTravaux = true;
    file.value = nouvelle;
    try {
      await action();
    } finally {
      _fileEnTravaux = false;
    }
    _diffuser();
  }

  Future<void> basculerAleatoire() async {
    aleatoire.value = !aleatoire.value;
    _garderModes();
    final ici = courant.value;
    if (ici == null) return;
    final nouvelle = aleatoire.value ? melanger(file.value, ici) : [..._origine];
    final avant = file.value.indexOf(ici);
    final place = nouvelle.indexOf(ici);
    // On remplace tout sauf le morceau en cours, qui continue sans coupure.
    await _modifier(nouvelle, () async {
      final fin = _audio.audioSources.length;
      if (avant + 1 < fin) await _audio.removeAudioSourceRange(avant + 1, fin);
      if (avant > 0) await _audio.removeAudioSourceRange(0, avant);
      if (place > 0) await _audio.insertAudioSources(0, nouvelle.sublist(0, place).map(_source).toList());
      if (place + 1 < nouvelle.length) {
        await _audio.addAudioSources(nouvelle.sublist(place + 1).map(_source).toList());
      }
    });
    _garderFile();
  }

  /// Aucune, toute la file, puis un seul morceau.
  Future<void> changerRepetition() async {
    await _appliquerRepetition(switch (repetition.value) {
      LoopMode.off => LoopMode.all,
      LoopMode.all => LoopMode.one,
      LoopMode.one => LoopMode.off,
    });
    _garderModes();
  }

  Future<void> _appliquerRepetition(LoopMode mode) {
    repetition.value = mode;
    return _audio.setLoopMode(mode);
  }

  // Minuterie de sommeil

  void programmerArret(Duration delai) {
    annulerMinuterie();
    arretPrevu.value = DateTime.now().add(delai);
    _minuterie = Timer(delai, () {
      annulerMinuterie();
      pause();
    });
  }

  void arreterFinMorceau() {
    annulerMinuterie();
    arretFinMorceau.value = true;
  }

  void annulerMinuterie() {
    _minuterie?.cancel();
    arretPrevu.value = null;
    arretFinMorceau.value = false;
  }

  // Commandes : l'application, la notification, l'écran verrouillé et les casques
  // passent toutes par ici.

  @override
  Future<void> play() async {
    // Réveil sans écran : on attend la dernière file.
    if (file.value.isEmpty) await preparer();
    if (file.value.isEmpty) return;
    // Le futur de just_audio ne se termine qu'à la pause.
    unawaited(_audio.play());
  }

  @override
  Future<void> pause() => _audio.pause();

  Future<void> basculer() => _audio.playing ? pause() : play();

  @override
  Future<void> stop() async {
    _garderPosition();
    await _audio.stop();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => _audio.seek(position);

  Future<void> decaler(Duration ecart) {
    final cible = _audio.position + ecart;
    return _audio.seek(cible < Duration.zero ? Duration.zero : (cible > duree ? duree : cible));
  }

  @override
  Future<void> fastForward() => decaler(const Duration(seconds: 10));

  @override
  Future<void> rewind() => decaler(const Duration(seconds: -10));

  @override
  Future<void> skipToNext() async {
    // En répétition d'un seul titre, « suivant » avance quand même.
    final i = file.value.indexWhere((e) => e == courant.value);
    if (i < 0) return;
    if (i + 1 < file.value.length) {
      await _audio.seek(Duration.zero, index: i + 1);
    } else if (repetition.value != LoopMode.off) {
      await _audio.seek(Duration.zero, index: 0);
    }
  }

  @override
  Future<void> skipToPrevious() async {
    final i = file.value.indexWhere((e) => e == courant.value);
    if (i <= 0 || _audio.position > const Duration(seconds: 3)) {
      await _audio.seek(Duration.zero);
    } else {
      await _audio.seek(Duration.zero, index: i - 1);
    }
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index < 0 || index >= file.value.length) return;
    await _audio.seek(Duration.zero, index: index);
    unawaited(play());
  }

  /// Application balayée des applis récentes : on continue si ça joue, sinon on
  /// libère le service.
  @override
  Future<void> onTaskRemoved() async {
    if (!_audio.playing) await stop();
  }

  // Suivi

  void _suivreIndex() {
    final i = _audio.currentIndex;
    if (_fileEnTravaux || i == null || i >= file.value.length) return;
    _changerCourant(file.value[i]);
  }

  void _changerCourant(Entree? e) {
    if (e == courant.value) return;
    courant.value = e;
    _ecouteNotee = false;
    final m = e?.contenu;
    if (m == null) {
      mediaItem.add(null);
      _montrerWidget();
    } else {
      _annoncer(m);
    }
    _diffuser();
    _garderPosition(depuisDebut: true);
  }

  Morceau? _annonce;

  /// Notification, écran verrouillé, casque et voiture.
  void _annoncer(Morceau m) {
    if (identical(m, _annonce)) return;
    _annonce = m;
    mediaItem.add(_fiche(m));
    _montrerWidget();
  }

  static MediaItem _fiche(Morceau m, {String? id}) => MediaItem(
        id: id ?? 'morceau/${m.cle}',
        title: m.titre,
        artist: m.artiste,
        album: m.album,
        duration: m.duree,
        artUri: m.pochette == null ? m.uri : Uri.file(m.pochette!),
        // Pour une adresse « content: », demande la pochette et non le fichier audio.
        extras: m.pochette == null ? const {'loadThumbnailUri': 'oui'} : null,
      );

  // Voiture (Android Auto) : parcourir et lancer la musique

  static MediaItem _dossierAuto(String id, String nom, [String? detail]) =>
      MediaItem(id: id, title: nom, displaySubtitle: detail, playable: false);

  @override
  Future<List<MediaItem>> getChildren(String parentMediaId, [Map<String, dynamic>? options]) async {
    await preparer();
    final b = _bibliotheque;
    if (parentMediaId == AudioService.recentRootId) {
      final m = courant.value?.contenu;
      return [if (m != null) _fiche(m)];
    }
    if (parentMediaId == AudioService.browsableRootId) {
      return [
        _dossierAuto('playlists', 'Playlists'),
        _dossierAuto('albums', 'Albums'),
        _dossierAuto('artistes', 'Artistes'),
      ];
    }
    return switch (parentMediaId) {
      'playlists' => [
          _dossierAuto('liste/favoris', 'Favoris'),
          _dossierAuto('liste/recents', 'Écoutés récemment'),
          for (final pl in _carnet.playlists)
            _dossierAuto('liste/${pl.id}', pl.nom, compter(pl.cles.length, 'titre')),
        ],
      'albums' => [for (final a in b.albums) _dossierAuto('album/${a.morceaux.first.cle}', a.nom, a.detail)],
      'artistes' => [
          for (final a in b.artistes) _dossierAuto('artiste/${a.morceaux.first.cle}', a.nom, a.detail),
        ],
      _ => [
          for (final m in _contenu(parentMediaId)) _fiche(m, id: '$parentMediaId//${m.cle}'),
        ],
    };
  }

  List<Morceau> _contenu(String liste) {
    final coupe = liste.indexOf('/');
    if (coupe < 0) return const [];
    final cle = liste.substring(coupe + 1);
    final b = _bibliotheque;
    final m = b.parCle(cle);
    return switch (liste.substring(0, coupe)) {
      'album' when m != null => b.albumDe(m).morceaux,
      'artiste' when m != null => b.artisteDe(m).morceaux,
      'liste' when cle == 'favoris' => b.retrouver(_carnet.favoris),
      'liste' when cle == 'recents' => b.retrouver(_carnet.recents),
      'liste' => b.retrouver(_carnet.playlists.where((p) => '${p.id}' == cle).firstOrNull?.cles ?? const []),
      _ => const [],
    };
  }

  @override
  Future<void> playFromMediaId(String mediaId, [Map<String, dynamic>? extras]) async {
    await preparer();
    final coupe = mediaId.indexOf('//');
    if (coupe >= 0) {
      final liste = _contenu(mediaId.substring(0, coupe));
      final i = liste.indexWhere((m) => m.cle == mediaId.substring(coupe + 2));
      if (i >= 0) return jouer(liste, debut: i);
    }
    final m = _bibliotheque.parCle(mediaId.replaceFirst('morceau/', ''));
    if (m != null) await jouer([m]);
  }

  /// « Ok Google, mets… » : sans précision, on mélange tout.
  @override
  Future<void> playFromSearch(String query, [Map<String, dynamic>? extras]) async {
    await preparer();
    final trouves = chercher(_bibliotheque.morceaux, query);
    trouves.isEmpty ? await jouer(_bibliotheque.morceaux, melange: true) : await jouer(trouves, debut: 0);
  }

  @override
  Future<List<MediaItem>> search(String query, [Map<String, dynamic>? extras]) async {
    await preparer();
    return chercher(_bibliotheque.morceaux, query).take(50).map(_fiche).toList();
  }

  void _surPosition(Duration position) {
    final m = courant.value?.contenu;
    if (m == null || !_audio.playing) return;
    if (!_ecouteNotee && position >= seuilEcoute(m.duree)) {
      _ecouteNotee = true;
      _carnet.noterEcoute(m);
    }
    if (_reglages.fondu > 0) {
      final v = volumeFondu(position, duree, _reglages.fondu);
      if ((v - _audio.volume).abs() > .01) _audio.setVolume(v);
    }
    final maintenant = DateTime.now().millisecondsSinceEpoch;
    if (maintenant - _derniereSauvegarde > 15000) _garderPosition();
  }

  void _diffuser() {
    final joue = _audio.playing;
    playbackState.add(PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        joue ? MediaControl.pause : MediaControl.play,
        MediaControl.skipToNext,
      ],
      systemActions: const {MediaAction.seek},
      androidCompactActionIndices: const [0, 1, 2],
      processingState: switch (_audio.processingState) {
        ProcessingState.idle => AudioProcessingState.idle,
        ProcessingState.loading => AudioProcessingState.loading,
        ProcessingState.buffering => AudioProcessingState.buffering,
        ProcessingState.ready => AudioProcessingState.ready,
        ProcessingState.completed => AudioProcessingState.completed,
      },
      playing: joue,
      updatePosition: _audio.position,
      bufferedPosition: _audio.bufferedPosition,
      speed: _audio.speed,
    ));
  }

  // Sauvegarde, pour reprendre au prochain lancement

  void _garderFile() => _carnet.ecrireEtat('file', {
        'cles': [for (final e in file.value) e.contenu.cle],
        'origine': [for (final e in _origine) e.contenu.cle],
      });

  void _garderModes() =>
      _carnet.ecrireEtat('modes', {'aleatoire': aleatoire.value, 'repetition': repetition.value.name});

  void _garderPosition({bool depuisDebut = false}) {
    final m = courant.value?.contenu;
    if (m == null || _fileEnTravaux) return;
    _derniereSauvegarde = DateTime.now().millisecondsSinceEpoch;
    _carnet.ecrireEtat('position', {'cle': m.cle, 'ms': depuisDebut ? 0 : _audio.position.inMilliseconds});
  }

  static AudioSource _source(Entree e) => AudioSource.uri(e.contenu.uri, tag: e);
}
