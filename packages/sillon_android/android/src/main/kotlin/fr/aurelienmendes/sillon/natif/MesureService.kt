package fr.aurelienmendes.sillon.natif

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.util.Log

/**
 * Garde l'appli éveillée pendant qu'elle mesure le tempo des morceaux, même dans une autre
 * appli ou téléphone verrouillé : sinon Android la fige. Le travail lui-même est lancé par
 * lib/donnees/rythmes.dart.
 */
class MesureService : Service() {
    private var eveil: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, drapeaux: Int, numero: Int): Int {
        val type = if (Build.VERSION.SDK_INT >= 35) {
            ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROCESSING
        } else {
            ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
        }
        startForeground(NUMERO, notification(this), type)
        actif = this
        if (!voulu) {
            stopSelf()
            return START_NOT_STICKY
        }
        if (eveil == null) {
            eveil = getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "sillon:mesure")
                .apply { acquire(DUREE_MAX) }
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        actif = null
        eveil?.takeIf { it.isHeld }?.release()
        eveil = null
        super.onDestroy()
    }

    /** Android limite ce genre de service à quelques heures par jour : la suite au prochain lancement. */
    override fun onTimeout(numero: Int, type: Int) {
        epuise = true
        stopSelf()
    }

    companion object {
        private const val NUMERO = 7301
        private const val CANAL = "mesure"
        private const val DUREE_MAX = 6 * 60 * 60 * 1000L

        private var actif: MesureService? = null
        private var voulu = false
        private var demande = false
        private var epuise = false
        private var faits = 0
        private var total = 0

        fun avancer(contexte: Context, faits: Int, total: Int) {
            this.faits = faits
            this.total = total
            voulu = true
            val service = actif
            if (service != null) {
                contexte.getSystemService(NotificationManager::class.java).notify(NUMERO, notification(service))
                return
            }
            if (epuise || demande) return
            try {
                contexte.startForegroundService(Intent(contexte, MesureService::class.java))
                demande = true
            } catch (e: IllegalStateException) {
                // Pas le droit de démarrer depuis l'arrière-plan : on réessaie au morceau suivant.
                Log.i("Sillon", "Mesure sans service : ${e.message}")
            }
        }

        fun arreter() {
            voulu = false
            demande = false
            actif?.stopSelf()
        }

        private fun notification(contexte: Context): Notification {
            val gestion = contexte.getSystemService(NotificationManager::class.java)
            gestion.createNotificationChannel(
                NotificationChannel(
                    CANAL,
                    contexte.getString(R.string.mesure_canal),
                    NotificationManager.IMPORTANCE_LOW,
                ).apply { setShowBadge(false) },
            )
            val icone = contexte.resources.getIdentifier("ic_notification", "drawable", contexte.packageName)
            val ouvrir = contexte.packageManager.getLaunchIntentForPackage(contexte.packageName)?.let {
                PendingIntent.getActivity(contexte, 0, it, PendingIntent.FLAG_IMMUTABLE)
            }
            return Notification.Builder(contexte, CANAL)
                .setSmallIcon(if (icone != 0) icone else R.drawable.widget_lire)
                .setContentTitle(contexte.getString(R.string.mesure_titre))
                .setContentText(contexte.getString(R.string.mesure_avancement, faits, total))
                .setProgress(total, faits, false)
                .setContentIntent(ouvrir)
                .setOnlyAlertOnce(true)
                .setOngoing(true)
                .build()
        }
    }
}
