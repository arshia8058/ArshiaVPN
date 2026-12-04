package com.arshia.vpn

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.VpnService
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.widget.Toast
import java.io.File
import java.util.Locale
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * The Go core (core/mobile, built into libs/core.aar by gomobile) runs in
 * this process. While the UI is open it runs with the proxy off, so the
 * settings and the accounts work. Turned on (the app's button, the Quick
 * Settings tile), this service keeps the core running in the foreground.
 * In VPN mode it is also the phone's VPN: it runs hev-socks5-tunnel on the
 * VPN's TUN device (Tun2Socks), which sends every app's traffic to the core; the
 * app itself is left out of the VPN, so the core's own connections go straight
 * out. In proxy mode there is no VPN: only apps set up to use the local
 * proxy (127.0.0.1 and the proxy port) go through it. The notification's
 * Stop action turns it off.
 */
class CoreService : VpnService() {
    private val main = Handler(Looper.getMainLooper())

    /** The country the notification shows; "" for "Connecting…", NO_NETWORK for none. */
    private var shownCountry: String? = null

    /** The local proxy the notification names (proxy mode); "" for none. */
    private var shownProxy = ""

    /** The speed the notification shows (the user's choice); "" for none. */
    private var shownSpeed = ""

    /** Android reported that no network is connected (no Wi-Fi, no mobile data). */
    @Volatile
    private var offline = false

    /** onDestroy ran: a network callback still in flight must not post again. */
    @Volatile
    private var destroyed = false

    /**
     * Keeps the notification on the country the traffic leaves from, and
     * the routing region's apps among the bypassed ones (checkSuggested).
     */
    private val watchCountry = object : Runnable {
        override fun run() {
            if (destroyed) return
            // Turned off: the notification goes with the service. Posting it
            // now, between Android removing it and onDestroy, would leave it
            // behind with no service.
            if (!on) return
            // A restart of a hung core is under way on the worker: the core is
            // not running for a moment, which is not the core stopping.
            if (restartingSince != 0L) {
                if (SystemClock.uptimeMillis() - restartingSince > RESTART_GIVE_UP_MS) {
                    Log.e(TAG, "restarting the core did not finish; turning the VPN off")
                    restartingSince = 0L
                    // Its own thread: the worker is the one that is stuck, and
                    // the main thread must not wait on the core either.
                    Thread { turnOff(this@CoreService) }.start()
                    return
                }
                main.postDelayed(this, COUNTRY_POLL_MS)
                return
            }
            if (!com.arshia.vpn.core.mobile.Mobile.running()) {
                Log.e(TAG, "the core stopped; turning the VPN off")
                turnOff(this@CoreService)
                return
            }
            // A core that stopped answering is not a core that stopped: the
            // tunnel stays up, carries nothing, and Running() still says true.
            if (coreStalled()) {
                restartStalledCore()
                // Still watched: the restart's outcome, and a give-up, show here.
                main.postDelayed(this, COUNTRY_POLL_MS)
                return
            }
            val pending = com.arshia.vpn.core.mobile.Mobile.connectPending()
            connected = on && com.arshia.vpn.core.mobile.Mobile.connected()
            // The country is shown only for a tunnel the core confirmed: a
            // known exit country stays set while a session is replaced or a
            // network change is not yet tested, and a flag then would say
            // "connected" when nothing is (it reads "Connecting…" instead).
            val code = when {
                pending -> ""
                offline -> NO_NETWORK
                connected -> com.arshia.vpn.core.mobile.Mobile.exitCountry()
                else -> ""
            }
            val now = System.currentTimeMillis()
            // The core's switch, not the tunnel: off means the user turned it
            // off (or auto-connect gave up); a connection that is merely
            // failing leaves it on and retries. The tunnel's own state is
            // Mobile.connected() above.
            if (!com.arshia.vpn.core.mobile.Mobile.isOn()) {
                if (!Automation.reconnect(this@CoreService) || !usesVpn(this@CoreService)) {
                    Log.w(TAG, "the connect was given up; turning the VPN off")
                    turnOff(this@CoreService)
                    return
                }
                if (reconnectAt == 0L) {
                    reconnectAt = now + reconnectDelay
                    Log.w(TAG, "the connect was given up; trying again in ${reconnectDelay / 1000} s")
                } else if (now >= reconnectAt) {
                    reconnectAt = 0L
                    reconnectDelay = (reconnectDelay * 2).coerceAtMost(RECONNECT_MAX_MS)
                    com.arshia.vpn.core.mobile.Mobile.connect()
                }
            } else if (connected) {
                reconnectDelay = RECONNECT_FIRST_MS
                reconnectAt = 0L
                unconfirmedAt = 0L
            } else if (pending || offline) {
                // A connect is being tried (it can take a minute on a slow
                // network, longer through WARP), or there is no network: not
                // a stuck session. Asking for another connect now would end
                // the one under way, and on a slow network none would finish.
                unconfirmedAt = 0L
            } else if (tunnelUp) {
                // The tunnel is up over a network, and nothing confirms it: the
                // core's session is stuck. Ask it for another one, waiting
                // longer after each try, instead of leaving the phone with a
                // tunnel that carries nothing until the user notices.
                if (unconfirmedAt == 0L) unconfirmedAt = now
                if (reconnectAt == 0L && now - unconfirmedAt >= UNCONFIRMED_WAIT_MS) {
                    reconnectAt = now + reconnectDelay
                    Log.w(TAG, "the tunnel is up but the core confirms nothing; retrying in ${reconnectDelay / 1000} s")
                } else if (reconnectAt != 0L && now >= reconnectAt) {
                    reconnectAt = 0L
                    reconnectDelay = (reconnectDelay * 2).coerceAtMost(RECONNECT_MAX_MS)
                    unconfirmedAt = now
                    com.arshia.vpn.core.mobile.Mobile.connect()
                }
            }
            // It could not start: without it the VPN would hold the phone's
            // traffic and carry none of it.
            if (Tun2Socks.ended()) {
                Log.e(TAG, "the VPN's tunnel ended; turning the VPN off")
                turnOff(this@CoreService)
                return
            }
            ConnectWidget.updateAll(this@CoreService)
            // Proxy mode names the address apps connect to; the VPN needs none.
            val proxy = if (usesVpn(this@CoreService) || !com.arshia.vpn.core.mobile.Mobile.running()) "" else com.arshia.vpn.core.mobile.Mobile.proxyAddress()
            val speed = if (showSpeed(this@CoreService) && !offline && com.arshia.vpn.core.mobile.Mobile.running()) trafficText(com.arshia.vpn.core.mobile.Mobile.traffic()) else ""
            val shownCode = if (reconnectAt != 0L) RECONNECTING else code
            if (shownCode != shownCountry || proxy != shownProxy || speed != shownSpeed) {
                shownCountry = shownCode
                shownProxy = proxy
                shownSpeed = speed
                shownChangedAt = now
                getSystemService(NotificationManager::class.java).notify(NOTIFICATION_ID, notification(shownCode))
            }
            if (on && usesVpn(this@CoreService) && routingEnabled(this@CoreService) && appMode(this@CoreService) == MODE_EXCLUDE) {
                checkSuggested()
            }
            // The speed changes all the time: shown, it is read more often. A
            // notification that has not changed for a while is checked far
            // less often: every poll is a wake-up on a phone often in a pocket.
            val interval = when {
                showSpeed(this@CoreService) || reconnectAt != 0L -> SPEED_POLL_MS
                now - shownChangedAt < BUSY_WINDOW_MS -> COUNTRY_POLL_MS
                else -> IDLE_POLL_MS
            }
            main.postDelayed(this, interval)
        }
    }

    private var networkCallback: ConnectivityManager.NetworkCallback? = null

    /** The network this VPN rides on, as the callback last saw it, or null. */
    @Volatile
    private var underlying: Network? = null

    /** When the next automatic reconnect runs (0: none waiting), and the pause before it. */
    private var reconnectAt = 0L
    private var reconnectDelay = RECONNECT_FIRST_MS

    /** When the tunnel came up with nothing confirming it (0: not waiting). */
    private var unconfirmedAt = 0L

    /** When the notification last changed; a quiet one is polled less. */
    private var shownChangedAt = 0L

    /** Restarts given to a core that stopped answering since it last answered. */
    private var stalledRestarts = 0

    /** The heartbeat last seen, and when (uptime) it was first seen at that value. */
    private var beatSeen = 0L
    private var beatSeenAt = 0L

    /** When (uptime) a restart of a hung core began on the worker; 0: none. */
    @Volatile
    private var restartingSince = 0L

    /**
     * Whether the core stopped answering: its heartbeat moves every couple of
     * seconds by taking the daemon's lock, so a hung daemon stops it while
     * Mobile.running() still says true (the tunnel stays up carrying nothing).
     */
    private fun coreStalled(): Boolean {
        val beat = com.arshia.vpn.core.mobile.Mobile.lastBeat()
        // Judged by whether the beat moves, on the uptime clock: like the
        // core's own ticker it stands still while the phone sleeps. Comparing
        // the beat's wall-clock time with now counted a phone's sleep (or a
        // clock change) as a hung core, and restarted a healthy one on wake.
        val uptime = SystemClock.uptimeMillis()
        // 0: no core runs, or an older one; nothing to judge.
        if (beat == 0L || beat != beatSeen) {
            if (beat != 0L && beatSeen != 0L) stalledRestarts = 0
            beatSeen = beat
            beatSeenAt = uptime
            return false
        }
        return uptime - beatSeenAt >= WATCHDOG_MS
    }

    /**
     * Restarts a core that stopped answering, and after [WATCHDOG_ATTEMPTS]
     * gives up and turns the VPN off: a tunnel that carries nothing is worse
     * than one that is honestly off and says so. Runs off the main thread:
     * the daemon's own stop may block on the lock it is stuck holding.
     */
    private fun restartStalledCore() {
        stalledRestarts++
        // The next judgement starts from the restarted core's first beat.
        beatSeen = 0L
        restartingSince = SystemClock.uptimeMillis()
        if (stalledRestarts > WATCHDOG_ATTEMPTS) {
            Log.e(TAG, "the core did not come back; turning the VPN off")
            // Off the main thread: turning the proxy off asks the hung daemon.
            worker.execute {
                try {
                    turnOff(this)
                } finally {
                    restartingSince = 0L
                }
            }
            return
        }
        Log.e(TAG, "the core stopped answering; restarting it")
        worker.execute {
            try {
                com.arshia.vpn.core.mobile.Mobile.stop()
                startCore(this, on = true)?.let { throw IllegalStateException(it) }
                main.post {
                    if (on && usesVpn(this) && !startTunnel()) Log.e(TAG, "the tunnel did not come back")
                }
            } catch (e: Throwable) {
                // The poll sees a core that is not running and turns the VPN off.
                Log.e(TAG, "restarting the stalled core failed", e)
            } finally {
                restartingSince = 0L
            }
        }
    }

    /**
     * Tells the core about the phone's network (apps may not read the route
     * table): lost, and back or another one, so the core reconnects to
     * Mozilla at once, and the app and the notification say at once when
     * there is none. The VPN follows it as its underlying network.
     *
     * The network watched is the best one that is not a VPN. This app's own
     * default network is no good for that on Android 12 and later: it can be
     * this VPN, whatever the app list says, and then a switch from Wi-Fi to
     * mobile data reached no one, the VPN stayed on the Wi-Fi that was gone,
     * and apps said "Waiting for network".
     */
    private fun watchNetwork() {
        if (networkCallback != null) return
        val callback = object : ConnectivityManager.NetworkCallback() {
            private var current: Network? = null
            private var lost = false

            override fun onAvailable(network: Network) {
                // This VPN's own network is no underlying one.
                val caps = getSystemService(ConnectivityManager::class.java).getNetworkCapabilities(network)
                if (caps?.hasTransport(NetworkCapabilities.TRANSPORT_VPN) == true) return
                // A "no network" report from an earlier run of the VPN is
                // taken back too, or the core would wait for a network.
                val changed = (current != null && current != network) || (current == null && lost) || reportedDown
                current = network
                lost = false
                underlying = network
                setUnderlyingNetworks(arrayOf(network))
                if (changed) {
                    com.arshia.vpn.core.mobile.Mobile.networkChanged(true)
                    reportedDown = false
                }
                if (offline) {
                    offline = false
                    refreshNotification()
                }
            }

            override fun onLost(network: Network) {
                if (network != current) return // another one took over already
                current = null
                lost = true
                underlying = null
                setUnderlyingNetworks(null)
                com.arshia.vpn.core.mobile.Mobile.networkChanged(false)
                reportedDown = true
                offline = true
                refreshNotification()
            }
        }
        try {
            val connectivity = getSystemService(ConnectivityManager::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val request = NetworkRequest.Builder()
                    .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                    .addCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
                    .build()
                connectivity.registerBestMatchingNetworkCallback(request, callback, main)
            } else {
                connectivity.registerDefaultNetworkCallback(callback)
            }
            networkCallback = callback
            // With no network at all the callback reports nothing: say so now.
            if (!hasNetwork(connectivity)) {
                com.arshia.vpn.core.mobile.Mobile.networkChanged(false)
                reportedDown = true
                offline = true
                refreshNotification()
            }
        } catch (e: Exception) {
            Log.w(TAG, "watching the network failed", e)
        }
    }

    /** Whether a network other than a VPN can reach the internet. */
    @Suppress("DEPRECATION") // allNetworks: the one way to list them all
    private fun hasNetwork(connectivity: ConnectivityManager): Boolean =
        connectivity.allNetworks.any { network ->
            val caps = connectivity.getNetworkCapabilities(network)
            caps != null &&
                caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
                !caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN)
        }

    /** Shows the network state in the notification now, not at the next poll. */
    private fun refreshNotification() {
        if (destroyed) return
        main.removeCallbacks(watchCountry)
        main.post(watchCountry)
    }

    private fun stopWatchingNetwork() {
        val callback = networkCallback ?: return
        networkCallback = null
        try {
            getSystemService(ConnectivityManager::class.java).unregisterNetworkCallback(callback)
        } catch (e: Exception) {
            // Not registered.
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            turnOff(this)
            return START_NOT_STICKY
        }
        if (intent?.action == ACTION_RECONNECT) {
            // New settings: the apps left out of the VPN, or the mode.
            if (on) {
                if (usesVpn(this)) {
                    if (!startTunnel()) turnOff(this)
                } else {
                    stopTunnel()
                }
            }
            return START_STICKY
        }
        startInForeground()
        // Started by turnOn, or again by the system after it ended the
        // process: either way the VPN is on.
        startCore(this, on = true)
        // On already after the button (Connect, which a SetOn would cancel);
        // this turns it on after the system restarted the service.
        if (!com.arshia.vpn.core.mobile.Mobile.isOn()) {
            if (intent == null) {
                com.arshia.vpn.core.mobile.Mobile.setOn(true)
            } else {
                turnOff(this)
                return START_NOT_STICKY
            }
        }
        if (usesVpn(this) && !startTunnel()) {
            turnOff(this)
            return START_NOT_STICKY
        }
        on = true
        instance = this
        Automation.clearOffer(this)
        offline = reportedDown
        QuickTile.refresh(this)
        ConnectWidget.updateAll(this)
        main.removeCallbacks(watchCountry)
        main.post(watchCountry)
        watchNetwork()
        return START_STICKY
    }

    /** Another VPN took over, or the user ended this one in the settings. */
    override fun onRevoke() {
        turnOff(this)
    }

    override fun onDestroy() {
        destroyed = true
        if (instance === this) instance = null
        main.removeCallbacks(watchCountry)
        // A notification posted at the last moment goes too.
        getSystemService(NotificationManager::class.java).cancel(NOTIFICATION_ID)
        stopWatchingNetwork()
        stopTunnel()
        on = false
        connected = false
        QuickTile.refresh(this)
        ConnectWidget.updateAll(this)
        super.onDestroy()
    }

    /**
     * The MTU the tunnel should use: the underlying network's own, less the
     * room the tunnel's headers take, capped at the usual 1500 and floored
     * where smaller values stop being useful. Android does no path-MTU
     * discovery for a VPN, so too large a value only shows up as pages that
     * stop half-way; too small a one costs throughput.
     */
    private fun underlyingMTU(): Int {
        val connectivity = getSystemService(ConnectivityManager::class.java) ?: return MTU
        val path = underlying?.let { connectivity.getLinkProperties(it)?.mtu } ?: 0
        if (path !in 576..9000) return MTU
        return (path - TUNNEL_OVERHEAD).coerceIn(1200, MTU)
    }

    /** Sets up the VPN interface and runs the tunnel to the core on its device. */
    private fun startTunnel(): Boolean {
        if (prepare(this) != null) {
            // No permission (revoked since): the app asks again.
            Log.w(TAG, "the VPN has no permission")
            return false
        }
        return try {
            // tun.mtu when the user set one, else what the network under the
            // VPN allows: a fixed 1500 under a 1492 path (PPPoE, some mobile
            // networks) loses the big packets, and pages stop half-way.
            val mtu = com.arshia.vpn.core.mobile.Mobile.tunMTU().takeIf { it > 0 } ?: underlyingMTU()
            val config = com.arshia.vpn.core.mobile.Mobile.tunConfig(mtu)
            val builder = Builder()
                .setSession(getString(R.string.app_name))
                .setMtu(mtu)
                .addAddress("172.19.0.1", 30)
                .addRoute("0.0.0.0", 0)
                // The tunnel answers DNS sent here (core/mobile), with
                // addresses that stand for names.
                .addDnsServer("172.19.0.2")
                .addAddress("fdfe:dcba:9876::1", 126)
                .addRoute("::", 0)
            applyApps(builder)
            // Not metered of its own: Android then takes the VPN's
            // meteredness from the networks under it (setUnderlyingNetworks),
            // so it is metered on mobile data and not on Wi-Fi, and follows
            // every switch between them. setMetered(true) would make it
            // metered on Wi-Fi too, and a value read here once would be wrong
            // after the first switch (VpnService.Builder.setMetered).
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) builder.setMetered(false)
            val tun = builder.establish() ?: return false
            if (!Tun2Socks.start(config, tun)) {
                Log.e(TAG, "the VPN's tunnel did not start")
                return false
            }
            tunnelUpAt = System.currentTimeMillis()
            tunnelUp = true
            true
        } catch (e: Throwable) { // An Error too: the native library may not load.
            Log.e(TAG, "the VPN did not start", e)
            Toast.makeText(this, e.message ?: e.toString(), Toast.LENGTH_LONG).show()
            false
        }
    }

    /**
     * Which apps use the VPN (Routing in the settings): only the chosen
     * ones (Proxy selected apps), or all but this app and the chosen ones
     * (Bypass selected apps). Apps no longer installed are skipped.
     */
    private fun applyApps(builder: Builder) {
        if (!routingEnabled(this)) {
            builder.addDisallowedApplication(packageName)
            return
        }
        fun each(packages: Set<String>, add: (String) -> Unit) {
            for (pkg in packages) {
                try {
                    add(pkg)
                } catch (e: PackageManager.NameNotFoundException) {
                    // Uninstalled since.
                }
            }
        }
        // Only the chosen apps that are still installed: with none, the
        // allow list would be empty, and Android would send every app, this
        // one included, into the VPN (a loop). Then it is as if none were
        // chosen. The Builder keeps what was added, so the count decides.
        if (appMode(this) == MODE_INCLUDE) {
            var added = 0
            each(appSet(this, ONLY) - packageName) {
                builder.addAllowedApplication(it)
                added++
            }
            if (added > 0) return
        }
        builder.addDisallowedApplication(packageName)
        each(appSet(this, BYPASS) - packageName) { builder.addDisallowedApplication(it) }
    }

    /** When the VPN interface last came up. */
    @Volatile
    private var tunnelUpAt = 0L

    /** A look at the region's apps runs in the background (checkSuggested). */
    private val suggesting = AtomicBoolean(false)

    /**
     * Keeps the region's apps up to date (suggest), off the UI's thread and
     * never while the VPN connects. The first time, before the user chose
     * any app, as soon as the region's list is there, and the VPN takes
     * them at once; after that every 3 days, once the VPN has run a while,
     * and the next connect takes the change: the running VPN is not cut.
     */
    private fun checkSuggested() {
        if (!autoSuggest(this)) return
        val first = !hasAppChoice(this)
        if (!first && (!suggestDue(this) || System.currentTimeMillis() - tunnelUpAt < SUGGEST_SETTLE_MS)) return
        if (!suggesting.compareAndSet(false, true)) return
        worker.execute {
            try {
                if (suggest(this) && first) {
                    main.post { if (on && !startTunnel()) turnOff(this) }
                }
            } finally {
                suggesting.set(false)
            }
        }
    }

    private fun startInForeground() {
        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            // No badge on the app icon: the notification is a state, not a
            // message (Samsung showed a "1"). A channel's badge setting is
            // fixed once created, so the old channel gives way to a new one.
            manager.deleteNotificationChannel(OLD_CHANNEL)
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, getString(R.string.notification_channel), NotificationManager.IMPORTANCE_LOW)
                    .apply { setShowBadge(false) },
            )
        }
        shownCountry = ""
        shownProxy = ""
        shownSpeed = ""
        val notification = notification("")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    /**
     * The VPN's notification: the flag and name (in the phone's language) of
     * the country [code] the traffic leaves from, or "Connecting…" while it
     * is unknown; a Stop action.
     */
    private fun notification(code: String): Notification {
        val state = when {
            code == NO_NETWORK -> getString(R.string.notification_no_network)
            code == RECONNECTING -> getString(R.string.notification_reconnecting)
            code.length == 2 -> "${flag(code)}  ${Locale.Builder().setRegion(code).build().displayCountry}"
            else -> getString(R.string.notification_connecting)
        }
        // The speed beside the place, on the line shown when collapsed; the
        // proxy address (proxy mode) also while connecting, so the user sees
        // it is the proxy, not the VPN.
        val first = if (shownSpeed.isEmpty()) state else "$state  ·  $shownSpeed"
        val text = if (shownProxy.isEmpty()) first else "$first\n${getString(R.string.notification_proxy, shownProxy)}"
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val stop = PendingIntent.getService(
            this, 1, Intent(this, CoreService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setSmallIcon(R.drawable.ic_stat_logo)
            .setContentTitle(getString(R.string.app_name))
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .addAction(Notification.Action.Builder(null, getString(R.string.notification_stop), stop).build())
            .build()
    }

    companion object {
        const val ACTION_STOP = "com.arshia.vpn.STOP"
        private const val ACTION_RECONNECT = "com.arshia.vpn.RECONNECT"
        private const val PREFS = "vpn"
        private const val MODE = "app_mode"
        const val MODE_EXCLUDE = "exclude"
        const val MODE_INCLUDE = "include"

        private const val CONNECTION = "connection_mode"

        /** The whole phone goes through the VPN. */
        const val MODE_VPN = "vpn"

        /** No VPN: only apps set up to use the local proxy. */
        const val MODE_PROXY = "proxy"

        private const val NO_NETWORK = "-"
        private const val RECONNECTING = "+"
        private const val RECONNECT_FIRST_MS = 5_000L
        private const val RECONNECT_MAX_MS = 120_000L

        /** How long the tunnel may be up with nothing confirming it before a retry. */
        private const val UNCONFIRMED_WAIT_MS = 20_000L

        /** A core that has not answered for this long is taken as hung. */
        private const val WATCHDOG_MS = 45_000L

        /** Restarts given to a hung core before the VPN is turned off instead. */
        private const val WATCHDOG_ATTEMPTS = 2

        /** A restart still running after this long is given up (Stop waits ~20 s at most). */
        private const val RESTART_GIVE_UP_MS = 60_000L

        /** The running service, for what Android tells only it (Always-on, lockdown). */
        @Volatile
        var instance: CoreService? = null
            private set

        /** The VPN interface and its tunnel run. */
        @Volatile
        var tunnelUp = false
            private set

        /** Always-on VPN is set for this app, null when Android does not tell (before 10, or not running). */
        fun alwaysOn(): Boolean? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) instance?.isAlwaysOn else null

        /** "Block connections without VPN" is on, null when Android does not tell. */
        fun lockdown(): Boolean? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) instance?.isLockdownEnabled else null

        /** "↓ 1.2 MB/s  ↑ 35 KB/s  ·  412 MB" from the core's "down,up,downRate,upRate". */
        fun trafficText(text: String): String {
            val p = text.split(",").map { it.toLongOrNull() ?: 0 }
            if (p.size < 4) return ""
            return "↓ ${rate(p[2])}  ↑ ${rate(p[3])}  ·  ${size(p[0] + p[1])}"
        }

        private fun size(bytes: Long): String = when {
            bytes >= 1L shl 30 -> String.format(Locale.US, "%.2f GB", bytes / 1073741824.0)
            bytes >= 1L shl 20 -> String.format(Locale.US, "%.1f MB", bytes / 1048576.0)
            bytes >= 1024 -> "${bytes / 1024} KB"
            else -> "$bytes B"
        }

        private const val SHOW_SPEED = "show_speed"

        /** Whether the notification shows the speed (off unless chosen). */
        fun showSpeed(context: Context) = prefs(context).getBoolean(SHOW_SPEED, false)

        fun setShowSpeed(context: Context, on: Boolean) {
            prefs(context).edit().putBoolean(SHOW_SPEED, on).apply()
        }

        /** "↓ 1.2 MB/s  ↑ 35 KB/s" from the core's "down,up" in bytes per second. */
        fun speedText(downUp: String): String {
            val parts = downUp.split(",")
            val down = parts.getOrNull(0)?.toLongOrNull() ?: 0
            val up = parts.getOrNull(1)?.toLongOrNull() ?: 0
            return "↓ ${rate(down)}  ↑ ${rate(up)}"
        }

        private fun rate(bytes: Long): String = when {
            bytes >= 1024 * 1024 -> String.format(Locale.US, "%.1f MB/s", bytes / 1048576.0)
            bytes >= 1024 -> "${bytes / 1024} KB/s"
            else -> "$bytes B/s"
        }

        fun connectionMode(context: Context): String =
            prefs(context).getString(CONNECTION, MODE_VPN) ?: MODE_VPN

        fun usesVpn(context: Context) = connectionMode(context) != MODE_PROXY

        /** Keeps the mode; a running service switches to it at once. */
        fun setConnectionMode(context: Context, mode: String) {
            prefs(context).edit().putString(CONNECTION, if (mode == MODE_PROXY) MODE_PROXY else MODE_VPN).apply()
            reconnect(context)
        }

        /** Apps left out of the VPN, by the user. */
        const val BYPASS = "bypass_apps"

        /** In MODE_INCLUDE, the only apps that use the VPN. */
        const val ONLY = "only_apps"

        /** The routing region's apps the user unchecked: never added again by themselves. */
        const val DECLINED = "declined_apps"

        /** The user allowed the region's apps to be added to the bypass by themselves (off by default). */
        const val AUTO_SUGGEST = "auto_suggest_apps"

        fun autoSuggest(context: Context) = prefs(context).getBoolean(AUTO_SUGGEST, false)

        /** When suggest last looked at the installed apps. */
        private const val SUGGESTED_AT = "suggested_at"

        /** How often suggest looks for newly installed apps of the region's list. */
        private const val SUGGEST_EVERY_MS = 3L * 24 * 60 * 60 * 1000

        /** How long the VPN runs before a later look (checkSuggested). */
        private const val SUGGEST_SETTLE_MS = 2L * 60 * 1000

        /** Where the looks at the installed apps run. */
        private val worker = Executors.newSingleThreadExecutor()

        /** The user has a choice of bypassed apps (or the first look made one). */
        fun hasAppChoice(context: Context) = prefs(context).contains(BYPASS)

        /** suggest would look now. */
        fun suggestDue(context: Context) =
            System.currentTimeMillis() - prefs(context).getLong(SUGGESTED_AT, 0) >= SUGGEST_EVERY_MS

        private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

        fun appMode(context: Context): String = prefs(context).getString(MODE, MODE_EXCLUDE) ?: MODE_EXCLUDE

        fun appSet(context: Context, key: String): Set<String> = prefs(context).getStringSet(key, emptySet()) ?: emptySet()

        const val ROUTING_ENABLED = "routing_enabled"

        fun routingEnabled(context: Context): Boolean {
            val p = prefs(context)
            if (p.contains(ROUTING_ENABLED)) {
                return p.getBoolean(ROUTING_ENABLED, false)
            }
            return p.getString(MODE, MODE_EXCLUDE) == MODE_INCLUDE ||
                    (p.getStringSet(BYPASS, emptySet())?.isNotEmpty() == true)
        }

        fun setRoutingEnabled(context: Context, on: Boolean) {
            val p = prefs(context)
            if (p.contains(ROUTING_ENABLED) && p.getBoolean(ROUTING_ENABLED, false) == on) return
            p.edit().putBoolean(ROUTING_ENABLED, on).apply()
            reconnect(context)
        }

        /** Keeps the app choice: the mode and the sets. */
        fun setAppRouting(context: Context, mode: String, sets: Map<String, Set<String>>) {
            val edit = prefs(context).edit().putString(MODE, mode)
            for ((key, packages) in sets) edit.putStringSet(key, packages)
            edit.apply()
        }

        /**
         * Keeps the routing region's suggested apps (core/routing) among the
         * bypassed ones: those installed are added, unless the user
         * unchecked them (DECLINED), and those no longer installed leave the
         * list. It looks at most every 3 days, unless [force] (the routing
         * page opens). Reports whether the bypassed apps changed.
         */
        fun suggest(context: Context, force: Boolean = false): Boolean {
            // Security audit M3: the list is downloaded; apps are added to the
            // bypass only if the user turned automatic suggestions on.
            // Otherwise the user adds them with "Suggested apps".
            if (!autoSuggest(context)) return false
            val p = prefs(context)
            val now = System.currentTimeMillis()
            if (!force && now - p.getLong(SUGGESTED_AT, 0) < SUGGEST_EVERY_MS) return false
            val region = regionAppList().toSet()
            // The list comes with the core: look again once it is there.
            if (region.isEmpty()) return false
            val installed = installedPackages(context)
            val before = appSet(context, BYPASS)
            var declined = appSet(context, DECLINED)
            if (!p.contains(SUGGESTED_AT) && p.contains(BYPASS)) {
                // From a version that suggested the whole list once: what
                // the user unchecked then stays out.
                declined = declined + (region intersect installed) - before
            }
            val after = before - (region - installed) + ((region intersect installed) - declined)
            p.edit()
                .putStringSet(BYPASS, after)
                .putStringSet(DECLINED, declined)
                .putLong(SUGGESTED_AT, now)
                .apply()
            return after != before
        }

        /** The packages installed on the phone. */
        private fun installedPackages(context: Context): Set<String> {
            @Suppress("DEPRECATION")
            return context.packageManager.getInstalledApplications(0).map { it.packageName }.toSet()
        }

        /** The routing region's suggested apps (core/routing). */
        fun regionAppList(): List<String> =
            if (com.arshia.vpn.core.mobile.Mobile.running()) com.arshia.vpn.core.mobile.Mobile.directApps().lines().filter { it.isNotBlank() } else emptyList()

        /** Sets the VPN interface up again, if on, with the current settings. */
        fun reconnect(context: Context) {
            if (!on) return
            context.startService(Intent(context, CoreService::class.java).setAction(ACTION_RECONNECT))
        }
        private const val CHANNEL = "status"
        private const val OLD_CHANNEL = "core"
        private const val NOTIFICATION_ID = 1
        private const val TAG = "CoreService"

        private const val COUNTRY_POLL_MS = 3000L
        private const val SPEED_POLL_MS = 2000L

        /** The notification is checked this often after a couple of quiet minutes. */
        private const val IDLE_POLL_MS = 15_000L

        /** How long after a change the notification is still polled closely. */
        private const val BUSY_WINDOW_MS = 120_000L

        /** A country's flag emoji: its code in regional indicator letters. */
        fun flag(code: String): String =
            code.uppercase().filter { it in 'A'..'Z' }
                .map { String(Character.toChars(0x1F1E6 + (it - 'A'))) }
                .joinToString("")

        /** The VPN interface's MTU, which the tunnel gets too. */
        private const val MTU = 1500

        /** What the tunnel's own headers take from the path's MTU. */
        private const val TUNNEL_OVERHEAD = 80

        /** The core was last told that no network is connected. */
        @Volatile
        private var reportedDown = false

        /** The VPN is on: the service runs. */
        @Volatile
        var on = false
            private set

        /**
         * On and through: the exit country is known (the notification shows
         * it). On but not [connected] is "Connecting…", for the widget.
         */
        @Volatile
        var connected = false
            private set

        /** The core's data folder: accounts, settings, logs, the local token. */
        fun dataDir(context: Context): File = File(context.filesDir, "core")

        /**
         * Turns the proxy on, and in VPN mode the VPN. For the VPN the user
         * must have given the permission ([VpnService.prepare] returns
         * null). It throws when Android does
         * not let the service start now (from the background on Android 12
         * and later).
         */
        fun turnOn(context: Context) {
            // The core first: one that cannot start is said to the caller
            // (the app's start_failed, the tile and widget open the app)
            // before a VPN holds the phone's traffic with nothing behind it.
            // Not after the service starts: stopping a service started with
            // startForegroundService before it reached startForeground
            // crashes the app on some Android versions.
            startCore(context, on = true)?.let { problem -> throw IllegalStateException(problem) }
            val intent = Intent(context, CoreService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
            // The core owns the connection and any retries.
            com.arshia.vpn.core.mobile.Mobile.connect()
            on = true
            connected = false
            QuickTile.refresh(context)
            ConnectWidget.updateAll(context)
        }

        /** Ends the VPN's tunnel and its device, and the core's side of it. */
        private fun stopTunnel() {
            tunnelUp = false
            Tun2Socks.stop()
            com.arshia.vpn.core.mobile.Mobile.stopTun()
        }

        /** Turns the VPN and the proxy off; the core keeps its API. */
        fun turnOff(context: Context) {
            stopTunnel()
            if (com.arshia.vpn.core.mobile.Mobile.running()) com.arshia.vpn.core.mobile.Mobile.setOn(false)
            on = false
            connected = false
            context.stopService(Intent(context, CoreService::class.java))
            QuickTile.refresh(context)
            ConnectWidget.updateAll(context)
        }

        /** Starts the core, with the proxy [on] or off, if it does not run. */
        @Synchronized
        fun startCore(context: Context, on: Boolean): String? {
            if (com.arshia.vpn.core.mobile.Mobile.running()) return null
            if ((context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0) {
                importFromComputer(context)
            } else {
                // Shared storage is writable by other apps on older Android:
                // a release build never takes data from there.
                File(context.getExternalFilesDir(null), "import").takeIf { it.exists() }?.deleteRecursively()
            }
            return try {
                // The phone's time zone: Go keeps UTC on Android, and a day
                // of data usage would start at UTC midnight (03:30 in Tehran).
                java.util.TimeZone.getDefault().let {
                    com.arshia.vpn.core.mobile.Mobile.setTimeZone(it.id, it.getOffset(System.currentTimeMillis()) / 1000)
                }
                // The WARP backup's engine (Aether) ships as libaether.so, an
                // executable the core runs; Android unpacks it into the
                // native library folder (useLegacyPackaging). Missing, the
                // app has no WARP backup and says so.
                com.arshia.vpn.core.mobile.Mobile.setWarpEngine(
                    File(context.applicationInfo.nativeLibraryDir, "libaether.so").absolutePath,
                )
                // The key the stored passwords are encrypted under: a seed the
                // app keeps wrapped by the Android Keystore, so a copy of the
                // data folder cannot decrypt them (secret.key alone did).
                try {
                    com.arshia.vpn.core.mobile.Mobile.setSecretSeed(SecretSeed.base64(context))
                } catch (e: Exception) {
                    // No keystore (rare): the core keeps its key file, and the
                    // passwords stay as they were.
                    Log.w(TAG, "the keystore seed is unavailable; passwords stay under the key file", e)
                }
                com.arshia.vpn.core.mobile.Mobile.start(dataDir(context).absolutePath, on)
                null
            } catch (e: Exception) {
                Log.e(TAG, "the core did not start", e)
                e.message ?: e.javaClass.simpleName
            }
        }

        /**
         * Takes a data folder copied from the computer (adb push to the
         * app's external files dir, `import/`): the accounts and the core's
         * settings, so the phone needs no new sign-in. A development aid in
         * debug builds only, until the app has its own export and import;
         * the copy is deleted.
         */
        private fun importFromComputer(context: Context) {
            val source = File(context.getExternalFilesDir(null), "import")
            if (!source.isDirectory) return
            val target = dataDir(context).apply { mkdirs() }
            try {
                for (name in listOf("config.json", "state.json", "selection.json")) {
                    val file = File(source, name)
                    if (file.isFile) file.copyTo(File(target, name), overwrite = true)
                }
                File(source, "accounts").takeIf { it.isDirectory }
                    ?.copyRecursively(File(target, "accounts"), overwrite = true)
                Log.i(TAG, "imported the data copied from the computer")
            } catch (e: Exception) {
                Log.e(TAG, "the import failed", e)
            } finally {
                source.deleteRecursively()
            }
        }

        @Synchronized
        fun stopCore() {
            // Turned on again meanwhile (the app reopened): the core stays.
            if (on) return
            Tun2Socks.stop()
            if (com.arshia.vpn.core.mobile.Mobile.running()) com.arshia.vpn.core.mobile.Mobile.stop()
        }
    }
}
