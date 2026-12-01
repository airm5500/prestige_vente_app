package com.dici.prestige_vente_app

import android.app.Activity
import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Prestige Pointage 1.4.0 (téléphone de l'employé) — canal « prestige/ecran », inactif tant que l'application ne
 * l'appelle pas (Prestige Mobile ne l'appelle jamais) :
 *  - « proteger » {actif} : écran protégé (FLAG_SECURE : ni capture, ni enregistrement, aperçu masqué dans les
 *    applications récentes) pendant l'affichage du code de connexion par badge, retiré ensuite ;
 *  - « luminosite » {valeur} : luminosité de la fenêtre (0..1 ; -1 = réglage du téléphone), sans permission ;
 *  - « reseau » : type du réseau actif (« wifi », « cellulaire », « ethernet », « aucun », « inconnu ») par
 *    ConnectivityManager (ACCESS_NETWORK_STATE, permission normale déjà déclarée ; aucune nouvelle permission).
 * Rien n'est journalisé.
 */
class EcranBridge(private val activity: Activity, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL = "prestige/ecran"
    }

    init {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "proteger" -> {
                    val actif = call.argument<Boolean>("actif") ?: false
                    activity.runOnUiThread {
                        if (actif) {
                            activity.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            activity.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                    }
                    result.success(true)
                }
                "luminosite" -> {
                    val v = (call.argument<Double>("valeur") ?: -1.0).toFloat()
                    activity.runOnUiThread {
                        val p = activity.window.attributes
                        p.screenBrightness = if (v < 0f) WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE else v.coerceIn(0.01f, 1f)
                        activity.window.attributes = p
                    }
                    result.success(true)
                }
                "reseau" -> result.success(reseau())
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("ECRAN", e.javaClass.simpleName, null)
        }
    }

    private fun reseau(): String {
        val cm = activity.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return "inconnu"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val n = cm.activeNetwork ?: return "aucun"
            val c = cm.getNetworkCapabilities(n) ?: return "inconnu"
            return when {
                c.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> "wifi"
                c.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> "cellulaire"
                c.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> "ethernet"
                else -> "inconnu"
            }
        }
        @Suppress("DEPRECATION")
        val i = cm.activeNetworkInfo ?: return "aucun"
        @Suppress("DEPRECATION")
        return when (i.type) {
            ConnectivityManager.TYPE_WIFI -> "wifi"
            ConnectivityManager.TYPE_MOBILE -> "cellulaire"
            ConnectivityManager.TYPE_ETHERNET -> "ethernet"
            else -> "inconnu"
        }
    }
}
