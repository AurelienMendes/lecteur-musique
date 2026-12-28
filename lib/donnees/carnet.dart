import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../modeles.dart';

/// Tout ce que l'utilisateur ajoute à sa musique : favoris, playlists, écoutes,
/// dossiers masqués. Gardé dans une base SQLite sur le téléphone, et en mémoire
/// pour l'affichage.
class Carnet extends ChangeNotifier {
  Carnet(this._base);

  final Database? _base;

  /// Du plus récent au plus ancien.
  final List<String> favoris = [];
  final List<Playlist> playlists = [];
  final Set<String> dossiersMasques = {};
  final Map<String, int> _nbEcoutes = {};
  final Map<String, int> _derniereEcoute = {};
  final Map<String, String> _etat = {};

  static Future<Carnet> ouvrir() async {
    final base = await openDatabase(
      p.join(await getDatabasesPath(), 'sillon.db'),
      version: 1,
      onCreate: (db, _) async {
        final lot = db.batch()
          ..execute('CREATE TABLE favoris (cle TEXT PRIMARY KEY, date INTEGER NOT NULL)')
          ..execute('CREATE TABLE playlists (id INTEGER PRIMARY KEY AUTOINCREMENT, nom TEXT NOT NULL)')
          ..execute('CREATE TABLE playlist_morceaux (playlist INTEGER NOT NULL, rang INTEGER NOT NULL, '
              'cle TEXT NOT NULL, PRIMARY KEY (playlist, rang))')
          // Une ligne par écoute : servira au bilan mensuel.
          ..execute('CREATE TABLE ecoutes (id INTEGER PRIMARY KEY AUTOINCREMENT, cle TEXT NOT NULL, '
              'date INTEGER NOT NULL, titre TEXT NOT NULL, artiste TEXT NOT NULL, album TEXT NOT NULL, '
              'duree INTEGER NOT NULL)')
          ..execute('CREATE INDEX ecoutes_cle ON ecoutes (cle)')
          ..execute('CREATE TABLE dossiers_masques (chemin TEXT PRIMARY KEY)')
          ..execute('CREATE TABLE etat (nom TEXT PRIMARY KEY, valeur TEXT NOT NULL)');
        await lot.commit(noResult: true);
      },
    );
    final carnet = Carnet(base);
    await carnet._lire(base);
    return carnet;
  }

  Future<void> _lire(Database db) async {
    favoris.addAll((await db.query('favoris', orderBy: 'date DESC')).map((l) => l['cle']! as String));
    for (final l in await db.query('playlists', orderBy: 'id')) {
      playlists.add(Playlist(l['id']! as int, l['nom']! as String, []));
    }
    final parId = {for (final pl in playlists) pl.id: pl};
    for (final l in await db.query('playlist_morceaux', orderBy: 'playlist, rang')) {
      parId[l['playlist']]?.cles.add(l['cle']! as String);
    }
    for (final l in await db.rawQuery('SELECT cle, COUNT(*) AS n, MAX(date) AS d FROM ecoutes GROUP BY cle')) {
      _nbEcoutes[l['cle']! as String] = l['n']! as int;
      _derniereEcoute[l['cle']! as String] = l['d']! as int;
    }
    dossiersMasques.addAll((await db.query('dossiers_masques')).map((l) => l['chemin']! as String));
    for (final l in await db.query('etat')) {
      _etat[l['nom']! as String] = l['valeur']! as String;
    }
  }

  // Favoris

  bool estFavori(Morceau m) => favoris.contains(m.cle);

  Future<void> basculerFavori(Morceau m) async {
    final retire = favoris.remove(m.cle);
    if (!retire) favoris.insert(0, m.cle);
    notifyListeners();
    if (retire) {
      await _base?.delete('favoris', where: 'cle = ?', whereArgs: [m.cle]);
    } else {
      await _base?.insert('favoris', {'cle': m.cle, 'date': DateTime.now().millisecondsSinceEpoch});
    }
  }

  // Playlists

  Future<Playlist> creerPlaylist(String nom) async {
    final id = await _base?.insert('playlists', {'nom': nom}) ?? playlists.length + 1;
    final playlist = Playlist(id, nom, []);
    playlists.add(playlist);
    notifyListeners();
    return playlist;
  }

  Future<void> renommerPlaylist(Playlist pl, String nom) async {
    pl.nom = nom;
    notifyListeners();
    await _base?.update('playlists', {'nom': nom}, where: 'id = ?', whereArgs: [pl.id]);
  }

  Future<void> supprimerPlaylist(Playlist pl) async {
    playlists.remove(pl);
    notifyListeners();
    await _base?.transaction((t) async {
      await t.delete('playlist_morceaux', where: 'playlist = ?', whereArgs: [pl.id]);
      await t.delete('playlists', where: 'id = ?', whereArgs: [pl.id]);
    });
  }

  /// Ajoute les morceaux absents de la playlist ; renvoie combien l'ont été.
  Future<int> ajouterAPlaylist(Playlist pl, List<Morceau> morceaux) async {
    final presents = pl.cles.toSet();
    final nouveaux = [
      for (final m in morceaux)
        if (presents.add(m.cle)) m.cle,
    ];
    pl.cles.addAll(nouveaux);
    await _enregistrerContenu(pl);
    return nouveaux.length;
  }

  Future<void> retirerDePlaylist(Playlist pl, Set<String> cles) async {
    pl.cles.removeWhere(cles.contains);
    await _enregistrerContenu(pl);
  }

  /// Place [cle] juste avant [avant], ou à la fin. Les morceaux absents du
  /// téléphone ne sont pas affichés mais gardent leur place.
  Future<void> deplacerDansPlaylist(Playlist pl, String cle, String? avant) async {
    pl.cles.remove(cle);
    final i = avant == null ? -1 : pl.cles.indexOf(avant);
    pl.cles.insert(i < 0 ? pl.cles.length : i, cle);
    await _enregistrerContenu(pl);
  }

  Future<void> _enregistrerContenu(Playlist pl) async {
    notifyListeners();
    final cles = [...pl.cles];
    await _base?.transaction((t) async {
      final lot = t.batch()..delete('playlist_morceaux', where: 'playlist = ?', whereArgs: [pl.id]);
      for (var i = 0; i < cles.length; i++) {
        lot.insert('playlist_morceaux', {'playlist': pl.id, 'rang': i, 'cle': cles[i]});
      }
      await lot.commit(noResult: true);
    });
  }

  // Écoutes

  List<String> get recents =>
      (_derniereEcoute.keys.toList()..sort((a, b) => _derniereEcoute[b]!.compareTo(_derniereEcoute[a]!)))
          .take(100)
          .toList();

  List<String> get plusEcoutes =>
      (_nbEcoutes.keys.toList()..sort((a, b) => _nbEcoutes[b]!.compareTo(_nbEcoutes[a]!))).take(100).toList();

  Future<void> noterEcoute(Morceau m) async {
    final date = DateTime.now().millisecondsSinceEpoch;
    _nbEcoutes[m.cle] = (_nbEcoutes[m.cle] ?? 0) + 1;
    _derniereEcoute[m.cle] = date;
    notifyListeners();
    await _base?.insert('ecoutes', {
      'cle': m.cle,
      'date': date,
      'titre': m.titre,
      'artiste': m.artiste,
      'album': m.album,
      'duree': m.duree.inMilliseconds,
    });
  }

  // Dossiers masqués

  Future<void> masquer(String chemin, {required bool masque}) async {
    masque ? dossiersMasques.add(chemin) : dossiersMasques.remove(chemin);
    notifyListeners();
    if (masque) {
      await _base?.insert(
        'dossiers_masques',
        {'chemin': chemin},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    } else {
      await _base?.delete('dossiers_masques', where: 'chemin = ?', whereArgs: [chemin]);
    }
  }

  // Petites valeurs (file en cours, tri…), sans prévenir l'affichage.

  Object? lireEtat(String nom) {
    final v = _etat[nom];
    return v == null ? null : jsonDecode(v);
  }

  Future<void> ecrireEtat(String nom, Object? valeur) async {
    final v = _etat[nom] = jsonEncode(valeur);
    await _base?.insert('etat', {'nom': nom, 'valeur': v}, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
