import 'package:material_ui/material_ui.dart';

import '../modeles.dart';
import 'services.dart';

class PageReglages extends StatelessWidget {
  const PageReglages({super.key});

  @override
  Widget build(BuildContext context) {
    final Services(bibliotheque: b, :carnet) = Services.de(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Réglages')),
      body: ListenableBuilder(
        listenable: b,
        builder: (context, _) => ListView(children: [
          ListTile(
            leading: const Icon(Icons.refresh),
            title: const Text('Actualiser la bibliothèque'),
            subtitle: Text(compter(b.morceaux.length, 'titre')),
            onTap: () {
              b.mediatheque.oublierPochettes();
              b.actualiser();
            },
          ),
          ListTile(
            leading: const Icon(Icons.battery_saver),
            title: const Text('La musique se coupe toute seule ?'),
            subtitle: const Text('Certains téléphones ferment les applis en arrière-plan. Dans les paramètres '
                'd’Android, rubrique Batterie, choisissez « Sans restriction ».'),
            onTap: b.mediatheque.ouvrirReglages,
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
