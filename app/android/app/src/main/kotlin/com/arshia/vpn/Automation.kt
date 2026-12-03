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
import android.net.ConnectivityManager.NetworkCallback
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.VpnService
import android.net.wifi.WifiManager
import android.os.Build
import android.util.Log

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

    /** What the phone's network is now: transport, the Wi-Fi's name when Android tells it. */
    fun network(c: Context): Map<String, Any> {
        val cm = c.getSystemService(ConnectivityManager::class.java)
        @Suppress("DEPRECATION")
        val caps = cm.allNetworks
            .mapNotNull { cm.getNetworkCapabilities(it) }
            .firstOrNull {
                it.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
                    !it.hasTransport(NetworkCapabilities.TRANSPORT_VPN)
            }
        val type = when {
            caps == null -> "none"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> "wifi"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> "cellular"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> "ethernet"
            else -> "other"
        }
        val ssid = if (type == "wifi") ssid(c) else null
        return mapOf(
            "type" to type,
            "ssid" to (ssid ?: ""),
            "ssid_known" to (ssid != null),
            "validated" to (caps?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) == true),
        )
    }

    fun hasLocation(c: Context) =
        c.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED

    /** The Wi-Fi's name, or null when Android hides it (no location permission, location off). */
    private fun ssid(c: Context): String? {
        if (!hasLocation(c)) return null
        return try {
            @Suppress("DEPRECATION")
            val raw = c.applicationContext.getSystemService(WifiManager::class.java).connectionInfo?.ssid ?: return null
            val name = raw.removeSurrounding("\"")
            if (name.isEmpty() || name == "<unknown ssid>") null else name
        } catch (e: Exception) {
            null
        }
    }

    /** A network came or changed: connect when the user's rules say so. */
    fun evaluate(c: Context, network: Network? = null) {
        if (CoreService.on) return
        val net = network(c)
        val type = net["type"] as String
        // Once per network: a user who disconnected on it is not overruled.
        // Without a location permission Android hides the Wi-Fi's name, so
        // every Wi-Fi looked the same ("wifi|"): moving from one untrusted
        // network to another never triggered. The handle tells them apart.
        val name = if (net["ssid_known"] == true) net["ssid"] else network?.networkHandle?.toString() ?: ""
        val key = "$type|$name"
        val p = prefs(c)
        if (p.getString(LAST_NETWORK, "") == key) return
        p.edit().putString(LAST_NETWORK, key).apply()
        val trusted = p.getStringSet(TRUSTED, emptySet()) ?: emptySet()
        val connect = when (type) {
            "wifi" -> p.getBoolean(UNTRUSTED_WIFI, false) && (net["ssid_known"] != true || net["ssid"] !in trusted)
            "cellular" -> p.getBoolean(MOBILE_DATA, false)
            else -> false
        }
        if (!connect) return
        if (VpnService.prepare(c) != null) {
            offer(c) // The VPN permission must be given in the app first.
            return
        }
        try {
            CoreService.turnOn(c)
        } catch (e: Exception) {
            Log.w(TAG, "auto-connect refused by Android: ${e.javaClass.simpleName}", e)
            offer(c)
        }
    }

    /** Forgets which network was last handled: the next one is judged afresh. */
    fun forgetNetwork(c: Context) {
        prefs(c).edit().remove(LAST_NETWORK).apply()
    }

    /** A notification that opens the app to connect. */
    private fun offer(c: Context) {
        val nm = c.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, c.getString(R.string.automation_channel), NotificationManager.IMPORTANCE_DEFAULT),
            )
        }
        val open = PendingIntent.getActivity(
            c, 3, Intent(c, MainActivity::class.java).setAction(MainActivity.ACTION_CONNECT)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE,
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
        // A callback without a network is one being lost: forget which
        // network was last handled, so the next one is judged on its own.
        @Suppress("DEPRECATION")
        val network = intent.getParcelableExtra(NetworkCallback.EXTRA_NETWORK) as? Network
        if (network == null) {
            Automation.forgetNetwork(context)
        } else {
            Automation.evaluate(context, network)
        }
    }
}

/** The network callback does not outlive a restart: register it again. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED || intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            Automation.register(context)
        }
    }
}
