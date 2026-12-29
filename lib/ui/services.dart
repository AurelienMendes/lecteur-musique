import 'package:flutter/widgets.dart';

import '../donnees/bibliotheque.dart';
import '../donnees/carnet.dart';
import '../donnees/infos_en_ligne.dart';
import '../donnees/reglages.dart';
import '../donnees/web.dart';
import '../lecture/lecteur.dart';

/// Donne à tous les écrans la bibliothèque, le carnet et le lecteur.
class Services extends InheritedWidget {
  const Services({
    super.key,
    required this.bibliotheque,
    required this.carnet,
    required this.lecteur,
    required this.reglages,
    required this.infos,
    required this.web,
    required super.child,
  });

  final Bibliotheque bibliotheque;
  final Carnet carnet;
  final Lecteur lecteur;
  final Reglages reglages;
  final InfosEnLigne infos;
  final Web web;

  static Services de(BuildContext context) => context.getInheritedWidgetOfExactType<Services>()!;

  @override
  bool updateShouldNotify(Services oldWidget) => false;
}
