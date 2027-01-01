import 'package:material_ui/material_ui.dart';

import '../donnees/bibliotheque.dart';
import '../donnees/carnet.dart';
import '../modeles.dart';
import 'actions.dart';
import 'liste_morceaux.dart';
import 'page_apparence.dart';
import 'page_infos.dart';
import 'page_son.dart';
import 'pochette.dart';
import 'services.dart';

List<Morceau> morceauxAVerifier(Bibliotheque b, Carnet carnet) =>
    b.morceaux.where((m) => carnet.infos[m.cle]?.origine == OrigineInfos.aVerifier).toList();

/// Morceaux pour lesquels le web a plusieurs réponses.
class PageAVerifier extends StatelessWidget {
  const PageAVerifier({super.key});

  @override
  Widget build(BuildContext context) {
    final Services(bibliotheque: b, :carnet) = Services.de(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Infos à vérifier')),
      body: ListenableBuilder(
        listenable: b,
        builder: (context, _) {
          final liste = morceauxAVerifier(b, carnet);
          if (liste.isEmpty) return const Vide('Tout est vérifié.');
          return ListView.builder(
            itemCount: liste.length,
            itemBuilder: (context, i) => ListTile(
              leading: Pochette(liste[i], cote: 48),
              title: Text(liste[i].titre, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(liste[i].artiste, maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: () => ouvrir(context, PageInfos(liste[i])),
            ),
          );
        },
      ),
    );
  }
}

Future<void> _restaurer(BuildContext context) async {
  final Services(bibliotheque: b, :carnet) = Services.de(context);
  final oui = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Restaurer une sauvegarde ?'),
      content: const Text('Elle remplace vos playlists, favoris, historique et réglages actuels.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Choisir le fichier')),
      ],
    ),
  );
  if (oui != true) return;
  final texte = await b.android.importer();
  if (texte == null) return;
  String message;
  try {
    await carnet.importer(texte);
    message = 'Sauvegarde restaurée';
  } on Exception {
    message = "Ce fichier n'est pas une sauvegarde de Sillon. Rien n'a changé.";
  }
  if (context.mounted) informer(context, message);
}

/// Morceaux retirés à la main, pour pouvoir changer d'avis.
class PageRetires extends StatelessWidget {
  const PageRetires({super.key});

  @override
  Widget build(BuildContext context) {
    final Services(bibliotheque: b, :carnet) = Services.de(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Morceaux retirés')),
      body: ListenableBuilder(
        listenable: b,
        builder: (context, _) => b.retires.isEmpty
            ? const Vide('Aucun morceau retiré.')
            : ListView.builder(
                itemCount: b.retires.length,
                itemBuilder: (context, i) {
                  final m = b.retires[i];
                  return ListTile(
                    leading: Pochette(m, cote: 48),
                    title: Text(m.titre, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(m.artiste, maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: TextButton(
                      onPressed: () => carnet.remettre({m.cle}),
                      child: const Text('Remettre'),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class PageReglages extends StatelessWidget {
  const PageReglages({super.key});

  @override
  Widget build(BuildContext context) {
    final Services(bibliotheque: b, :carnet, :reglages, :infos) = Services.de(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Réglages')),
      body: ListenableBuilder(
        listenable: Listenable.merge([b, reglages, infos]),
        builder: (context, _) => ListView(children: [
          ListTile(
            leading: const Icon(Icons.palette_outlined),
            title: const Text('Apparence'),
            subtitle: Text(reglages.palette.nom),
            onTap: () => ouvrir(context, const PageApparence()),
          ),
          ListTile(
            leading: const Icon(Icons.tune),
            title: const Text('Son'),
            subtitle: const Text('Égaliseur, vitesse, passage au morceau suivant'),
            onTap: () => ouvrir(context, const PageSon()),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.travel_explore),
            title: const Text('Compléter les infos en ligne'),
            subtitle: Text(
              infos.horsLigne
                  ? 'Pas de réponse : nouvel essai dans quelques minutes'
                  : 'Titre, artiste et durée sont envoyés à MusicBrainz, TheAudioDB et LRCLIB, qui fournissent les infos',
            ),
            value: reglages.enLigne ?? false,
            onChanged: (v) => reglages.changer(() => reglages.enLigne = v),
          ),
          if (morceauxAVerifier(b, carnet) case final liste when liste.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.rule),
              title: const Text('Infos à vérifier'),
              subtitle: Text(compter(liste.length, 'titre')),
              onTap: () => ouvrir(context, const PageAVerifier()),
            ),
          if (b.retires.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Morceaux retirés'),
              subtitle: Text(compter(b.retires.length, 'titre')),
              onTap: () => ouvrir(context, const PageRetires()),
            ),
          ListTile(
            leading: const Icon(Icons.save_alt),
            title: const Text('Sauvegarder mes données'),
            subtitle: const Text('Playlists, favoris, historique et réglages'),
            onTap: () async {
              final jour = DateTime.now().toIso8601String().substring(0, 10);
              final fait = await b.android.exporter('sillon-$jour.json', await carnet.exporter());
              if (fait && context.mounted) informer(context, 'Sauvegarde enregistrée');
            },
          ),
          ListTile(
            leading: const Icon(Icons.settings_backup_restore),
            title: const Text('Restaurer une sauvegarde'),
            onTap: () => _restaurer(context),
          ),
          ListTile(
            leading: const Icon(Icons.refresh),
            title: const Text('Actualiser la bibliothèque'),
            subtitle: Text(compter(b.morceaux.length, 'titre')),
            onTap: () {
              b.android.oublierPochettes();
              b.actualiser();
            },
          ),
          ListTile(
            leading: const Icon(Icons.battery_saver),
            title: const Text('La musique se coupe toute seule ?'),
            subtitle: const Text('Certains téléphones ferment les applis en arrière-plan. Dans les paramètres '
                'd’Android, rubrique Batterie, choisissez « Sans restriction ».'),
            onTap: b.android.ouvrirReglages,
          ),
          const Divider(indent: 16, endIndent: 16),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text('Dossiers affichés', style: Theme.of(context).textTheme.titleLarge),
          ),
          for (final (liste, visible) in [(b.dossiers, true), (b.dossiersMasques, false)])
            for (final d in liste)
              SwitchListTile(
                title: Text(d.nom),
                subtitle: Text(compter(d.morceaux.length, 'titre')),
                value: visible,
                onChanged: (v) => carnet.masquer(d.detail, masque: !v),
              ),
        ]),
      ),
    );
  }
}
