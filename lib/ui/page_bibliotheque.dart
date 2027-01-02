import 'package:material_ui/material_ui.dart';

import '../modeles.dart';
import 'actions.dart';
import 'liste_morceaux.dart';
import 'page_groupe.dart';
import 'page_reglages.dart';
import 'pochette.dart';
import 'services.dart';

class PageBibliotheque extends StatefulWidget {
  const PageBibliotheque({super.key});

  @override
  State<PageBibliotheque> createState() => _PageBibliothequeState();
}

class _PageBibliothequeState extends State<PageBibliotheque> {
  late Tri _tri = Tri.values.asNameMap()[Services.de(context).carnet.lireEtat('tri')] ?? Tri.titre;

  void _trier(Tri tri) {
    setState(() => _tri = tri);
    Services.de(context).carnet.ecrireEtat('tri', tri.name);
  }

  @override
  Widget build(BuildContext context) {
    final b = Services.de(context).bibliotheque;
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Bibliothèque'),
          actions: [
            IconButton(
              tooltip: 'Réglages',
              onPressed: () => ouvrir(context, const PageReglages()),
              icon: const Icon(Icons.settings_outlined),
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            dividerHeight: 0,
            tabs: [Tab(text: 'Titres'), Tab(text: 'Albums'), Tab(text: 'Artistes'), Tab(text: 'Dossiers')],
          ),
        ),
        body: ListenableBuilder(
          listenable: b,
          builder: (context, _) => b.morceaux.isEmpty && b.dossiersMasques.isEmpty
              ? Vide(
                  'Aucun fichier audio sur ce téléphone. Copiez-en dans le dossier Music, puis actualisez.',
                  action: FilledButton(onPressed: b.actualiser, child: const Text('Actualiser')),
                )
              : TabBarView(children: [
                  ListeMorceaux(
                    _tri == Tri.titre ? b.morceaux : trier(b.morceaux, _tri),
                    enTete: const _EnLigne(),
                    tri: PopupMenuButton<Tri>(
                      tooltip: 'Trier les titres',
                      initialValue: _tri,
                      onSelected: _trier,
                      itemBuilder: (_) => [
                        for (final t in Tri.values) PopupMenuItem(value: t, child: Text(t.nom)),
                      ],
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(spacing: 6, children: [
                          Text(_tri.nom, style: Theme.of(context).textTheme.bodyMedium),
                          const Icon(Icons.sort, size: 20),
                        ]),
                      ),
                    ),
                  ),
                  GridView.builder(
                    padding: const EdgeInsets.all(16),
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 220,
                      mainAxisSpacing: 16,
                      crossAxisSpacing: 16,
                      mainAxisExtent: 172 + MediaQuery.textScalerOf(context).scale(48),
                    ),
                    itemCount: b.albums.length,
                    itemBuilder: (context, i) => _Album(b.albums[i]),
                  ),
                  _liste(b.artistes, Icons.person_outline, PageGroupe.artiste),
                  _liste(b.dossiers, Icons.folder_outlined, PageGroupe.dossier),
                ]),
        ),
      ),
    );
  }

  Widget _liste(List<Groupe> groupes, IconData icone, Widget Function(Groupe) page) => ListView.builder(
        itemCount: groupes.length,
        itemBuilder: (context, i) {
          final g = groupes[i];
          final nombre = compter(g.morceaux.length, 'titre');
          return ListTile(
            leading: SizedBox.square(dimension: 40, child: Icon(icone)),
            title: Text(g.nom, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(g.detail == nombre || g.detail.isEmpty ? nombre : '$nombre dans ${g.detail}',
                maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: () => ouvrir(context, page(g)),
          );
        },
      );
}

/// Propose une fois de compléter les infos en ligne, puis montre l'avancement.
class _EnLigne extends StatelessWidget {
  const _EnLigne();

  @override
  Widget build(BuildContext context) {
    final Services(:reglages, :infos, :bibliotheque, :carnet, :lecteur) = Services.de(context);
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([reglages, infos, bibliotheque, lecteur.tempsAMesurer]),
      builder: (context, _) {
        if (reglages.enLigne == null) {
          return ColoredBox(
            color: theme.colorScheme.surfaceContainer,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
                Text('Compléter les morceaux en ligne ?', style: theme.textTheme.bodyLarge),
                Text(
                  "Pour trouver l'artiste, l'album, la pochette et les paroles manquants, Sillon envoie le titre, "
                  "l'artiste et la durée à MusicBrainz, TheAudioDB et LRCLIB. Vos fichiers ne sont pas modifiés.",
                  style: theme.textTheme.bodyMedium,
                ),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TextButton(
                    onPressed: () => reglages.changer(() => reglages.enLigne = false),
                    child: const Text('Non merci'),
                  ),
                  FilledButton(
                    onPressed: () => reglages.changer(() => reglages.enLigne = true),
                    child: const Text('Compléter'),
                  ),
                ]),
              ]),
            ),
          );
        }
        if (infos.enCours && infos.restants == 0 && infos.pochettesEnAttente > 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text('Recherche des pochettes : encore ${infos.pochettesEnAttente}',
                style: theme.textTheme.bodyMedium),
          );
        }
        if (infos.restants == 0) {
          final n = morceauxAVerifier(bibliotheque, carnet).length;
          final tempos = lecteur.tempsAMesurer.value;
          if (n == 0 && tempos > 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text('Mesure du tempo : encore ${compter(tempos, 'titre')}', style: theme.textTheme.bodyMedium),
            );
          }
          if (n == 0) return const SizedBox.shrink();
          return ListTile(
            leading: const Icon(Icons.rule),
            title: Text('${compter(n, 'titre')} à vérifier'),
            subtitle: const Text('Plusieurs réponses possibles : choisissez la bonne'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => ouvrir(context, const PageAVerifier()),
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Text('Recherche des infos en ligne : encore ${compter(infos.restants, 'titre')}',
              style: theme.textTheme.bodyMedium),
        );
      },
    );
  }
}

class _Album extends StatelessWidget {
  const _Album(this.album);

  final Groupe album;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => ouvrir(context, PageGroupe.album(album)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: LayoutBuilder(
              builder: (_, place) => Pochette(
                album.morceaux.first,
                cote: place.biggest.shortestSide,
                rayon: 10,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(album.nom,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodyLarge),
          Text(album.detail,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodyMedium),
        ]),
      );
}
