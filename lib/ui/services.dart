import 'package:flutter/widgets.dart';

import '../donnees/bibliotheque.dart';
import '../donnees/carnet.dart';
import '../lecture/lecteur.dart';

/// Donne à tous les écrans la bibliothèque, le carnet et le lecteur.
class Services extends InheritedWidget {
  const Services({
    super.key,
    required this.bibliotheque,
    required this.carnet,
    required this.lecteur,
    required super.child,
  });

  final Bibliotheque bibliotheque;
  final Carnet carnet;
  final Lecteur lecteur;

  static Services de(BuildContext context) => context.getInheritedWidgetOfExactType<Services>()!;

  @override
  bool updateShouldNotify(Services oldWidget) => false;
}
