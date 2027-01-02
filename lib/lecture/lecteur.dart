import 'dart:async';
import 'dart:isolate';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../donnees/bibliotheque.dart';
import '../donnees/carnet.dart';
import '../donnees/reglages.dart';
import '../donnees/rythmes.dart';
import '../modeles.dart';
import 'ordre.dart';
import 'ordre_dj.dart';
import 'rythme.dart';

typedef Entree = Place<Morceau>;

/// La lecture. Tourne dans le service audio d'Android : elle continue écran éteint,
/// dans une autre application ou une fois l'application fermée.
///
/// La file est toujours dans l'ordre réel de lecture. Le mode aléatoire la
/// réorganise et garde l'ordre d'origine pour y revenir.
class Lecteur extends BaseAudioHandler with SeekHandler {
  Lecteur(this._bibliotheque, this._carnet, this._reglages, this._rythmes) {
    _initialiser();
  }

  final Bibliotheque _bibliotheque;
  final Carnet _carnet;
  final Reglages _reglages;
  final Rythmes _rythmes;

  /// Le lecteur qu'on entend et qu'on commande.
  AudioPlayer _audio = _nouveau();

  /// Le second, chargé juste avant une transition. Il prend la place du premier quand le
  /// morceau suivant démarre ; l'ancien finit son fondu puis se libère.
  AudioPlayer? _renfort;

  // Un fichier illisible est sauté, sans boucler si toute la file l'est.
  static AudioPlayer _nouveau() => AudioPlayer(maxSkipsOnError: 5);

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
  final _sessions = <AudioPlayer, int>{};

  /// La file vient d'une playlist : les transitions peuvent se caler sur le tempo.
  bool _dePlaylist = false;
  Future<void>? _preparation;

  final _positions = StreamController<Duration>.broadcast();
  Stream<Duration> get positions => _positions.stream;
  Duration get position => _audio.position;
  Duration get duree => _audio.duration ?? courant.value?.contenu.duree ?? Duration.zero;

  Future<void> _initialiser() async {
    _ecouter(_audio);
    _reglages.addListener(_surReglages);
    _bibliotheque.addListener(_surBibliotheque);
    _surReglages();
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
  }

  /// Chaque lecteur est suivi, mais seul celui qu'on entend a son mot à dire.
  void _ecouter(AudioPlayer lecteur) {
    bool muet() => lecteur != _audio;
    lecteur.playbackEventStream.listen((_) {
      if (!muet()) _diffuser();
    });
    lecteur.playingStream.listen((joue) {
      if (muet()) return;
      // Appel, casque débranché… : l'ancien morceau s'arrête aussi.
      if (!joue) _couper();
      enLecture.value = joue;
      _diffuser();
      _montrerWidget();
      if (!joue) _garderPosition();
    });
    lecteur.currentIndexStream.listen((_) {
      if (!muet()) _suivreIndex();
    });
    lecteur.positionStream.listen((p) {
      if (muet()) return;
      _positions.add(p);
      _surPosition(p);
    });
    lecteur.positionDiscontinuityStream.listen((d) {
      if (muet()) return;
      if (d.reason == PositionDiscontinuityReason.autoAdvance) {
        _ecouteNotee = false;
        if (arretFinMorceau.value) {
          annulerMinuterie();
          pause();
        }
      }
    });
    lecteur.processingStateStream.listen((etat) {
      if (muet()) return;
      if (etat == ProcessingState.completed) {
        annulerMinuterie();
        pause();
        _audio.seek(Duration.zero, index: 0);
      }
    });
    lecteur.errorStream.listen((e) {
      debugPrint('Lecture impossible : $e');
      if (muet()) return;
      _erreurs.add('Fichier illisible, passage au morceau suivant');
    });
    lecteur.androidAudioSessionIdStream.listen((id) {
      if (id == null || id == 0 || _sessions[lecteur] == id) return;
      _oublierSession(lecteur);
      _sessions[lecteur] = id;
      _appliquerEffets();
    });
  }

  void _oublierSession(AudioPlayer lecteur) {
    final ancienne = _sessions.remove(lecteur);
    if (ancienne != null) _bibliotheque.android.libererEffets(ancienne).ignore();
  }

  /// Lit la bibliothèque et reprend la dernière file. Appelé au démarrage, même sans
  /// écran : un bouton de casque ou le widget peut avoir réveillé l'appli.
  Future<void> preparer() => _preparation ??= () async {
        _bibliotheque.android.surChangement(_bibliotheque.actualiser);
        await _bibliotheque.actualiser();
        if (_bibliotheque.etat == EtatBibliotheque.prete) await restaurer();
        _mesurerDAvance();
      }();

  // Effets et réglages

  void _surReglages() {
    final croisement = (_reglages.transition, _reglages.fondu, _reglages.mesures, _reglages.vitesse);
    if (croisement != _croisement) {
      _croisement = croisement;
      _couper();
      if (_audio.speed != _reglages.vitesse) _audio.setSpeed(_reglages.vitesse);
    }
    _appliquerEffets();
  }

  ValueNotifier<int> get tempsAMesurer => _rythmes.restants;

  static Future<List<int>> _ranger(List<Rythme?> rythmes) => Isolate.run(() => ordreDj(rythmes));

  /// Lit [liste] dans l'ordre qui s'enchaîne le mieux. Renvoie le nombre de morceaux pas
  /// encore mesurés, laissés à la fin.
  Future<int> jouerOrdreDj(List<Morceau> liste) async {
    final rythmes = await _rythmes.connus(liste);
    final ordre = await _ranger(rythmes);
    final range = [for (final i in ordre) liste[i]];
    debugPrint('Ordre DJ : ${[
      for (final i in ordre) '${liste[i].titre} ${rythmes[i]?.entree.bpm.round() ?? '?'} ${rythmes[i]?.tonalite?.nom ?? '?'}',
    ].join(' | ')}');
    await jouer(range, debut: 0, melange: false, playlist: true);
    final manquants = rythmes.where((r) => r == null).length;
    if (manquants > 0) unawaited(_rythmes.prendreDeLAvance([...liste, ..._bibliotheque.morceaux]));
    return manquants;
  }

  List<Morceau>? _mesures;

  void _mesurerDAvance() {
    final tous = _bibliotheque.morceaux;
    if (tous.isEmpty || identical(tous, _mesures)) return;
    _mesures = tous;
    unawaited(_rythmes.prendreDeLAvance(tous));
  }

  Future<void> _appliquerEffets() async {
    final r = _reglages;
    for (final session in [..._sessions.values]) {
      try {
        await _bibliotheque.android.effets({
          'session': session,
          'actif': r.egaliseur,
          'frequences': r.gains.length == 5 ? frequences5 : frequences10,
          'gains': r.gains,
          'graves': r.graves,
          'espace': r.espace,
          'salle': r.salle,
          'homogene': r.homogene,
          'pret': _auTempo,
        });
      } on Exception catch (e) {
        debugPrint('Effets impossibles : $e');
      }
    }
  }

  /// Des infos ont changé : la file, la notification et le widget suivent.
  void _surBibliotheque() {
    for (final e in file.value) {
      e.contenu = _bibliotheque.parCle(e.contenu.cle) ?? e.contenu;
    }
    final m = courant.value?.contenu;
    if (m != null) _annoncer(m);
    _mesurerDAvance();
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
  Future<void> jouer(List<Morceau> liste, {int? debut, bool? melange, bool playlist = false}) async {
    if (liste.isEmpty) return;
    final auTempo = _auTempo;
    _dePlaylist = playlist;
    if (_auTempo != auTempo) unawaited(_appliquerEffets());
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
    _couper();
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
    _dePlaylist = garde['playlist'] == true;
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
    _couper();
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
    _oublierPlan();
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
    _oublierPlan();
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

  // Passage d'un morceau au suivant

  (Transition, int, int, double)? _croisement;

  /// Le morceau en cours, celui qui le suivra, et comment passer de l'un à l'autre.
  /// Provisoire tant que les deux morceaux ne sont pas mesurés.
  ({Entree de, Entree vers, Enchainement? comment, bool sur})? _plan;

  /// Ce qui est prévu pour le prochain passage, en clair.
  final prochainPassage = ValueNotifier<String?>(null);
  bool _planEnCours = false;
  DateTime _planDepuis = DateTime(0);
  bool _renfortPret = false;
  Timer? _declencheur;

  /// L'ancien morceau, tant que son fondu n'est pas fini.
  AudioPlayer? _sortant;
  Timer? _melange;

  /// Change à chaque abandon : ce qui était en attente s'arrête là.
  int _tour = 0;

  /// Temps que met le second lecteur à se faire entendre, appris à chaque transition.
  double _reaction = .08;

  static double _secondes(Duration d) => d.inMicroseconds / 1e6;
  static Duration _duree(double s) => Duration(microseconds: (s * 1e6).round());

  Entree? get _suivantAuto {
    final ici = courant.value;
    final f = file.value;
    final i = ici == null ? -1 : f.indexOf(ici);
    if (i < 0 || f.length < 2 || repetition.value == LoopMode.one || arretFinMorceau.value) return null;
    if (i + 1 < f.length) return f[i + 1];
    return repetition.value == LoopMode.all ? f.first : null;
  }

  /// Appelé plusieurs fois par seconde : prévoit la transition, charge le morceau suivant,
  /// puis la déclenche à l'heure.
  void _surveiller(Duration position) {
    if (_reglages.transition == Transition.aucune || _fileEnTravaux || _sortant != null) return;
    final ici = courant.value, suivant = _suivantAuto;
    if (ici == null || suivant == null) return _oublierPlan();
    if (_plan != null && (_plan!.de != ici || _plan!.vers != suivant)) _oublierPlan();
    // Le temps de laisser passer quelqu'un qui cherche son morceau.
    if (position < const Duration(seconds: 3)) return;
    if (_plan == null) {
      // Sans attendre les mesures : on a pu sauter directement à la fin du morceau.
      final provisoire = _sansMesure(suivant);
      _plan = (de: ici, vers: suivant, comment: provisoire, sur: false);
      _planDepuis = DateTime.now();
      prochainPassage.value = 'Prochain passage : mesure du tempo en cours';
    }
    if (!_plan!.sur && !_planEnCours) _prevoir(ici, suivant);
    // Un tempo déjà mesuré arrive en un instant : on ne part pas sans lui.
    if (!_plan!.sur && DateTime.now().difference(_planDepuis) < const Duration(seconds: 1)) return;
    var plan = _plan!.comment;
    if (plan == null) return;
    if (!_renfortPret && _declencheur == null) {
      // On a avancé au-delà du départ : le passage commence plus loin, et dure moins. Il
      // faut environ une seconde pour charger le morceau suivant.
      final ajuste = plan.apres(_secondes(position) + (_secondes(position) > plan.depart - 1 ? 1.2 * _reglages.vitesse : 0));
      if (ajuste == null) return;
      if (ajuste != plan) {
        // Tant qu'il reste une chance d'être calé, on laisse la mesure finir.
        if (!_plan!.sur && plan.duree - (_secondes(position) - plan.depart) > 5) return;
        debugPrint('Transition : commencée en retard, pendant ${ajuste.duree.toStringAsFixed(1)} s');
        _plan = (de: ici, vers: suivant, comment: ajuste, sur: _plan!.sur);
        plan = ajuste;
      }
    }
    final vitesse = _reglages.vitesse;
    final reste = (plan.depart - _secondes(position)) / vitesse;
    if (reste < (_plan!.sur ? 12 : 3) && !_renfortPret) _charger(plan, suivant);
    if (reste < 10 && plan.vitesseSortant != 1) {
      final v = vitesse * (1 + (plan.vitesseSortant - 1) * (1 - reste / 10).clamp(0, 1));
      if ((v - _audio.speed).abs() > .008 || reste < .8 && v != _audio.speed) _audio.setSpeed(v);
    }
    if (reste < 1.5 && _declencheur == null && _renfortPret) {
      final delai = (plan.depart - _secondes(_audio.position)) / _audio.speed - _reaction;
      final choisi = plan;
      _declencheur = Timer(_duree(max(0, delai)), () => _enchainer(choisi, suivant));
    }
  }

  Enchainement? _sansMesure(Entree vers, [Rythme? a, Rythme? b]) => croiser(
        a,
        b,
        _secondes(duree),
        _secondes(vers.contenu.duree),
        _auTempo ? min(12, _reglages.mesures * 2) : _reglages.fondu,
        superpose: _auTempo,
      );

  bool get _auTempo => _reglages.transition == Transition.tempo && _dePlaylist;

  Future<void> _prevoir(Entree de, Entree vers) async {
    _planEnCours = true;
    final tour = _tour;
    try {
      final a = await _rythmes.de(de.contenu);
      final b = await _rythmes.de(vers.contenu);
      // Le passage a pu commencer sans attendre la mesure.
      if (tour != _tour || courant.value != de || _plan == null || _renfortPret) return;
      final cale = _auTempo && a != null && b != null
          ? caler(a, b, _secondes(duree), _secondes(vers.contenu.duree), _reglages.mesures)
          : null;
      final comment = cale ?? _sansMesure(vers, a, b);
      _plan = (de: de, vers: vers, comment: comment, sur: true);
      prochainPassage.value = switch (comment) {
        null => 'Prochain passage : direct, morceau trop court',
        Enchainement(cale: true) => [
            'Prochain passage : ${comment.nombre} mesures (${comment.duree.round()} s)',
            if (comment.ecourte case final raison?) 'Écourté : $raison',
            for (final (m, p, r) in [(de, a!.sortie, a), (vers, b!.entree, b)])
              '${m.contenu.titre} : ${p.bpm.round()} BPM, ${r.tonalite?.nom ?? 'tonalité incertaine'}',
          ].join('\n'),
        _ when _reglages.transition != Transition.tempo => 'Prochain passage : fondu de ${comment.duree.round()} s',
        _ when !_dePlaylist => 'Prochain passage : fondu simple, la lecture ne vient pas d’une playlist',
        _ => 'Prochain passage : superposés ${comment.duree.round()} s sans calage, rythme pas assez net',
      };
      debugPrint(comment == null
          ? 'Transition : directe'
          : 'Transition : ${comment.cale ? 'au tempo' : 'fondu'}, à ${comment.depart.toStringAsFixed(3)} s '
              'vers ${comment.entree.toStringAsFixed(3)} s, pendant ${comment.duree.toStringAsFixed(1)} s, '
              'vitesses ${comment.vitesseSortant.toStringAsFixed(3)} et ${comment.vitesseEntrant.toStringAsFixed(3)}, '
              '${comment.nombre} mesures${comment.ecourte == null ? '' : ', écourté : ${comment.ecourte}'}');
    } finally {
      _planEnCours = false;
    }
  }

  /// Charge la file dans le second lecteur, calé au bon endroit, sans bruit.
  Future<void> _charger(Enchainement plan, Entree suivant) async {
    _renfortPret = true;
    final tour = _tour;
    var renfort = _renfort;
    if (renfort == null) {
      renfort = _renfort = _nouveau();
      _ecouter(renfort);
    }
    try {
      await renfort.setVolume(0);
      await renfort.setLoopMode(repetition.value);
      // Un rien à côté : la mise au point qui suit le départ donne une mesure fraîche.
      await renfort.setSpeed(_reglages.vitesse * plan.vitesseEntrant * (plan.cale ? 1.002 : 1));
      await renfort.setAudioSources(
        file.value.map(_source).toList(),
        initialIndex: file.value.indexOf(suivant),
        initialPosition: _duree(plan.entree),
      );
      if (tour != _tour) return _liberer(renfort);
      // L'égaliseur ne se branche qu'une fois le lecteur prêt ; il faut l'avoir avant le départ.
      for (var i = 0; i < 10 && !_sessions.containsKey(renfort); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      if (tour != _tour) return;
      await _appliquerEffets();
      if (tour == _tour && plan.superpose) {
        final gain = await _doser(renfort, 0);
        debugPrint('Transition : basses du suivant retenues, gain ${gain?.toStringAsFixed(1)} dB');
      }
    } on Object catch (e) {
      debugPrint('Transition impossible : $e');
      // L'enchaînement normal prendra le relais.
      if (tour == _tour) _plan = (de: courant.value!, vers: suivant, comment: null, sur: true);
    }
  }

  /// Laisse passer une [part] des basses d'un des deux morceaux.
  Future<double?> _doser(AudioPlayer lecteur, double part) async {
    final session = _sessions[lecteur];
    if (session == null) return null;
    try {
      return await _bibliotheque.android.basses(session, part);
    } on Exception catch (e) {
      debugPrint('Basses impossibles : $e');
      return null;
    }
  }

  /// Le second lecteur devient celui qu'on entend.
  void _enchainer(Enchainement plan, Entree suivant) {
    final entrant = _renfort;
    if (entrant == null || !_audio.playing || _plan?.vers != suivant || _suivantAuto != suivant) return _oublierPlan();
    if (entrant.processingState != ProcessingState.ready) return _oublierPlan();
    final sortant = _audio;
    prochainPassage.value = null;
    debugPrint('Transition : les deux morceaux jouent ensemble pendant ${plan.duree.toStringAsFixed(1)} s');
    _declencheur = null;
    _plan = null;
    _renfortPret = false;
    _audio = entrant;
    _renfort = sortant;
    _sortant = sortant;
    unawaited(entrant.play());
    _changerCourant(suivant);
    _diffuser();

    final tour = _tour;
    final chrono = Stopwatch()..start();
    var dernier = 0.0;
    var echangees = false;
    var regles = (-1.0, -1.0);
    _melange = Timer.periodic(const Duration(milliseconds: 20), (_) {
      final ecoule = _secondes(chrono.elapsed) * _reglages.vitesse;
      // Calé : c'est le morceau qui finit qui donne l'heure, pour échanger sur le temps juste.
      final entendu = (_secondes(sortant.position) - plan.depart) / plan.vitesseSortant;
      final temps = max(dernier, plan.cale && (entendu - ecoule).abs() < 1 ? entendu : ecoule);
      if (temps - dernier > 1) debugPrint('Transition : appli bloquée ${(temps - dernier).toStringAsFixed(1)} s');
      final (avantA, avantB) = plan.basses(dernier);
      final (bassesA, bassesB) = plan.basses(temps);
      if (bassesA != avantA) _doser(sortant, bassesA);
      if (bassesB != avantB) {
        final retour = _doser(entrant, bassesB);
        if (bassesB == 1 && !echangees) {
          echangees = true;
          final ici = _secondes(sortant.position);
          retour.then((gain) => debugPrint(gain == null
              ? 'Transition : basses non échangées, effet absent'
              : 'Transition : basses échangées à ${ici.toStringAsFixed(3)} s, gain ${gain.toStringAsFixed(1)} dB'));
        }
      }
      dernier = temps;
      final (baisse, monte) = plan.volumes(temps);
      if ((monte - regles.$2).abs() + (baisse - regles.$1).abs() > .01 || temps >= plan.duree) {
        regles = (baisse, monte);
        entrant.setVolume(monte);
        sortant.setVolume(baisse);
      }
      if (temps >= plan.duree) _conclure(plan);
    });
    if (plan.cale) unawaited(_aligner(plan, sortant, entrant, tour, chrono));
  }

  /// Fait tomber les temps ensemble, comme un DJ : on mesure l'écart, et le morceau qui
  /// entre accélère ou ralentit un instant pour le combler.
  Future<void> _aligner(Enchainement plan, AudioPlayer sortant, AudioPlayer entrant, int tour, Stopwatch chrono) async {
    final vitesse = _reglages.vitesse * plan.vitesseEntrant;
    bool fini() => tour != _tour || _sortant != sortant || _secondes(chrono.elapsed) > plan.duree - 1;

    /// En secondes réelles ; positif si l'entrant est en avance.
    Future<double> mesurer() async {
      await entrant.setSpeed(vitesse);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      return (_secondes(entrant.position) - plan.attendu(_secondes(sortant.position))) / vitesse;
    }

    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (fini()) return;
    var ecart = await mesurer();
    debugPrint('Transition : écart de départ ${(ecart * 1000).round()} ms');
    _reaction = (_reaction - ecart * .7).clamp(0, .5);
    // Trop loin pour un coup de pouce : on se replace, tant que l'entrant est presque muet.
    if (ecart.abs() > .06 && !fini()) {
      await entrant.seek(_duree(plan.attendu(_secondes(sortant.position)) + .05 * vitesse));
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (fini()) return;
      await entrant.setSpeed(vitesse * 1.002);
      ecart = await mesurer();
    }
    for (var essai = 0; essai < 6 && ecart.abs() > .008 && !fini(); essai++) {
      final pouce = (-ecart).clamp(-.05, .05);
      await entrant.setSpeed(vitesse * (1 + pouce));
      await Future<void>.delayed(const Duration(seconds: 1));
      if (fini()) return;
      await entrant.setSpeed(vitesse);
      // Le nouveau réglage met un moment à atteindre le haut-parleur.
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (fini()) return;
      await entrant.setSpeed(vitesse * 1.002);
      ecart = await mesurer();
      debugPrint('Transition : essai ${essai + 1}, écart ${(ecart * 1000).round()} ms');
    }
    debugPrint('Transition : calée à ${(ecart * 1000).round()} ms');
  }

  /// Fondu terminé : l'ancien lecteur se libère, le nouveau morceau revient à son tempo.
  void _conclure(Enchainement plan) {
    _tour++;
    _melange?.cancel();
    _melange = null;
    final sortant = _sortant;
    _sortant = null;
    if (sortant != null) _liberer(sortant);
    _audio.setVolume(1);
    if (plan.superpose) _doser(_audio, 1);
    final cible = _reglages.vitesse;
    final depart = cible * plan.vitesseEntrant;
    if (!plan.cale) return;
    const etapes = 16;
    var etape = 0;
    _retour = Timer.periodic(const Duration(milliseconds: 500), (t) {
      etape++;
      _audio.setSpeed(etape >= etapes ? cible : depart + (cible - depart) * etape / etapes);
      if (etape < etapes) return;
      t.cancel();
      _retour = null;
      debugPrint('Transition : tempo d’origine retrouvé');
    });
  }

  Timer? _retour;

  void _liberer(AudioPlayer lecteur) {
    lecteur.stop().ignore();
    _oublierSession(lecteur);
  }

  /// La file ou les réglages ont changé avant la transition : elle sera prévue à nouveau.
  void _oublierPlan() {
    if (_plan == null && !_planEnCours && !_renfortPret) return;
    _tour++;
    _plan = null;
    prochainPassage.value = null;
    _declencheur?.cancel();
    _declencheur = null;
    final renfort = _renfort;
    if (_renfortPret && renfort != null) _liberer(renfort);
    _renfortPret = false;
    if (_retour == null && _sortant == null && _audio.speed != _reglages.vitesse) _audio.setSpeed(_reglages.vitesse);
  }

  /// Met fin tout de suite à une transition : on n'entend plus que le morceau affiché, à
  /// sa vitesse normale.
  void _couper() {
    _oublierPlan();
    final sortant = _sortant;
    final modifie = sortant != null || _retour != null;
    if (!modifie) return;
    _tour++;
    _melange?.cancel();
    _melange = null;
    _retour?.cancel();
    _retour = null;
    _sortant = null;
    if (sortant != null) _liberer(sortant);
    _audio.setVolume(1);
    _doser(_audio, 1);
    _audio.setSpeed(_reglages.vitesse);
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
  Future<void> pause() {
    _couper();
    return _audio.pause();
  }

  Future<void> basculer() => _audio.playing ? pause() : play();

  @override
  Future<void> stop() async {
    _couper();
    _garderPosition();
    await _audio.stop();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => _aller(position);

  /// Tout déplacement voulu par l'utilisateur met fin à la transition en cours.
  Future<void> _aller(Duration position, {int? index}) {
    _couper();
    return _audio.seek(position, index: index);
  }

  Future<void> decaler(Duration ecart) {
    final cible = _audio.position + ecart;
    return _aller(cible < Duration.zero ? Duration.zero : (cible > duree ? duree : cible));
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
      await _aller(Duration.zero, index: i + 1);
    } else if (repetition.value != LoopMode.off) {
      await _aller(Duration.zero, index: 0);
    }
  }

  @override
  Future<void> skipToPrevious() async {
    final i = file.value.indexWhere((e) => e == courant.value);
    if (i <= 0 || _audio.position > const Duration(seconds: 3)) {
      await _aller(Duration.zero);
    } else {
      await _aller(Duration.zero, index: i - 1);
    }
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index < 0 || index >= file.value.length) return;
    await _aller(Duration.zero, index: index);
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
    _surveiller(position);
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
        'playlist': _dePlaylist,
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
