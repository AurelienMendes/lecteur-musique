import 'package:material_ui/material_ui.dart';

import '../donnees/reglages.dart';
import '../donnees/styles.dart';
import '../modeles.dart';
import 'page_choix.dart';
import 'page_groupe.dart';
import 'page_infos.dart';
import 'pochette.dart';
import 'services.dart';

void informer(BuildContext context, String texte) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(texte)));

/// Lance [liste] dans l'ordre où les tempos et les tonalités s'enchaînent le mieux.
Future<void> jouerOrdreDj(BuildContext context, List<Morceau> liste) async {
  final Services(:lecteur, :reglages) = Services.de(context);
  final messages = ScaffoldMessenger.of(context);
  final manquants = await lecteur.jouerOrdreDj(liste);
  messages
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(manquants == 0
          ? 'Rangés par tempo et tonalité'
          : 'Rangés par tempo et tonalité. Pas encore mesurés, à la fin : ${compter(manquants, 'titre')}'),
      duration: const Duration(seconds: 5),
      persist: false,
      action: reglages.transition == Transition.tempo
          ? null
          : SnackBarAction(
              label: 'Enchaîner au tempo',
              onPressed: () => reglages.changer(() => reglages.transition = Transition.tempo),
            ),
    ));
}

/// Menu d'un morceau. [playlist] : celle d'où il est ouvert, pour pouvoir l'en retirer.
Future<void> menuMorceau(BuildContext context, Morceau m, {Playlist? playlist}) {
  final services = Services.de(context);
  final favori = services.carnet.estFavori(m);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (feuille) {
      Widget action(IconData icone, String texte, VoidCallback faire) => ListTile(
            leading: Icon(icone),
            title: Text(texte),
            onTap: () {
              Navigator.pop(feuille);
              faire();
            },
          );
      return SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
              leading: Pochette(m, cote: 48),
              title: Text(m.titre, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text('${m.artiste}, ${m.album}', maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            const Divider(),
            action(Icons.playlist_play, 'Lire ensuite', () {
              services.lecteur.lireEnsuite([m]);
              informer(context, 'Lu juste après le morceau en cours');
            }),
            action(Icons.queue_music, 'Ajouter à la file', () {
              services.lecteur.ajouterALaFile([m]);
              informer(context, 'Ajouté à la fin de la file');
            }),
            action(Icons.playlist_add, 'Ajouter à une playlist', () => choisirPlaylist(context, [m])),
            action(
              favori ? Icons.favorite : Icons.favorite_border,
              favori ? 'Retirer des favoris' : 'Ajouter aux favoris',
              () => services.carnet.basculerFavori(m),
            ),
            action(Icons.album_outlined, "Voir l'album",
                () => ouvrir(context, PageGroupe.album(services.bibliotheque.albumDe(m)))),
            action(Icons.person_outline, "Voir l'artiste",
                () => ouvrir(context, PageGroupe.artiste(services.bibliotheque.artisteDe(m)))),
            action(Icons.edit_outlined, 'Modifier les infos', () => ouvrir(context, PageInfos(m))),
            action(Icons.sell_outlined, 'Style : ${services.bibliotheque.styleDe(m) ?? 'inconnu'}',
                () => choisirStyle(context, [m])),
            action(Icons.share_outlined, 'Partager le fichier', () => services.bibliotheque.android.partager([m])),
            action(Icons.notifications_active_outlined, 'Définir comme sonnerie', () async {
              final fait = await services.bibliotheque.android.sonnerie(m);
              if (!context.mounted) return;
              informer(
                context,
                fait ? '« ${m.titre} » est la nouvelle sonnerie' : 'Donnez l’accord dans cet écran, puis recommencez',
              );
            }),
            action(Icons.delete_outline, 'Retirer de la bibliothèque', () => retirerDeBibliotheque(context, [m])),
            if (playlist != null)
              action(Icons.remove_circle_outline, 'Retirer de « ${playlist.nom} »',
                  () => services.carnet.retirerDePlaylist(playlist, {m.cle})),
          ]),
        ),
      );
    },
  );
}

/// Choisir des morceaux à ajouter dans « [nom] ». [deja] : ceux qui y sont.
Future<List<Morceau>?> choisirMorceaux(BuildContext context, String nom, Set<String> deja) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => PageChoix(nom, deja)));

/// Range des morceaux dans un style. Pour un seul, propose ensuite tout l'artiste.
Future<void> choisirStyle(BuildContext context, List<Morceau> morceaux) async {
  final Services(:carnet, :bibliotheque) = Services.de(context);
  final messages = ScaffoldMessenger.of(context);
  final actuel = morceaux.length == 1 ? bibliotheque.styleDe(morceaux.first) : null;
  final style = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (feuille) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(feuille).height * .8),
        child: ListView(shrinkWrap: true, children: [
          for (final s in styles)
            ListTile(
              title: Text(s),
              selected: s == actuel,
              trailing: s == actuel ? const Icon(Icons.check) : null,
              onTap: () => Navigator.pop(feuille, s),
            ),
        ]),
      ),
    ),
  );
  if (style == null) return;
  await carnet.noterStyle([for (final m in morceaux) m.cle], style);
  final artiste = morceaux.first.artiste;
  final memes = bibliotheque.morceaux.where((m) => m.artiste == artiste).toList();
  final proposer = morceaux.length == 1 && artiste != Morceau.artisteInconnu && memes.length > 1;
  messages
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text('${compter(morceaux.length, 'titre')} dans « $style »'),
      duration: Duration(seconds: proposer ? 6 : 3),
      persist: false,
      action: proposer
          ? SnackBarAction(
              label: 'Tout l’artiste',
              onPressed: () => carnet.noterStyle([cleArtiste(artiste), for (final m in memes) m.cle], style),
            )
          : null,
    ));
}

/// Retire sans demander, mais avec de quoi revenir en arrière.
Future<void> retirerDeBibliotheque(BuildContext context, List<Morceau> morceaux) async {
  final Services(:carnet, :lecteur) = Services.de(context);
  final messages = ScaffoldMessenger.of(context);
  final cles = {for (final m in morceaux) m.cle};
  await lecteur.oublier(cles);
  await carnet.retirer(cles);
  final quoi = morceaux.length == 1 ? '« ${morceaux.first.titre} » retiré' : '${morceaux.length} titres retirés';
  messages
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text('$quoi. Le fichier reste sur le téléphone.'),
      duration: const Duration(seconds: 6),
      persist: false,
      action: SnackBarAction(label: 'Annuler', onPressed: () => carnet.remettre(cles)),
    ));
}

void ouvrir(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

Future<void> choisirPlaylist(BuildContext context, List<Morceau> morceaux) async {
  final carnet = Services.de(context).carnet;
  Playlist? choix;
  String? style;
  var nouvelle = false;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (feuille) => SafeArea(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('Nouvelle playlist'),
            onTap: () {
              nouvelle = true;
              Navigator.pop(feuille);
            },
          ),
          for (final pl in carnet.playlists)
            ListTile(
              leading: const Icon(Icons.queue_music),
              title: Text(pl.nom),
              subtitle: Text(compter(pl.cles.length, 'titre')),
              onTap: () {
                choix = pl;
                Navigator.pop(feuille);
              },
            ),
          const Divider(indent: 16, endIndent: 16),
          for (final s in styles)
            ListTile(
              leading: const Icon(Icons.sell_outlined),
              title: Text(s),
              subtitle: const Text('Playlist par style'),
              onTap: () {
                style = s;
                Navigator.pop(feuille);
              },
            ),
        ]),
      ),
    ),
  );
  if (style case final s?) {
    await carnet.noterStyle([for (final m in morceaux) m.cle], s);
    if (context.mounted) informer(context, '${compter(morceaux.length, 'titre')} dans « $s »');
    return;
  }
  if (nouvelle && context.mounted) {
    final nom = await demanderNom(context, titre: 'Nouvelle playlist', valider: 'Créer');
    if (nom != null) choix = await carnet.creerPlaylist(nom);
  }
  final cible = choix;
  if (cible == null) return;
  final n = await carnet.ajouterAPlaylist(cible, morceaux);
  if (!context.mounted) return;
  informer(
    context,
    n == 0 ? 'Déjà dans « ${cible.nom} »' : '${compter(n, 'titre')} dans « ${cible.nom} »',
  );
}

Future<String?> demanderNom(
  BuildContext context, {
  required String titre,
  required String valider,
  String depart = '',
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _SaisieNom(titre: titre, valider: valider, depart: depart),
    );

class _SaisieNom extends StatefulWidget {
  const _SaisieNom({required this.titre, required this.valider, required this.depart});

  final String titre;
  final String valider;
  final String depart;

  @override
  State<_SaisieNom> createState() => _SaisieNomState();
}

class _SaisieNomState extends State<_SaisieNom> {
  late final _champ = TextEditingController(text: widget.depart);

  void _valider() {
    final nom = _champ.text.trim();
    if (nom.isNotEmpty) Navigator.pop(context, nom);
  }

  @override
  void dispose() {
    _champ.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.titre),
        content: TextField(
          controller: _champ,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Nom'),
          onSubmitted: (_) => _valider(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          FilledButton(onPressed: _valider, child: Text(widget.valider)),
        ],
      );
}
