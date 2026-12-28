import 'package:material_ui/material_ui.dart';

import '../modeles.dart';
import 'liste_morceaux.dart';
import 'services.dart';

class PageRecherche extends StatefulWidget {
  const PageRecherche({super.key});

  @override
  State<PageRecherche> createState() => _PageRechercheState();
}

class _PageRechercheState extends State<PageRecherche> {
  final _champ = TextEditingController();

  @override
  void dispose() {
    _champ.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = Services.de(context).bibliotheque;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 76,
        title: TextField(
          controller: _champ,
          textInputAction: TextInputAction.search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Titre, artiste ou album',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _champ.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Effacer',
                    onPressed: () => setState(_champ.clear),
                    icon: const Icon(Icons.close),
                  ),
            filled: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
          ),
        ),
      ),
      body: ListenableBuilder(
        listenable: b,
        builder: (context, _) {
          final texte = _champ.text.trim();
          if (texte.isEmpty) return const Vide('Cherchez parmi tous vos morceaux, avec ou sans accents.');
          final trouves = chercher(b.morceaux, texte);
          return trouves.isEmpty
              ? Vide('Aucun morceau pour « $texte ».')
              : ListeMorceaux(trouves, key: ValueKey(texte), boutons: false);
        },
      ),
    );
  }
}
