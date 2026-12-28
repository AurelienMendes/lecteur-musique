import 'package:material_ui/material_ui.dart';

import '../modeles.dart';
import 'liste_morceaux.dart';
import 'mini_lecteur.dart';
import 'pochette.dart';
import 'services.dart';

/// Page d'un album, d'un artiste ou d'un dossier.
class PageGroupe extends StatelessWidget {
  const PageGroupe.album(this.groupe, {super.key}) : _album = true, _dossier = false;
  const PageGroupe.artiste(this.groupe, {super.key}) : _album = false, _dossier = false;
  const PageGroupe.dossier(this.groupe, {super.key}) : _album = false, _dossier = true;

  final Groupe groupe;
  final bool _album;
  final bool _dossier;

  @override
  Widget build(BuildContext context) {
    final annee = groupe.morceaux.first.annee;
    return Scaffold(
      appBar: AppBar(
        title: _album ? null : Text(groupe.nom),
        actions: [
          if (_dossier)
            TextButton(
              onPressed: () {
                Services.de(context).carnet.masquer(groupe.detail, masque: true);
                Navigator.pop(context);
              },
              child: const Text('Masquer ce dossier'),
            ),
        ],
      ),
      body: ListeMorceaux(
        groupe.morceaux,
        numeros: _album,
        enTete: !_album
            ? null
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, spacing: 16, children: [
                  Pochette(groupe.morceaux.first, cote: 132, rayon: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                      Text(groupe.nom,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge),
                      Text(annee > 0 ? '${groupe.detail}, $annee' : groupe.detail,
                          style: Theme.of(context).textTheme.bodyMedium),
                    ]),
                  ),
                ]),
              ),
      ),
      bottomNavigationBar: const SafeArea(child: MiniLecteur()),
    );
  }
}
