import 'package:material_ui/material_ui.dart';

import '../modeles.dart';
import 'liste_morceaux.dart';
import 'pochette.dart';
import 'services.dart';

/// Toute la bibliothèque, à cocher, pour remplir une playlist.
class PageChoix extends StatefulWidget {
  const PageChoix(this.nom, this.deja, {super.key});

  final String nom;

  /// Morceaux déjà dans la playlist : pas proposés.
  final Set<String> deja;

  @override
  State<PageChoix> createState() => _PageChoixState();
}

class _PageChoixState extends State<PageChoix> {
  final _champ = TextEditingController();
  final _choisis = <String>{};

  @override
  void dispose() {
    _champ.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = Services.de(context).bibliotheque;
    final texte = _champ.text.trim();
    final libres = (texte.isEmpty ? b.morceaux : chercher(b.morceaux, texte))
        .where((m) => !widget.deja.contains(m.cle))
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(_choisis.isEmpty ? 'Ajouter à « ${widget.nom} »' : compter(_choisis.length, 'titre')),
        actions: [
          TextButton(
            onPressed: _choisis.isEmpty ? null : () => Navigator.pop(context, b.retrouver(_choisis)),
            child: const Text('Ajouter'),
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            controller: _champ,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Titre, artiste ou album',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
          ),
        ),
        Expanded(
          child: libres.isEmpty
              ? const Vide('Aucun autre morceau.')
              : ListView.builder(
                  itemCount: libres.length,
                  itemBuilder: (context, i) {
                    final m = libres[i];
                    return CheckboxListTile(
                      value: _choisis.contains(m.cle),
                      onChanged: (oui) => setState(() => oui! ? _choisis.add(m.cle) : _choisis.remove(m.cle)),
                      secondary: Pochette(m, cote: 48),
                      title: Text(m.titre, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        [m.artiste, ?b.styleDe(m)].join(', '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
