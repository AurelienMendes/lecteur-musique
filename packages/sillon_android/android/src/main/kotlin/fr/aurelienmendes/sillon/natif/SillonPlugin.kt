package fr.aurelienmendes.sillon.natif

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Tout ce que Sillon demande à Android. C'est un plugin, et non du code de l'écran
 * principal, pour exister aussi quand la lecture est lancée sans écran (casque,
 * widget, voiture).
 */
class SillonPlugin :
    FlutterPlugin,
    ActivityAware,
    MethodChannel.MethodCallHandler,
    PluginRegistry.RequestPermissionsResultListener,
    PluginRegistry.ActivityResultListener {
    private lateinit var contexte: Context
    private lateinit var canal: MethodChannel
    private lateinit var mediatheque: Mediatheque
    private val principal = Handler(Looper.getMainLooper())
    private val executeur = Executors.newFixedThreadPool(3)

    // À part et un à la fois : décoder un morceau ne doit pas retarder les pochettes.
    private val analyste = Executors.newSingleThreadExecutor { Thread(it).apply { priority = Thread.NORM_PRIORITY - 1 } }
    private val presse = Executors.newSingleThreadExecutor()

    // Un morceau ajouté ou supprimé pendant que l'appli tourne. Une copie fait beaucoup de
    // bruit : on attend que ça se calme.
    private val annonce = Runnable { canal.invokeMethod("change", null) }
    private val guetteur = object : ContentObserver(principal) {
        override fun onChange(deSoi: Boolean) {
            principal.removeCallbacks(annonce)
            principal.postDelayed(annonce, 3000)
        }
    }

    private var liaison: ActivityPluginBinding? = null
    private val ecran: Activity? get() = liaison?.activity

    private var demandeAccord: MethodChannel.Result? = null
    private var demandeFichier: MethodChannel.Result? = null
    private var texteAEcrire: String? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        contexte = binding.applicationContext
        mediatheque = Mediatheque(contexte)
        canal = MethodChannel(binding.binaryMessenger, "sillon/android")
        canal.setMethodCallHandler(this)
        contexte.contentResolver.registerContentObserver(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
            true,
            guetteur,
        )
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        contexte.contentResolver.unregisterContentObserver(guetteur)
        principal.removeCallbacks(annonce)
        MesureService.arreter()
        canal.setMethodCallHandler(null)
        executeur.shutdown()
        analyste.shutdownNow()
        presse.shutdownNow()
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        liaison = binding
        binding.addRequestPermissionsResultListener(this)
        binding.addActivityResultListener(this)
    }

    override fun onDetachedFromActivity() {
        liaison?.removeRequestPermissionsResultListener(this)
        liaison?.removeActivityResultListener(this)
        liaison = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    override fun onMethodCall(appel: MethodCall, resultat: MethodChannel.Result) {
        when (appel.method) {
            "autorise" -> resultat.success(autorise())
            "demander" -> demanderAccord(resultat)
            "reglages" -> ouvrirReglages(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, resultat)
            "morceaux" -> enFond(resultat) { mediatheque.morceaux() }
            "pochette" -> enFond(resultat) {
                mediatheque.pochette(id(appel), appel.argument<Int>("taille")!!)
            }
            "effets" -> {
                Effets.appliquer(
                    appel.argument<Int>("session")!!,
                    appel.argument<Boolean>("actif")!!,
                    appel.argument<List<Double>>("frequences")!!,
                    appel.argument<List<Double>>("gains")!!,
                    appel.argument<Int>("graves")!!,
                    appel.argument<Int>("espace")!!,
                    appel.argument<Int>("salle")!!,
                    appel.argument<Boolean>("homogene")!!,
                    appel.argument<Boolean>("pret")!!,
                )
                resultat.success(null)
            }
            "basses" -> resultat.success(
                Effets.basses(appel.argument<Int>("session")!!, appel.argument<Double>("part")!!.toFloat()),
            )
            "libererEffets" -> {
                Effets.liberer(appel.argument<Int>("session")!!)
                resultat.success(null)
            }
            "rythme" -> enFond(resultat, if (appel.argument<Boolean>("urgent") == true) presse else analyste) { Rythme.lire(contexte, mediatheque.adresse(id(appel))) }
            "mesure" -> {
                val total = appel.argument<Int>("total")!!
                if (total == 0) MesureService.arreter() else MesureService.avancer(contexte, appel.argument<Int>("faits")!!, total)
                resultat.success(null)
            }
            "widget" -> enFond(resultat) {
                WidgetLecture.actualiser(
                    contexte,
                    appel.argument<String>("titre"),
                    appel.argument<String>("artiste") ?: "",
                    appel.argument<Boolean>("joue") ?: false,
                    appel.argument<ByteArray>("pochette"),
                )
                null
            }
            "partager" -> partagerMorceaux(appel.argument<List<Number>>("ids")!!.map { it.toLong() }, resultat)
            "partagerImage" -> partagerImage(appel.argument<ByteArray>("image")!!, resultat)
            "sonnerie" -> sonnerie(id(appel), resultat)
            "exporter" -> {
                texteAEcrire = appel.argument<String>("texte")
                choisir(
                    Intent(Intent.ACTION_CREATE_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE)
                        .setType("application/json")
                        .putExtra(Intent.EXTRA_TITLE, appel.argument<String>("nom")),
                    CODE_EXPORT,
                    resultat,
                )
            }
            "importer" -> choisir(
                Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*"),
                CODE_IMPORT,
                resultat,
            )
            "choisirImage" -> choisir(
                Intent(Intent.ACTION_GET_CONTENT).addCategory(Intent.CATEGORY_OPENABLE).setType("image/*"),
                CODE_IMAGE,
                resultat,
            )
            else -> resultat.notImplemented()
        }
    }

    private fun id(appel: MethodCall) = appel.argument<Number>("id")!!.toLong()

    private fun enFond(resultat: MethodChannel.Result, ou: ExecutorService = executeur, travail: () -> Any?) {
        ou.execute {
            try {
                val valeur = travail()
                principal.post { resultat.success(valeur) }
            } catch (e: Exception) {
                principal.post { resultat.error("android", e.toString(), null) }
            }
        }
    }

    // Accès aux fichiers audio

    private val permission: String
        get() = if (Build.VERSION.SDK_INT >= 33) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }

    private fun autorise() = contexte.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private fun demanderAccord(resultat: MethodChannel.Result) {
        val e = ecran
        if (autorise() || e == null) {
            resultat.success(autorise())
            return
        }
        demandeAccord?.success(false)
        demandeAccord = resultat
        e.requestPermissions(arrayOf(permission), CODE_ACCORD)
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, reponses: IntArray): Boolean {
        if (code != CODE_ACCORD) return false
        demandeAccord?.success(autorise())
        demandeAccord = null
        return true
    }

    private fun ouvrirReglages(action: String, resultat: MethodChannel.Result) {
        ecran?.startActivity(Intent(action, Uri.fromParts("package", contexte.packageName, null)))
        resultat.success(null)
    }

    // Partage et sonnerie

    private fun partagerMorceaux(ids: List<Long>, resultat: MethodChannel.Result) {
        val adresses = ArrayList(ids.map(mediatheque::adresse))
        val envoi = if (adresses.size == 1) {
            Intent(Intent.ACTION_SEND).putExtra(Intent.EXTRA_STREAM, adresses[0])
        } else {
            Intent(Intent.ACTION_SEND_MULTIPLE).putParcelableArrayListExtra(Intent.EXTRA_STREAM, adresses)
        }
        ecran?.startActivity(
            Intent.createChooser(
                envoi.setType("audio/*").addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),
                null,
            ),
        )
        resultat.success(null)
    }

    private fun partagerImage(image: ByteArray, resultat: MethodChannel.Result) {
        val fichier = File(contexte.cacheDir, "partage/bilan.png")
        fichier.parentFile!!.mkdirs()
        fichier.writeBytes(image)
        val adresse = FileProvider.getUriForFile(contexte, "${contexte.packageName}.partage", fichier)
        val envoi = Intent(Intent.ACTION_SEND)
            .setType("image/png")
            .putExtra(Intent.EXTRA_STREAM, adresse)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        envoi.clipData = android.content.ClipData.newRawUri(null, adresse)
        ecran?.startActivity(Intent.createChooser(envoi, null))
        resultat.success(null)
    }

    /** Renvoie false s'il faut d'abord donner l'accord dans l'écran qui vient de s'ouvrir. */
    private fun sonnerie(id: Long, resultat: MethodChannel.Result) {
        if (!Settings.System.canWrite(contexte)) {
            ecran?.startActivity(
                Intent(Settings.ACTION_MANAGE_WRITE_SETTINGS, Uri.fromParts("package", contexte.packageName, null)),
            )
            resultat.success(false)
            return
        }
        enFond(resultat) {
            RingtoneManager.setActualDefaultRingtoneUri(
                contexte,
                RingtoneManager.TYPE_RINGTONE,
                mediatheque.adresse(id),
            )
            true
        }
    }

    // Fichiers choisis par l'utilisateur

    private fun choisir(intention: Intent, code: Int, resultat: MethodChannel.Result) {
        demandeFichier?.success(null)
        demandeFichier = null
        val e = ecran
        if (e == null) {
            resultat.success(null)
            return
        }
        try {
            demandeFichier = resultat
            e.startActivityForResult(intention, code)
        } catch (_: ActivityNotFoundException) {
            demandeFichier = null
            resultat.error("android", "Aucune application pour choisir un fichier", null)
        }
    }

    override fun onActivityResult(code: Int, reponse: Int, donnees: Intent?): Boolean {
        if (code !in listOf(CODE_EXPORT, CODE_IMPORT, CODE_IMAGE)) return false
        val resultat = demandeFichier ?: return true
        demandeFichier = null
        val adresse = donnees?.data
        if (reponse != Activity.RESULT_OK || adresse == null) {
            resultat.success(null)
            return true
        }
        val fichiers = contexte.contentResolver
        enFond(resultat) {
            when (code) {
                CODE_EXPORT -> {
                    fichiers.openOutputStream(adresse, "wt")!!.use { it.write(texteAEcrire!!.toByteArray()) }
                    true
                }
                CODE_IMPORT -> fichiers.openInputStream(adresse)!!.use { it.readBytes().decodeToString() }
                else -> {
                    // Copie privée : l'image d'origine peut être déplacée ou supprimée.
                    val copie = File(contexte.filesDir, "images/${System.currentTimeMillis()}")
                    copie.parentFile!!.mkdirs()
                    fichiers.openInputStream(adresse)!!.use { entree -> copie.outputStream().use { entree.copyTo(it) } }
                    copie.path
                }
            }
        }
        return true
    }

    private companion object {
        const val CODE_ACCORD = 4201
        const val CODE_EXPORT = 4202
        const val CODE_IMPORT = 4203
        const val CODE_IMAGE = 4204
    }
}
