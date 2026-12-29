import 'package:material_ui/material_ui.dart';

import '../modeles.dart';
import 'actions.dart';
import 'liste_morceaux.dart';
import 'page_bilan.dart';
import 'page_groupe.dart';
import 'pochette.dart';
import 'services.dart';

/// Des idées d'écoute tirées de l'historique, sans rien envoyer en ligne.
class PagePourVous extends StatelessWidget {
  const PagePourVous({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Services.de(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Pour vous')),
      body: ListenableBuilder(
        listenable: Listenable.merge([s.bibliotheque, s.carnet]),
        builder: (context, _) {
          final tous = s.bibliotheque.morceaux;
          if (tous.isEmpty) return const Vide('Vos idées d’écoute apparaîtront ici.');
          final il30jours = DateTime.now().subtract(const Duration(days: 30));
          // Déjà aimés, mais plus écoutés depuis un mois.
          final oublies = s.bibliotheque
              .retrouver({...s.carnet.favoris, ...s.carnet.plusEcoutes})
              .where((m) => s.carnet.derniereEcoute(m)?.isBefore(il30jours) ?? true)
              .toList();
          final jamais = tous.where((m) => s.carnet.nbEcoutes(m) == 0).toList();
          final recents = s.bibliotheque.retrouver(s.carnet.recents);
          final albums = <Object, Groupe>{};
          for (final m in recents) {
            albums.putIfAbsent(m.cleAlbum, () => s.bibliotheque.albumDe(m));
          }
          return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
            _Mix('Tout mélanger', compter(tous.length, 'titre'), tous),
            if (jamais.isNotEmpty && jamais.length < tous.length)
              _Mix('Jamais écoutés', compter(jamais.length, 'titre'), jamais),
            if (oublies.isNotEmpty) _Mix('À redécouvrir', compter(oublies.length, 'titre'), oublies),
            ListTile(
              leading: const SizedBox.square(dimension: 56, child: Icon(Icons.insights, size: 30)),
              title: const Text('Bilan du mois'),
              subtitle: const Text('Temps d’écoute, titres et artistes préférés'),
              onTap: () => ouvrir(context, const PageBilan()),
            ),
            if (albums.isNotEmpty)
              _Rangee('Reprendre un album', [
                for (final a in albums.values.take(12))
                  (a.morceaux.first, a.nom, () => ouvrir(context, PageGroupe.album(a))),
              ]),
            _Rangee('Ajoutés récemment', [
              for (final (i, m) in trier(tous, Tri.ajout).take(12).indexed)
                (m, m.titre, () => s.lecteur.jouer(trier(tous, Tri.ajout).take(50).toList(), debut: i)),
            ]),
          ]);
        },
      ),
    );
  }
}

class _Mix extends StatelessWidget {
  const _Mix(this.nom, this.detail, this.morceaux);

  final String nom;
  final String detail;
  final List<Morceau> morceaux;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Pochette(morceaux.first, cote: 56, rayon: 28),
        title: Text(nom),
        subtitle: Text(detail),
        trailing: const Icon(Icons.shuffle),
        onTap: () => Services.de(context).lecteur.jouer(morceaux, melange: true),
      );
}

class _Rangee extends StatelessWidget {
  const _Rangee(this.nom, this.cartes);

  final String nom;
  final List<(Morceau, String, VoidCallback)> cartes;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
          child: Text(nom, style: Theme.of(context).textTheme.titleLarge),
        ),
        SizedBox(
          height: 136 + MediaQuery.textScalerOf(context).scale(46),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: cartes.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final (m, titre, action) = cartes[i];
              return InkWell(
                onTap: action,
                child: SizedBox(
                  width: 128,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
                    Pochette(m, cote: 128, rayon: 8),
                    Text(titre,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyLarge),
                  ]),
                ),
              );
            },
          ),
        ),
      ]);
}
