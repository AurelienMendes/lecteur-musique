import 'package:material_ui/material_ui.dart';

import '../lecture/lecteur.dart';
import '../modeles.dart';
import 'actions.dart';
import 'pochette.dart';
import 'services.dart';

/// Liste de morceaux : boutons Lire et Mélanger, menu, sélection par appui long.
class ListeMorceaux extends StatefulWidget {
  const ListeMorceaux(
    this.morceaux, {
    super.key,
    this.enTete,
    this.tri,
    this.playlist,
    this.numeros = false,
    this.boutons = true,
    this.enPlaylist = false,
    this.parStyle = false,
  });

  final List<Morceau> morceaux;
  final Widget? enTete;

  /// Bouton de tri, à droite du nombre de titres.
  final Widget? tri;
  final Playlist? playlist;

  /// Numéro de piste à la place de la pochette (page d'un album).
  final bool numeros;
  final bool boutons;

  /// Lancée d'ici, la musique peut s'enchaîner au tempo.
  final bool enPlaylist;

  /// Page d'un style : la sélection permet d'en changer.
  final bool parStyle;

  @override
  State<ListeMorceaux> createState() => _ListeMorceauxState();
}

class _ListeMorceauxState extends State<ListeMorceaux> {
  final _choisis = <String>{};
  final _defilement = ScrollController();

  @override
  void dispose() {
    _defilement.dispose();
    super.dispose();
  }

  void _choisir(Morceau m) => setState(() {
        if (!_choisis.remove(m.cle)) _choisis.add(m.cle);
      });

  void _fini() => setState(_choisis.clear);

  @override
  Widget build(BuildContext context) {
    final liste = widget.morceaux;
    final lecteur = Services.de(context).lecteur;
    return PopScope(
      canPop: _choisis.isEmpty,
      onPopInvokedWithResult: (sorti, _) {
        if (!sorti) _fini();
      },
      child: Column(children: [
        if (_choisis.isNotEmpty) _barreSelection(context),
        Expanded(
          child: Scrollbar(
            controller: _defilement,
            interactive: true,
            child: ListView.builder(
              controller: _defilement,
              itemCount: liste.length + 1,
              itemBuilder: (context, i) {
                if (i == 0) return _haut(context, lecteur);
                final m = liste[i - 1];
                return LigneMorceau(
                  m,
                  numero: widget.numeros ? m.piste % 1000 : null,
                  choisi: _choisis.isEmpty ? null : _choisis.contains(m.cle),
                  playlist: widget.playlist,
                  onLong: () => _choisir(m),
                  onTap: () => _choisis.isEmpty ? lecteur.jouer(liste, debut: i - 1, playlist: widget.enPlaylist) : _choisir(m),
                );
              },
            ),
          ),
        ),
      ]),
    );
  }

  Widget _haut(BuildContext context, Lecteur lecteur) {
    final liste = widget.morceaux;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ?widget.enTete,
      if (widget.boutons && liste.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => lecteur.jouer(liste, debut: 0, melange: false, playlist: widget.enPlaylist),
                icon: const Icon(Icons.play_arrow),
                label: const Text('Lire'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () => lecteur.jouer(liste, melange: true, playlist: widget.enPlaylist),
                icon: const Icon(Icons.shuffle),
                label: const Text('Mélanger'),
              ),
            ),
          ]),
        ),
      if (widget.boutons && widget.enPlaylist && liste.length > 2)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: OutlinedButton.icon(
            onPressed: () => jouerOrdreDj(context, liste),
            icon: const Icon(Icons.auto_awesome_motion_outlined),
            label: const Text('Ordre DJ'),
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
        child: Row(children: [
          Expanded(child: Text(compter(liste.length, 'titre'), style: Theme.of(context).textTheme.bodyMedium)),
          widget.tri ?? const SizedBox(height: 40),
        ]),
      ),
    ]);
  }

  Widget _barreSelection(BuildContext context) {
    final services = Services.de(context);
    List<Morceau> choix() => widget.morceaux.where((m) => _choisis.contains(m.cle)).toList();
    final playlist = widget.playlist;
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Row(children: [
        IconButton(tooltip: 'Quitter la sélection', onPressed: _fini, icon: const Icon(Icons.close)),
        Expanded(
          child: Text(compter(_choisis.length, 'titre'), style: Theme.of(context).textTheme.bodyLarge),
        ),
        IconButton(
          tooltip: 'Tout sélectionner',
          onPressed: () => setState(() => _choisis.addAll(widget.morceaux.map((m) => m.cle))),
          icon: const Icon(Icons.select_all),
        ),
        IconButton(
          tooltip: 'Ajouter à la file',
          onPressed: () {
            services.lecteur.ajouterALaFile(choix());
            informer(context, 'Ajouté à la fin de la file');
            _fini();
          },
          icon: const Icon(Icons.queue_music),
        ),
        IconButton(
          tooltip: 'Ajouter à une playlist',
          onPressed: () async {
            await choisirPlaylist(context, choix());
            if (mounted) _fini();
          },
          icon: const Icon(Icons.playlist_add),
        ),
        if (widget.parStyle)
          IconButton(
            tooltip: 'Changer le style',
            onPressed: () async {
              await choisirStyle(context, choix());
              if (mounted) _fini();
            },
            icon: const Icon(Icons.sell_outlined),
          ),
        IconButton(
          tooltip: 'Retirer de la bibliothèque',
          onPressed: () {
            retirerDeBibliotheque(context, choix());
            _fini();
          },
          icon: const Icon(Icons.delete_outline),
        ),
        if (playlist != null)
          IconButton(
            tooltip: 'Retirer de la playlist',
            onPressed: () {
              services.carnet.retirerDePlaylist(playlist, {..._choisis});
              _fini();
            },
            icon: const Icon(Icons.remove_circle_outline),
          ),
      ]),
    );
  }
}

class LigneMorceau extends StatelessWidget {
  const LigneMorceau(
    this.morceau, {
    super.key,
    required this.onTap,
    this.onLong,
    this.numero,
    this.choisi,
    this.playlist,
  });

  final Morceau morceau;
  final VoidCallback onTap;
  final VoidCallback? onLong;
  final int? numero;

  /// null : pas de sélection en cours.
  final bool? choisi;
  final Playlist? playlist;

  @override
  Widget build(BuildContext context) {
    final lecteur = Services.de(context).lecteur;
    final n = numero;
    return ValueListenableBuilder(
      valueListenable: lecteur.courant,
      builder: (context, courant, _) {
        final joue = courant?.contenu.cle == morceau.cle;
        return ListTile(
          contentPadding: const EdgeInsets.only(left: 16, right: 4),
          selected: joue || (choisi ?? false),
          selectedTileColor: (choisi ?? false) ? null : Colors.transparent,
          leading: choisi != null
              ? SizedBox.square(
                  dimension: 48,
                  child: Icon(choisi! ? Icons.check_circle : Icons.circle_outlined),
                )
              : n != null
                  ? SizedBox(
                      width: 32,
                      child: Center(
                        child: joue ? const Icon(Icons.graphic_eq, size: 20) : Text(n == 0 ? '–' : '$n'),
                      ),
                    )
                  : Pochette(morceau, cote: 48),
          title: Text(morceau.titre, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(morceau.artiste, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(
              formatDuree(morceau.duree),
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
            IconButton(
              tooltip: 'Options pour ${morceau.titre}',
              onPressed: () => menuMorceau(context, morceau, playlist: playlist),
              icon: const Icon(Icons.more_vert),
            ),
          ]),
          onTap: onTap,
          onLongPress: onLong,
        );
      },
    );
  }
}

/// Écran ou onglet vide : dit quoi faire.
class Vide extends StatelessWidget {
  const Vide(this.texte, {super.key, this.action});

  final String texte;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, spacing: 20, children: [
            Text(texte, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
            ?action,
          ]),
        ),
      );
}
