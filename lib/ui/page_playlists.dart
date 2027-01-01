import 'package:material_ui/material_ui.dart';

import '../modeles.dart';
import 'actions.dart';
import 'liste_morceaux.dart';
import 'mini_lecteur.dart';
import 'pochette.dart';
import 'services.dart';

enum _Auto {
  favoris('Favoris', Icons.favorite, 'Touchez le cœur d’un morceau pour le retrouver ici.'),
  ajouts('Ajoutés récemment', Icons.new_releases_outlined, 'Les nouveaux fichiers apparaîtront ici.'),
  recents('Écoutés récemment', Icons.history, 'Vos dernières écoutes apparaîtront ici.'),
  plus('Les plus écoutés', Icons.trending_up, 'Vos morceaux préférés apparaîtront ici.');

  const _Auto(this.nom, this.icone, this.vide);
  final String nom;
  final IconData icone;
  final String vide;

  List<Morceau> morceaux(Services s) => switch (this) {
        favoris => s.bibliotheque.retrouver(s.carnet.favoris),
        ajouts => trier(s.bibliotheque.morceaux, Tri.ajout).take(100).toList(),
        recents => s.bibliotheque.retrouver(s.carnet.recents),
        plus => s.bibliotheque.retrouver(s.carnet.plusEcoutes),
      };
}

class PagePlaylists extends StatelessWidget {
  const PagePlaylists({super.key});

  Future<void> _creer(BuildContext context) async {
    final carnet = Services.de(context).carnet;
    final nom = await demanderNom(context, titre: 'Nouvelle playlist', valider: 'Créer');
    if (nom == null) return;
    final pl = await carnet.creerPlaylist(nom);
    if (context.mounted) ouvrir(context, PagePlaylist(pl));
  }

  @override
  Widget build(BuildContext context) {
    final s = Services.de(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Playlists'),
        actions: [
          IconButton(tooltip: 'Nouvelle playlist', onPressed: () => _creer(context), icon: const Icon(Icons.add)),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([s.carnet, s.bibliotheque, s.infos]),
        builder: (context, _) => ListView(children: [
          for (final a in _Auto.values)
            ListTile(
              leading: SizedBox.square(
                dimension: 48,
                child: Icon(a.icone, color: a == _Auto.favoris ? Theme.of(context).colorScheme.tertiary : null),
              ),
              title: Text(a.nom),
              subtitle: Text(compter(a.morceaux(s).length, 'titre')),
              onTap: () => ouvrir(context, _PageAuto(a)),
            ),
          const Divider(indent: 16, endIndent: 16, height: 24),
          if (s.carnet.playlists.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: OutlinedButton.icon(
                onPressed: () => _creer(context),
                icon: const Icon(Icons.add),
                label: const Text('Créer une playlist'),
              ),
            ),
          for (final pl in s.carnet.playlists)
            Builder(builder: (context) {
              final morceaux = s.bibliotheque.retrouver(pl.cles);
              return ListTile(
                leading: Pochette(morceaux.firstOrNull, cote: 48),
                title: Text(pl.nom, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(compter(morceaux.length, 'titre')),
                onTap: () => ouvrir(context, PagePlaylist(pl)),
              );
            }),
          const Divider(indent: 16, endIndent: 16, height: 24),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Text('Par style', style: Theme.of(context).textTheme.titleLarge),
          ),
          if (s.infos.stylesEnAttente case final n when n > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Style à trouver en ligne pour ${compter(n, 'artiste')}',
                  style: Theme.of(context).textTheme.bodyMedium),
            ),
          for (final g in s.bibliotheque.parStyle)
            ListTile(
              leading: Pochette(g.morceaux.first, cote: 48),
              title: Text(g.nom.isEmpty ? 'Sans style' : g.nom),
              subtitle: Text(g.detail),
              onTap: () => ouvrir(context, _PageStyle(g.nom)),
            ),
        ]),
      ),
    );
  }
}

class _PageAuto extends StatelessWidget {
  const _PageAuto(this.auto);

  final _Auto auto;

  @override
  Widget build(BuildContext context) {
    final s = Services.de(context);
    return Scaffold(
      appBar: AppBar(title: Text(auto.nom)),
      body: ListenableBuilder(
        listenable: Listenable.merge([s.carnet, s.bibliotheque]),
        builder: (context, _) {
          final liste = auto.morceaux(s);
          return liste.isEmpty ? Vide(auto.vide) : ListeMorceaux(liste, enPlaylist: true);
        },
      ),
      bottomNavigationBar: const SafeArea(child: MiniLecteur()),
    );
  }
}

/// Tous les morceaux d'un style ; nom vide : ceux qui n'en ont pas.
class _PageStyle extends StatelessWidget {
  const _PageStyle(this.nom);

  final String nom;

  @override
  Widget build(BuildContext context) {
    final s = Services.de(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(nom.isEmpty ? 'Sans style' : nom),
        actions: [
          if (nom.isNotEmpty)
            IconButton(
              tooltip: 'Ajouter des titres',
              onPressed: () async {
                final deja = {
                  for (final m in s.bibliotheque.morceaux)
                    if (s.bibliotheque.styleDe(m) == nom) m.cle,
                };
                final choix = await choisirMorceaux(context, nom, deja);
                if (choix != null) await s.carnet.noterStyle([for (final m in choix) m.cle], nom);
              },
              icon: const Icon(Icons.add),
            ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([s.carnet, s.bibliotheque]),
        builder: (context, _) {
          final liste = s.bibliotheque.parStyle.where((g) => g.nom == nom).firstOrNull?.morceaux ?? const [];
          if (liste.isEmpty) return const Vide('Plus aucun morceau ici.');
          return ListeMorceaux(
            liste,
            enPlaylist: true,
            parStyle: true,
            enTete: nom.isNotEmpty
                ? null
                : Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Text('Un appui long permet d’en choisir plusieurs et de leur donner un style.',
                        style: Theme.of(context).textTheme.bodyMedium),
                  ),
          );
        },
      ),
      bottomNavigationBar: const SafeArea(child: MiniLecteur()),
    );
  }
}

class PagePlaylist extends StatefulWidget {
  const PagePlaylist(this.playlist, {super.key});

  final Playlist playlist;

  @override
  State<PagePlaylist> createState() => _PagePlaylistState();
}

class _PagePlaylistState extends State<PagePlaylist> {
  bool _range = false;

  Future<void> _supprimer() async {
    final carnet = Services.de(context).carnet;
    final oui = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Supprimer « ${widget.playlist.nom} » ?'),
        content: const Text('Les morceaux restent sur le téléphone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Supprimer')),
        ],
      ),
    );
    if (oui != true || !mounted) return;
    Navigator.pop(context);
    await carnet.supprimerPlaylist(widget.playlist);
  }

  Future<void> _renommer() async {
    final carnet = Services.de(context).carnet;
    final nom = await demanderNom(
      context,
      titre: 'Renommer la playlist',
      valider: 'Renommer',
      depart: widget.playlist.nom,
    );
    if (nom != null) await carnet.renommerPlaylist(widget.playlist, nom);
  }

  @override
  Widget build(BuildContext context) {
    final s = Services.de(context);
    final pl = widget.playlist;
    return ListenableBuilder(
      listenable: Listenable.merge([s.carnet, s.bibliotheque]),
      builder: (context, _) {
        final liste = s.bibliotheque.retrouver(pl.cles);
        return Scaffold(
          appBar: AppBar(
            title: Text(pl.nom),
            actions: _range
                ? [TextButton(onPressed: () => setState(() => _range = false), child: const Text('Terminé'))]
                : [
                    IconButton(
                      tooltip: 'Ajouter des titres',
                      onPressed: () async {
                        final choix = await choisirMorceaux(context, pl.nom, pl.cles.toSet());
                        if (choix != null) await s.carnet.ajouterAPlaylist(pl, choix);
                      },
                      icon: const Icon(Icons.add),
                    ),
                    PopupMenuButton<VoidCallback>(
                      tooltip: 'Options de la playlist',
                      onSelected: (action) => action(),
                      itemBuilder: (_) => [
                        if (liste.length > 1)
                          PopupMenuItem(
                            value: () => setState(() => _range = true),
                            child: const Text("Changer l'ordre"),
                          ),
                        PopupMenuItem(value: _renommer, child: const Text('Renommer')),
                        PopupMenuItem(value: _supprimer, child: const Text('Supprimer')),
                      ],
                    ),
                  ],
          ),
          body: liste.isEmpty
              ? const Vide('Playlist vide. Dans la bibliothèque, un appui long sur un titre permet '
                  "d'en choisir plusieurs et de les ajouter ici.")
              : _range
                  ? ReorderableListView.builder(
                      itemCount: liste.length,
                      onReorderItem: (depart, a) {
                        if (a == depart) return;
                        final m = liste.removeAt(depart);
                        s.carnet.deplacerDansPlaylist(pl, m.cle, a < liste.length ? liste[a].cle : null);
                      },
                      itemBuilder: (context, i) => ListTile(
                        key: ValueKey(liste[i].cle),
                        leading: Pochette(liste[i], cote: 48),
                        title: Text(liste[i].titre, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(liste[i].artiste, maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: const Icon(Icons.drag_handle),
                      ),
                    )
                  : ListeMorceaux(liste, playlist: pl, enPlaylist: true),
          bottomNavigationBar: const SafeArea(child: MiniLecteur()),
        );
      },
    );
  }
}
