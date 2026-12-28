import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

import 'donnees/bibliotheque.dart';
import 'donnees/carnet.dart';
import 'donnees/mediatheque.dart';
import 'lecture/lecteur.dart';
import 'ui/accueil.dart';
import 'ui/services.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final carnet = await Carnet.ouvrir();
  final bibliotheque = Bibliotheque(Mediatheque(), carnet);
  final lecteur = await AudioService.init(
    builder: () => Lecteur(bibliotheque, carnet),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'fr.aurelienmendes.sillon.lecture',
      androidNotificationChannelName: 'Lecture en cours',
      androidNotificationIcon: 'drawable/ic_notification',
    ),
  );
  runApp(Services(
    bibliotheque: bibliotheque,
    carnet: carnet,
    lecteur: lecteur,
    child: const AppliSillon(),
  ));
}

class AppliSillon extends StatelessWidget {
  const AppliSillon({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Sillon',
        debugShowCheckedModeBanner: false,
        theme: themeSillon(Brightness.light),
        darkTheme: themeSillon(Brightness.dark),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('fr')],
        home: const Accueil(),
      );
}
