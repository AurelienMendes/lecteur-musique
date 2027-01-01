import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

import 'donnees/android.dart';
import 'donnees/bibliotheque.dart';
import 'donnees/carnet.dart';
import 'donnees/infos_en_ligne.dart';
import 'donnees/reglages.dart';
import 'donnees/rythmes.dart';
import 'donnees/web.dart';
import 'lecture/lecteur.dart';
import 'ui/accueil.dart';
import 'ui/services.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final carnet = await Carnet.ouvrir();
  final bibliotheque = Bibliotheque(Android(), carnet);
  final reglages = Reglages(carnet);
  final web = Web();
  final lecteur = await AudioService.init(
    builder: () => Lecteur(bibliotheque, carnet, reglages, Rythmes(bibliotheque.android, carnet)),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'fr.aurelienmendes.sillon.lecture',
      androidNotificationChannelName: 'Lecture en cours',
      androidNotificationIcon: 'drawable/ic_notification',
      artDownscaleWidth: 512,
      artDownscaleHeight: 512,
    ),
  );
  unawaited(lecteur.preparer());
  runApp(Services(
    bibliotheque: bibliotheque,
    carnet: carnet,
    lecteur: lecteur,
    reglages: reglages,
    infos: InfosEnLigne(bibliotheque, carnet, reglages, web),
    web: web,
    child: const AppliSillon(),
  ));
}

class AppliSillon extends StatelessWidget {
  const AppliSillon({super.key});

  @override
  Widget build(BuildContext context) {
    final r = Services.de(context).reglages;
    return ListenableBuilder(
      listenable: r,
      builder: (context, _) => MaterialApp(
        title: 'Sillon',
        debugShowCheckedModeBanner: false,
        theme: themeSillon(Brightness.light, r.palette, image: r.image),
        darkTheme: themeSillon(Brightness.dark, r.palette, image: r.image),
        themeMode: switch (r.mode) {
          Mode.auto => ThemeMode.system,
          Mode.clair => ThemeMode.light,
          Mode.sombre => ThemeMode.dark,
        },
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('fr')],
        home: const Accueil(),
      ),
    );
  }
}
