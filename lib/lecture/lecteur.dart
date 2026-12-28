import 'dart:async';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../donnees/bibliotheque.dart';
import '../donnees/carnet.dart';
import '../modeles.dart';
import 'ordre.dart';

typedef Entree = Place<Morceau>;

/// La lecture. Tourne dans le service audio d'Android : elle continue écran éteint,
/// dans une autre application ou une fois l'application fermée.
///
/// La file est toujours dans l'ordre réel de lecture. Le mode aléatoire la
/// réorganise et garde l'ordre d'origine pour y revenir.
class Lecteur extends BaseAudioHandler with SeekHandler {
  Lecteur(this._bibliotheque, this._carnet) {
    _initialiser();
  }

  final Bibliotheque _bibliotheque;
  final Carnet _carnet;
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

  Stream<Duration> get positions => _audio.positionStream;
  Duration get position => _audio.position;
  Duration get duree => _audio.duration ?? courant.value?.contenu.duree ?? Duration.zero;

  Future<void> _initialiser() async {
    _audio.playbackEventStream.listen((_) => _diffuser());
    _audio.playingStream.listen((joue) {
      enLecture.value = joue;
      _diffuser();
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
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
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
    mediaItem.add(
      m == null
          ? null
          : MediaItem(
              id: '${m.id}',
              title: m.titre,
              artist: m.artiste,
              album: m.album,
              duration: m.duree,
              artUri: m.uri,
            ),
    );
    _diffuser();
    _garderPosition(depuisDebut: true);
  }

  void _surPosition(Duration position) {
    final m = courant.value?.contenu;
    if (m == null || !_audio.playing) return;
    if (!_ecouteNotee && position >= seuilEcoute(m.duree)) {
      _ecouteNotee = true;
      _carnet.noterEcoute(m);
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
