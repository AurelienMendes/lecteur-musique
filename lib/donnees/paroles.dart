import '../modeles.dart';
import 'infos_en_ligne.dart' show deviner;
import 'web.dart';

/// Une ligne de paroles ; [debut] est null quand elles ne sont pas synchronisées.
typedef LigneParoles = ({Duration? debut, String texte});

final _repere = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');

/// Lit le format LRC (« [01:23.45]texte ») ou un texte simple.
List<LigneParoles> lireParoles(String brut) {
  final lignes = <LigneParoles>[];
  for (final l in brut.split(RegExp(r'\r?\n'))) {
    final reperes = _repere.allMatches(l).toList();
    final texte = l.replaceAll(_repere, '').trim();
    for (final r in reperes) {
      final fraction = (r[3] ?? '0').padRight(3, '0');
      lignes.add((
        debut: Duration(
          minutes: int.parse(r[1]!),
          seconds: int.parse(r[2]!),
          milliseconds: int.parse(fraction),
        ),
        texte: texte,
      ));
    }
    // En-têtes LRC : [ar:…], [ti:…].
    if (reperes.isEmpty && !RegExp(r'^\[[a-z#]+:.*\]$', caseSensitive: false).hasMatch(l.trim())) {
      lignes.add((debut: null, texte: texte));
    }
  }
  if (!lignes.any((l) => l.debut != null)) {
    while (lignes.isNotEmpty && lignes.last.texte.isEmpty) {
      lignes.removeLast();
    }
    return lignes;
  }
  return lignes.where((l) => l.debut != null).toList()..sort((a, b) => a.debut!.compareTo(b.debut!));
}

/// Rang de la ligne chantée à [position], ou -1 avant la première.
int ligneEnCours(List<LigneParoles> lignes, Duration position) =>
    lignes.lastIndexWhere((l) => l.debut != null && l.debut! <= position);

/// Cherche les paroles sur LRCLIB, une base ouverte. Renvoie '' si elle n'en a pas.
Future<String> chercherParoles(Web web, Morceau m) async {
  final (titre, artiste) = deviner(m);
  final json = await web.json(Uri.https('lrclib.net', '/api/search', {
    'track_name': titre,
    'artist_name': ?artiste,
  }));
  if (json is! List) return '';
  final proches = json
      .whereType<Map<String, dynamic>>()
      .where((r) => ((r['duration'] as num? ?? 0) - m.duree.inSeconds).abs() <= 4)
      .toList();
  String? texte(String champ) =>
      proches.map((r) => r[champ] as String?).where((t) => t != null && t.isNotEmpty).firstOrNull;
  return texte('syncedLyrics') ?? texte('plainLyrics') ?? '';
}
