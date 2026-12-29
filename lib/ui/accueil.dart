import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../donnees/bibliotheque.dart';
import 'actions.dart';
import 'liste_morceaux.dart';
import 'mini_lecteur.dart';
import 'page_bibliotheque.dart';
import 'page_playlists.dart';
import 'page_pour_vous.dart';
import 'page_recherche.dart';
import 'services.dart';

class Accueil extends StatefulWidget {
  const Accueil({super.key});

  @override
  State<Accueil> createState() => _AccueilState();
}

class _AccueilState extends State<Accueil> with WidgetsBindingObserver {
  int _onglet = 0;
  bool _refuse = false;
  StreamSubscription<String>? _erreurs;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _erreurs = Services.de(context).lecteur.erreurs.listen((e) {
      if (mounted) informer(context, e);
    });
    _demarrer();
  }

  Future<void> _demarrer() async {
    final s = Services.de(context);
    await s.lecteur.preparer();
    await s.bibliotheque.actualiser();
    if (s.bibliotheque.etat == EtatBibliotheque.prete) await s.lecteur.restaurer();
  }

  /// Au retour dans l'application : de nouveaux fichiers ont pu arriver.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _demarrer();
    _renvoyerStyleSysteme();
  }

  /// Quand Android recrée l'écran, il oublie la couleur de l'heure et de la batterie, et
  /// Flutter ne la renvoie que si elle change. On envoie une variante invisible : la page
  /// affichée remet la bonne à l'image suivante.
  void _renvoyerStyleSysteme() {
    final sombre = Theme.of(context).brightness == Brightness.dark;
    SystemChrome.setSystemUIOverlayStyle(
      (sombre ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(systemNavigationBarDividerColor: const Color(0x01000000)),
    );
    WidgetsBinding.instance.scheduleForcedFrame();
  }

  @override
  void dispose() {
    _erreurs?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _autoriser() async {
    final b = Services.de(context).bibliotheque;
    // Après un refus, Android ne repose plus la question : on ouvre ses paramètres.
    if (_refuse) return b.android.ouvrirReglages();
    final ok = await b.demanderAcces();
    if (!ok && mounted) setState(() => _refuse = true);
  }

  @override
  Widget build(BuildContext context) {
    final b = Services.de(context).bibliotheque;
    return ListenableBuilder(
      listenable: b,
      builder: (context, _) => switch (b.etat) {
        EtatBibliotheque.chargement => const Scaffold(body: Center(child: CircularProgressIndicator())),
        EtatBibliotheque.aAutoriser => Scaffold(
            body: SafeArea(
              child: Vide(
                _refuse
                    ? "L'accès à la musique est refusé. Dans les paramètres, ouvrez Autorisations et "
                        'acceptez « Musique et audio ».'
                    : 'Sillon lit la musique déjà présente sur ce téléphone. Il lui faut votre accord pour '
                        'accéder aux fichiers audio.',
                action: FilledButton(
                  onPressed: _autoriser,
                  child: Text(_refuse ? 'Ouvrir les paramètres' : "Autoriser l'accès"),
                ),
              ),
            ),
          ),
        EtatBibliotheque.prete => Scaffold(
            body: IndexedStack(
              index: _onglet,
              children: const [PageBibliotheque(), PagePourVous(), PagePlaylists(), PageRecherche()],
            ),
            bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
              const MiniLecteur(),
              NavigationBar(
                selectedIndex: _onglet,
                onDestinationSelected: (i) => setState(() => _onglet = i),
                destinations: const [
                  NavigationDestination(icon: Icon(Icons.library_music_outlined), label: 'Bibliothèque'),
                  NavigationDestination(icon: Icon(Icons.auto_awesome_outlined), label: 'Pour vous'),
                  NavigationDestination(icon: Icon(Icons.queue_music), label: 'Playlists'),
                  NavigationDestination(icon: Icon(Icons.search), label: 'Recherche'),
                ],
              ),
            ]),
          ),
      },
    );
  }
}
