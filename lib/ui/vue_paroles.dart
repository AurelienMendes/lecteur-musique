import 'package:material_ui/material_ui.dart';

import '../donnees/paroles.dart';
import '../donnees/web.dart';
import '../modeles.dart';
import 'services.dart';

/// Paroles du morceau en cours. Synchronisées, elles défilent et on touche une ligne
/// pour y aller.
class VueParoles extends StatefulWidget {
  const VueParoles(this.morceau, {super.key});

  final Morceau morceau;

  @override
  State<VueParoles> createState() => _VueParolesState();
}

class _VueParolesState extends State<VueParoles> {
  final _defilement = ScrollController();
  List<LigneParoles> _lignes = const [];
  List<GlobalKey> _reperes = const [];
  String _brut = '';
  bool _charge = true;
  String? _message;
  int _ici = -1;

  @override
  void initState() {
    super.initState();
    _lire();
  }

  @override
  void didUpdateWidget(VueParoles ancien) {
    super.didUpdateWidget(ancien);
    if (ancien.morceau.cle != widget.morceau.cle) _lire();
  }

  @override
  void dispose() {
    _defilement.dispose();
    super.dispose();
  }

  Future<void> _lire({bool forcer = false}) async {
    final s = Services.de(context);
    final m = widget.morceau;
    setState(() {
      _charge = true;
      _message = null;
      _poser('');
    });
    String? message;
    var texte = forcer ? null : await s.carnet.lireParoles(m.cle);
    if (texte == null && (forcer || s.reglages.enLigne == true)) {
      try {
        texte = await chercherParoles(s.web, m);
        await s.carnet.noterParoles(m.cle, texte);
      } on HorsLigne {
        message = 'Pas de réponse du serveur. Vérifiez la connexion.';
      }
    }
    if (!mounted || widget.morceau.cle != m.cle) return;
    setState(() {
      _poser(texte ?? '');
      _charge = false;
      _message = message;
    });
  }

  void _poser(String texte) {
    _brut = texte;
    _lignes = lireParoles(texte);
    _reperes = [for (final _ in _lignes) GlobalKey()];
    _ici = -1;
  }

  void _suivre(int rang) {
    if (rang == _ici) return;
    _ici = rang;
    if (rang < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final cible = rang < _reperes.length ? _reperes[rang].currentContext : null;
      if (cible == null) return;
      Scrollable.ensureVisible(
        cible,
        alignment: .4,
        duration: MediaQuery.disableAnimationsOf(cible) ? Duration.zero : const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _modifier() async {
    final carnet = Services.de(context).carnet;
    final m = widget.morceau;
    final texte = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => _Saisie(_brut)),
    );
    if (texte == null) return;
    await carnet.noterParoles(m.cle, texte.trim());
    if (mounted && widget.morceau.cle == m.cle) setState(() => _poser(texte.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_charge) return const Center(child: CircularProgressIndicator());
    if (_lignes.isEmpty || _lignes.every((l) => l.texte.isEmpty)) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
          Text(_message ?? 'Pas de paroles pour ce morceau.',
              textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
          FilledButton.tonal(onPressed: () => _lire(forcer: true), child: const Text('Chercher en ligne')),
          TextButton(onPressed: _modifier, child: const Text('Écrire ou coller les paroles')),
        ]),
      );
    }
    final lecteur = Services.de(context).lecteur;
    return Stack(children: [
      StreamBuilder(
        stream: lecteur.positions,
        builder: (context, _) {
          final ici = ligneEnCours(_lignes, lecteur.position);
          _suivre(ici);
          return SingleChildScrollView(
            controller: _defilement,
            padding: const EdgeInsets.symmetric(vertical: 64),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, l) in _lignes.indexed)
                InkWell(
                  key: _reperes[i],
                  onTap: l.debut == null ? null : () => lecteur.seek(l.debut!),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      l.texte.isEmpty ? ' ' : l.texte,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: l.debut == null
                            ? null
                            : i == ici
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
            ]),
          );
        },
      ),
      Positioned(
        right: 0,
        bottom: 0,
        child: IconButton.filledTonal(
          tooltip: 'Modifier les paroles',
          onPressed: _modifier,
          icon: const Icon(Icons.edit_outlined),
        ),
      ),
    ]);
  }
}

class _Saisie extends StatefulWidget {
  const _Saisie(this.texte);

  final String texte;

  @override
  State<_Saisie> createState() => _SaisieState();
}

class _SaisieState extends State<_Saisie> {
  late final _champ = TextEditingController(text: widget.texte);

  @override
  void dispose() {
    _champ.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Paroles'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, _champ.text), child: const Text('Enregistrer')),
          ],
        ),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: _champ,
            expands: true,
            maxLines: null,
            textAlignVertical: TextAlignVertical.top,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: 'Une ligne par vers. Pour les synchroniser, commencez chaque ligne par son temps : '
                  '[01:23.45]',
            ),
          ),
        ),
      );
}
