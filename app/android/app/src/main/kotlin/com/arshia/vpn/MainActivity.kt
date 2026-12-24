package com.arshia.vpn

import android.Manifest
import android.app.ActivityManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Base64
import android.util.Log
import java.io.ByteArrayOutputStream
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.concurrent.Executor
import java.util.concurrent.Executors
import android.net.Uri
import android.net.VpnService
import android.os.Build
import android.provider.OpenableColumns
import android.provider.Settings
import android.service.quicksettings.TileService
import android.telephony.SubscriptionManager
import android.telephony.TelephonyManager
import androidx.webkit.ProxyConfig
import androidx.webkit.ProxyController
import androidx.webkit.WebViewFeature
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.Result

/**
 * The Flutter UI. Channel "app/android": dataDir, startCore (with the proxy
 * off), setOn, isRunning, openUrl. The UI talks to the core itself through
 * its HTTP API on loopback, as on the desktop.
 */
class MainActivity : FlutterActivity() {
    private var androidChannel: MethodChannel? = null
    private var updateChannel: MethodChannel? = null
    /** Waits for the user's answer to the VPN permission. */
    private var pendingOn: Result? = null

    /**
     * The VPN permission's dialog is open for a Connect. Kept across the
     * activity being made again (a configuration change the manifest does
     * not list, or the process ended while the dialog was open): the new
     * activity gets the answer, and pendingOn, the old engine's call, is
     * gone; without this an allowed VPN was never turned on.
     */
    private var askingVpn = false
    // A backup waiting for the place the user picks to save it.
    private var pendingSave: Pair<ByteArray, Result>? = null
    // A backup being picked to open.
    private var pendingOpen: Result? = null
    // The location permission being asked (the Wi-Fi's name).
    private var pendingLocation: Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        holdPhoneUpright(resources.configuration)
        askingVpn = savedInstanceState?.getBoolean(STATE_ASKING_VPN) == true
        // Before the engine reads it (launchAction).
        intent?.let { dropForeignConnect(it) }
        super.onCreate(savedInstanceState)
        removeOtherCards()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putBoolean(STATE_ASKING_VPN, askingVpn)
    }

    /** A tile long-press returns an already open UI to its home page. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        dropForeignConnect(intent)
        setIntent(intent)
        if (intent.action == TileService.ACTION_QS_TILE_PREFERENCES) {
            androidChannel?.invokeMethod("openHome", null)
        }
        if (intent.action == ACTION_CONNECT) {
            androidChannel?.invokeMethod("connect", null)
        }
    }

    /**
     * A connect asked by another app (security audit L1): this activity is
     * exported (the launcher needs it), so any app could send ACTION_CONNECT
     * and connect the VPN. Only the app's own intent (connectIntent, behind
     * an immutable PendingIntent) carries the token; any other opens the app
     * as the launcher does, without connecting.
     */
    private fun dropForeignConnect(intent: Intent) {
        if (intent.action == ACTION_CONNECT && !isOwnConnect(this, intent)) {
            Log.w(TAG, "a connect from outside the app was ignored")
            intent.action = Intent.ACTION_MAIN
        }
        // Checked once: the token goes no further (the engine, a later recreation).
        try {
            intent.removeExtra(EXTRA_CONNECT_TOKEN)
        } catch (e: Exception) {
            // Extras another app made that do not unpack.
        }
    }

    /**
     * One card in the recent apps. A card stays there after Back, and with no
     * task affinity (the manifest's, against task hijacking) Android keeps it
     * beside a new task opened with another intent: from the notification,
     * the tile, the widget, or the installer's Open.
     */
    private fun removeOtherCards() {
        for (task in getSystemService(ActivityManager::class.java).appTasks) {
            try {
                @Suppress("DEPRECATION") // taskId came only with Android 10.
                if (task.taskInfo.persistentId != taskId) task.finishAndRemoveTask()
            } catch (e: IllegalArgumentException) {
                // That task went by itself meanwhile.
            }
        }
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        holdPhoneUpright(newConfig)
    }

    /**
     * A phone stays upright (its layout is made for it); a tablet, whose
     * shorter side is 600 dp or more, turns freely. Asked again when the
     * screen changes, so a foldable follows its folding. A TV (960 x 540 dp,
     * so "short" too) cannot turn: it keeps its own orientation.
     */
    private fun holdPhoneUpright(config: Configuration) {
        val wanted = if (config.smallestScreenWidthDp < 600 && !isTv(config)) {
            ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
        } else {
            ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
        }
        if (requestedOrientation != wanted) requestedOrientation = wanted
    }

    /** Whether this is a TV (Android TV, Google TV), worked with a remote. */
    private fun isTv(config: Configuration) =
        config.uiMode and Configuration.UI_MODE_TYPE_MASK == Configuration.UI_MODE_TYPE_TELEVISION

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app/android")
        androidChannel = channel
        // The in-app update (UpdateInstaller.kt).
        val updates = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app/update")
        updateChannel = updates
        UpdateInstaller.attach(this, updates)
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "dataDir" -> result.success(CoreService.dataDir(this).absolutePath)
                // Off the UI thread: a core still stopping (the app was
                // closed a moment ago) holds the start until it is gone.
                "startCore" -> inBackground(result) { CoreService.startCore(applicationContext, on = false) }
                "dashboardAddress" -> result.success(com.arshia.vpn.core.mobile.Mobile.dashboardAddress())
                "setOn" -> {
                    if (call.argument<Boolean>("on") != true) {
                        // Only the stop here; the core's side runs on the
                        // service's control thread, not this one.
                        CoreService.turnOff(this)
                        result.success(null)
                    } else {
                        askForNotifications()
                        // The first time, Android asks the user to allow the
                        // VPN; proxy mode needs no VPN.
                        val consent = if (CoreService.usesVpn(this)) VpnService.prepare(this) else null
                        if (consent == null) {
                            turnOn(result)
                        } else {
                            pendingOn?.error("vpn_denied", "superseded", null)
                            pendingOn = result
                            askingVpn = true
                            try {
                                startActivityForResult(consent, VPN_REQUEST)
                            } catch (e: ActivityNotFoundException) {
                                pendingOn = null
                                askingVpn = false
                                result.error("vpn_denied", "this device cannot allow a VPN", null)
                            }
                        }
                    }
                }
                "isRunning" -> result.success(com.arshia.vpn.core.mobile.Mobile.running())
                // Why the VPN last went off, and its retries (CoreService.serviceState).
                "serviceState" -> result.success(CoreService.serviceState(this))
                // A setting the VPN interface takes only when set up again (tun.mtu).
                "applyTunnelSettings" -> {
                    CoreService.reconnect(this)
                    result.success(null)
                }
                // Opened from the auto-connect notification: the UI connects.
                "launchAction" -> {
                    result.success(intent?.action)
                    if (intent?.action == ACTION_CONNECT) intent?.action = Intent.ACTION_MAIN
                }
                // Off the main thread: the Wi-Fi's name and the networks are
                // binder calls, read every few seconds while the page shows.
                "protectionInfo" -> inBackground(result) {
                    mapOf(
                        "sdk" to Build.VERSION.SDK_INT,
                        "vpn_permission" to (VpnService.prepare(this) == null),
                        "service_on" to CoreService.on,
                        "tunnel_up" to CoreService.tunnelUp,
                        "mode" to CoreService.connectionMode(this),
                        "always_on" to CoreService.alwaysOn(),
                        "lockdown" to CoreService.lockdown(),
                        // The VPN routes ::/0 into its interface (CoreService.startTunnel).
                        "ipv6_routed" to CoreService.tunnelUp,
                        "dns_server" to if (CoreService.tunnelUp) "172.19.0.2" else "",
                        "location_permission" to Automation.hasLocation(this),
                        "network" to Automation.network(this),
                    )
                }
                "openVpnSettings" -> {
                    try {
                        startActivity(Intent(Settings.ACTION_VPN_SETTINGS))
                        result.success(true)
                    } catch (e: ActivityNotFoundException) {
                        result.success(false)
                    }
                }
                "requestLocation" -> {
                    if (Automation.hasLocation(this)) {
                        result.success(true)
                    } else {
                        pendingLocation?.success(false)
                        pendingLocation = result
                        requestPermissions(
                            arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION),
                            LOCATION_REQUEST,
                        )
                    }
                }
                "setAutomation" -> {
                    // The auto-connect's offer is a notification (Android 13+ asks).
                    if (call.argument<Boolean>("untrusted_wifi") == true || call.argument<Boolean>("mobile_data") == true) {
                        askForNotifications()
                    }
                    Automation.configure(
                        this,
                        untrustedWifi = call.argument<Boolean>("untrusted_wifi") == true,
                        mobileData = call.argument<Boolean>("mobile_data") == true,
                        reconnect = call.argument<Boolean>("reconnect") != false,
                        trusted = (call.argument<List<String>>("trusted") ?: emptyList()).toSet(),
                    )
                    result.success(null)
                }
                "connectionMode" -> result.success(CoreService.connectionMode(this))
                "showSpeed" -> result.success(CoreService.showSpeed(this))
                "setShowSpeed" -> {
                    CoreService.setShowSpeed(this, call.argument<Boolean>("on") == true)
                    result.success(null)
                }
                "routingEnabled" -> result.success(CoreService.routingEnabled(this))
                "setRoutingEnabled" -> {
                    CoreService.setRoutingEnabled(this, call.argument<Boolean>("on") == true)
                    result.success(null)
                }
                "setConnectionMode" -> {
                    val mode = call.argument<String>("mode") ?: CoreService.MODE_VPN
                    // A running proxy switched to the VPN needs the permission
                    // first; the app turns it off and on again to ask.
                    if (CoreService.on && mode == CoreService.MODE_VPN && VpnService.prepare(this) != null) {
                        result.error("vpn_denied", "the VPN is not allowed yet", null)
                    } else {
                        CoreService.setConnectionMode(this, mode)
                        result.success(null)
                    }
                }
                // Per-app data usage (AppUsage.kt): Android's own count,
                // behind the user's usage access.
                "usageAccess" -> result.success(AppUsage.granted(this))
                "openUsageAccess" -> result.success(AppUsage.openSettings(this))
                "appUsage" -> {
                    val start = call.argument<Number>("start")?.toLong() ?: 0L
                    val end = call.argument<Number>("end")?.toLong() ?: System.currentTimeMillis()
                    inBackground(result) { AppUsage.query(applicationContext, start, end) }
                }
                "installedApps" -> inBackground(result) { installedApps() }
                "appIcon" -> {
                    val pkg = call.argument<String>("package") ?: ""
                    inBackground(result) { appIcon(pkg) }
                }
                "appRouting" -> inBackground(result) {
                    // The page shows the region's apps installed since the
                    // last look checked; the VPN takes them at once.
                    if (CoreService.appMode(this) == CoreService.MODE_EXCLUDE &&
                        CoreService.suggest(this, force = true)
                    ) {
                        CoreService.reconnect(this)
                    }
                    val bypass = CoreService.appSet(this, CoreService.BYPASS)
                    val only = CoreService.appSet(this, CoreService.ONLY)
                    mapOf(
                        "mode" to CoreService.appMode(this),
                        "bypass" to bypass.toList(),
                        "only" to only.toList(),
                        "declined" to CoreService.appSet(this, CoreService.DECLINED).toList(),
                        "region" to CoreService.regionAppList(),
                        // Chosen but not on the phone (uninstalled since, or
                        // from an older version's whole suggested list): kept
                        // for a reinstall, but not counted or shown.
                        "missing" to ((bypass + only) - listedPackages()).toList(),
                    )
                }
                "setAppRouting" -> {
                    fun set(key: String) = (call.argument<List<String>>(key) ?: emptyList()).toSet()
                    CoreService.setAppRouting(
                        this,
                        call.argument<String>("mode") ?: CoreService.MODE_EXCLUDE,
                        mapOf(
                            CoreService.BYPASS to set("bypass"),
                            CoreService.ONLY to set("only"),
                            CoreService.DECLINED to set("declined"),
                        ),
                    )
                    if (call.argument<Boolean>("apply") == true) CoreService.reconnect(this)
                    result.success(null)
                }
                // The browser sign-in's WebView goes through the core's
                // sign-in proxy (an address), or straight out again (null).
                // The override covers every WebView of this app, and takes
                // effect once the callback runs.
                "setWebViewProxy" -> {
                    if (!WebViewFeature.isFeatureSupported(WebViewFeature.PROXY_OVERRIDE)) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val address = call.argument<String>("address")
                    val proxies = ProxyController.getInstance()
                    val done = Runnable { result.success(true) }
                    val onMain = Executor { main.post(it) }
                    if (address.isNullOrEmpty()) {
                        proxies.clearProxyOverride(onMain, done)
                    } else {
                        proxies.setProxyOverride(
                            ProxyConfig.Builder().addProxyRule(address).build(),
                            onMain,
                            done,
                        )
                    }
                }
                // Saves a file (a backup) where the user picks, with the
                // system's own dialog: no storage permission. Answers the
                // file's name, or null when the user backs out.
                "saveFile" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    if (bytes == null) {
                        result.error("no_data", "nothing to save", null)
                        return@setMethodCallHandler
                    }
                    pendingSave?.second?.success(null)
                    pendingSave = bytes to result
                    val create = Intent(Intent.ACTION_CREATE_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE)
                        .setType(call.argument<String>("mime") ?: "application/octet-stream")
                        .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name") ?: "backup")
                    try {
                        startActivityForResult(create, SAVE_REQUEST)
                    } catch (e: ActivityNotFoundException) {
                        pendingSave = null
                        result.error("no_picker", "this device has no file picker", null)
                    }
                }
                // Opens a file (a backup) the user picks, with the system's
                // own dialog, and answers its bytes, or null when the user
                // backs out. It reads to the end: the size a provider
                // reports can be wrong (0 for a file written through it).
                "openFile" -> {
                    pendingOpen?.success(null)
                    pendingOpen = result
                    val open = Intent(Intent.ACTION_OPEN_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE)
                        .setType("*/*")
                        .putExtra(Intent.EXTRA_MIME_TYPES, call.argument<List<String>>("mimes")?.toTypedArray())
                    try {
                        startActivityForResult(open, OPEN_REQUEST)
                    } catch (e: ActivityNotFoundException) {
                        pendingOpen = null
                        result.error("no_picker", "this device has no file picker", null)
                    }
                }
                // The phone's main processor type (arm64-v8a, armeabi-v7a, ...).
                "abi" -> result.success(Build.SUPPORTED_ABIS.firstOrNull() ?: "")
                "isTv" -> result.success(isTv(resources.configuration))
                "routingCountries" -> inBackground(result) { routingCountries() }
                "openUrl" -> {
                    val url = call.argument<String>("url") ?: ""
                    val view = Intent(Intent.ACTION_VIEW, Uri.parse(url))
                    try {
                        // A TV without a browser does not throw: its stub
                        // "browser" only shows Android's "no app" message.
                        val handlers = packageManager.queryIntentActivities(view, 0)
                            .filter { it.activityInfo.packageName != "com.android.tv.frameworkpackagestubs" }
                        if (handlers.isEmpty()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        startActivity(view)
                        result.success(true)
                    } catch (e: ActivityNotFoundException) {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    /** Country codes for first-run routing; no phone or location permissions. */
    private fun routingCountries(): Map<String, String> {
        if (!packageManager.hasSystemFeature(PackageManager.FEATURE_TELEPHONY)) {
            return emptyMap()
        }
        val service = getSystemService(TelephonyManager::class.java) ?: return emptyMap()
        // On dual-SIM devices use the subscription selected for mobile data.
        val phone = runCatching {
            val subscription = SubscriptionManager.getDefaultDataSubscriptionId()
            if (subscription >= 0) {
                service.createForSubscriptionId(subscription)
            } else {
                service
            }
        }.getOrDefault(service)
        return mapOf(
            "network_country" to runCatching { phone.networkCountryIso ?: "" }.getOrDefault(""),
            "sim_country" to runCatching { phone.simCountryIso ?: "" }.getOrDefault("")
        )
    }

    /** Runs [work] off the UI thread and answers with its value. */
    private fun inBackground(result: Result, work: () -> Any?) {
        try {
            worker.execute {
                val value = try {
                    work()
                } catch (e: Exception) {
                    null
                }
                main.post { result.success(value) }
            }
        } catch (e: java.util.concurrent.RejectedExecutionException) {
            // The activity is being destroyed.
            result.error("destroyed", "the app is closing", null)
        }
    }

    /** The installed apps the apps page can list: with code, not this one. */
    private fun listedApplications(): List<ApplicationInfo> {
        @Suppress("DEPRECATION")
        return packageManager.getInstalledApplications(0)
            .filter { it.packageName != packageName && (it.flags and ApplicationInfo.FLAG_HAS_CODE) != 0 }
    }

    private fun listedPackages(): Set<String> = listedApplications().map { it.packageName }.toSet()

    /**
     * The installed apps but this one: package, name, and whether it has a
     * launcher icon, on a phone's home screen or a TV's (the others are
     * mostly the system's).
     */
    private fun installedApps(): List<Map<String, Any>> {
        val pm = packageManager
        val withIcon = listOf(Intent.CATEGORY_LAUNCHER, Intent.CATEGORY_LEANBACK_LAUNCHER)
            .flatMap { pm.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(it), 0) }
            .map { it.activityInfo.packageName }
            .toSet()
        return listedApplications()
            .map {
                mapOf(
                    "package" to it.packageName,
                    "label" to it.loadLabel(pm).toString(),
                    "launcher" to (it.packageName in withIcon),
                )
            }
    }

    /** An app's icon as a small PNG. */
    private fun appIcon(pkg: String): ByteArray {
        val drawable = packageManager.getApplicationIcon(pkg)
        val size = 96
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        drawable.setBounds(0, 0, size, size)
        drawable.draw(Canvas(bitmap))
        return ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }.toByteArray()
    }

    /**
     * Turns the VPN on off the main thread (the core's start reads its
     * files, and a hung core must not freeze the UI); [result] is answered
     * on it, or nothing when the call came from an engine no longer there.
     */
    private fun turnOn(result: Result?) {
        val app = applicationContext
        CoreService.background {
            try {
                CoreService.turnOn(app)
                main.post { result?.success(null) }
            } catch (e: Exception) {
                Log.w(TAG, "turning the VPN on failed", e)
                main.post { result?.error("start_failed", e.message, null) }
            }
        }
    }

    @Deprecated("The VPN permission is asked with startActivityForResult.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == SAVE_REQUEST) {
            saved(resultCode, data?.data)
            return
        }
        if (requestCode == OPEN_REQUEST) {
            opened(resultCode, data?.data)
            return
        }
        if (requestCode != VPN_REQUEST) return
        val asked = askingVpn
        askingVpn = false
        val result = pendingOn
        pendingOn = null
        if (result == null) {
            // Asked by an activity made again since (askingVpn): the user
            // allowed it for a Connect, so it connects; the new UI sees it.
            if (asked && resultCode == RESULT_OK) turnOn(null)
            return
        }
        if (resultCode == RESULT_OK) turnOn(result) else result.error("vpn_denied", "the VPN was not allowed", null)
    }

    /** Writes the pending file to [uri], the place the user picked. */
    private fun saved(resultCode: Int, uri: Uri?) {
        val (bytes, result) = pendingSave ?: return
        pendingSave = null
        if (resultCode != RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        worker.execute {
            val name = try {
                contentResolver.openOutputStream(uri, "wt")?.use { it.write(bytes) }
                    ?: throw IllegalStateException("the file could not be opened")
                displayName(uri)
            } catch (e: Exception) {
                main.post { result.error("write_failed", e.message, null) }
                return@execute
            }
            main.post { result.success(name) }
        }
    }

    /** Reads the picked file at [uri], to the end. */
    private fun opened(resultCode: Int, uri: Uri?) {
        val result = pendingOpen ?: return
        pendingOpen = null
        if (resultCode != RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        worker.execute {
            val bytes = try {
                contentResolver.openInputStream(uri)?.use { input ->
                    val out = ByteArrayOutputStream()
                    val buf = ByteArray(64 * 1024)
                    while (true) {
                        val n = input.read(buf)
                        if (n < 0) break
                        out.write(buf, 0, n)
                        // A backup is a few kilobytes; nothing sensible is this big.
                        if (out.size() > MAX_OPEN_BYTES) throw IllegalStateException("the file is too large")
                    }
                    out.toByteArray()
                } ?: throw IllegalStateException("the file could not be opened")
            } catch (e: Exception) {
                main.post { result.error("read_failed", e.message, null) }
                return@execute
            }
            main.post { result.success(bytes) }
        }
    }

    private fun displayName(uri: Uri): String =
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
            if (it.moveToFirst()) it.getString(0) else null
        } ?: uri.lastPathSegment ?: ""

    override fun onTrimMemory(level: Int) {
        CrashReport.noteTrim("the app", level)
        super.onTrimMemory(level)
    }

    override fun onDestroy() {
        updateChannel?.let { UpdateInstaller.detach(it) }
        updateChannel = null
        // A call waiting on a system dialog this activity no longer owns is
        // answered here: without it the app waits on a future that can never
        // complete, and its button looks dead. (The decoupled launcher API
        // needs a ComponentActivity; FlutterActivity is not one.)
        if (isFinishing) {
            pendingOn?.error("vpn_denied", "the screen closed before the VPN was allowed", null)
            pendingSave?.second?.success(null)
            pendingOpen?.success(null)
            pendingOn = null
            pendingSave = null
            pendingOpen = null
        }
        // Off, nothing needs the core once the UI is gone. Stopping it waits
        // for the core (up to 15 s, and the WARP backup's engine), so not on
        // the UI thread.
        if (isFinishing && !CoreService.on) {
            // In order with the service's own changes: a Connect a moment
            // before is not cut by this stop.
            CoreService.stopCoreLater()
        }
        // This activity's thread goes with it; the next one has its own.
        worker.shutdown()
        super.onDestroy()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == LOCATION_REQUEST) {
            pendingLocation?.success(Automation.hasLocation(this))
            pendingLocation = null
        }
    }

    companion object {
        private const val TAG = "MainActivity"
        const val ACTION_CONNECT = "com.arshia.vpn.CONNECT"
        private const val EXTRA_CONNECT_TOKEN = "com.arshia.vpn.extra.CONNECT_TOKEN"
        private const val STATE_ASKING_VPN = "asking_vpn"
        private const val LAUNCH_PREFS = "launch"
        private const val CONNECT_TOKEN = "connect_token"

        /**
         * The app's own intent to open and connect (the auto-connect
         * notification): it carries a token only this app knows, kept in
         * its private storage, so another app cannot make one.
         */
        fun connectIntent(context: Context): Intent =
            Intent(context, MainActivity::class.java)
                .setAction(ACTION_CONNECT)
                .putExtra(EXTRA_CONNECT_TOKEN, connectToken(context))

        /** Whether [intent] is the app's own connect (connectIntent). */
        fun isOwnConnect(context: Context, intent: Intent): Boolean {
            if (intent.action != ACTION_CONNECT) return false
            val given = try {
                intent.getStringExtra(EXTRA_CONNECT_TOKEN)
            } catch (e: Exception) {
                // Extras another app made that do not unpack.
                null
            } ?: return false
            return MessageDigest.isEqual(given.toByteArray(), connectToken(context).toByteArray())
        }

        @Synchronized
        private fun connectToken(context: Context): String {
            val prefs = context.getSharedPreferences(LAUNCH_PREFS, Context.MODE_PRIVATE)
            prefs.getString(CONNECT_TOKEN, null)?.let { return it }
            val bytes = ByteArray(32).also { SecureRandom().nextBytes(it) }
            val token = Base64.encodeToString(bytes, Base64.NO_WRAP or Base64.URL_SAFE)
            prefs.edit().putString(CONNECT_TOKEN, token).commit()
            return token
        }
        private const val LOCATION_REQUEST = 10
        private const val VPN_REQUEST = 7
        private const val SAVE_REQUEST = 8
        private const val OPEN_REQUEST = 9
        private const val MAX_OPEN_BYTES = 16 * 1024 * 1024
    }

    /** The service's notification needs this on Android 13 and later. */
    private fun askForNotifications() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
        }
    }
}
