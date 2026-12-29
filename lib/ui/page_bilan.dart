import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../donnees/bilan.dart';
import 'liste_morceaux.dart';
import 'services.dart';

/// Ce qu'on a écouté dans le mois, avec une carte à partager.
class PageBilan extends StatefulWidget {
  const PageBilan({super.key});

  @override
  State<PageBilan> createState() => _PageBilanState();
}

class _PageBilanState extends State<PageBilan> {
  DateTime _mois = DateTime(DateTime.now().year, DateTime.now().month);
  Bilan? _bilan;
  final _carte = GlobalKey();

  @override
  void initState() {
    super.initState();
    _lire();
  }

  Future<void> _lire() async {
    final mois = _mois;
    final ecoutes = await Services.de(context).carnet.ecoutes(mois, DateTime(mois.year, mois.month + 1));
    if (mounted && mois == _mois) setState(() => _bilan = Bilan(ecoutes));
  }

  void _changer(int pas) {
    setState(() {
      _mois = DateTime(_mois.year, _mois.month + pas);
      _bilan = null;
    });
    _lire();
  }

  Future<void> _partager() async {
    final android = Services.de(context).bibliotheque.android;
    final rendu = _carte.currentContext?.findRenderObject();
    if (rendu is! RenderRepaintBoundary) return;
    final image = await rendu.toImage(pixelRatio: 3);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (png != null) await android.partagerImage(png.buffer.asUint8List());
  }

  @override
  Widget build(BuildContext context) {
    final b = _bilan;
    final maintenant = DateTime.now();
    final dernier = _mois.year == maintenant.year && _mois.month == maintenant.month;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bilan du mois'),
        actions: [
          if (b != null && b.nombre > 0)
            IconButton(tooltip: 'Partager la carte', onPressed: _partager, icon: const Icon(Icons.share_outlined)),
        ],
      ),
      body: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(tooltip: 'Mois précédent', onPressed: () => _changer(-1), icon: const Icon(Icons.chevron_left)),
          SizedBox(
            width: 180,
            child: Text(nomMois(_mois), textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
          ),
          IconButton(
            tooltip: 'Mois suivant',
            onPressed: dernier ? null : () => _changer(1),
            icon: const Icon(Icons.chevron_right),
          ),
        ]),
        Expanded(
          child: b == null
              ? const Center(child: CircularProgressIndicator())
              : b.nombre == 0
                  ? const Vide('Aucune écoute ce mois-ci.')
                  : ListView(padding: const EdgeInsets.all(16), children: [
                      RepaintBoundary(key: _carte, child: _Carte(nomMois(_mois), b)),
                      _classement(context, 'Titres', b.titres),
                      _classement(context, 'Artistes', b.artistes),
                      _classement(context, 'Albums', b.albums),
                    ]),
        ),
      ]),
    );
  }

  Widget _classement(BuildContext context, String nom, List<Rang> rangs) {
    if (rangs.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 24),
      Text(nom, style: Theme.of(context).textTheme.titleLarge),
      for (final (i, r) in rangs.take(5).indexed)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: SizedBox(width: 28, child: Text('${i + 1}', style: Theme.of(context).textTheme.titleLarge)),
          title: Text(r.nom, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: r.detail.isEmpty ? null : Text(r.detail, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: Text(compterEcoutes(r.ecoutes), style: Theme.of(context).textTheme.bodyMedium),
        ),
    ]);
  }
}

String compterEcoutes(int n) => n > 1 ? '$n écoutes' : '$n écoute';

class _Carte extends StatelessWidget {
  const _Carte(this.mois, this.bilan);

  final String mois;
  final Bilan bilan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final couleurs = theme.colorScheme;
    Widget premier(String nom, List<Rang> rangs) => rangs.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(nom, style: theme.textTheme.bodyMedium),
              Text(rangs.first.nom, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleLarge),
            ]),
          );
    return ColoredBox(
      color: couleurs.surfaceContainerHighest,
      child: CustomPaint(
        painter: _SillonsCarte(couleurs.outline.withValues(alpha: .25)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Ma musique en $mois', style: theme.textTheme.bodyLarge),
            const SizedBox(height: 8),
            Text(formatTemps(bilan.temps),
                style: theme.textTheme.headlineMedium?.copyWith(fontSize: 44, color: couleurs.primary)),
            Text('${compterEcoutes(bilan.nombre)} sur ${bilan.jours} jour${bilan.jours > 1 ? 's' : ''}',
                style: theme.textTheme.bodyMedium),
            premier('Titre du mois', bilan.titres),
            premier('Artiste du mois', bilan.artistes),
            premier('Album du mois', bilan.albums),
            for (final badge in bilan.badges)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Row(spacing: 8, children: [
                  Icon(Icons.workspace_premium, color: couleurs.tertiary),
                  Expanded(child: Text(badge, style: theme.textTheme.bodyLarge)),
                ]),
              ),
            const SizedBox(height: 18),
            Text('Sillon', style: theme.textTheme.bodyMedium),
          ]),
        ),
      ),
    );
  }
}

class _SillonsCarte extends CustomPainter {
  _SillonsCarte(this.couleur);

  final Color couleur;

  @override
  void paint(Canvas toile, Size taille) {
    toile.clipRect(Offset.zero & taille);
    final trait = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = couleur;
    for (var r = 40.0; r < taille.width * .6; r += 14) {
      toile.drawCircle(Offset(taille.width, taille.height), r, trait);
    }
  }

  @override
  bool shouldRepaint(_SillonsCarte ancien) => ancien.couleur != couleur;
}
