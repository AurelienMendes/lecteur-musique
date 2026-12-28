import 'package:material_ui/material_ui.dart';

import '../lecture/lecteur.dart';
import '../lecture/ordre.dart';
import '../modeles.dart';
import 'services.dart';

const _hauteurLigne = 64.0;

/// File d'attente : on touche pour jouer, on glisse pour ranger ou retirer.
void ouvrirFile(BuildContext context) {
  final lecteur = Services.de(context).lecteur;
  final ici = lecteur.file.value.indexWhere((e) => e == lecteur.courant.value);
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => FractionallySizedBox(heightFactor: .85, child: _File(lecteur, ici < 0 ? 0 : ici)),
  );
}

class _File extends StatefulWidget {
  const _File(this.lecteur, this.depart);

  final Lecteur lecteur;
  final int depart;

  @override
  State<_File> createState() => _FileState();
}

class _FileState extends State<_File> {
  late final _defilement = ScrollController(initialScrollOffset: widget.depart * _hauteurLigne);

  @override
  void dispose() {
    _defilement.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lecteur = widget.lecteur;
    return ListenableBuilder(
      listenable: Listenable.merge([lecteur.file, lecteur.courant]),
      builder: (context, _) {
        final file = lecteur.file.value;
        final erreur = Theme.of(context).colorScheme.error;
        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
            child: Row(children: [
              Expanded(child: Text("File d'attente", style: Theme.of(context).textTheme.titleLarge)),
              Text(compter(file.length, 'titre'), style: Theme.of(context).textTheme.bodyMedium),
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  lecteur.vider();
                },
                child: const Text('Vider'),
              ),
            ]),
          ),
          Expanded(
            child: ReorderableListView.builder(
              scrollController: _defilement,
              buildDefaultDragHandles: false,
              itemExtent: _hauteurLigne,
              itemCount: file.length,
              onReorder: (depart, avant) => lecteur.deplacer(depart, arrivee(depart, avant)),
              itemBuilder: (context, i) {
                final e = file[i];
                final joue = e == lecteur.courant.value;
                return Dismissible(
                  key: ObjectKey(e),
                  background: ColoredBox(color: erreur),
                  onDismissed: (_) => lecteur.retirer(e),
                  child: ListTile(
                    contentPadding: const EdgeInsets.only(left: 16),
                    selected: joue,
                    leading: SizedBox(
                      width: 28,
                      child: joue ? const Icon(Icons.graphic_eq) : Text('${i + 1}'),
                    ),
                    title: Text(e.contenu.titre, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(e.contenu.artiste, maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: ReorderableDragStartListener(
                      index: i,
                      child: const Padding(
                        padding: EdgeInsets.all(16),
                        child: Icon(Icons.drag_handle, semanticLabel: 'Déplacer'),
                      ),
                    ),
                    onTap: () => lecteur.skipToQueueItem(i),
                  ),
                );
              },
            ),
          ),
        ]);
      },
    );
  }
}
