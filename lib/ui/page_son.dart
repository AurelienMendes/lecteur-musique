import 'package:material_ui/material_ui.dart';

import '../donnees/reglages.dart';
import '../modeles.dart';
import 'services.dart';

/// Égaliseur, effets, vitesse et passage d'un morceau au suivant.
class PageSon extends StatelessWidget {
  const PageSon({super.key});

  @override
  Widget build(BuildContext context) {
    final Services(reglages: r, :lecteur) = Services.de(context);
    final titre = Theme.of(context).textTheme.titleLarge;
    return Scaffold(
      appBar: AppBar(title: const Text('Son')),
      body: ListenableBuilder(
        listenable: r,
        builder: (context, _) => ListView(padding: const EdgeInsets.only(bottom: 32), children: [
          SwitchListTile(
            title: Text('Égaliseur', style: titre),
            value: r.egaliseur,
            onChanged: (v) => r.changer(() => r.egaliseur = v),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final MapEntry(key: nom, value: courbe) in prereglages.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(nom),
                      selected: r.egaliseur && _identiques(r.gains, convertirBandes(courbe, r.gains.length)),
                      onSelected: (_) => r.changer(() {
                        r
                          ..egaliseur = true
                          ..gains = [...convertirBandes(courbe, r.gains.length)];
                      }),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 220,
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: _Bandes(r)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 5, label: Text('5 bandes')),
                ButtonSegment(value: 10, label: Text('10 bandes')),
              ],
              selected: {r.gains.length},
              onSelectionChanged: (s) => r.changer(() => r.gains = [...convertirBandes(r.gains, s.first)]),
            ),
          ),
          _Curseur(
            nom: 'Basses renforcées',
            valeur: r.graves / 1000,
            texte: '${r.graves ~/ 10} %',
            onChange: (v) => r.changer(() => r
              ..egaliseur = true
              ..graves = (v * 1000).round()),
          ),
          _Curseur(
            nom: 'Effet stéréo élargi',
            valeur: r.espace / 1000,
            texte: '${r.espace ~/ 10} %',
            onChange: (v) => r.changer(() => r
              ..egaliseur = true
              ..espace = (v * 1000).round()),
          ),
          ListTile(
            title: const Text('Réverbération'),
            trailing: DropdownButton<int>(
              value: r.salle,
              underline: const SizedBox.shrink(),
              onChanged: (v) => r.changer(() => r
                ..egaliseur = true
                ..salle = v!),
              items: [
                for (final (i, nom) in salles.indexed) DropdownMenuItem(value: i, child: Text(nom)),
              ],
            ),
          ),
          const Divider(indent: 16, endIndent: 16, height: 32),
          SwitchListTile(
            title: const Text('Volume homogène'),
            subtitle: const Text('Rapproche les morceaux trop faibles et trop forts'),
            value: r.homogene,
            onChanged: (v) => r.changer(() => r.homogene = v),
          ),
          _Curseur(
            nom: 'Vitesse',
            valeur: (r.vitesse - .5) / 1.5,
            divisions: 30,
            texte: '× ${r.vitesse.toStringAsFixed(2).replaceFirst('.', ',')}',
            onChange: (v) => r.changer(() => r.vitesse = ((.5 + v * 1.5) * 20).round() / 20),
          ),
          const Divider(indent: 16, endIndent: 16, height: 32),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text('Passage au morceau suivant', style: titre),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: SegmentedButton<Transition>(
              showSelectedIcon: false,
              segments: [for (final t in Transition.values) ButtonSegment(value: t, label: Text(t.nom))],
              selected: {r.transition},
              onSelectionChanged: (s) => r.changer(() => r.transition = s.first),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(r.transition.detail, style: Theme.of(context).textTheme.bodyMedium),
          ),
          if (r.transition == Transition.tempo) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text('Durée du passage', style: Theme.of(context).textTheme.bodyLarge),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: SegmentedButton<int>(
                showSelectedIcon: false,
                segments: [for (final n in const [4, 8, 16]) ButtonSegment(value: n, label: Text('$n mesures'))],
                selected: {r.mesures},
                onSelectionChanged: (s) => r.changer(() => r.mesures = s.first),
              ),
            ),
          ],
          if (r.transition == Transition.fondu)
            _Curseur(
              nom: 'Durée du passage',
              valeur: (r.fondu - 2) / 10,
              divisions: 10,
              texte: '${r.fondu} s',
              onChange: (v) => r.changer(() => r.fondu = 2 + (v * 10).round()),
            ),
          if (r.transition != Transition.aucune)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: ListenableBuilder(
                listenable: Listenable.merge([lecteur.prochainPassage, lecteur.tempsAMesurer]),
                builder: (context, _) {
                  final n = lecteur.tempsAMesurer.value;
                  return Text(
                    [
                      ?lecteur.prochainPassage.value,
                      if (n > 0 && r.transition == Transition.tempo) 'Tempo à mesurer : ${compter(n, 'titre')}',
                    ].join('\n'),
                    style: Theme.of(context).textTheme.bodyMedium,
                  );
                },
              ),
            ),
        ]),
      ),
    );
  }

  static bool _identiques(List<double> a, List<double> b) {
    for (var i = 0; i < a.length; i++) {
      if ((a[i] - b[i]).abs() > .05) return false;
    }
    return true;
  }
}

class _Bandes extends StatelessWidget {
  const _Bandes(this.r);

  final Reglages r;

  @override
  Widget build(BuildContext context) {
    final frequences = r.gains.length == 5 ? frequences5 : frequences10;
    final petit = Theme.of(context).textTheme.bodyMedium?.copyWith(fontSize: 11);
    return Row(children: [
      for (final (i, f) in frequences.indexed)
        Expanded(
          child: Column(children: [
            Text(r.gains[i].toStringAsFixed(r.gains[i] % 1 == 0 ? 0 : 1).replaceFirst('.', ','), style: petit),
            Expanded(
              child: RotatedBox(
                quarterTurns: 3,
                child: Slider(
                  value: r.gains[i],
                  min: -12,
                  max: 12,
                  divisions: 48,
                  semanticFormatterCallback: (v) => '${_nom(f)}hertz, ${v.toStringAsFixed(1)} décibels',
                  onChanged: (v) => r.changer(() {
                    r
                      ..egaliseur = true
                      ..gains = ([...r.gains]..[i] = v);
                  }),
                ),
              ),
            ),
            Text(_nom(f).trim(), style: petit),
          ]),
        ),
    ]);
  }

  static String _nom(double f) =>
      f >= 1000 ? '${(f / 1000).toStringAsFixed(f % 1000 == 0 ? 0 : 1).replaceFirst('.', ',')} k' : '${f.round()} ';
}

class _Curseur extends StatelessWidget {
  const _Curseur({
    required this.nom,
    required this.valeur,
    required this.texte,
    required this.onChange,
    this.divisions = 20,
  });

  final String nom;
  final double valeur;
  final String texte;
  final int divisions;
  final ValueChanged<double> onChange;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Expanded(child: Text(nom, style: Theme.of(context).textTheme.bodyLarge)),
              Text(texte, style: Theme.of(context).textTheme.bodyMedium),
            ]),
          ),
          Slider(
            value: valeur.clamp(0, 1),
            divisions: divisions,
            semanticFormatterCallback: (_) => '$nom : $texte',
            onChanged: onChange,
          ),
        ]),
      );
}
