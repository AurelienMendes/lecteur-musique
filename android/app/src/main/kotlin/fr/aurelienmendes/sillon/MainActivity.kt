package fr.aurelienmendes.sillon

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Hérite d'AudioServiceActivity pour partager le moteur Flutter avec le service de
 * lecture : la musique continue quand cet écran est fermé.
 */
class MainActivity : AudioServiceActivity() {
    private var demandeEnCours: MethodChannel.Result? = null

    private val permission: String
        get() = if (Build.VERSION.SDK_INT >= 33) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }

    private fun autorise() = checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val mediatheque = Mediatheque(applicationContext)
        val principal = Handler(Looper.getMainLooper())

        fun enFond(resultat: MethodChannel.Result, travail: () -> Any?) {
            executeur.execute {
                try {
                    val valeur = travail()
                    principal.post { resultat.success(valeur) }
                } catch (e: Exception) {
                    principal.post { resultat.error("mediatheque", e.toString(), null) }
                }
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sillon/mediatheque")
            .setMethodCallHandler { appel, resultat ->
                when (appel.method) {
                    "autorise" -> resultat.success(autorise())
                    "demander" -> demander(resultat)
                    "reglages" -> {
                        startActivity(
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.fromParts("package", packageName, null),
                            ),
                        )
                        resultat.success(null)
                    }
                    "morceaux" -> enFond(resultat) { mediatheque.morceaux() }
                    "pochette" -> enFond(resultat) {
                        mediatheque.pochette(
                            appel.argument<Number>("id")!!.toLong(),
                            appel.argument<Int>("taille")!!,
                        )
                    }
                    else -> resultat.notImplemented()
                }
            }
    }

    private fun demander(resultat: MethodChannel.Result) {
        if (autorise()) {
            resultat.success(true)
            return
        }
        demandeEnCours?.success(false)
        demandeEnCours = resultat
        requestPermissions(arrayOf(permission), CODE_PERMISSION)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == CODE_PERMISSION) {
            demandeEnCours?.success(autorise())
            demandeEnCours = null
        }
    }

    private companion object {
        const val CODE_PERMISSION = 4201
        val executeur = Executors.newFixedThreadPool(3)
    }
}
