# Sillon (nom provisoire)

Lecteur de musique locale pour Android, sans pub, en Flutter. Android 10 minimum ; iPhone plus tard.

## Organisation du code

```
lib/
├── modeles.dart        morceau, playlist, tri, recherche
├── donnees/            android (canal natif), bibliotheque, carnet (SQLite), reglages,
│                       infos_en_ligne et identification (MusicBrainz, LRCLIB), paroles (LRC, LRCLIB), bilan
├── lecture/            lecteur (file, notification, effets, Android Auto), ordre
└── ui/                 écrans
packages/sillon_android/  code Kotlin : fichiers audio, effets, widget, partage
tool/essai_emulateur.py   essai de l'APK sur un vrai Android
docs/                     fiche Play Store et politique de confidentialité
```

Un morceau est reconnu par son nom de fichier et sa taille, pas par son dossier : le déplacer ne
le retire ni des playlists ni des favoris. **À prévoir avec l'éditeur de tags** : modifier un fichier
change sa taille, il faudra reporter sa clé dans le carnet.

## Récupérer l'APK

Chaque envoi sur GitHub compile l'APK et l'essaie sur un émulateur. Sur `main`, si la version est
nouvelle, il est publié dans les **Releases** : touche le fichier `.apk` depuis le téléphone.
Les captures du dernier essai sont sur la branche `captures`.

### Publier une version

1. Change `version` dans `pubspec.yaml`.
2. Ajoute sa rubrique dans `CHANGELOG.md`.
3. Envoie sur `main`.

## Avant le Play Store

- Choisir le nom définitif et l'identifiant `fr.aurelienmendes.sillon` : il ne pourra plus changer.
- Créer la vraie clé de signature et l'ajouter aux secrets GitHub `ANDROID_KEYSTORE_BASE64`,
  `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. La clé `essai.jks` du
  dépôt ne sert qu'aux essais. Au changement de clé, il faudra désinstaller l'appli une fois.
