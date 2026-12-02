package com.arshia.vpn

import android.Manifest
import android.app.Activity
import android.app.AppOpsManager
import android.app.usage.NetworkStats
import android.app.usage.NetworkStatsManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.Uri
import android.os.Build
import android.os.Process
import android.os.RemoteException
import android.provider.Settings

/**
 * The data each app used, from Android's own count (NetworkStatsManager),
 * which needs the user's "usage access" (PACKAGE_USAGE_STATS, granted in
 * Settings, never by a dialog). Read only on the phone; nothing is sent.
 *
 * What Android counts: every app's bytes on Wi-Fi and on mobile data. A
 * VPN's traffic is counted to the app that made it, on the network under
 * the VPN (Android moves it off the VPN app's own count), so the figures
 * are device-wide: Android has no public per-app count of what went
 * through a VPN (NetworkStatsManager makes no template for TYPE_VPN).
 */
object AppUsage {
    /** Whether the user allowed usage access to this app. */
    fun granted(context: Context): Boolean {
        val ops = context.getSystemService(AppOpsManager::class.java) ?: return false
        val mode = try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                ops.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName)
            } else {
                @Suppress("DEPRECATION")
                ops.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName)
            }
        } catch (e: Exception) {
            return false
        }
        // MODE_DEFAULT: the permission itself decides (some devices).
        return if (mode == AppOpsManager.MODE_DEFAULT) {
            context.checkSelfPermission(Manifest.permission.PACKAGE_USAGE_STATS) == PackageManager.PERMISSION_GRANTED
        } else {
            mode == AppOpsManager.MODE_ALLOWED
        }
    }

    /**
     * Opens the usage-access settings, on this app's own switch where the
     * phone supports it, otherwise on the list of apps; false when the
     * phone has no such screen (some TVs).
     */
    fun openSettings(activity: Activity): Boolean {
        val own = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS, Uri.parse("package:${activity.packageName}"))
        for (intent in listOf(own, Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))) {
            try {
                activity.startActivity(intent)
                return true
            } catch (e: ActivityNotFoundException) {
                // Try the next one.
            } catch (e: SecurityException) {
                // Try the next one.
            }
        }
        return false
    }

    /**
     * The bytes each UID used from [start] to [end] (ms since the epoch), on
     * Wi-Fi and on mobile data, with the app each UID belongs to. Runs off
     * the UI thread: NetworkStatsManager reads from the system service.
     */
    fun query(context: Context, start: Long, end: Long): Map<String, Any?> {
        if (!granted(context)) return mapOf("granted" to false)
        if (end <= start) return mapOf("granted" to true, "rows" to emptyList<Any>(), "wifi_ok" to true, "mobile_ok" to true)
        val stats = context.getSystemService(NetworkStatsManager::class.java)
            ?: return mapOf("granted" to true, "error" to "no_service")
        // uid -> Wi-Fi down, Wi-Fi up, mobile down, mobile up.
        val byUid = HashMap<Int, LongArray>()

        fun collect(type: Int, at: Int): Boolean = try {
            // subscriberId null: every SIM (allowed without READ_PHONE_STATE
            // on Android 10 and later). Tags are not included, so no byte
            // is counted twice.
            val summary = stats.querySummary(type, null, start, end)
            try {
                val bucket = NetworkStats.Bucket()
                while (summary.hasNextBucket()) {
                    summary.getNextBucket(bucket)
                    val v = byUid.getOrPut(bucket.uid) { LongArray(4) }
                    v[at] += bucket.rxBytes
                    v[at + 1] += bucket.txBytes
                }
            } finally {
                summary.close()
            }
            true
        } catch (e: SecurityException) {
            false
        } catch (e: RemoteException) {
            false
        } catch (e: RuntimeException) {
            false
        }

        val wifiOk = collect(ConnectivityManager.TYPE_WIFI, 0)
        // Before Android 10 mobile data needs the SIM's subscriber ID, which
        // needs READ_PHONE_STATE: the app does not ask for it, so mobile
        // data is reported as not available there instead of as zero.
        val mobileOk = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
            collect(ConnectivityManager.TYPE_MOBILE, 2)

        val pm = context.packageManager
        val rows = ArrayList<Map<String, Any?>>()
        for ((uid, v) in byUid) {
            if (v.all { it == 0L }) continue
            val row = HashMap<String, Any?>(owner(pm, uid))
            row.putAll(
                mapOf(
                    "uid" to uid,
                    "wifi_rx" to v[0],
                    "wifi_tx" to v[1],
                    "mobile_rx" to v[2],
                    "mobile_tx" to v[3],
                ),
            )
            rows.add(row)
        }
        return mapOf(
            "granted" to true,
            "wifi_ok" to wifiOk,
            "mobile_ok" to mobileOk,
            "rows" to rows,
        )
    }

    /** Who a UID is: an app (package and name), the system, or a special count. */
    private fun owner(pm: PackageManager, uid: Int): Map<String, Any?> {
        when (uid) {
            NetworkStats.Bucket.UID_REMOVED -> return mapOf("kind" to "removed")
            NetworkStats.Bucket.UID_TETHERING -> return mapOf("kind" to "tethering")
        }
        // System UIDs (root, system, media, ...) are shared by many packages.
        if (uid < 0 || uid % PER_USER_RANGE < Process.FIRST_APPLICATION_UID) return mapOf("kind" to "system")
        val packages = try {
            pm.getPackagesForUid(uid)
        } catch (e: Exception) {
            null
        }
        if (packages.isNullOrEmpty()) return mapOf("kind" to "system")
        val sorted = packages.sorted()
        for (p in sorted) {
            val label = try {
                pm.getApplicationInfo(p, 0).loadLabel(pm).toString()
            } catch (e: PackageManager.NameNotFoundException) {
                continue
            } catch (e: RuntimeException) {
                p
            }
            return mapOf("kind" to "app", "package" to p, "label" to label, "shared" to packages.size)
        }
        return mapOf("kind" to "system")
    }

    /** UIDs per Android user (UserHandle.PER_USER_RANGE). */
    private const val PER_USER_RANGE = 100000
}
