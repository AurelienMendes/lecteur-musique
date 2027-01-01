import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../donnees/identification.dart';
import '../donnees/web.dart';
import '../modeles.dart';
import 'actions.dart';
import 'pochette.dart';
import 'services.dart';

/// Modifier les infos d'un morceau, à la main ou depuis le web. Le fichier n'est pas
/// touché : les infos vivent dans l'appli.
class PageInfos extends StatefulWidget {
  const PageInfos(this.morceau, {super.key});

  final Morceau morceau;

  @override
  State<PageInfos> createState() => _PageInfosState();
}

class _PageInfosState extends State<PageInfos> {
  late final _titre = TextEditingController(text: widget.morceau.titre);
  late final _artiste = TextEditingController(
    text: widget.morceau.artiste == Morceau.artisteInconnu ? '' : widget.morceau.artiste,
  );
  late final _album = TextEditingController(
    text: widget.morceau.album == Morceau.albumInconnu ? '' : widget.morceau.album,
  );
  late final _annee = TextEditingController(text: _nombre(widget.morceau.annee));
  late final _piste = TextEditingController(text: _nombre(widget.morceau.piste % 1000));
  late String? _image = widget.morceau.pochette;

  bool _cherche = false;
  String? _message;
  List<Candidat> _candidats = const [];

  /// Lectures possibles du nom du fichier, quand les bases ne savent pas.
  List<Candidat> _lectures = const [];

  static String _nombre(int n) => n == 0 ? '' : '$n';

  @override
  void dispose() {
    for (final c in [_titre, _artiste, _album, _annee, _piste]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _chercher() async {
    final infos = Services.de(context).infos;
    final m = widget.morceau;
    setState(() {
      _cherche = true;
      _message = null;
      _candidats = const [];
      _lectures = const [];
    });
    try {
      // Les champs peuvent être mal remplis : la recherche s'en accommode.
      final (:notes, :complet) = await infos.identifier(_titre.text, _artiste.text, m.duree);
      final trouves = [for (final n in notes.take(12)) n.candidat];
      if (!mounted) return;
      setState(() {
        _candidats = trouves;
        if (!notes.any((n) => n.sur)) _lectures = lecturesDuNom(_titre.text);
        if (trouves.isEmpty && !complet) {
          _message = 'MusicBrainz est saturé et les autres sources ne connaissent pas ce morceau. '
              'Relancez dans une minute.';
        } else if (trouves.isEmpty) {
          _message = 'Inconnu des bases en ligne. C’est fréquent pour un titre récent ou autoproduit.';
        } else if (!complet) {
          _message = 'MusicBrainz est saturé : il manque peut-être des réponses. Relancez pour en avoir plus.';
        }
      });
    } on HorsLigne {
      if (mounted) {
        setState(() {
          _message = 'Pas de réponse du serveur. Vérifiez la connexion.';
          _lectures = lecturesDuNom(_titre.text);
        });
      }
    } finally {
      if (mounted) setState(() => _cherche = false);
    }
  }

  Future<void> _choisir(Candidat c) async {
    setState(() {
      _titre.text = titreFinal(c, widget.morceau.titre);
      _artiste.text = c.artiste;
      _album.text = c.album ?? '';
      _annee.text = _nombre(c.annee ?? 0);
      _piste.text = _nombre(c.piste ?? 0);
      _candidats = const [];
      _lectures = const [];
      _message = 'Recherche de la pochette…';
    });
    String? image;
    String? message;
    try {
      final infos = Services.de(context).infos;
      // Une réponse de LRCLIB n'a pas d'image : on la cherche à partir des noms.
      ({String chemin, Edition edition})? trouvee;
      try {
        trouvee = await infos.telechargerPochette(editionsAEssayer([c], c.album));
      } on HorsLigne {
        // Les autres sources peuvent répondre.
      }
      trouvee ??= await infos.chercherPochette(c.titre, c.artiste, c.duree ?? widget.morceau.duree, c.album);
      image = trouvee?.chemin;
      if (image == null) message = 'Aucune pochette trouvée. Vous pouvez choisir une image.';
    } on HorsLigne {
      message = 'Les serveurs de pochettes sont occupés. Enregistrez : elle arrivera plus tard, toute seule.';
    }
    if (!mounted) return;
    setState(() {
      _image = image ?? _image;
      _message = message;
    });
  }

  Future<void> _enregistrer() async {
    final s = Services.de(context);
    final brut = s.bibliotheque.brut(widget.morceau.cle) ?? widget.morceau;
    // On ne garde que ce qui diffère du fichier.
    String? texte(TextEditingController c, String origine) {
      final t = c.text.trim();
      return t.isEmpty || t == origine ? null : t;
    }

    int? nombre(TextEditingController c, int origine) {
      final n = int.tryParse(c.text.trim());
      return n == null || n == origine ? null : n;
    }

    await s.carnet.noterInfos(
      widget.morceau.cle,
      InfosMorceau(
        origine: OrigineInfos.manuel,
        titre: texte(_titre, brut.titre),
        artiste: texte(_artiste, brut.artiste),
        album: texte(_album, brut.album),
        annee: nombre(_annee, brut.annee),
        piste: nombre(_piste, brut.piste % 1000),
        pochette: _image,
      ),
    );
    if (_image == null) unawaited(s.infos.illustrerPlusTard(widget.morceau.cle));
    if (!mounted) return;
    informer(context, 'Infos enregistrées');
    Navigator.pop(context);
  }

  Future<void> _retablir() async {
    await Services.de(context).carnet.noterInfos(
          widget.morceau.cle,
          const InfosMorceau(origine: OrigineInfos.manuel),
        );
    if (!mounted) return;
    informer(context, 'Infos du fichier rétablies');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget champ(TextEditingController c, String nom, {bool chiffres = false}) => TextField(
          controller: c,
          keyboardType: chiffres ? TextInputType.number : null,
          textCapitalization: chiffres ? TextCapitalization.none : TextCapitalization.sentences,
          decoration: InputDecoration(labelText: nom, border: const OutlineInputBorder()),
        );
    final modifie = Services.de(context).carnet.infos[widget.morceau.cle];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Infos du morceau'),
        actions: [TextButton(onPressed: _enregistrer, child: const Text('Enregistrer'))],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 16, children: [
          Pochette(
            widget.morceau.avec(InfosMorceau(origine: OrigineInfos.manuel, pochette: _image)),
            cote: 112,
            rayon: 10,
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextButton.icon(
                onPressed: () async {
                  final chemin = await Services.de(context).bibliotheque.android.choisirImage();
                  if (chemin != null && mounted) setState(() => _image = chemin);
                },
                icon: const Icon(Icons.image_outlined),
                label: const Text('Choisir une image'),
              ),
              TextButton.icon(
                onPressed: _cherche ? null : _chercher,
                icon: const Icon(Icons.travel_explore),
                label: const Text('Chercher en ligne'),
              ),
            ]),
          ),
        ]),
        if (_cherche) ...[
          const SizedBox(height: 16),
          const LinearProgressIndicator(),
          const SizedBox(height: 8),
          Text('Recherche en cours. Jusqu’à 30 secondes quand les serveurs sont chargés.',
              style: theme.textTheme.bodyMedium),
        ],
        if (_message case final message?)
          Padding(padding: const EdgeInsets.only(top: 16), child: Text(message, style: theme.textTheme.bodyMedium)),
        if (_candidats.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('Est-ce un de ceux-ci ?', style: theme.textTheme.titleLarge),
          for (final c in _candidats)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(c.titre),
              subtitle: Text([
                c.artiste,
                if (c.album != null) c.annee == null ? c.album! : '${c.album} (${c.annee})',
              ].join('\n')),
              trailing: c.duree == null ? null : Text(formatDuree(c.duree!), style: theme.textTheme.bodyMedium),
              onTap: () => _choisir(c),
            ),
          const Divider(),
        ],
        if (_lectures.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('D’après le nom du fichier', style: theme.textTheme.titleLarge),
          for (final c in _lectures)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Titre : ${c.titre}'),
              subtitle: Text('Artiste : ${c.artiste}'),
              onTap: () => _choisir(c),
            ),
          const Divider(),
        ],
        const SizedBox(height: 20),
        champ(_titre, 'Titre'),
        const SizedBox(height: 14),
        champ(_artiste, 'Artiste'),
        const SizedBox(height: 14),
        champ(_album, 'Album'),
        const SizedBox(height: 14),
        Row(spacing: 14, children: [
          Expanded(child: champ(_annee, 'Année', chiffres: true)),
          Expanded(child: champ(_piste, 'Piste', chiffres: true)),
        ]),
        const SizedBox(height: 20),
        Text(
          'Fichier : ${widget.morceau.dossier}/${widget.morceau.fichier}\n'
          "Il n'est pas modifié : ces infos sont gardées dans Sillon.",
          style: theme.textTheme.bodyMedium,
        ),
        if (modifie != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: _retablir, child: const Text('Rétablir les infos du fichier')),
          ),
      ]),
    );
  }
}
