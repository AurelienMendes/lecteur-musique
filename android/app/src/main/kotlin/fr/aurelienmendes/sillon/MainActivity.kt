package fr.aurelienmendes.sillon

import com.ryanheise.audioservice.AudioServiceActivity

/**
 * Hérite d'AudioServiceActivity pour partager le moteur Flutter avec le service de
 * lecture : la musique continue quand cet écran est fermé. Le reste du code Android
 * est dans packages/sillon_android, disponible même sans écran.
 */
class MainActivity : AudioServiceActivity()
