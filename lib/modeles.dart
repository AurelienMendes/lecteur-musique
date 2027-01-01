/// Un fichier audio du téléphone.
class Morceau {
  const Morceau({
    required this.id,
    required this.titre,
    required this.artiste,
    required this.album,
    required this.albumId,
    required this.duree,
    required this.fichier,
    required this.taille,
    required this.dossier,
    required this.ajoute,
    this.piste = 0,
    this.annee = 0,
    this.pochette,
    this.albumRenseigne = false,
    this.genre,
  });

  factory Morceau.depuisAndroid(Map<Object?, Object?> m) {
    final fichier = m['fichier'] as String? ?? '';
    return Morceau(
      id: m['id']! as int,
      titre: _propre(m['titre']) ?? fichier,
      artiste: _propre(m['artiste']) ?? artisteInconnu,
      album: _propre(m['album']) ?? albumInconnu,
      albumId: m['albumId'] as int? ?? 0,
      duree: Duration(milliseconds: m['duree'] as int? ?? 0),
      piste: m['piste'] as int? ?? 0,
      annee: m['annee'] as int? ?? 0,
      fichier: fichier,
      taille: m['taille'] as int? ?? 0,
      ajoute: DateTime.fromMillisecondsSinceEpoch((m['ajoute'] as int? ?? 0) * 1000),
      dossier: _sansBarre(m['dossier'] as String? ?? ''),
      genre: _propre(m['genre']),
    );
  }

  static const artisteInconnu = 'Artiste inconnu';
  static const albumInconnu = 'Album inconnu';

  final int id;
  final String titre;
  final String artiste;
  final String album;
  final int albumId;
  final Duration duree;

  /// Numéro de piste ; Android ajoute 1000 par disque (2003 : disque 2, piste 3).
  final int piste;
  final int annee;
  final String fichier;
  final int taille;

  /// Chemin du dossier, par exemple « Music/Jazz ».
  final String dossier;
  final DateTime ajoute;

  /// Image choisie ou trouvée en ligne ; null : celle du fichier.
  final String? pochette;

  /// L'album vient de l'utilisateur ou du web, pas du fichier.
  final bool albumRenseigne;

  /// Genre écrit dans le fichier, tel quel.
  final String? genre;

  /// Ce qui réunit les morceaux d'un même album.
  Object get cleAlbum => albumRenseigne ? normaliser(album) : albumId;

  /// Le même morceau, avec les infos ajoutées par-dessus celles du fichier.
  Morceau avec(InfosMorceau? i) => i == null
      ? this
      : Morceau(
          id: id,
          titre: i.titre ?? titre,
          artiste: i.artiste ?? artiste,
          album: i.album ?? album,
          albumId: albumId,
          duree: duree,
          piste: i.piste ?? piste,
          annee: i.annee ?? annee,
          fichier: fichier,
          taille: taille,
          dossier: dossier,
          ajoute: ajoute,
          pochette: i.pochette,
          albumRenseigne: i.album != null,
          genre: genre,
        );

  /// Identité du fichier pour les playlists, les favoris et l'historique. Elle ne
  /// contient pas le dossier : un morceau déplacé garde tout.
  String get cle => '$taille:$fichier';

  Uri get uri => Uri.parse('content://media/external/audio/media/$id');

  /// Android met « `<unknown>` » quand le fichier n'est pas renseigné.
  static String? _propre(Object? v) {
    final s = (v as String?)?.trim();
    return s == null || s.isEmpty || s == '<unknown>' ? null : s;
  }

  static String _sansBarre(String s) => s.endsWith('/') ? s.substring(0, s.length - 1) : s;
}

/// Infos gardées dans l'appli, sans toucher au fichier. Un champ null laisse voir
/// celui du fichier.
class InfosMorceau {
  const InfosMorceau({
    required this.origine,
    this.titre,
    this.artiste,
    this.album,
    this.annee,
    this.piste,
    this.pochette,
  });

  final OrigineInfos origine;
  final String? titre;
  final String? artiste;
  final String? album;
  final int? annee;
  final int? piste;

  /// Chemin de l'image.
  final String? pochette;

  InfosMorceau avecPochette(String? chemin) => InfosMorceau(
        origine: origine,
        titre: titre,
        artiste: artiste,
        album: album,
        annee: annee,
        piste: piste,
        pochette: chemin,
      );

  Map<String, Object?> enLigne() => {
        'origine': origine.name,
        'titre': titre,
        'artiste': artiste,
        'album': album,
        'annee': annee,
        'piste': piste,
        'pochette': pochette,
      };

  static InfosMorceau depuisLigne(Map<String, Object?> l) => InfosMorceau(
        origine: OrigineInfos.values.asNameMap()[l['origine']] ?? OrigineInfos.manuel,
        titre: l['titre'] as String?,
        artiste: l['artiste'] as String?,
        album: l['album'] as String?,
        annee: l['annee'] as int?,
        piste: l['piste'] as int?,
        pochette: l['pochette'] as String?,
      );
}

enum OrigineInfos {
  /// Trouvées en ligne, correspondance sûre.
  web,

  /// Plusieurs réponses possibles : à l'utilisateur de choisir.
  aVerifier,

  /// Cherché, rien trouvé.
  rien,

  /// Saisies ou choisies par l'utilisateur : jamais remplacées automatiquement.
  manuel,
}

/// Album, artiste ou dossier : un nom et ses morceaux.
class Groupe {
  const Groupe(this.nom, this.detail, this.morceaux);

  final String nom;
  final String detail;
  final List<Morceau> morceaux;
}

class Playlist {
  Playlist(this.id, this.nom, this.cles);

  final int id;
  String nom;
  final List<String> cles;
}

enum Tri {
  titre('Titre'),
  artiste('Artiste'),
  ajout('Ajout récent'),
  duree('Durée');

  const Tri(this.nom);
  final String nom;
}

const _accents = {
  'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'ã': 'a', 'å': 'a', //
  'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', //
  'î': 'i', 'ï': 'i', 'í': 'i', 'ì': 'i', 'ñ': 'n', //
  'ô': 'o', 'ö': 'o', 'ó': 'o', 'ò': 'o', 'õ': 'o', 'ø': 'o', //
  'û': 'u', 'ü': 'u', 'ù': 'u', 'ú': 'u', 'ÿ': 'y', 'œ': 'oe', 'æ': 'ae', '’': "'",
};

/// Minuscules sans accents, pour chercher et trier.
String normaliser(String s) => s.toLowerCase().split('').map((c) => _accents[c] ?? c).join();

/// Morceaux dont le titre, l'artiste ou l'album contiennent tous les mots cherchés.
List<Morceau> chercher(List<Morceau> liste, String texte) {
  final mots = normaliser(texte).split(' ').where((m) => m.isNotEmpty).toList();
  if (mots.isEmpty) return const [];
  return liste.where((m) {
    final cible = normaliser('${m.titre} ${m.artiste} ${m.album}');
    return mots.every(cible.contains);
  }).toList();
}

List<Morceau> trier(List<Morceau> liste, Tri tri) {
  if (tri == Tri.ajout) return [...liste]..sort((a, b) => b.ajoute.compareTo(a.ajoute));
  if (tri == Tri.duree) return [...liste]..sort((a, b) => a.duree.compareTo(b.duree));
  // Clés calculées une seule fois : sur des milliers de titres, ça compte.
  final cles = {
    for (final m in liste)
      m: tri == Tri.titre ? normaliser(m.titre) : '${normaliser(m.artiste)}\u0000${normaliser(m.titre)}',
  };
  return [...liste]..sort((a, b) => cles[a]!.compareTo(cles[b]!));
}

String formatDuree(Duration d) {
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  if (d.inHours == 0) return '${d.inMinutes}:$s';
  return '${d.inHours}:${(d.inMinutes % 60).toString().padLeft(2, '0')}:$s';
}

String compter(int n, String mot) => n > 1 ? '$n ${mot}s' : '$n $mot';
