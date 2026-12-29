package fr.aurelienmendes.sillon.natif

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.view.KeyEvent
import android.widget.RemoteViews

/** Widget d'écran d'accueil : morceau en cours et commandes. */
class WidgetLecture : AppWidgetProvider() {
    override fun onUpdate(contexte: Context, gestionnaire: AppWidgetManager, ids: IntArray) {
        gestionnaire.updateAppWidget(ids, vue(contexte))
    }

    companion object {
        // Gardés tant que l'appli tourne ; sinon le widget invite à l'ouvrir.
        private var titre: String? = null
        private var artiste = ""
        private var joue = false
        private var pochette: Bitmap? = null

        fun actualiser(contexte: Context, titre: String?, artiste: String, joue: Boolean, image: ByteArray?) {
            this.titre = titre
            this.artiste = artiste
            this.joue = joue
            pochette = image?.let { BitmapFactory.decodeByteArray(it, 0, it.size) }
            AppWidgetManager.getInstance(contexte)
                .updateAppWidget(ComponentName(contexte, WidgetLecture::class.java), vue(contexte))
        }

        private fun vue(c: Context) = RemoteViews(c.packageName, R.layout.widget_lecture).apply {
            setTextViewText(R.id.widget_titre, titre ?: c.getString(R.string.widget_vide))
            setTextViewText(R.id.widget_artiste, artiste)
            setImageViewResource(R.id.widget_lecture, if (joue) R.drawable.widget_pause else R.drawable.widget_lire)
            val image = pochette
            if (image != null) {
                setImageViewBitmap(R.id.widget_pochette, image)
            } else {
                setImageViewIcon(
                    R.id.widget_pochette,
                    android.graphics.drawable.Icon.createWithResource(c, c.applicationInfo.icon),
                )
            }
            ouverture(c)?.let { setOnClickPendingIntent(R.id.widget, it) }
            setOnClickPendingIntent(R.id.widget_precedent, touche(c, KeyEvent.KEYCODE_MEDIA_PREVIOUS))
            setOnClickPendingIntent(R.id.widget_lecture, touche(c, KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE))
            setOnClickPendingIntent(R.id.widget_suivant, touche(c, KeyEvent.KEYCODE_MEDIA_NEXT))
        }

        private const val DRAPEAUX = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE

        private fun ouverture(c: Context): PendingIntent? =
            c.packageManager.getLaunchIntentForPackage(c.packageName)
                ?.let { PendingIntent.getActivity(c, 0, it, DRAPEAUX) }

        /** Même chemin qu'un bouton de casque : marche aussi appli fermée. */
        private fun touche(c: Context, code: Int): PendingIntent = PendingIntent.getBroadcast(
            c,
            code,
            Intent(Intent.ACTION_MEDIA_BUTTON)
                .setComponent(ComponentName(c, "com.ryanheise.audioservice.MediaButtonReceiver"))
                .putExtra(Intent.EXTRA_KEY_EVENT, KeyEvent(KeyEvent.ACTION_DOWN, code)),
            DRAPEAUX,
        )
    }
}
