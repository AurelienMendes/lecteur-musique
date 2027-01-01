import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../lecture/rythme.dart';
import '../modeles.dart';
import 'android.dart';
import 'carnet.dart';

/// Le rythme des morceaux, mesuré quand on en a besoin puis gardé.
class Rythmes {
  Rythmes(this._android, this._carnet);

  final Android _android;
  final Carnet _carnet;
  final _memoire = <String, Future<Rythme?>>{};

  /// À augmenter quand le calcul change : les anciennes mesures sont refaites.
  static const _version = 1;

  /// null : morceau illisible, trop court ou trop long.
  Future<Rythme?> de(Morceau m) {
    if (_memoire.length > 50) _memoire.clear();
    return _memoire.putIfAbsent(m.cle, () => _mesurer(m));
  }

  Future<Rythme?> _mesurer(Morceau m) async {
    try {
      final garde = await _carnet.lireRythme(m.cle);
      if (garde is Map && garde['version'] == _version) {
        final r = garde['rythme'];
        return r is Map ? Rythme.depuis(r.cast()) : null;
      }
      // Un mix d'une heure prendrait trop de temps à décoder.
      final brut = m.duree > const Duration(minutes: 15) ? null : await _android.rythme(m.id);
      final r = brut == null ? null : await _calculer(brut);
      await _carnet.noterRythme(m.cle, {'version': _version, 'rythme': r?.enJson()});
      debugPrint(r == null
          ? 'Rythme : aucun (${m.titre})'
          : 'Rythme : ${r.entree.bpm.toStringAsFixed(2)} (${r.entree.force.toStringAsFixed(2)}) puis '
              '${r.sortie.bpm.toStringAsFixed(2)} (${r.sortie.force.toStringAsFixed(2)}), '
              'son de ${r.debutSon.toStringAsFixed(2)} à ${r.finSon.toStringAsFixed(2)} s (${m.titre})');
      return r;
    } on Exception catch (e) {
      debugPrint('Rythme impossible : $e');
      return null;
    }
  }

  static Future<Rythme?> _calculer(Map<String, Object?> brut) {
    final cadence = brut['cadence']! as double;
    final attaques = brut['attaques']! as Float32List;
    final graves = brut['graves']! as Float32List;
    final volumes = brut['volumes']! as Float32List;
    return Isolate.run(() => analyser(cadence, attaques, graves, volumes));
  }
}
