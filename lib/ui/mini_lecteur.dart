import 'package:material_ui/material_ui.dart';

import 'page_lecture.dart';
import 'pochette.dart';
import 'services.dart';

/// Barre du morceau en cours, en bas de tous les écrans.
class MiniLecteur extends StatelessWidget {
  const MiniLecteur({super.key});

  @override
  Widget build(BuildContext context) {
    final lecteur = Services.de(context).lecteur;
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([lecteur.courant, Services.de(context).bibliotheque]),
      builder: (context, _) {
        final m = lecteur.courant.value?.contenu;
        if (m == null) return const SizedBox.shrink();
        return Material(
          color: theme.colorScheme.surfaceContainerHighest,
          child: InkWell(
            onTap: () => ouvrirLecture(context),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              StreamBuilder(
                stream: lecteur.positions,
                builder: (context, _) {
                  final total = lecteur.duree.inMilliseconds;
                  return LinearProgressIndicator(
                    minHeight: 3,
                    value: total == 0 ? 0 : (lecteur.position.inMilliseconds / total).clamp(0, 1),
                    backgroundColor: Colors.transparent,
                  );
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                child: Row(children: [
                  Pochette(m, cote: 44, rayon: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(m.titre, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyLarge),
                      Text(m.artiste, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium),
                    ]),
                  ),
                  ValueListenableBuilder(
                    valueListenable: lecteur.enLecture,
                    builder: (context, joue, _) => IconButton(
                      tooltip: joue ? 'Pause' : 'Lecture',
                      iconSize: 32,
                      onPressed: lecteur.basculer,
                      icon: Icon(joue ? Icons.pause : Icons.play_arrow),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Morceau suivant',
                    onPressed: lecteur.skipToNext,
                    icon: const Icon(Icons.skip_next),
                  ),
                ]),
              ),
            ]),
          ),
        );
      },
    );
  }
}
