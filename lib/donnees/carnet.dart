import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../modeles.dart';

/// Une ligne de l'historique.
class Ecoute {
  const Ecoute({
    required this.cle,
    required this.date,
    required this.titre,
    required this.artiste,
    required this.album,
    required this.duree,
  });

  Ecoute.depuisLigne(Map<String, Object?> l)
      : cle = l['cle']! as String,
        date = DateTime.fromMillisecondsSinceEpoch(l['date']! as int),
        titre = l['titre']! as String,
        artiste = l['artiste']! as String,
        album = l['album']! as String,
        duree = Duration(milliseconds: l['duree']! as int);

  final String cle;
  final DateTime date;
  final String titre;
  final String artiste;
  final String album;
  final Duration duree;
}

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

  final Map<String, InfosMorceau> infos = {};

  /// Style choisi à la main pour un morceau (sa clé) ou trouvé en ligne pour un artiste
  /// (voir `cleArtiste`) ; vide : cherché, rien trouvé.
  final Map<String, String> styles = {};

  /// Augmente à chaque changement de [infos] : évite de tout reclasser pour rien.
  int versionInfos = 0;

  /// Morceaux retirés de la bibliothèque, le dernier en premier. Leurs fichiers sont
  /// toujours là, mais un nouveau scan ne les fait pas revenir.
  final Set<String> retires = {};

  static Future<Carnet> ouvrir() async {
    final base = await openDatabase(
      p.join(await getDatabasesPath(), 'sillon.db'),
      version: 4,
      onUpgrade: (db, avant, _) async {
        if (avant < 2) await _creerV2(db);
        if (avant < 3) await _creerV3(db);
        if (avant < 4) await _creerV4(db);
      },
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
        await _creerV2(db);
        await _creerV3(db);
        await _creerV4(db);
      },
    );
    final carnet = Carnet(base);
    await carnet._lire(base);
    return carnet;
  }

  static Future<void> _creerV2(Database db) async {
    await db.execute('CREATE TABLE infos (cle TEXT PRIMARY KEY, origine TEXT NOT NULL, titre TEXT, '
        'artiste TEXT, album TEXT, annee INTEGER, piste INTEGER, pochette TEXT)');
    await db.execute('CREATE TABLE paroles (cle TEXT PRIMARY KEY, texte TEXT NOT NULL)');
  }

  static Future<void> _creerV3(Database db) =>
      db.execute('CREATE TABLE retires (cle TEXT PRIMARY KEY, date INTEGER NOT NULL)');

  static Future<void> _creerV4(Database db) async {
    await db.execute('CREATE TABLE styles (cle TEXT PRIMARY KEY, style TEXT NOT NULL)');
    // Recalculable : ne fait pas partie de la sauvegarde.
    await db.execute('CREATE TABLE rythmes (cle TEXT PRIMARY KEY, mesure TEXT NOT NULL)');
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
    retires.addAll((await db.query('retires', orderBy: 'date DESC')).map((l) => l['cle']! as String));
    for (final l in await db.query('infos')) {
      infos[l['cle']! as String] = InfosMorceau.depuisLigne(l);
    }
    for (final l in await db.query('styles')) {
      styles[l['cle']! as String] = l['style']! as String;
    }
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

  /// Écoutes entre deux dates, pour le bilan.
  Future<List<Ecoute>> ecoutes(DateTime debut, DateTime fin) async {
    final lignes = await _base?.query(
      'ecoutes',
      where: 'date >= ? AND date < ?',
      whereArgs: [debut.millisecondsSinceEpoch, fin.millisecondsSinceEpoch],
      orderBy: 'date',
    );
    return [for (final l in lignes ?? const <Map<String, Object?>>[]) Ecoute.depuisLigne(l)];
  }

  int nbEcoutes(Morceau m) => _nbEcoutes[m.cle] ?? 0;

  DateTime? derniereEcoute(Morceau m) {
    final d = _derniereEcoute[m.cle];
    return d == null ? null : DateTime.fromMillisecondsSinceEpoch(d);
  }

  // Morceaux retirés

  Future<void> retirer(Set<String> cles) async {
    final avant = {...retires}..removeAll(cles);
    retires
      ..clear()
      ..addAll(cles)
      ..addAll(avant);
    versionInfos++;
    notifyListeners();
    final date = DateTime.now().millisecondsSinceEpoch;
    await _base?.transaction((t) async {
      final lot = t.batch();
      for (final c in cles) {
        lot.insert('retires', {'cle': c, 'date': date}, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await lot.commit(noResult: true);
    });
  }

  Future<void> remettre(Set<String> cles) async {
    retires.removeAll(cles);
    versionInfos++;
    notifyListeners();
    await _base?.transaction((t) async {
      final lot = t.batch();
      for (final c in cles) {
        lot.delete('retires', where: 'cle = ?', whereArgs: [c]);
      }
      await lot.commit(noResult: true);
    });
  }

  // Infos ajoutées et paroles

  Future<void> noterInfos(String cle, InfosMorceau? i) async {
    if (i == null) {
      infos.remove(cle);
    } else {
      infos[cle] = i;
    }
    versionInfos++;
    notifyListeners();
    if (i == null) {
      await _base?.delete('infos', where: 'cle = ?', whereArgs: [cle]);
    } else {
      await _base?.insert('infos', {'cle': cle, ...i.enLigne()}, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  /// null : jamais cherchées ; vide : cherchées, introuvables.
  Future<String?> lireParoles(String cle) async {
    final l = await _base?.query('paroles', where: 'cle = ?', whereArgs: [cle]);
    return l == null || l.isEmpty ? null : l.first['texte']! as String;
  }

  Future<void> noterParoles(String cle, String? texte) async {
    if (texte == null) {
      await _base?.delete('paroles', where: 'cle = ?', whereArgs: [cle]);
    } else {
      await _base?.insert('paroles', {'cle': cle, 'texte': texte}, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  // Styles et rythmes

  /// Range ces clés dans [style] ; null : oublie ce qu'on en savait.
  Future<void> noterStyle(Iterable<String> cles, String? style) async {
    final toutes = cles.toList();
    for (final c in toutes) {
      style == null ? styles.remove(c) : styles[c] = style;
    }
    notifyListeners();
    await _base?.transaction((t) async {
      final lot = t.batch();
      for (final c in toutes) {
        if (style == null) {
          lot.delete('styles', where: 'cle = ?', whereArgs: [c]);
        } else {
          lot.insert('styles', {'cle': c, 'style': style}, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
      await lot.commit(noResult: true);
    });
  }

  /// null : jamais mesuré.
  Future<Object?> lireRythme(String cle) async {
    final l = await _base?.query('rythmes', where: 'cle = ?', whereArgs: [cle]);
    return l == null || l.isEmpty ? null : jsonDecode(l.first['mesure']! as String);
  }

  /// Clés des morceaux déjà mesurés avec cette version du calcul.
  Future<Set<String>> rythmesMesures(int version) async {
    final l = await _base?.query('rythmes', columns: ['cle'], where: 'mesure LIKE ?', whereArgs: ['{"version":$version,%']);
    return {for (final x in l ?? const <Map<String, Object?>>[]) x['cle']! as String};
  }

  Future<Map<String, Object?>> lireRythmes() async => {
        for (final l in await _base?.query('rythmes') ?? const <Map<String, Object?>>[])
          l['cle']! as String: jsonDecode(l['mesure']! as String),
      };

  Future<void> noterRythme(String cle, Object mesure) async {
    await _base?.insert(
      'rythmes',
      {'cle': cle, 'mesure': jsonEncode(mesure)},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // Sauvegarde

  static const _tables = [
    'favoris',
    'playlists',
    'playlist_morceaux',
    'ecoutes',
    'dossiers_masques',
    'infos',
    'paroles',
    'retires',
    'styles',
    'etat',
  ];

  /// Tout le carnet en JSON. Les images ne sont pas comprises.
  Future<String> exporter() async => jsonEncode({
        'sillon': 1,
        for (final t in _tables) t: await _base!.query(t),
      });

  /// Remplace tout le carnet par la sauvegarde. Rien n'est modifié si elle est illisible.
  Future<void> importer(String texte) async {
    final Map<String, dynamic> s;
    try {
      s = jsonDecode(texte) as Map<String, dynamic>;
    } on Object {
      throw const FormatException('fichier illisible');
    }
    if (s['sillon'] != 1) throw const FormatException('pas une sauvegarde de Sillon');
    await _base!.transaction((t) async {
      for (final table in _tables) {
        await t.delete(table);
        for (final l in s[table] as List? ?? const []) {
          final ligne = Map<String, Object?>.from(l as Map);
          // Sur un autre téléphone, les images n'existent pas : elles seront recherchées.
          if (table == 'infos' && !File(ligne['pochette'] as String? ?? '').existsSync()) ligne['pochette'] = null;
          if (table == 'etat' && ligne['nom'] == 'versionPochettes') continue;
          await t.insert(table, ligne);
        }
      }
    });
    favoris.clear();
    playlists.clear();
    dossiersMasques.clear();
    _nbEcoutes.clear();
    _derniereEcoute.clear();
    infos.clear();
    retires.clear();
    styles.clear();
    _etat.clear();
    await _lire(_base);
    versionInfos++;
    notifyListeners();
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
