package fr.aurelienmendes.sillon.natif

import android.content.ContentUris
import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.util.Size
import java.io.ByteArrayOutputStream
import java.io.IOException

/** Lit la bibliothèque audio que tient Android (MediaStore). */
class Mediatheque(private val contexte: Context) {
    private val source: Uri = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI

    fun morceaux(): List<Map<String, Any?>> {
        val colonnes = mutableListOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.ALBUM_ID,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.TRACK,
            MediaStore.Audio.Media.YEAR,
            MediaStore.Audio.Media.DISPLAY_NAME,
            MediaStore.Audio.Media.SIZE,
            MediaStore.Audio.Media.DATE_ADDED,
            MediaStore.Audio.Media.RELATIVE_PATH,
        )
        val avecGenre = Build.VERSION.SDK_INT >= 30
        if (avecGenre) colonnes.add(MediaStore.Audio.Media.GENRE)
        // IS_MUSIC écarte les sonneries, alarmes et notifications. Pas de filtre sur la
        // durée : Android ne la connaît pas toujours juste après une copie.
        val filtre = "${MediaStore.Audio.Media.IS_MUSIC} != 0"
        val liste = ArrayList<Map<String, Any?>>()
        contexte.contentResolver.query(source, colonnes.toTypedArray(), filtre, null, null)?.use { c ->
            while (c.moveToNext()) {
                liste.add(
                    mapOf(
                        "id" to c.getLong(0),
                        "titre" to c.getString(1),
                        "artiste" to c.getString(2),
                        "album" to c.getString(3),
                        "albumId" to c.getLong(4),
                        "duree" to c.getLong(5),
                        "piste" to c.getInt(6),
                        "annee" to c.getInt(7),
                        "fichier" to c.getString(8),
                        "taille" to c.getLong(9),
                        "ajoute" to c.getLong(10),
                        "dossier" to c.getString(11),
                        "genre" to if (avecGenre) c.getString(12) else null,
                    ),
                )
            }
        }
        return liste
    }

    fun adresse(id: Long): Uri = ContentUris.withAppendedId(source, id)

    /** Pochette du morceau en JPEG, ou null s'il n'en a pas. */
    fun pochette(id: Long, taille: Int): ByteArray? {
        val vignette = try {
            contexte.contentResolver.loadThumbnail(
                adresse(id), Size(taille, taille), null,
            )
        } catch (_: IOException) {
            return null
        }
        val sortie = ByteArrayOutputStream()
        vignette.compress(Bitmap.CompressFormat.JPEG, 88, sortie)
        return sortie.toByteArray()
    }
}
