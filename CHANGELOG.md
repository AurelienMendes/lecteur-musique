# Versions

Le numéro se lit `refonte.nouveauté.correction`. La 1.0.0 sera la première version du Play Store.

## 0.10.0

- Le tempo des morceaux se mesure dès l'ouverture de l'appli, quel que soit le réglage de transition.
- La mesure continue dans une autre appli et téléphone verrouillé.
- Un morceau ajouté pendant que l'appli tourne apparaît et se mesure tout seul.
- La bibliothèque montre l'avancement.

## 0.9.0

- Transition « Au tempo », façon DJ : les basses passent d'un morceau à l'autre au milieu du passage,
  sur un premier temps, au lieu de jouer ensemble.
- La durée se règle en mesures : 4, 8 ou 16. Le passage démarre au début d'une mesure et, quand les
  blocs du morceau sont nets, au début d'un bloc.
- Plus court tout seul quand les tempos ou les tonalités s'accordent mal.
- Bouton « Ordre DJ » dans les playlists : lit les morceaux dans l'ordre qui s'enchaîne le mieux.
- Le premier temps de la mesure est bien mieux repéré.
- Réglages > Son montre le tempo et la tonalité des deux morceaux du prochain passage.

## 0.8.0

- Transition « Au tempo » : la fin d'un morceau et le début du suivant jouent vraiment ensemble, au
  même tempo, pendant toute la durée réglée. Le tempo est aligné même quand il est très différent.
- Corrigé : en avançant jusqu'aux dernières secondes, ou si le tempo n'était pas encore mesuré, le
  passage était direct quel que soit le réglage.
- Les tempos sont mesurés d'avance. Réglages > Son annonce le prochain passage.
- Styles : nouvelle source, Wikidata, et chaque artiste d'un titre collectif est cherché.
- Nouveau style « Enfants » : dessins animés et comptines y vont d'office.
- On ajoute des titres à une playlist, même automatique, depuis la playlist ou depuis le morceau.
- Un titre inconnu des bases en ligne se remplit en une touche à partir du nom du fichier.

## 0.7.0

- Vrai fondu enchaîné : les deux morceaux se croisent. Avant, le son baissait puis remontait.
- Nouvelle transition « Au tempo », dans les playlists : le morceau suivant démarre au tempo du
  précédent, temps sur temps, puis revient au sien. Si les tempos sont trop éloignés ou s'il n'y a pas
  de rythme net, fondu simple.
- Les silences au début et à la fin des fichiers sont sautés pendant une transition.
- Playlists automatiques par style : rap, zouk et kompa, afro, reggae et dancehall, rock… Le style vient
  du fichier, sinon de l'artiste (MusicBrainz, TheAudioDB). Il se change à la main, pour un titre, une
  sélection ou tout un artiste.

## 0.6.0

- Recherche en ligne bien plus fiable : quand MusicBrainz est saturé, il refuse une demande puis
  accepte la suivante. L'appli insiste maintenant au rythme qu'il demande, au lieu d'abandonner.
- Les pochettes en attente arrivent vraiment : elles passaient toujours après les morceaux non
  reconnus et n'avaient jamais leur tour.
- Une seule question regroupe toutes les façons de lire un titre.
- Les autres noms d'un artiste sont reconnus (« Pochy Familia y su Coco Band » et « Pochy y su
  Cocoband »).
- Restaurer une sauvegarde ne fait plus perdre les pochettes.
- La recherche manuelle dit clairement si un serveur est saturé ou si le morceau est inconnu.

## 0.5.0

- Pochettes : nouvelle source, TheAudioDB, utilisée en premier. Elles n'attendent plus que
  MusicBrainz soit disponible.
- Un morceau sans image reprend celle d'un autre morceau du même album.
- Les morceaux encore sans pochette sont tous cherchés à nouveau.

## 0.4.1

- Pochettes : quand MusicBrainz est occupé, l'appli réessaie jusqu'à obtenir une vraie réponse. Elle
  abandonnait trop tôt, surtout pour les titres avec une mention comme « Extended Version ».
- Si un album n'a pas d'image, les autres albums où figure le morceau sont essayés.
- Une réponse choisie à la main sans image reçoit aussi sa pochette plus tard.
- Les morceaux déjà reconnus sans pochette sont repris automatiquement.

## 0.4.0

- Titres mieux reconnus : provenance (« From the Movie… »), label (« [… Records] »), « Extended
  Version », noms en trois parties, tout en majuscules.
- Un titre sans artiste est complété quand tous les morceaux de ce nom et de cette durée sont du
  même artiste.
- La bibliothèque signale les titres à vérifier ; on touche la ligne pour choisir la bonne réponse.

## 0.3.0

- Retirer un morceau de la bibliothèque, depuis son menu ou une sélection. Il ne revient pas au scan
  suivant ; le fichier reste sur le téléphone. Pour changer d'avis : Réglages, Morceaux retirés.
- Recherche en ligne bien plus tolérante : artiste et titre mélangés, « (Official Video) », invités,
  numéros de piste, fautes de frappe. Les morceaux non trouvés avant sont cherchés à nouveau.
- Une seconde source prend le relais quand MusicBrainz ne trouve pas ou ne répond pas.
- Un morceau introuvable ne bloque plus la recherche des suivants.
- Heure et batterie de nouveau lisibles quand on rouvre l'appli.
- Paroles trouvées plus souvent, pour les mêmes raisons.

## 0.2.0

- Infos, pochettes et paroles manquantes cherchées en ligne, si vous l'acceptez. Une réponse n'est
  appliquée seule que si elle est sûre ; les autres sont à vérifier dans les réglages.
- Infos d'un morceau modifiables à la main, sans toucher au fichier.
- Paroles synchronisées.
- Son : égaliseur 5 ou 10 bandes, basses, effet stéréo, réverbération, volume homogène, vitesse, fondu.
- Apparence : cinq palettes, clair ou sombre, image de fond.
- Widget d'écran d'accueil et Android Auto.
- « Pour vous », bilan mensuel à partager, sonnerie, partage de fichiers.
- Sauvegarde et restauration des playlists, favoris, historique et réglages.

## 0.1.0

Première version d'essai.

- Bibliothèque : titres, albums, artistes et dossiers ; tri, recherche sans accents, dossiers à masquer.
- Lecture en arrière-plan : écran éteint, dans une autre appli ou appli balayée ; commandes dans la
  notification, sur l'écran verrouillé et au casque.
- Aléatoire, répétition, ±10 secondes, minuterie de sommeil.
- File d'attente à réorganiser, reprise du morceau au lancement suivant.
- Favoris, playlists, ajouts récents, écoutes récentes, plus écoutés.
- Tout fonctionne hors connexion : l'appli ne demande même pas l'accès à Internet.
