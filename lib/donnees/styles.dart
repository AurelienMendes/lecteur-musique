import '../modeles.dart';
import 'identification.dart';

/// Les styles proposés, avec les mots qui y mènent. Les bases en ligne et les fichiers
/// contiennent des centaines de genres libres : on les ramène à une poignée.
const _mots = <String, String>{
  'Zouk et kompa': r'zouk\w*|kompa|compas|konpa|cadence(?: lypso| rampa)?|biguine|gwo ?ka|bouyon|kizomba|antill\w+|french caribbean',
  'Latino': r'latin[oa]?|reggaeton|regueton|salsa|bachata|merengue|cumbia|dembow|mambo|bolero|tango|vallenato|'
      r'sertanejo|forro|samba|bossa(?: nova)?|mpb|baile funk|urbano|urban latin',
  'Afro': r'afro\w*|amapiano|highlife|coupe decale|ndombolo|soukous|rumba congolaise|congolese rumba|mbalax|makossa|'
      r'azonto|gqom|african|bongo flava|naija|world africa',
  'Reggae et dancehall': r'reggae|dancehall|ragga\w*|dub|ska|rocksteady|lovers rock|soca',
  'Gospel': r'gospel|worship|christian',
  'Musiques de film': r'soundtracks?|film score|bande originale|musique de film|ost|score',
  'Rap': r'rap|hip ?hop|trap|drill|boom bap|grime|g funk',
  'R&B et soul': r'r and b|r n b|rnb|rhythm and blues|soul|motown|new jack swing',
  'Funk et disco': r'funk|disco|boogie',
  'Électro': r'electro\w*|house|techno|trance|edm|dance|dubstep|drum and bass|drum n bass|dnb|jungle|hardstyle|'
      r'garage|ambient|downtempo|trip ?hop|club|synthwave|eurodance',
  'Metal': r'\w*metal|\w*metalcore|grindcore|deathcore',
  'Rock': r'rock|\w*punk|grunge|new wave|britpop|shoegaze',
  'Jazz et blues': r'jazz|blues|swing|bebop|big band',
  'Classique': r'classical|classique|baroque|opera|orchestral|symphon\w+|chamber music',
  'Country et folk': r'country|folk|bluegrass|americana|singer songwriter',
  'Chanson française': r'chansons?|variete\w*|nouvelle scene francaise',
  'Pop': r'\w*pop|schlager',
};

final _motifs = {
  for (final MapEntry(:key, :value) in _mots.entries) key: RegExp('\\b(?:$value)\\b'),
};

/// Dans « latin jazz » ou « afro house », c'est l'origine qui compte ; dans « pop rap » ou
/// « dance pop », c'est le dernier mot.
const _origines = 6;

final List<String> styles = [..._mots.keys]..sort((a, b) => normaliser(a).compareTo(normaliser(b)));

final _connus = <String, String?>{};

/// Le style d'un genre écrit librement ; null s'il ne veut rien dire (« Music », « Other »).
String? styleDuGenre(String? genre) {
  if (genre == null) return null;
  return _connus.putIfAbsent(genre, () {
    // « Rap/Hip-Hop; Zouk » : le premier qui parle.
    for (final g in genre.split(RegExp(r'[;,/|]'))) {
      final s = _style(simplifier(g));
      if (s != null) return s;
    }
    return null;
  });
}

String? _style(String genre) {
  if (genre.contains('african american')) return null;
  String? trouve;
  var fin = -1;
  for (final (i, MapEntry(:key, :value)) in _motifs.entries.indexed) {
    for (final m in value.allMatches(genre)) {
      if (i < _origines) return key;
      if (m.end > fin) (trouve, fin) = (key, m.end);
    }
  }
  return trouve;
}

/// Le style qui rassemble le plus de votes. « Pop » est donné à presque tout le monde : il
/// compte moitié moins.
String? styleDesVotes(Iterable<(String, int)> votes) {
  final points = <String, double>{};
  for (final (genre, n) in votes) {
    final s = _style(simplifier(genre));
    if (s == null || n < 0) continue;
    final poids = n + .5;
    points[s] = (points[s] ?? 0) + (s == 'Pop' ? poids / 2 : poids);
  }
  if (points.isEmpty) return null;
  return points.keys.reduce((a, b) => points[b]! > points[a]! ? b : a);
}

/// Sous quelle clé garder le style d'un artiste. Les invités ne comptent pas.
String cleArtiste(String artiste) => 'artiste:${simplifier(nettoyerArtiste(artiste))}';

/// Le style d'un artiste d'après la réponse de MusicBrainz. Les homonymes sont écartés :
/// seul le premier artiste qui porte vraiment ce nom compte.
String? lireStyleMusicBrainz(Object? json, String artiste) {
  final liste = json is Map ? json['artists'] : null;
  if (liste is! List) return null;
  for (final a in liste.whereType<Map<String, dynamic>>()) {
    final noms = [
      a['name'],
      for (final x in a['aliases'] as List? ?? const [])
        if (x is Map) x['name'],
    ].whereType<String>();
    if (!noms.any((n) => ressemblance(artiste, n) >= .85)) continue;
    return styleDesVotes([
      for (final t in a['tags'] as List? ?? const [])
        if (t is Map && t['name'] is String) (t['name'] as String, t['count'] is int ? t['count'] as int : 1),
    ]);
  }
  return null;
}

/// Le style d'après la fiche d'un morceau chez TheAudioDB.
String? lireStyleAudioDb(Object? json) {
  final fiche = json is Map ? (json['track'] as List?)?.firstOrNull : null;
  if (fiche is! Map) return null;
  return styleDuGenre(fiche['strGenre'] as String?) ?? styleDuGenre(fiche['strStyle'] as String?);
}
