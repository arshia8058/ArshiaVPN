package com.arshia.vpn

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.VpnService
import android.net.wifi.WifiInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.util.Log
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference

/**
 * Auto-connect on untrusted Wi-Fi and on mobile data. Android delivers
 * network changes to [NetworkReceiver] through a PendingIntent callback
 * (ConnectivityManager.registerNetworkCallback), which works while the app
 * is closed, until the phone restarts; [BootReceiver] registers it again.
 *
 * Android limits what an app may start from the background (Android 12+);
 * when it refuses, a notification offers to connect with one tap.
 */
object Automation {
    private const val PREFS = "automation"
    private const val UNTRUSTED_WIFI = "untrusted_wifi"
    private const val MOBILE_DATA = "mobile_data"
    private const val RECONNECT = "reconnect"
    private const val TRUSTED = "trusted"
    private const val LAST_NETWORK = "last_network"
    private const val CHANNEL = "automation"
    private const val NOTIFICATION_ID = 7
    private const val TAG = "Automation"

    /** How long a background check waits for Android 12+ to tell the Wi-Fi's name. */
    private const val SSID_WAIT_MS = 1_500L

    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun reconnect(c: Context) = prefs(c).getBoolean(RECONNECT, true)

    fun configure(c: Context, untrustedWifi: Boolean, mobileData: Boolean, reconnect: Boolean, trusted: Set<String>) {
        prefs(c).edit()
            .putBoolean(UNTRUSTED_WIFI, untrustedWifi)
            .putBoolean(MOBILE_DATA, mobileData)
            .putBoolean(RECONNECT, reconnect)
            .putStringSet(TRUSTED, trusted)
            .apply()
        register(c)
    }

    private fun wanted(c: Context) = prefs(c).let { it.getBoolean(UNTRUSTED_WIFI, false) || it.getBoolean(MOBILE_DATA, false) }

    private fun pending(c: Context) = PendingIntent.getBroadcast(
        c, 0, Intent(c, NetworkReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
    )

    /** Asks Android for network changes while an auto-connect is on; stops asking otherwise. */
    fun register(c: Context) {
        val cm = c.getSystemService(ConnectivityManager::class.java)
        val pi = pending(c)
        try {
            cm.unregisterNetworkCallback(pi)
        } catch (_: Exception) {
            // Not registered.
        }
        if (!wanted(c)) return
        try {
            val request = NetworkRequest.Builder()
                .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                .addCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
                .build()
            cm.registerNetworkCallback(request, pi)
        } catch (e: Exception) {
            Log.w(TAG, "network watch failed", e)
        }
    }

    /**
     * What the phone's network is now: transport, the Wi-Fi's name when
     * Android tells it. [waitForName]: may wait up to [SSID_WAIT_MS] for
     * Android 12+ to report the name (a background receiver; never on the
     * main thread).
     */
    fun network(c: Context, waitForName: Boolean = false): Map<String, Any> {
        val cm = c.getSystemService(ConnectivityManager::class.java)
        @Suppress("DEPRECATION")
        val found = cm.allNetworks
            .mapNotNull { network -> cm.getNetworkCapabilities(network)?.let { network to it } }
            .firstOrNull { (_, caps) ->
                caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
                    !caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN)
            }
        val caps = found?.second
        val type = when {
            caps == null -> "none"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> "wifi"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> "cellular"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> "ethernet"
            else -> "other"
        }
        val ssid = if (type == "wifi") ssid(c, found?.first, waitForName) else null
        return mapOf(
            "type" to type,
            "ssid" to (ssid ?: ""),
            "ssid_known" to (ssid != null),
            // Android gives each network its own handle: without a location
            // permission the Wi-Fi's name is hidden, and two different
            // networks would otherwise look the same.
            "handle" to (found?.first?.networkHandle?.toString() ?: ""),
            "validated" to (caps?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) == true),
        )
    }

    /**
     * Whether Android would tell the Wi-Fi's name: the precise location on
     * Android 10 and later; on 8 and 9 the approximate one is enough
     * (WifiManager's rule there).
     */
    fun hasLocation(c: Context) =
        c.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED ||
            (
                Build.VERSION.SDK_INT < Build.VERSION_CODES.Q &&
                    c.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
                )

    /**
     * The Wi-Fi's name, or null when Android hides it (no location
     * permission, location off, or the app in the background on Android 10+
     * without the background location). On Android 12+ the name comes only
     * with a network callback that asks for it (FLAG_INCLUDE_LOCATION_INFO);
     * WifiManager is the way before, and the fallback.
     */
    private fun ssid(c: Context, network: Network?, wait: Boolean): String? {
        if (!hasLocation(c)) return null
        if (wait && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            callbackSsid(c, network)?.let { return it }
        }
        return try {
            @Suppress("DEPRECATION")
            name(c.applicationContext.getSystemService(WifiManager::class.java).connectionInfo?.ssid)
        } catch (e: Exception) {
            null
        }
    }

    /** A Wi-Fi name as Android gives it, or null for none or a hidden one. */
    private fun name(raw: String?): String? {
        val name = raw?.removeSurrounding("\"") ?: return null
        return if (name.isEmpty() || name == "<unknown ssid>") null else name
    }

    /**
     * Android 12+: the Wi-Fi's name from a short-lived network callback
     * registered with FLAG_INCLUDE_LOCATION_INFO, which reports the Wi-Fi
     * networks there are at once; waits at most [SSID_WAIT_MS].
     */
    private fun callbackSsid(c: Context, network: Network?): String? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return null
        val cm = c.getSystemService(ConnectivityManager::class.java) ?: return null
        val found = AtomicReference<String?>(null)
        val done = CountDownLatch(1)
        val thread = HandlerThread("ssid").apply { start() }
        val callback = object : ConnectivityManager.NetworkCallback(ConnectivityManager.NetworkCallback.FLAG_INCLUDE_LOCATION_INFO) {
            override fun onCapabilitiesChanged(n: Network, caps: NetworkCapabilities) {
                if (network != null && n != network) return
                val info = caps.transportInfo as? WifiInfo ?: return
                found.set(name(info.ssid))
                done.countDown()
            }
        }
        val request = NetworkRequest.Builder()
            .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
            .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .build()
        return try {
            cm.registerNetworkCallback(request, callback, Handler(thread.looper))
            done.await(SSID_WAIT_MS, TimeUnit.MILLISECONDS)
            found.get()
        } catch (e: Exception) {
            Log.w(TAG, "reading the Wi-Fi's name failed", e)
            null
        } finally {
            try {
                cm.unregisterNetworkCallback(callback)
            } catch (e: Exception) {
                // Not registered.
            }
            thread.quitSafely()
        }
    }

    /**
     * A network came or changed: connect when the user's rules say so. Not
     * on the main thread (NetworkReceiver): reading the Wi-Fi's name may
     * wait a moment, and the core's start reads its files.
     */
    fun evaluate(c: Context) {
        if (CoreService.on) return
        val net = network(c, waitForName = true)
        val type = net["type"] as String
        val p = prefs(c)
        val trusted = p.getStringSet(TRUSTED, emptySet()) ?: emptySet()
        val ssidKnown = net["ssid_known"] == true
        // Trusted networks are named, and the name is hidden (no location
        // permission, or none in the background on Android 10+): this may
        // be a trusted one, so nothing is done. Treating it as untrusted
        // connected the VPN on the user's own Wi-Fi. Not remembered as seen,
        // so a later change with the name known is judged.
        if (type == "wifi" && !ssidKnown && trusted.isNotEmpty() && p.getBoolean(UNTRUSTED_WIFI, false)) {
            Log.i(TAG, "the Wi-Fi's name is hidden and trusted networks are set: not auto-connecting")
            return
        }
        // Once per network: a user who disconnected on it is not overruled.
        // Without a location permission Android hides the Wi-Fi's name, so
        // every Wi-Fi looked the same ("wifi|"): moving from one untrusted
        // network to another never triggered. The handle tells them apart.
        val name = if (ssidKnown) net["ssid"] else net["handle"]
        val key = "$type|$name"
        if (p.getString(LAST_NETWORK, "") == key) return
        p.edit().putString(LAST_NETWORK, key).apply()
        val connect = when (type) {
            // Unknown here means no trusted networks are set: every Wi-Fi is untrusted.
            "wifi" -> p.getBoolean(UNTRUSTED_WIFI, false) && (!ssidKnown || net["ssid"] !in trusted)
            "cellular" -> p.getBoolean(MOBILE_DATA, false)
            else -> false
        }
        if (!connect) return
        if (VpnService.prepare(c) != null) {
            offer(c) // The VPN permission must be given in the app first.
            return
        }
        try {
            // Nothing is turned on when Android refuses the service's start
            // (CoreService.turnOn): the offer asks the user instead.
            CoreService.turnOn(c)
        } catch (e: Exception) {
            Log.w(TAG, "auto-connect refused by Android: ${e.javaClass.simpleName}", e)
            offer(c)
        }
    }

    /** A notification that opens the app to connect. */
    private fun offer(c: Context) {
        val nm = c.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, c.getString(R.string.automation_channel), NotificationManager.IMPORTANCE_DEFAULT),
            )
        }
        // The app's own connect intent, which other apps cannot make (MainActivity.connectIntent).
        val open = PendingIntent.getActivity(
            c, 3, MainActivity.connectIntent(c)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(c, CHANNEL) else {
            @Suppress("DEPRECATION")
            Notification.Builder(c)
        }
        nm.notify(
            NOTIFICATION_ID,
            b.setSmallIcon(R.drawable.ic_stat_logo)
                .setContentTitle(c.getString(R.string.app_name))
                .setContentText(c.getString(R.string.automation_offer))
                .setContentIntent(open)
                .setAutoCancel(true)
                .build(),
        )
    }

    fun clearOffer(c: Context) = c.getSystemService(NotificationManager::class.java).cancel(NOTIFICATION_ID)

    /** Forgets the network last seen, so the next change counts (the VPN went off). */
    fun forgetNetwork(c: Context) = prefs(c).edit().remove(LAST_NETWORK).apply()
}

/** Receives the network changes [Automation.register] asked for. */
class NetworkReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // Off the main thread, with the broadcast kept alive until it ends.
        val pending = goAsync()
        val app = context.applicationContext
        Thread({
            try {
                Automation.evaluate(app)
            } catch (e: Exception) {
                Log.w("Automation", "the auto-connect check failed", e)
            } finally {
                pending.finish()
            }
        }, "automation").start()
    }
}

/** The network callback does not outlive a restart: register it again. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED || intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            Automation.register(context)
        }
        if (intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            // afterUpdate may reconnect, and turnOn waits for the core to
            // start: never on the main thread (a receiver runs there).
            val pending = goAsync()
            val app = context.applicationContext
            CoreService.background {
                try {
                    UpdateInstaller.afterUpdate(app)
                } catch (e: Exception) {
                    Log.w("Automation", "the reconnect after an update failed", e)
                } finally {
                    pending.finish()
                }
            }
        }
    }
}
