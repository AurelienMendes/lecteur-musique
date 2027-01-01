import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../modeles.dart';
import 'carnet.dart';
import 'android.dart';
import 'styles.dart';

enum EtatBibliotheque { chargement, aAutoriser, prete }

/// Les morceaux du téléphone, rangés par album, artiste et dossier.
class Bibliotheque extends ChangeNotifier {
  Bibliotheque(this.android, this._carnet) {
    _carnet.addListener(_surCarnet);
  }

  final Android android;
  final Carnet _carnet;

  EtatBibliotheque etat = EtatBibliotheque.chargement;

  /// Tels que lus dans les fichiers.
  List<Morceau> _bruts = const [];
  int _versionInfos = 0;
  List<Morceau> _tous = const [];
  Map<String, Morceau> _parCle = const {};
  Set<String> _masques = const {};

  /// Morceaux visibles, triés par titre (sans les dossiers masqués).
  List<Morceau> morceaux = const [];
  List<Groupe> albums = const [];
  List<Groupe> artistes = const [];
  List<Groupe> dossiers = const [];

  /// Dossiers masqués par l'utilisateur, avec leurs morceaux.
  List<Groupe> dossiersMasques = const [];

  /// Morceaux retirés à la main, toujours présents sur le téléphone.
  List<Morceau> retires = const [];

  Future<void> actualiser() async {
    try {
      if (!await android.autorise()) {
        etat = EtatBibliotheque.aAutoriser;
      } else {
        charger(await android.morceaux());
        return;
      }
    } on MissingPluginException {
      // Lancée par un bouton de casque, sans écran : rien à lire pour l'instant.
    } on PlatformException catch (e) {
      debugPrint('Bibliothèque illisible : $e');
      if (etat == EtatBibliotheque.chargement) etat = EtatBibliotheque.prete;
    }
    notifyListeners();
  }

  /// Renvoie false si l'utilisateur a refusé.
  Future<bool> demanderAcces() async {
    final ok = await android.demander();
    if (ok) await actualiser();
    return ok;
  }

  @visibleForTesting
  void charger(List<Morceau> liste) {
    _bruts = liste;
    _completer();
    etat = EtatBibliotheque.prete;
    _ranger();
  }

  /// Pose les infos ajoutées par-dessus celles des fichiers.
  void _completer() {
    _versionInfos = _carnet.versionInfos;
    final complets = trier([for (final m in _bruts) m.avec(_carnet.infos[m.cle])], Tri.titre);
    _tous = complets.where((m) => !_carnet.retires.contains(m.cle)).toList();
    retires = complets.where((m) => _carnet.retires.contains(m.cle)).toList();
    _parCle = {for (final m in _tous) m.cle: m};
  }

  Morceau? parCle(String cle) => _parCle[cle];

  /// Pochette ajoutée, sinon celle du fichier.
  Future<Uint8List?> image(Morceau m, int taille) async {
    final chemin = m.pochette;
    if (chemin != null) {
      try {
        return await File(chemin).readAsBytes();
      } on FileSystemException {
        // Image effacée : on retombe sur celle du fichier.
      }
    }
    return android.pochette(m.id, taille);
  }

  /// Morceaux visibles tels que lus dans les fichiers, sans les infos ajoutées.
  List<Morceau> get bruts => _bruts
      .where((m) => !_masques.contains(m.dossier) && !_carnet.retires.contains(m.cle))
      .toList();

  Morceau? brut(String cle) => _bruts.where((m) => m.cle == cle).firstOrNull;

  /// Retrouve les morceaux encore présents sur le téléphone, dans l'ordre donné.
  List<Morceau> retrouver(Iterable<String> cles) => [for (final c in cles) ?_parCle[c]];

  final _evidents = Expando<String>();

  /// Choisi à la main, sinon évident (dessin animé, comptine), sinon celui du fichier, de
  /// l'artiste ou du titre ; null : inconnu.
  String? styleDe(Morceau m) {
    final choisi = _carnet.styles[m.cle];
    if (choisi != null && choisi.isNotEmpty) return choisi;
    final evident = _evidents[m] ??= styleEvident(m) ?? '';
    if (evident.isNotEmpty) return evident;
    final artiste = _carnet.styles[cleArtiste(m.artiste)];
    return styleDuGenre(m.genre) ?? (artiste == null || artiste.isEmpty ? styleDuTitre(m) : artiste);
  }

  /// Une playlist par style, la plus fournie en premier. Le dernier groupe, au nom vide,
  /// réunit les morceaux sans style.
  List<Groupe> get parStyle {
    final paquets = <String, List<Morceau>>{};
    for (final m in morceaux) {
      (paquets[styleDe(m) ?? ''] ??= []).add(m);
    }
    final sans = paquets.remove('');
    return [
      for (final e in paquets.entries.toList()..sort((a, b) => b.value.length.compareTo(a.value.length)))
        Groupe(e.key, compter(e.value.length, 'titre'), e.value),
      if (sans != null) Groupe('', compter(sans.length, 'titre'), sans),
    ];
  }

  Groupe albumDe(Morceau m) => albums.firstWhere(
        (a) => a.morceaux.first.cleAlbum == m.cleAlbum,
        orElse: () => Groupe(m.album, m.artiste, [m]),
      );

  Groupe artisteDe(Morceau m) => artistes.firstWhere(
        (a) => a.nom == m.artiste,
        orElse: () => Groupe(m.artiste, '', [m]),
      );

  void _surCarnet() {
    final infos = _versionInfos != _carnet.versionInfos;
    if (infos) _completer();
    if (infos || !setEquals(_masques, _carnet.dossiersMasques)) _ranger();
  }

  void _ranger() {
    _masques = {..._carnet.dossiersMasques};
    morceaux = _tous.where((m) => !_masques.contains(m.dossier)).toList();

    albums = _grouper(morceaux, (m) => m.cleAlbum, (liste) {
      liste.sort((a, b) => a.piste.compareTo(b.piste));
      final artistes = liste.map((m) => m.artiste).toSet();
      return Groupe(liste.first.album, artistes.length == 1 ? artistes.first : 'Plusieurs artistes', liste);
    });
    artistes = _grouper(morceaux, (m) => m.artiste, (l) => Groupe(l.first.artiste, compter(l.length, 'titre'), l));
    final parDossier = _grouper(_tous, (m) => m.dossier, (l) {
      final chemin = l.first.dossier;
      return Groupe(chemin.isEmpty ? 'Mémoire du téléphone' : chemin.split('/').last, chemin, l);
    });
    dossiers = parDossier.where((d) => !_masques.contains(d.detail)).toList();
    dossiersMasques = parDossier.where((d) => _masques.contains(d.detail)).toList();
    notifyListeners();
  }

  static List<Groupe> _grouper(
    List<Morceau> liste,
    Object Function(Morceau) cle,
    Groupe Function(List<Morceau>) creer,
  ) {
    final paquets = <Object, List<Morceau>>{};
    for (final m in liste) {
      (paquets[cle(m)] ??= []).add(m);
    }
    final groupes = paquets.values.map(creer).toList();
    final noms = {for (final g in groupes) g: normaliser(g.nom)};
    return groupes..sort((a, b) => noms[a]!.compareTo(noms[b]!));
  }

  @override
  void dispose() {
    _carnet.removeListener(_surCarnet);
    super.dispose();
  }
}
