import 'dart:async';
import 'dart:isolate';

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
  static const _version = 3;

  /// Morceaux dont le tempo reste à mesurer.
  final restants = ValueNotifier<int>(0);
  bool _avance = false;
  List<Morceau> _aMesurer = const [];

  /// null : morceau illisible, trop court ou trop long.
  Future<Rythme?> de(Morceau m) => _lancer(m, urgent: true);

  Future<Rythme?> _lancer(Morceau m, {required bool urgent}) {
    if (_memoire.length > 50) _memoire.clear();
    return _memoire.putIfAbsent(m.cle, () => _mesurer(m, urgent: urgent));
  }

  /// Les mesures déjà faites, sans en lancer de nouvelles.
  Future<List<Rythme?>> connus(List<Morceau> morceaux) async {
    final tous = await _carnet.lireRythmes();
    return [
      for (final m in morceaux)
        switch (tous[m.cle]) {
          {'version': _version, 'rythme': final Map<String, dynamic> r} => Rythme.depuis(r),
          _ => null,
        },
    ];
  }

  /// Mesure tout à l'avance, sans se presser : une transition ne doit pas attendre.
  Future<void> prendreDeLAvance(List<Morceau> morceaux) async {
    _aMesurer = morceaux;
    if (_avance) return;
    _avance = true;
    var service = false, mesures = 0;
    try {
      final faits = await _carnet.rythmesMesures(_version);
      while (true) {
        final reste = _aMesurer.where((m) => !faits.contains(m.cle)).toList();
        restants.value = reste.length;
        if (reste.isEmpty) return;
        // Un ou deux nouveaux morceaux : c'est fait avant qu'Android ne fige l'appli.
        if (service || reste.length > 2) {
          service = true;
          await _signaler(mesures, mesures + reste.length);
        }
        await _lancer(reste.first, urgent: false);
        faits.add(reste.first.cle);
        mesures++;
      }
    } finally {
      _avance = false;
      if (service) await _signaler(0, 0);
    }
  }

  Future<void> _signaler(int faits, int total) async {
    try {
      await _android.mesure(faits, total);
    } on Exception catch (e) {
      // Sans service, les mesures avancent quand même tant que l'appli est active.
      debugPrint('Mesure en arrière-plan impossible : $e');
    }
  }

  Future<Rythme?> _mesurer(Morceau m, {required bool urgent}) async {
    try {
      final garde = await _carnet.lireRythme(m.cle);
      if (garde is Map && garde['version'] == _version) {
        final r = garde['rythme'];
        return r is Map ? Rythme.depuis(r.cast()) : null;
      }
      // Un mix d'une heure prendrait trop de temps à décoder.
      final brut = m.duree > const Duration(minutes: 15) ? null : await _android.rythme(m.id, urgent: urgent);
      final r = brut == null ? null : await _calculer(brut);
      await _carnet.noterRythme(m.cle, {'version': _version, 'rythme': r?.enJson()});
      debugPrint(r == null
          ? 'Rythme : aucun (${m.titre})'
          : 'Rythme : ${r.entree.bpm.toStringAsFixed(2)} (${r.entree.force.toStringAsFixed(2)}) puis '
              '${r.sortie.bpm.toStringAsFixed(2)} (${r.sortie.force.toStringAsFixed(2)}), '
              '${r.tonalite?.nom ?? 'sans tonalité'}, blocs ${r.entree.phrase} et ${r.sortie.phrase}, '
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
    final hauteurs = [...brut['hauteurs']! as Float32List];
    return Isolate.run(() => analyser(cadence, attaques, graves, volumes, hauteurs));
  }
}
