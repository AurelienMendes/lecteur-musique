import '../modeles.dart';
import 'identification.dart';

/// Les styles proposés, avec les mots qui y mènent. Les bases en ligne et les fichiers
/// contiennent des centaines de genres libres : on les ramène à une poignée.
const _mots = <String, String>{
  'Enfants': r'children\w*|kids?|comptines?|nursery rhymes?|enfant\w*|lullab\w+|berceuses?',
  'Zouk et kompa': r'zouk\w*|kompa|compas|konpa|cadence(?: lypso| rampa)?|biguine|gwo ?ka|bouyon|kizomba|antill\w+|french caribbean',
  'Latino': r'latin[oa]?|reggaeton|regueton|salsa|bachata|descarga|timba|guaracha|son cubano|merengue|cumbia|dembow|mambo|bolero|tango|vallenato|'
      r'sertanejo|forro|samba|bossa(?: nova)?|mpb|baile funk|urbano|urban latin',
  'Afro': r'afro\w*|amapiano|highlife|coupe decale|ndombolo|soukous|rumba congolaise|congolese rumba|mbalax|makossa|'
      r'azonto|gqom|african|bongo flava|naija|world africa',
  'Reggae et dancehall': r'reggae|dancehall|ragga\w*|dub|ska|rocksteady|lovers rock|soca',
  'Gospel': r'gospel|worship|christian',
  'Musiques de film': r'soundtracks?|film score|bande originale|musique de film|ost|score',
  'Rap': r'rap|rappeu\w+|rappers?|hip ?hop|trap|drill|boom bap|grime|g funk',
  'R&B et soul': r'r and b|r n b|rnb|rhythm and blues|soul|motown|new jack swing',
  'Funk et disco': r'funk|disco|boogie',
  'Électro': r'electro\w*|house|techno|trance|edm|dance|dubstep|drum and bass|drum n bass|dnb|jungle|hardstyle|'
      r'garage|ambient|downtempo|trip ?hop|club|synthwave|eurodance',
  'Metal': r'\w*metal|\w*metalcore|grindcore|deathcore',
  'Rock': r'rock|\w*punk|grunge|new wave|britpop|shoegaze',
  'Jazz et blues': r'jazz|blues|swing|bebop|big band',
  'Classique': r'classical|classique|baroque|opera|orchestral|symphon\w+|chamber music',
  'Country et folk': r'country|folk|bluegrass|americana|singer songwriter',
  'Chanson française': r'chansons?|variete\w*|variety|nouvelle scene francaise',
  'Pop': r'\w*pop|schlager',
};

final _motifs = {
  for (final MapEntry(:key, :value) in _mots.entries) key: RegExp('\\b(?:$value)\\b'),
};

/// Dans « latin jazz » ou « afro house », c'est l'origine qui compte ; dans « pop rap » ou
/// « dance pop », c'est le dernier mot.
const _origines = 7;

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

/// Ce que le nom d'un morceau dit à coup sûr : dessins animés et comptines. Passe avant le
/// genre du fichier, souvent « Soundtrack » ou « Pop » pour ces chansons.
String? styleEvident(Morceau m) {
  final nom = simplifier('${m.fichier} ${m.titre} ${m.album} ${m.artiste} ${m.dossier}');
  if (_enfance.hasMatch(nom) || _artistesEnfants.hasMatch(simplifier(m.artiste))) return 'Enfants';
  // « Coco » ou « Frozen » sont aussi des mots ordinaires : il faut que ce soit l'album ou
  // une provenance.
  final origine = simplifier(m.album);
  if (RegExp('^(?:$_filmsCourts)\\b').hasMatch(origine) ||
      RegExp('\\b(?:from|extrait|film|bof?|ost)\\b.*\\b(?:$_filmsCourts)\\b').hasMatch(nom)) {
    return 'Enfants';
  }
  return null;
}

final _enfance = RegExp(
  r'\b(?:disney\w*|pixar|comptines?|berceuses?|nursery rhymes?|dessins? animes?|generiques? (?:tv|dessin\w*)|'
  r'(?:chansons?|musiques?) (?:pour )?(?:les )?(?:d ?)?enfants?|'
  r'(?:la )?reine des neiges|roi lion|lion king|petite sirene|little mermaid|livre de la jungle|jungle book|'
  r'belle et la bete|beauty and the beast|toy story|princesse et la grenouille|aristochats|cendrillon|'
  r'blanche neige|101 dalmatiens|pat patrouille|paw patrol|peppa pig|miraculous|winnie l ourson|'
  r'au clair de la lune|frere jacques|une souris verte|ainsi font font|sur le pont d ?avignon|'
  r'promenons nous dans les bois|il etait un petit navire|bateau sur l ?eau|meunier tu dors|baby shark|bebe requin|'
  r'petits poissons dans l ?eau|savez vous planter les choux|un elephant qui se balanc\w+|a la claire fontaine|'
  r'liberee? delivree?|hakuna matata|ce reve bleu|sous l ?ocean|il en faut peu pour etre heureux|'
  r'je voudrais deja etre roi|tout le monde veut devenir un cat)\b',
);
final _artistesEnfants = RegExp(
  r'^(?:henri des|chantal goya|dorothee|les titounis|titounis|pinkfong|cocomelon|bebe lilly|ilona mitrecey|'
  r'anny versini.*|bernard minet|les minikeums|pinpon)$',
);
const _filmsCourts = 'frozen|vaiana|moana|encanto|aladdin|mulan|pocahontas|raiponce|tangled|zootopie?|coco|tarzan|'
    'hercule|bambi|dumbo|pinocchio|rebelle|ratatouille|moi moche et mechant|shrek|trolls|les minions';

final _motsSurs = RegExp(
  r'\b(?:zouk|kompa|kizomba|salsa|bachata|merengue|reggaeton|cumbia|descarga|dancehall|reggae|amapiano|afrobeats?)\b',
);

/// Dernier recours, quand ni le fichier ni les bases ne savent : un style nommé en toutes
/// lettres dans le titre.
String? styleDuTitre(Morceau m) =>
    switch (_motsSurs.firstMatch(simplifier('${m.fichier} ${m.titre}'))?.group(0)) { final mot? => _style(mot), _ => null };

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

/// « SCH, Kofs & Jul » : le nom entier, puis chacun.
List<String> artistesSepares(String artiste) {
  final parts = artiste
      .split(RegExp(r'\s*[,;/&+]\s*|\s+(?:feat\.?|ft\.?|featuring|x|et|and|avec|with)\s+', caseSensitive: false))
      .map(nettoyerArtiste)
      .where((a) => simplifier(a).isNotEmpty);
  return {nettoyerArtiste(artiste), ...parts}.take(8).toList();
}

/// Sous quelle clé garder le style d'un artiste. Les invités ne comptent pas.
String cleArtiste(String artiste) => 'artiste:${simplifier(nettoyerArtiste(artiste))}';

/// Le style d'après la réponse de MusicBrainz sur un ou plusieurs artistes. Seuls ceux qui
/// portent vraiment l'un de ces noms comptent ; entre homonymes, le premier dont le style
/// est connu.
String? lireStyleMusicBrainz(Object? json, List<String> artistes) {
  final liste = json is Map ? json['artists'] : null;
  if (liste is! List) return null;
  for (final artiste in artistes) {
    for (final a in liste.whereType<Map<String, dynamic>>()) {
      final noms = [
        a['name'],
        for (final x in a['aliases'] as List? ?? const [])
          if (x is Map) x['name'],
      ].whereType<String>();
      if (!noms.any((n) => ressemblance(artiste, n) >= .85)) continue;
      final style = styleDesVotes([
        for (final t in a['tags'] as List? ?? const [])
          if (t is Map && t['name'] is String) (t['name'] as String, t['count'] is int ? t['count'] as int : 1),
      ]);
      if (style != null) return style;
    }
  }
  return null;
}

/// Fiches Wikidata dont le nom est bien celui de l'artiste.
List<String> lireFichesWikidata(Object? json, String artiste) => [
      for (final f in (json is Map ? json['search'] as List? : null) ?? const [])
        if (f is Map &&
            [f['label'], (f['match'] as Map?)?['text']].whereType<String>().any((n) => ressemblance(artiste, n) >= .85))
          f['id'] as String,
    ].take(5).toList();

/// Genres (identifiants) et description de la première fiche qui parle de musique.
({List<String> genres, String description})? lireArtisteWikidata(Object? json, List<String> fiches) {
  final entites = json is Map ? json['entities'] : null;
  if (entites is! Map) return null;
  for (final id in fiches) {
    final e = entites[id];
    if (e is! Map) continue;
    final textes = e['descriptions'] is Map ? e['descriptions'] as Map : const {};
    final description = simplifier([
      for (final l in const ['fr', 'en'])
        if (textes[l] case {'value': final String v}) v,
    ].join(' '));
    final genres = [
      if (e['claims'] case {'P136': final List declarations})
        for (final d in declarations)
          if (d case {'mainsnak': {'datavalue': {'value': {'id': final String g}}}}) g,
    ];
    final musique = RegExp(r'\b(?:chant\w+|singer\w*|rappeu\w+|rapper|music\w*|musique|groupe|band|dj|disc jockey|composit\w+|songwriter|duo|collectif)\b');
    if (musique.hasMatch(description)) return (genres: genres, description: description);
  }
  return null;
}

/// Le style d'après les genres de Wikidata, sinon d'après la description : « rappeur
/// français », « chanteuse belge ».
String? styleWikidata(Object? noms, String description) {
  final entites = noms is Map ? noms['entities'] : null;
  final genres = [
    if (entites is Map)
      for (final e in entites.values)
        if (e case {'labels': final Map libelles})
          if ((libelles['en'] ?? libelles['fr']) case {'value': final String v}) (v, 1),
  ];
  final style = styleDesVotes(genres) ?? _style(description);
  final francophone = RegExp(r'\b(?:francais\w*|french|belge|belgian|quebecois\w*|suisse|swiss)\b').hasMatch(description);
  final chanteur = RegExp(r'\b(?:chanteu\w+|singer\w*|interprete)\b').hasMatch(description);
  if ((style == null || style == 'Pop') && francophone && chanteur) return 'Chanson française';
  return style;
}

/// Le style d'après la fiche d'un morceau chez TheAudioDB.
String? lireStyleAudioDb(Object? json) {
  final fiche = json is Map ? (json['track'] as List?)?.firstOrNull : null;
  if (fiche is! Map) return null;
  return styleDuGenre(fiche['strGenre'] as String?) ?? styleDuGenre(fiche['strStyle'] as String?);
}
