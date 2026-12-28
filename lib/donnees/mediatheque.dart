import 'package:flutter/services.dart';

import '../modeles.dart';

/// Accès aux fichiers audio du téléphone (code Android : Mediatheque.kt).
class Mediatheque {
  static const _canal = MethodChannel('sillon/mediatheque');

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

  /// Pochette du morceau, gardée en mémoire (les 400 dernières).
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
}
