package fr.aurelienmendes.sillon.natif

import android.media.audiofx.BassBoost
import android.media.audiofx.DynamicsProcessing
import android.media.audiofx.PresetReverb
import android.media.audiofx.Virtualizer
import android.util.Log
import kotlin.math.sqrt

/** Effets sonores posés sur une session audio. Pendant une transition, il y en a deux. */
class Effets private constructor(private val session: Int) {
    private var bandes = 0
    private var traitement: DynamicsProcessing? = null
    private var basses: BassBoost? = null
    private var largeur: Virtualizer? = null
    private var reverb: PresetReverb? = null

    /**
     * @param frequences centre de chaque bande de l'égaliseur, en Hz
     * @param gains en dB, un par bande
     * @param graves renfort des basses, de 0 à 1000
     * @param espace effet stéréo élargi, de 0 à 1000
     * @param salle une constante de PresetReverb (0 : aucune)
     * @param homogene rapproche le volume des passages faibles et forts
     */
    private fun appliquer(
        actif: Boolean,
        frequences: List<Double>,
        gains: List<Double>,
        graves: Int,
        espace: Int,
        salle: Int,
        homogene: Boolean,
    ) {
        if (frequences.size != bandes) liberer()
        bandes = frequences.size

        essayer("égaliseur") {
            if (!actif && !homogene) {
                traitement?.release()
                traitement = null
            } else {
                val t = traitement ?: creer().also { traitement = it }
                gains.forEachIndexed { i, gain ->
                    // Android attend la limite haute de la bande, pas son centre.
                    val limite = if (i == bandes - 1) 20000.0 else sqrt(frequences[i] * frequences[i + 1])
                    t.setPreEqBandAllChannelsTo(
                        i,
                        DynamicsProcessing.EqBand(true, limite.toFloat(), if (actif) gain.toFloat() else 0f),
                    )
                }
                t.setMbcBandAllChannelsTo(0, compresseur(homogene))
                t.enabled = true
            }
        }
        essayer("basses") {
            if (actif && graves > 0) {
                val b = basses ?: BassBoost(0, session).also { basses = it }
                b.setStrength(graves.toShort())
                b.enabled = true
            } else {
                basses?.release()
                basses = null
            }
        }
        essayer("espace") {
            if (actif && espace > 0) {
                val v = largeur ?: Virtualizer(0, session).also { largeur = it }
                v.setStrength(espace.toShort())
                v.enabled = true
            } else {
                largeur?.release()
                largeur = null
            }
        }
        essayer("réverbération") {
            if (actif && salle > 0) {
                val r = reverb ?: PresetReverb(0, session).also { reverb = it }
                r.preset = salle.toShort()
                r.enabled = true
            } else {
                reverb?.release()
                reverb = null
            }
        }
    }

    private fun creer() = DynamicsProcessing(
        0,
        session,
        DynamicsProcessing.Config.Builder(
            DynamicsProcessing.VARIANT_FAVOR_FREQUENCY_RESOLUTION,
            2,
            true, bandes,
            true, 1,
            false, 0,
            // Le limiteur évite la saturation quand on monte des bandes.
            true,
        ).build(),
    )

    private fun compresseur(actif: Boolean) = if (actif) {
        DynamicsProcessing.MbcBand(true, 20000f, 10f, 200f, 3f, -28f, 6f, -90f, 1f, 0f, 7f)
    } else {
        DynamicsProcessing.MbcBand(true, 20000f, 10f, 200f, 1f, 0f, 0f, -90f, 1f, 0f, 0f)
    }

    private fun liberer() {
        listOfNotNull(traitement, basses, largeur, reverb).forEach { it.release() }
        traitement = null
        basses = null
        largeur = null
        reverb = null
    }

    /** Tous les téléphones n'ont pas tous les effets : celui qui manque est ignoré. */
    private fun essayer(nom: String, action: () -> Unit) {
        try {
            action()
        } catch (e: RuntimeException) {
            Log.w("Sillon", "Effet indisponible : $nom", e)
        }
    }

    companion object {
        private val parSession = HashMap<Int, Effets>()

        fun appliquer(
            session: Int,
            actif: Boolean,
            frequences: List<Double>,
            gains: List<Double>,
            graves: Int,
            espace: Int,
            salle: Int,
            homogene: Boolean,
        ) {
            if (session == 0) return
            parSession.getOrPut(session) { Effets(session) }
                .appliquer(actif, frequences, gains, graves, espace, salle, homogene)
        }

        fun liberer(session: Int) {
            parSession.remove(session)?.liberer()
        }
    }
}
