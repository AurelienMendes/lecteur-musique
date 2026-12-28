import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../modeles.dart';
import 'carnet.dart';
import 'mediatheque.dart';

enum EtatBibliotheque { chargement, aAutoriser, prete }

/// Les morceaux du téléphone, rangés par album, artiste et dossier.
class Bibliotheque extends ChangeNotifier {
  Bibliotheque(this.mediatheque, this._carnet) {
    _carnet.addListener(_surCarnet);
  }

  final Mediatheque mediatheque;
  final Carnet _carnet;

  EtatBibliotheque etat = EtatBibliotheque.chargement;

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

  Future<void> actualiser() async {
    try {
      if (!await mediatheque.autorise()) {
        etat = EtatBibliotheque.aAutoriser;
      } else {
        charger(await mediatheque.morceaux());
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
    final ok = await mediatheque.demander();
    if (ok) await actualiser();
    return ok;
  }

  @visibleForTesting
  void charger(List<Morceau> liste) {
    _tous = trier(liste, Tri.titre);
    _parCle = {for (final m in _tous) m.cle: m};
    etat = EtatBibliotheque.prete;
    _ranger();
  }

  /// Retrouve les morceaux encore présents sur le téléphone, dans l'ordre donné.
  List<Morceau> retrouver(Iterable<String> cles) => [for (final c in cles) ?_parCle[c]];

  Groupe albumDe(Morceau m) => albums.firstWhere(
        (a) => a.morceaux.first.albumId == m.albumId,
        orElse: () => Groupe(m.album, m.artiste, [m]),
      );

  Groupe artisteDe(Morceau m) => artistes.firstWhere(
        (a) => a.nom == m.artiste,
        orElse: () => Groupe(m.artiste, '', [m]),
      );

  void _surCarnet() {
    if (!setEquals(_masques, _carnet.dossiersMasques)) _ranger();
  }

  void _ranger() {
    _masques = {..._carnet.dossiersMasques};
    morceaux = _tous.where((m) => !_masques.contains(m.dossier)).toList();

    albums = _grouper(morceaux, (m) => m.albumId, (liste) {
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
