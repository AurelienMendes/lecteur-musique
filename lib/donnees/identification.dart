import 'dart:math';

import '../modeles.dart';

/// Reconnaître un morceau malgré un titre mal rangé, du genre
/// « 03. Zoé Lune - Matin clair (Official Video) ft. Max [HD] ».

/// Un album, ou une édition d'album, où figure le morceau. Tous n'ont pas de pochette.
class Edition {
  const Edition({this.album, this.sortie, this.groupe, this.audioDb, this.annee, this.piste, this.rang = 0});

  final String? album;

  /// Identifiants MusicBrainz de l'édition et de l'album.
  final String? sortie;
  final String? groupe;

  /// Identifiant de l'album chez TheAudioDB, qui a parfois l'image quand les autres ne l'ont pas.
  final String? audioDb;
  final int? annee;
  final int? piste;

  /// 0 pour un album officiel d'origine ; plus pour les compilations, singles, pirates.
  final int rang;
}

/// Une réponse possible d'une base en ligne.
class Candidat {
  const Candidat({
    required this.titre,
    required this.artiste,
    this.album,
    this.sortie,
    this.groupe,
    this.annee,
    this.piste,
    this.duree,
    this.editions = const [],
    this.alias = const [],
  });

  final String titre;
  final String artiste;
  final String? album;

  /// Identifiants MusicBrainz de l'édition et de l'album, pour la pochette.
  final String? sortie;
  final String? groupe;
  final int? annee;
  final int? piste;
  final Duration? duree;

  /// Toutes les éditions connues, la préférée en premier.
  final List<Edition> editions;

  /// Autres noms de l'artiste : « Pochy Familia y su Coco Band » pour « Pochy y su Cocoband ».
  final List<String> alias;
}

/// Où chercher la pochette : l'album affiché d'abord, puis les albums d'origine, puis le
/// reste. Un même album n'est proposé qu'une fois.
List<Edition> editionsAEssayer(Iterable<Candidat> candidats, String? album) {
  final voulu = simplifier(album ?? '');
  int ordre(Edition e) => (voulu.isNotEmpty && simplifier(e.album ?? '') == voulu ? 0 : 10) + e.rang;
  final vues = <String?>{};
  final toutes = [for (final c in candidats) ...c.editions];
  // Tri stable : à rang égal, l'ordre des réponses compte.
  final tri = [for (final (i, e) in toutes.indexed) (i, e)]
    ..sort((a, b) => ordre(a.$2) != ordre(b.$2) ? ordre(a.$2).compareTo(ordre(b.$2)) : a.$1.compareTo(b.$1));
  return [
    for (final (_, e) in tri)
      if ((e.groupe ?? e.sortie ?? e.audioDb) != null && vues.add(e.groupe ?? e.sortie ?? e.audioDb)) e,
  ];
}

/// Ce que le nom du morceau veut peut-être dire.
typedef Hypothese = ({String titre, String? artiste});

/// Minuscules sans accents ni ponctuation.
String simplifier(String s) => normaliser(s)
    .replaceAll(RegExp("['`´]"), '')
    .replaceAll('&', ' and ')
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
    .trim();

Set<String> _mots(String s) => simplifier(s).split(' ').where((m) => m.isNotEmpty).toSet();

// Mentions qui ne font pas partie du titre.
const _bruit = r'official|officiel\w*|lyrics?|paroles|audio|vid[eé]o\w*|clip|visuali[sz]er|'
    r'hd|hq|4k|8k|uhd|1080p|720p|\d{2,3} ?kbps|mp3|flac|'
    r'remaster(?:ed|is[eé]e?)?|explicit|clean|full song|free download|nouveaut[eé]|new|ncs(?: release)?|'
    r'radio edit|album version|single version|original (?:mix|version)|version originale|'
    r'ost|bande originale|prod\.?(?: by)?|vostfr|sous-titr\w*|with|avec';

// Provenance : « (From the Movie GOAT) », « [Moustache Records] ».
final _provenance = RegExp(
  r'^\s*(?:from (?:the|["“«\u2018\u0027])|music from|theme from|extrait[es]* d|tir[ée]*s? d|bof? d)|'
  r'\b(?:soundtrack|motion picture|records?|recordings|label)\b',
  caseSensitive: false,
);

/// Version allongée : même morceau, autre durée.
final _allonge = RegExp(r'\s*[(\[]?\b((?:original )?extended(?: (?:version|mix|edit|club mix))?|version longue|12["”]? (?:mix|version))\b[)\]]?',
    caseSensitive: false);

final _parentheses = RegExp(r'\s*[(\[{]([^()\[\]{}]*)[)\]}]');
final _motBruit = RegExp('(?<![\\p{L}\\p{N}])(?:$_bruit)(?![\\p{L}\\p{N}])', caseSensitive: false, unicode: true);
final _invites = RegExp(r'(?<![\p{L}\p{N}])(?:feat|ft|featuring)(?:\.|\s)', caseSensitive: false, unicode: true);
final _finBruit = RegExp(
  r'[\s\-–—|:,]+(?:'
  r'(?:the )?official(?: (?:music|lyrics?|hd|4k))*(?: (?:video|audio|clip|visuali[sz]er))?|'
  r'(?:music|lyrics?) video|clip(?: vid[eé]o)? officiel|vid[eé]o officielle|audio officiel|'
  r'lyrics?|paroles|with lyrics|hd|hq|4k|\d{2,3} ?kbps|'
  r'(?:\d{4} )?(?:digital )?remaster(?:ed)?(?: (?:version|\d{4}))?|radio edit|(?:album|single) version'
  r')\s*$',
  caseSensitive: false,
);
final _separateur = RegExp(r'\s+[-–—‐~]+\s+|\s*[|]\s*|\s+//\s+');

/// Versions différentes de l'original : à ne pas confondre avec lui.
final _versions = {
  'remix': RegExp(r'\b(remix|rmx|mix|bootleg|mashup)\b'),
  'live': RegExp(r'\b(live|concert)\b|\ben direct\b'),
  'acoustique': RegExp(r'\b(acoustic|acoustique|unplugged)\b'),
  'instrumental': RegExp(r'\b(instrumental|karaoke)\b'),
  'reprise': RegExp(r'\b(cover|reprise)\b'),
  'vitesse': RegExp(r'\b(sped up|slowed|nightcore|reverb)\b'),
};

Set<String> _versionsDe(String s) {
  final t = simplifier(s)
      .replaceAll(RegExp(r'\b(original|radio|extended|extended club|12) mix\b'), '');
  return {
    for (final MapEntry(:key, :value) in _versions.entries)
      if (value.hasMatch(t)) key,
  };
}

/// Retire du titre tout ce qui n'en est pas : extension, numéro, mentions vidéo,
/// qualité, invités. Garde « (I Can't Get No) » et « (Live) ».
String nettoyerTitre(String brut) {
  var t = brut.replaceFirst(RegExp(r'\.(mp3|m4a|flac|ogg|opus|wav|aac|webm|mp4)$', caseSensitive: false), '');
  t = t.replaceAll('_', ' ');
  // Identifiant YouTube laissé par les convertisseurs : 11 signes mêlant les genres.
  t = t.replaceFirst(RegExp(r'\s*[\[(](?=[^\])]*[\d_-])(?=[^\])]*[A-Z])[\w-]{11}[\])]\s*$'), '');
  t = t.replaceAllMapped(_parentheses, (m) {
    final dedans = '${m[1]} ';
    final garder = _versionsDe(dedans).isNotEmpty ||
        !(m[0]!.trimLeft().startsWith('[') ||
            _provenance.hasMatch(dedans) ||
            _motBruit.hasMatch(dedans) ||
            _invites.hasMatch(dedans) || RegExp(r'^\s*(\d{4})?\s*$').hasMatch(dedans));
    return garder ? m[0]! : ' ';
  });
  t = _sansInvites(t);
  // Plusieurs mentions peuvent se suivre : « … Official Video HD ».
  for (var i = 0; i < 4; i++) {
    final court = t.replaceFirst(_finBruit, '');
    if (court.trim().isEmpty || court == t) break;
    t = court;
  }
  t = t.replaceAll(RegExp(r'["“”«»]'), ' ').replaceAll(RegExp(r'\s+'), ' ');
  t = t.replaceAll(RegExp(r'^[\s\-–—|,.:]+|[\s\-–—|,:]+$'), '');
  return t.isEmpty ? brut.trim() : t;
}

/// « Zoé ft. Max - Matin » donne « Zoé - Matin » ; en fin de titre, tout part.
String _sansInvites(String t) {
  final m = _invites.firstMatch(t);
  if (m == null || m.start == 0) return t;
  final suite = t.substring(m.end);
  final coupe = _separateur.firstMatch(suite);
  // Une parenthèse gardée, comme « (Live) », survit aux invités.
  final version = _parentheses.allMatches(suite).map((p) => p[0]!).where((p) => _versionsDe(p).isNotEmpty).join();
  return t.substring(0, m.start) + (coupe == null ? version : suite.substring(coupe.start));
}

/// « ZoeLuneVEVO », « Zoé Lune - Topic » : des chaînes YouTube, pas des noms.
String nettoyerArtiste(String brut) => _sansInvites(brut)
    .replaceFirst(RegExp(r'\s*-\s*topic$', caseSensitive: false), '')
    .replaceFirst(RegExp(r'\s*(vevo|official( channel)?|officiel(le)?)$', caseSensitive: false), '')
    .trim();

/// Quand aucune base ne connaît le morceau, son nom contient souvent déjà tout :
/// « Titre - Artiste » ou l'inverse. À l'utilisateur de dire lequel.
List<Candidat> lecturesDuNom(String titre) => [
      for (final h in hypotheses(titre, null))
        if (h.artiste case final a?) Candidat(titre: h.titre, artiste: a),
    ].take(4).toList();

/// Les lectures possibles d'un titre, de la plus à la moins probable.
List<Hypothese> hypotheses(String titreBrut, String? artisteBrut) {
  final artiste = artisteBrut == null || artisteBrut.trim().isEmpty ? null : nettoyerArtiste(artisteBrut);
  final propre = nettoyerTitre(titreBrut);
  // « 03 - Titre », « 03. Titre » ; mais « 99 Luftballons » garde son nombre.
  final sansNumero = propre.replaceFirst(RegExp(r'^\d{1,3}\s*[-.)–]\s*(?=\S)'), '');
  final base = sansNumero.isEmpty ? propre : sansNumero;
  final morceaux = base.split(_separateur).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

  final liste = <Hypothese>[];
  void ajouter(String titre, String? a, {bool entier = true}) {
    final t = entier ? nettoyerTitre(titre) : titre.trim();
    if (simplifier(t).isEmpty) return;
    final h = (titre: t, artiste: a == null || simplifier(a).isEmpty ? null : nettoyerArtiste(a));
    if (!liste.any((x) =>
        simplifier(x.titre) == simplifier(h.titre) &&
        simplifier(x.artiste ?? '') == simplifier(h.artiste ?? ''))) {
      liste.add(h);
    }
    // Tout de suite après, la même lecture sans « (Extended Version) » ni parenthèses.
    if (entier) {
      final nu = t.replaceAll(_allonge, ' ').replaceAll(_parentheses, ' ').replaceAll(RegExp(r'\s+'), ' ');
      if (nu != t) ajouter(nu, a, entier: false);
    }
  }

  if (artiste != null) {
    final reste = morceaux.where((p) => ressemblanceArtistes(p, artiste) < .85).toList();
    if (reste.isNotEmpty && reste.length < morceaux.length) ajouter(reste.first, artiste);
    // « Zoé Lune Matin clair », sans séparateur.
    final (t, a) = (simplifier(base), simplifier(artiste));
    if (morceaux.length == 1 && a.isNotEmpty && t.startsWith('$a ')) {
      ajouter(base.split(' ').skip(artiste.split(' ').length).join(' '), artiste);
    }
    if (morceaux.length == 1) ajouter(base, artiste);
  }
  if (morceaux.length >= 2) {
    ajouter(morceaux[1], morceaux[0]);
    // « Cuisse la - Wipitipiti - Les Aiglons » : le titre, son sous-titre, l'artiste.
    ajouter(morceaux[0], morceaux.last);
    if (morceaux.length > 2) {
      ajouter(morceaux[morceaux.length - 2], morceaux.last);
      ajouter(morceaux[0], morceaux[1]);
      ajouter(morceaux.last, morceaux[0]);
    }
  }
  if (artiste != null) ajouter(base, artiste);
  // « Zoe_Lune-Matin_clair » : un seul tiret, sans espaces.
  final colle = base.split('-');
  if (artiste == null && morceaux.length == 1 && colle.length == 2) ajouter(colle[1], colle[0]);
  if (liste.isEmpty || artiste == null) ajouter(base, null);
  return liste;
}

/// De 0 à 1 : mots communs, ou lettres communes en cas de faute de frappe.
double ressemblance(String a, String b) {
  final (sa, sb) = (simplifier(a), simplifier(b));
  if (sa.isEmpty || sb.isEmpty) return 0;
  if (sa == sb || sa.replaceAll(' ', '') == sb.replaceAll(' ', '')) return 1;
  final (ma, mb) = (_mots(a), _mots(b));
  final mots = 2 * ma.intersection(mb).length / (ma.length + mb.length);
  final lettres = 1 - _distance(sa, sb) / max(sa.length, sb.length);
  return max(mots, lettres);
}

/// Un artiste cité seul ressemble au même avec ses invités.
double ressemblanceArtistes(String a, String b) {
  final (ma, mb) = (_mots(a)..remove('the'), _mots(b)..remove('the'));
  if (ma.isEmpty || mb.isEmpty) return 0;
  final (petit, grand) = ma.length <= mb.length ? (ma, mb) : (mb, ma);
  // Un seul mot très court (« M ») ne prouve rien au milieu d'autres.
  if (grand.containsAll(petit) && (petit.length > 1 || petit.first.length > 2 || grand.length == 1)) return 1;
  return ressemblance(a, b);
}

int _distance(String a, String b) {
  var avant = List.generate(b.length + 1, (i) => i);
  for (var i = 0; i < a.length; i++) {
    final ligne = [i + 1];
    for (var j = 0; j < b.length; j++) {
      ligne.add(min(min(ligne[j], avant[j + 1]) + 1, avant[j] + (a[i] == b[j] ? 0 : 1)));
    }
    avant = ligne;
  }
  return avant.last;
}

/// Un candidat et ce qu'il vaut.
class Note {
  const Note(this.candidat, this.valeur, {required this.sur});

  final Candidat candidat;

  /// De 0 à 1, pour classer.
  final double valeur;

  /// Assez sûr pour être appliqué sans demander.
  final bool sur;
}

/// Compare un candidat aux lectures possibles du titre.
Note noter(Candidat c, String titreBrut, String? artisteBrut, Duration duree) {
  final titre = nettoyerTitre(c.titre);
  var (meilleurTitre, meilleurArtiste) = (0.0, 0.0);
  var rangLecture = 0;
  for (final (i, h) in hypotheses(titreBrut, artisteBrut).indexed) {
    final t = max(ressemblance(titre, h.titre), ressemblance(c.titre, h.titre));
    final a = h.artiste == null ? 0.0 : [c.artiste, ...c.alias].map((n) => ressemblanceArtistes(n, h.artiste!)).reduce(max);
    if (t * .6 + a * .4 > meilleurTitre * .6 + meilleurArtiste * .4) {
      (meilleurTitre, meilleurArtiste) = (t, a);
      rangLecture = i;
    }
  }
  // « matin clair zoe lune » : tout y est, sans ordre ni séparateur.
  final dispo = _mots('${nettoyerTitre(titreBrut)} ${artisteBrut ?? ''}');
  final (motsTitre, motsArtiste) = (_mots(titre), _mots(nettoyerArtiste(c.artiste)));
  final attendus = {...motsTitre, ...motsArtiste};
  if (motsTitre.isNotEmpty &&
      motsArtiste.isNotEmpty &&
      attendus.length > 1 &&
      dispo.containsAll(attendus) &&
      dispo.difference(attendus).isEmpty) {
    (meilleurTitre, meilleurArtiste) = (1, 1);
  }

  final ecart = c.duree == null || duree == Duration.zero ? null : (c.duree! - duree).inSeconds.abs();
  // Un clip a souvent une intro : 30 secondes d'écart restent plausibles.
  final temps = switch (ecart) {
    null => .5,
    <= 3 => 1.0,
    <= 10 => .9,
    <= 30 => .6,
    // Une version allongée n'a jamais la durée de l'original.
    _ => _allonge.hasMatch(titreBrut) ? .6 : .0,
  };
  final memeVersion = _versionsDe('$titreBrut ').difference(_versionsDe(c.titre)).isEmpty &&
      _versionsDe(c.titre).difference(_versionsDe(titreBrut)).isEmpty;
  final valeur = meilleurTitre * .5 + meilleurArtiste * .3 + temps * .2 - (memeVersion ? 0 : .3) - min(rangLecture, 9) * .003;
  final parfait = meilleurTitre == 1 && meilleurArtiste == 1;
  return Note(
    c,
    valeur,
    sur: memeVersion &&
        meilleurTitre >= .85 &&
        meilleurArtiste >= .85 &&
        // Titre et artiste exacts : la durée ne dit plus que l'édition.
        (temps >= .9 || parfait),
  );
}

/// Titre à afficher : celui de la base, avec la mention « (Extended Version) » du fichier.
String titreFinal(Candidat c, String titreBrut) {
  final m = _allonge.firstMatch(nettoyerTitre(titreBrut));
  return m == null || _allonge.hasMatch(c.titre) ? c.titre : '${c.titre} (${m[1]})';
}

/// Les candidats plausibles, le meilleur en premier, sans doublons.
///
/// Sans artiste, un titre seul ne prouve rien. Mais avec [complet] (toutes les sources ont
/// répondu), si tous les morceaux de ce nom et de cette durée sont du même artiste, c'est lui.
List<Note> classer(
  List<Candidat> candidats,
  String titreBrut,
  String? artisteBrut,
  Duration duree, {
  bool complet = false,
}) {
  var notes = [
    for (final c in candidats) noter(c, titreBrut, artisteBrut, duree),
  ].where((n) => n.valeur >= .35).toList();
  final pistes = hypotheses(titreBrut, artisteBrut);
  if (complet && duree > Duration.zero && pistes.every((h) => h.artiste == null) && _mots(pistes.first.titre).length > 1) {
    bool jumeau(Note n) {
      final d = n.candidat.duree;
      return d != null &&
          (d - duree).inSeconds.abs() <= 3 &&
          _versionsDe(n.candidat.titre).isEmpty &&
          ressemblance(nettoyerTitre(n.candidat.titre), pistes.first.titre) == 1;
    }

    final jumeaux = notes.where(jumeau).toList();
    if (jumeaux.length >= 3 &&
        jumeaux.every((n) => ressemblanceArtistes(n.candidat.artiste, jumeaux.first.candidat.artiste) >= .85)) {
      notes = [for (final n in notes) jumeau(n) ? Note(n.candidat, n.valeur, sur: true) : n];
    }
  }
  // À note égale : une pochette, un album, et l'album le plus souvent cité.
  final citations = <String, int>{};
  for (final n in notes.where((n) => n.sur && n.candidat.album != null)) {
    final a = simplifier(n.candidat.album!);
    citations[a] = (citations[a] ?? 0) + 1;
  }
  // « SORRY ANGEL » et « Gainsbourg, Serge » passent après les formes habituelles.
  double defaut(Candidat c) =>
      (c.titre.length > 3 && c.titre == c.titre.toUpperCase() ? .02 : 0) +
      (RegExp(r'^[^\s,]+, [^\s,]+$').hasMatch(c.artiste) ? .02 : 0);
  double rang(Note n) =>
      n.valeur -
      defaut(n.candidat) + (n.sur ? 1 : 0) + (n.candidat.sortie == null ? 0 : .02) + (n.candidat.album == null ? 0 : .01) +
      min(citations[simplifier(n.candidat.album ?? '')] ?? 0, 9) * .001;
  notes.sort((a, b) => rang(b).compareTo(rang(a)));
  final vus = <String>{};
  return notes
      .where((n) => vus.add('${simplifier(nettoyerTitre(n.candidat.titre))}|${simplifier(n.candidat.artiste)}|'
          '${simplifier(n.candidat.album ?? '')}'))
      .toList();
}

const _motsCreux = {'the', 'and', 'et', 'y', 'e', 'su', 'de', 'la', 'le', 'les', 'los', 'el', 'das', 'der', 'die', 'of'};

/// Une seule question à MusicBrainz pour toutes les lectures du titre. Tous les mots du
/// titre sont exigés ; un seul mot de l'artiste suffit, car son nom s'écrit de bien des
/// façons. Le tri des réponses se fait ensuite, dans [classer].
String questionMusicBrainz(List<Hypothese> pistes, Duration duree) {
  String mots(Iterable<String> m, String lien) => '(${m.map((x) => '"$x"').join(' $lien ')})';
  return [
    for (final h in pistes)
      if (_mots(h.titre).isNotEmpty)
        [
          'recording:${mots(_mots(h.titre), 'AND')}',
          if (h.artiste case final a?)
            'artist:${mots(_mots(a).difference(_motsCreux).isEmpty ? _mots(a) : _mots(a).difference(_motsCreux), 'OR')}'
          // Un titre seul : la durée évite d'être noyé sous les homonymes.
          else if (duree > Duration.zero)
            'dur:[${max(0, duree.inMilliseconds - 4000)} TO ${duree.inMilliseconds + 4000}]',
        ].join(' AND '),
  ].map((q) => '($q)').join(' OR ');
}

/// Lit la réponse de MusicBrainz et choisit, pour chaque enregistrement, l'album
/// d'origine plutôt qu'une compilation.
List<Candidat> lireMusicBrainz(Object? json) {
  final liste = json is Map ? json['recordings'] : null;
  if (liste is! List) return const [];
  return [
    for (final r in liste.whereType<Map<String, dynamic>>()) _candidat(r),
  ];
}

Candidat _candidat(Map<String, dynamic> r) {
  final sorties = (r['releases'] as List? ?? const []).whereType<Map<String, dynamic>>().toList();
  int rang(Map<String, dynamic> s) {
    final g = s['release-group'] as Map? ?? const {};
    return (s['status'] == 'Official' ? 0 : 4) +
        ((g['secondary-types'] as List? ?? const []).isEmpty ? 0 : 2) +
        (g['primary-type'] == 'Album' ? 0 : 1);
  }

  String date(Map<String, dynamic> s) => s['date'] as String? ?? '9999';
  sorties.sort((a, b) => rang(a) != rang(b) ? rang(a).compareTo(rang(b)) : date(a).compareTo(date(b)));
  final editions = [
    for (final s in sorties)
      Edition(
        album: s['title'] as String?,
        sortie: s['id'] as String?,
        groupe: (s['release-group'] as Map?)?['id'] as String?,
        annee: date(s).length >= 4 && date(s) != '9999' ? int.tryParse(date(s).substring(0, 4)) : null,
        piste: int.tryParse(
          '${((((s['media'] as List?)?.firstOrNull as Map?)?['track'] as List?)?.firstOrNull as Map?)?['number']}',
        ),
        rang: rang(s),
      ),
  ];
  final e = editions.firstOrNull;
  return Candidat(
    titre: r['title'] as String? ?? '',
    // Le nom est tantôt sur le crédit, tantôt sur l'artiste lui-même.
    artiste: (r['artist-credit'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map((a) => '${a['name'] ?? (a['artist'] as Map?)?['name'] ?? ''}${a['joinphrase'] ?? ''}')
        .join(),
    album: e?.album,
    sortie: e?.sortie,
    groupe: e?.groupe,
    annee: e?.annee,
    piste: e?.piste,
    duree: r['length'] is int ? Duration(milliseconds: r['length'] as int) : null,
    editions: editions,
    alias: [
      if ((r['artist-credit'] as List? ?? const []).length == 1)
        for (final a in (((r['artist-credit'] as List).first as Map)['artist'] as Map?)?['aliases'] as List? ?? const [])
          if ((a as Map)['name'] case final String nom) nom,
    ],
  );
}

/// Lit la réponse de TheAudioDB. Elle donne l'identifiant MusicBrainz de l'album, donc
/// l'accès à sa pochette, même quand la recherche MusicBrainz est saturée.
List<Candidat> lireAudioDb(Object? json) {
  final liste = json is Map ? json['track'] : null;
  if (liste is! List) return const [];
  String? texte(Object? v) => v is String && v.trim().isNotEmpty && v != '0' ? v.trim() : null;
  return [
    for (final r in liste.whereType<Map<String, dynamic>>())
      if ((texte(r['strTrack']), texte(r['strArtist'])) case (final titre?, final artiste?))
        Candidat(
          titre: titre,
          artiste: artiste,
          album: texte(r['strAlbum']),
          groupe: texte(r['strMusicBrainzAlbumID']),
          piste: int.tryParse('${r['intTrackNumber']}'),
          duree: switch (int.tryParse('${r['intDuration']}')) {
            final ms? when ms > 0 => Duration(milliseconds: ms),
            _ => null,
          },
          editions: [
            Edition(
              album: texte(r['strAlbum']),
              groupe: texte(r['strMusicBrainzAlbumID']),
              audioDb: texte(r['idAlbum']),
              piste: int.tryParse('${r['intTrackNumber']}'),
            ),
          ],
        ),
  ];
}

/// Les questions à poser à LRCLIB : par champs d'abord, car sa recherche libre fait
/// passer les remix avant l'original.
List<Uri> questionsLrclib(List<Hypothese> pistes) => [
      for (final h in pistes.take(6))
        if (h.artiste case final a?)
          Uri.https('lrclib.net', '/api/search', {'track_name': simplifier(h.titre), 'artist_name': simplifier(a)}),
      for (final h in pistes.take(1))
        Uri.https('lrclib.net', '/api/search', {'q': simplifier('${h.artiste ?? ''} ${h.titre}')}),
    ];

/// Lit la réponse de LRCLIB. Ses fiches viennent du public : on les nettoie aussi.
List<Candidat> lireLrclib(Object? json) {
  if (json is! List) return const [];
  final candidats = <Candidat>[];
  for (final r in json.whereType<Map<String, dynamic>>()) {
    final artiste = nettoyerArtiste(
      (r['artistName'] as String? ?? '').replaceAll(RegExp(r'^[\s,;]+|[\s,;]+$'), '').replaceAll(RegExp(r'\s*[;/]\s*'), ', '),
    );
    final brut = r['trackName'] as String? ?? '';
    if (artiste.isEmpty || brut.isEmpty) continue;
    final titre = hypotheses(brut, artiste).firstOrNull?.titre ?? brut;
    var album = (r['albumName'] as String?)?.replaceFirst(RegExp(r'\s*-\s*(single|ep)$', caseSensitive: false), '').trim();
    // « Saisons (10th Anniversary Edition) » : c'est « Saisons ».
    final sansEdition = album?.replaceAll(_parentheses, '').trim() ?? '';
    if (sansEdition.isNotEmpty) album = sansEdition;
    // « Zoé - Matin clair (Official Video) » n'est pas un album.
    if (album == null ||
        simplifier(album).isEmpty ||
        simplifier(album) == 'null' ||
        simplifier(album) == simplifier(artiste) ||
        nettoyerTitre(album) != album ||
        _separateur.hasMatch(album)) {
      album = null;
    }
    final d = r['duration'];
    candidats.add(Candidat(
      titre: titre,
      artiste: artiste,
      album: album,
      duree: d is num && d > 0 ? Duration(milliseconds: (d * 1000).round()) : null,
    ));
  }
  return candidats;
}
