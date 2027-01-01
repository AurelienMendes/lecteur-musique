package fr.aurelienmendes.sillon.natif

import android.content.Context
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Décode un morceau et mesure, 200 fois par seconde, la force des attaques et le volume.
 * Le calcul du tempo se fait ensuite côté Dart (lib/lecture/rythme.dart).
 */
object Rythme {
    private const val ATTENTE_US = 10_000L

    fun lire(contexte: Context, adresse: Uri): Map<String, Any>? {
        val lecteur = MediaExtractor()
        var decodeur: MediaCodec? = null
        try {
            lecteur.setDataSource(contexte, adresse, null)
            val piste = (0 until lecteur.trackCount).firstOrNull {
                lecteur.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
            } ?: return null
            lecteur.selectTrack(piste)
            val format = lecteur.getTrackFormat(piste)
            val d = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
            decodeur = d
            d.configure(format, null, null, 0)
            d.start()

            var mesure: Mesure? = null
            val infos = MediaCodec.BufferInfo()
            var toutLu = false
            while (true) {
                if (Thread.currentThread().isInterrupted) return null
                if (!toutLu) {
                    val i = d.dequeueInputBuffer(ATTENTE_US)
                    if (i >= 0) {
                        val n = lecteur.readSampleData(d.getInputBuffer(i)!!, 0)
                        if (n < 0) {
                            d.queueInputBuffer(i, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            toutLu = true
                        } else {
                            d.queueInputBuffer(i, 0, n, lecteur.sampleTime, 0)
                            lecteur.advance()
                        }
                    }
                }
                val o = d.dequeueOutputBuffer(infos, ATTENTE_US)
                if (o < 0) continue
                if (infos.size > 0) {
                    val sortie = d.getOutputFormat(o)
                    val m = mesure ?: Mesure(
                        sortie.getInteger(MediaFormat.KEY_SAMPLE_RATE),
                        sortie.getInteger(MediaFormat.KEY_CHANNEL_COUNT),
                    ).also { mesure = it }
                    val octets = d.getOutputBuffer(o)!!.order(ByteOrder.nativeOrder())
                    octets.position(infos.offset).limit(infos.offset + infos.size)
                    val reels = sortie.containsKey(MediaFormat.KEY_PCM_ENCODING) &&
                        sortie.getInteger(MediaFormat.KEY_PCM_ENCODING) == AudioFormat.ENCODING_PCM_FLOAT
                    if (reels) {
                        val s = octets.slice().order(ByteOrder.nativeOrder()).asFloatBuffer()
                        while (s.hasRemaining()) m.ajouter(s.get())
                    } else {
                        val s = octets.slice().order(ByteOrder.nativeOrder()).asShortBuffer()
                        while (s.hasRemaining()) m.ajouter(s.get() / 32768f)
                    }
                }
                d.releaseOutputBuffer(o, false)
                if (infos.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
            }
            return mesure?.resultat()
        } finally {
            decodeur?.release()
            lecteur.release()
        }
    }

    /** Reçoit les échantillons un à un et ne garde que les mesures. */
    private class Mesure(frequence: Int, private val canaux: Int) {
        // Le rythme n'a pas besoin des aigus : on travaille autour de 11 kHz, en mono.
        private val reduction = max(1, (frequence / 11025.0).roundToInt())
        private val reduite = frequence.toDouble() / reduction
        private val pas = (reduite / 200).roundToInt()
        private val groupe = reduction * canaux

        private val fenetre = FloatArray(TAILLE) { (0.5 - 0.5 * cos(2 * PI * it / (TAILLE - 1))).toFloat() }
        private val tampon = FloatArray(TAILLE)
        private var rempli = 0
        private var somme = 0f
        private var compte = 0

        private val petit = Fourier(TAILLE)
        private val re = FloatArray(TAILLE)
        private val im = FloatArray(TAILLE)
        private val passes = Array(4) { FloatArray(TAILLE / 2) }
        private var images = 0
        private val basses = (150 / (reduite / TAILLE)).toInt() + 1

        private val attaques = Suite()
        private val graves = Suite()
        private val volumes = Suite()

        // Pour les notes, il faut une fenêtre bien plus longue : 0,4 s.
        private val grand = Fourier(GRANDE)
        private val grandeFenetre = FloatArray(GRANDE) { (0.5 - 0.5 * cos(2 * PI * it / (GRANDE - 1))).toFloat() }
        private val long = FloatArray(GRANDE)
        private val grandRe = FloatArray(GRANDE)
        private val grandIm = FloatArray(GRANDE)
        private val tranche = FloatArray(12)
        private val hauteurs = FloatArray(12)
        private var longRempli = 0

        fun ajouter(v: Float) {
            somme += v
            if (++compte < groupe) return
            val echantillon = somme / groupe
            tampon[rempli++] = echantillon
            long[longRempli++] = echantillon
            if (longRempli == GRANDE) {
                noter()
                longRempli = 0
            }
            somme = 0f
            compte = 0
            if (rempli < TAILLE) return
            mesurer()
            System.arraycopy(tampon, pas, tampon, 0, TAILLE - pas)
            rempli = TAILLE - pas
        }

        private fun mesurer() {
            var energie = 0f
            for (i in 0 until TAILLE) {
                val v = tampon[i]
                energie += v * v
                re[i] = v * fenetre[i]
                im[i] = 0f
            }
            petit.calculer(re, im)
            // Une attaque : de l'énergie qui n'était pas là 20 ms plus tôt.
            val avant = passes[images % 4]
            var toutes = 0f
            var bas = 0f
            for (i in 0 until TAILLE / 2) {
                val niveau = ln(1f + 20f * hypot(re[i], im[i]))
                val hausse = if (images < 4) 0f else max(0f, niveau - avant[i])
                avant[i] = niveau
                toutes += hausse
                if (i in 1..basses) bas += hausse
            }
            images++
            attaques.ajouter(toutes / (TAILLE / 2))
            graves.ajouter(bas / basses)
            volumes.ajouter(sqrt(energie / TAILLE))
        }

        /** Notes entendues dans la tranche : les pics du spectre, ramenés aux douze demi-tons. */
        private fun noter() {
            for (i in 0 until GRANDE) {
                grandRe[i] = long[i] * grandeFenetre[i]
                grandIm[i] = 0f
            }
            grand.calculer(grandRe, grandIm)
            for (i in 0 until GRANDE / 2) grandRe[i] = hypot(grandRe[i], grandIm[i])
            tranche.fill(0f)
            val largeur = reduite / GRANDE
            for (i in (100 / largeur).toInt()..(2000 / largeur).toInt()) {
                val v = grandRe[i]
                if (v <= grandRe[i - 1] || v < grandRe[i + 1]) continue
                val note = 69 + 12 * ln(i * largeur / 440) / ln(2.0)
                val proche = note.roundToInt()
                val justesse = cos(PI * (note - proche))
                tranche[proche % 12] += (sqrt(v) * justesse * justesse).toFloat()
            }
            val plus = tranche.max()
            if (plus < 1e-3f) return
            for (i in 0 until 12) hauteurs[i] += tranche[i] / plus
        }

        fun resultat(): Map<String, Any> = mapOf(
            "cadence" to reduite / pas,
            "attaques" to attaques.valeurs(),
            "graves" to graves.valeurs(),
            "volumes" to volumes.valeurs(),
            "hauteurs" to hauteurs,
        )
    }

    private class Fourier(private val taille: Int) {
        private val cosinus = FloatArray(taille / 2) { cos(2 * PI * it / taille).toFloat() }
        private val sinus = FloatArray(taille / 2) { sin(2 * PI * it / taille).toFloat() }

        fun calculer(re: FloatArray, im: FloatArray) {
            var j = 0
            for (i in 1 until taille) {
                var bit = taille shr 1
                while (j and bit != 0) {
                    j = j xor bit
                    bit = bit shr 1
                }
                j = j xor bit
                if (i < j) {
                    val t = re[i]
                    re[i] = re[j]
                    re[j] = t
                }
            }
            var longueur = 2
            while (longueur <= taille) {
                val moitie = longueur / 2
                val saut = taille / longueur
                var i = 0
                while (i < taille) {
                    for (k in 0 until moitie) {
                        val c = cosinus[k * saut]
                        val s = -sinus[k * saut]
                        val a = i + k
                        val b = a + moitie
                        val x = re[b] * c - im[b] * s
                        val y = re[b] * s + im[b] * c
                        re[b] = re[a] - x
                        im[b] = im[a] - y
                        re[a] += x
                        im[a] += y
                    }
                    i += longueur
                }
                longueur *= 2
            }
        }
    }

    private class Suite {
        private var t = FloatArray(65536)
        private var n = 0

        fun ajouter(v: Float) {
            if (n == t.size) t = t.copyOf(n * 2)
            t[n++] = v
        }

        fun valeurs(): FloatArray = t.copyOf(n)
    }

    private const val TAILLE = 512
    private const val GRANDE = 4096
}
