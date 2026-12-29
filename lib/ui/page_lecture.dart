import 'package:just_audio/just_audio.dart' show LoopMode;
import 'package:material_ui/material_ui.dart';

import '../lecture/lecteur.dart';
import '../modeles.dart';
import 'actions.dart';
import 'disque.dart';
import 'feuille_file.dart';
import 'page_son.dart';
import 'services.dart';
import 'theme.dart';
import 'vue_paroles.dart';

void ouvrirLecture(BuildContext context) => Navigator.of(context).push(
      PageRouteBuilder<void>(
        pageBuilder: (context, _, _) =>
            Fond(image: Services.de(context).reglages.image, child: const PageLecture()),
        transitionsBuilder: (_, animation, _, enfant) => SlideTransition(
          position: Tween(begin: const Offset(0, 1), end: Offset.zero)
              .animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
          child: enfant,
        ),
      ),
    );

class PageLecture extends StatefulWidget {
  const PageLecture({super.key});

  @override
  State<PageLecture> createState() => _PageLectureState();
}

class _PageLectureState extends State<PageLecture> {
  bool _paroles = false;

  @override
  Widget build(BuildContext context) {
    final Services(:lecteur, :carnet, :bibliotheque) = Services.de(context);
    return ListenableBuilder(
      listenable: Listenable.merge([lecteur.courant, bibliotheque]),
      builder: (context, _) {
        final m = lecteur.courant.value?.contenu;
        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              tooltip: 'Réduire',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.keyboard_arrow_down, size: 32),
            ),
            actions: [
              IconButton(
                tooltip: _paroles ? 'Voir la pochette' : 'Voir les paroles',
                isSelected: _paroles,
                onPressed: () => setState(() => _paroles = !_paroles),
                icon: Icon(_paroles ? Icons.album : Icons.lyrics_outlined),
              ),
              IconButton(
                tooltip: 'Son',
                onPressed: () => ouvrir(context, const PageSon()),
                icon: const Icon(Icons.tune),
              ),
              ListenableBuilder(
                listenable: Listenable.merge([lecteur.arretPrevu, lecteur.arretFinMorceau]),
                builder: (context, _) {
                  final active = lecteur.arretPrevu.value != null || lecteur.arretFinMorceau.value;
                  return IconButton(
                    tooltip: 'Minuterie de sommeil',
                    isSelected: active,
                    onPressed: () => _minuterie(context, lecteur),
                    icon: Icon(active ? Icons.bedtime : Icons.bedtime_outlined),
                  );
                },
              ),
              IconButton(
                tooltip: "File d'attente",
                onPressed: () => ouvrirFile(context),
                icon: const Icon(Icons.queue_music),
              ),
              if (m != null)
                IconButton(
                  tooltip: 'Options',
                  onPressed: () => menuMorceau(context, m),
                  icon: const Icon(Icons.more_vert),
                ),
            ],
          ),
          body: m == null
              ? const Center(child: Text('Aucun morceau en cours'))
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                    child: Column(children: [
                      Expanded(
                        child: _paroles ? VueParoles(m) : StreamBuilder(
                          stream: lecteur.positions,
                          builder: (context, _) => Disque(
                            morceau: m,
                            position: lecteur.position,
                            duree: lecteur.duree,
                            onChercher: lecteur.seek,
                            onSuivant: lecteur.skipToNext,
                            onPrecedent: lecteur.skipToPrevious,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _temps(context, lecteur),
                      const SizedBox(height: 16),
                      Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                            Text(m.titre,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.headlineMedium),
                            Text(m.artiste,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyLarge),
                          ]),
                        ),
                        ListenableBuilder(
                          listenable: carnet,
                          builder: (context, _) {
                            final favori = carnet.estFavori(m);
                            return IconButton(
                              tooltip: favori ? 'Retirer des favoris' : 'Ajouter aux favoris',
                              iconSize: 30,
                              color: favori ? Theme.of(context).colorScheme.tertiary : null,
                              onPressed: () => carnet.basculerFavori(m),
                              icon: Icon(favori ? Icons.favorite : Icons.favorite_border),
                            );
                          },
                        ),
                      ]),
                      const SizedBox(height: 20),
                      _commandes(context, lecteur),
                    ]),
                  ),
                ),
        );
      },
    );
  }

  Widget _temps(BuildContext context, Lecteur lecteur) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            tooltip: 'Reculer de 10 secondes',
            onPressed: lecteur.rewind,
            icon: const Icon(Icons.replay_10),
          ),
          SizedBox(
            width: 140,
            child: StreamBuilder(
              stream: lecteur.positions,
              builder: (context, _) => Text(
                '${formatDuree(lecteur.position)} / ${formatDuree(lecteur.duree)}',
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Avancer de 10 secondes',
            onPressed: lecteur.fastForward,
            icon: const Icon(Icons.forward_10),
          ),
        ],
      );

  Widget _commandes(BuildContext context, Lecteur lecteur) {
    final accent = Theme.of(context).colorScheme.primary;
    return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      ValueListenableBuilder(
        valueListenable: lecteur.aleatoire,
        builder: (context, actif, _) => IconButton(
          tooltip: actif ? 'Lecture aléatoire activée' : 'Lecture aléatoire désactivée',
          color: actif ? accent : null,
          onPressed: lecteur.basculerAleatoire,
          icon: Icon(actif ? Icons.shuffle_on_outlined : Icons.shuffle),
        ),
      ),
      IconButton(
        tooltip: 'Morceau précédent',
        iconSize: 40,
        onPressed: lecteur.skipToPrevious,
        icon: const Icon(Icons.skip_previous),
      ),
      ValueListenableBuilder(
        valueListenable: lecteur.enLecture,
        builder: (context, joue, _) => IconButton.filled(
          tooltip: joue ? 'Pause' : 'Lecture',
          iconSize: 44,
          padding: const EdgeInsets.all(16),
          onPressed: lecteur.basculer,
          icon: Icon(joue ? Icons.pause : Icons.play_arrow),
        ),
      ),
      IconButton(
        tooltip: 'Morceau suivant',
        iconSize: 40,
        onPressed: lecteur.skipToNext,
        icon: const Icon(Icons.skip_next),
      ),
      ValueListenableBuilder(
        valueListenable: lecteur.repetition,
        builder: (context, mode, _) => IconButton(
          tooltip: switch (mode) {
            LoopMode.off => 'Répétition désactivée',
            LoopMode.all => 'Répéter toute la file',
            LoopMode.one => 'Répéter ce morceau',
          },
          color: mode == LoopMode.off ? null : accent,
          onPressed: lecteur.changerRepetition,
          icon: Icon(switch (mode) {
            LoopMode.off => Icons.repeat,
            LoopMode.all => Icons.repeat_on_outlined,
            LoopMode.one => Icons.repeat_one_on_outlined,
          }),
        ),
      ),
    ]);
  }

  Future<void> _minuterie(BuildContext context, Lecteur lecteur) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (feuille) {
          void choisir(VoidCallback action, String message) {
            action();
            Navigator.pop(feuille);
            informer(context, message);
          }

          final prevu = lecteur.arretPrevu.value;
          final active = prevu != null || lecteur.arretFinMorceau.value;
          return SafeArea(
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                ListTile(
                  title: const Text('Arrêter la musique'),
                  subtitle: Text(prevu != null
                      ? 'Prévu à ${prevu.hour} h ${prevu.minute.toString().padLeft(2, '0')}'
                      : active
                          ? 'Prévu à la fin du morceau'
                          : 'Choisir quand la lecture se met en pause'),
                ),
                for (final minutes in const [15, 30, 45, 60, 90])
                  ListTile(
                    title: Text('Dans $minutes minutes'),
                    onTap: () => choisir(
                      () => lecteur.programmerArret(Duration(minutes: minutes)),
                      'Pause dans $minutes minutes',
                    ),
                  ),
                ListTile(
                  title: const Text('À la fin du morceau'),
                  onTap: () => choisir(lecteur.arreterFinMorceau, 'Pause à la fin du morceau'),
                ),
                if (active)
                  ListTile(
                    title: Text(
                      'Désactiver la minuterie',
                      style: TextStyle(color: Theme.of(context).colorScheme.error),
                    ),
                    onTap: () => choisir(lecteur.annulerMinuterie, 'Minuterie désactivée'),
                  ),
              ]),
            ),
          );
        },
      );
}
