import 'package:material_ui/material_ui.dart';

import '../donnees/reglages.dart';
import 'services.dart';

class PageApparence extends StatelessWidget {
  const PageApparence({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Services.de(context);
    final r = s.reglages;
    return Scaffold(
      appBar: AppBar(title: const Text('Apparence')),
      body: ListenableBuilder(
        listenable: r,
        builder: (context, _) => ListView(padding: const EdgeInsets.all(16), children: [
          SegmentedButton<Mode>(
            showSelectedIcon: false,
            segments: [for (final m in Mode.values) ButtonSegment(value: m, label: Text(m.nom))],
            selected: {r.mode},
            onSelectionChanged: (c) => r.changer(() => r.mode = c.first),
          ),
          const SizedBox(height: 28),
          Text('Couleurs', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          for (final p in Palette.values)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: _Apercu(p),
              title: Text(p.nom),
              trailing: p == r.palette ? const Icon(Icons.check, semanticLabel: 'Choisie') : null,
              onTap: () => r.changer(() => r.palette = p),
            ),
          const SizedBox(height: 20),
          Text('Image de fond', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Wrap(spacing: 12, runSpacing: 8, children: [
            FilledButton.tonal(
              onPressed: () async {
                final chemin = await s.bibliotheque.android.choisirImage();
                if (chemin != null) r.changer(() => r.image = chemin);
              },
              child: Text(r.image == null ? 'Choisir une image' : "Changer l'image"),
            ),
            if (r.image != null)
              TextButton(
                onPressed: () => r.changer(() => r.image = null),
                child: const Text("Retirer l'image"),
              ),
          ]),
        ]),
      ),
    );
  }
}

/// Un petit disque aux couleurs de la palette.
class _Apercu extends StatelessWidget {
  const _Apercu(this.palette);

  final Palette palette;

  @override
  Widget build(BuildContext context) => Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: HSLColor.fromAHSL(1, palette.teinte, .25, .2).toColor(),
        ),
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: palette.accentSombre, width: 5),
          ),
        ),
      );
}
