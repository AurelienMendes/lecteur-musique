import 'package:flutter/services.dart';

import '../modeles.dart';

/// Tout ce qu'on demande à Android (code : packages/sillon_android).
class Android {
  static const _canal = MethodChannel('sillon/android');

  // Du plus ancien au plus récemment utilisé.
  final _pochettes = <(int, int), Future<Uint8List?>>{};

  Future<bool> autorise() async => await _canal.invokeMethod<bool>('autorise') ?? false;

  Future<bool> demander() async => await _canal.invokeMethod<bool>('demander') ?? false;

  /// Ouvre la fiche de l'application dans les paramètres d'Android.
  Future<void> ouvrirReglages() => _canal.invokeMethod<void>('reglages');

  Future<List<Morceau>> morceaux() async {
    final brut = await _canal.invokeListMethod<Map<Object?, Object?>>('morceaux') ?? const [];
    return brut.map(Morceau.depuisAndroid).toList();
  }

  /// Pochette rangée dans le fichier, gardée en mémoire (les 400 dernières).
  Future<Uint8List?> pochette(int id, int taille) {
    final cle = (id, taille);
    final connue = _pochettes.remove(cle);
    final image = connue ??
        _canal
            .invokeMethod<Uint8List>('pochette', {'id': id, 'taille': taille})
            .catchError((Object _) => null);
    _pochettes[cle] = image;
    if (_pochettes.length > 400) _pochettes.remove(_pochettes.keys.first);
    return image;
  }

  void oublierPochettes() => _pochettes.clear();

  Future<void> effets(Map<String, Object> reglages) => _canal.invokeMethod<void>('effets', reglages);

  /// Ne laisse passer qu'une [part] des basses, de 0 à 1. Renvoie le gain obtenu, en dB ;
  /// null si le téléphone n'a pas l'effet.
  Future<double?> basses(int session, double part) =>
      _canal.invokeMethod<double>('basses', {'session': session, 'part': part});

  /// Le lecteur a fermé cette session audio.
  Future<void> libererEffets(int session) => _canal.invokeMethod<void>('libererEffets', {'session': session});

  /// Mesures du son d'un morceau, pour en trouver le tempo ; null s'il est illisible.
  /// [urgent] : passe devant les mesures faites d'avance.
  Future<Map<String, Object?>?> rythme(int id, {required bool urgent}) =>
      _canal.invokeMapMethod<String, Object?>('rythme', {'id': id, 'urgent': urgent});

  /// Avancement des mesures, pour qu'Android laisse l'appli travailler en arrière-plan ;
  /// [total] à 0 : fini.
  Future<void> mesure(int faits, int total) =>
      _canal.invokeMethod<void>('mesure', {'faits': faits, 'total': total});

  /// Appelle [suite] quand un fichier audio arrive sur le téléphone ou en part.
  void surChangement(Future<void> Function() suite) => _canal.setMethodCallHandler((appel) async {
        if (appel.method == 'change') await suite();
      });

  Future<void> widget({String? titre, String? artiste, required bool joue, Uint8List? pochette}) =>
      _canal.invokeMethod<void>('widget', {
        'titre': titre,
        'artiste': artiste,
        'joue': joue,
        'pochette': pochette,
      });

  Future<void> partager(List<Morceau> morceaux) =>
      _canal.invokeMethod<void>('partager', {'ids': [for (final m in morceaux) m.id]});

  Future<void> partagerImage(Uint8List png) => _canal.invokeMethod<void>('partagerImage', {'image': png});

  /// false : Android vient d'ouvrir l'écran où donner l'accord, il faut recommencer.
  Future<bool> sonnerie(Morceau m) async => await _canal.invokeMethod<bool>('sonnerie', {'id': m.id}) ?? false;

  /// L'utilisateur choisit où enregistrer ; false s'il renonce.
  Future<bool> exporter(String nom, String texte) async =>
      await _canal.invokeMethod<bool>('exporter', {'nom': nom, 'texte': texte}) ?? false;

  /// Contenu du fichier choisi, ou null.
  Future<String?> importer() => _canal.invokeMethod<String>('importer');

  /// Chemin d'une copie privée de l'image choisie, ou null.
  Future<String?> choisirImage() => _canal.invokeMethod<String>('choisirImage');
}
