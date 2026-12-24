package com.arshia.vpn

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.net.ConnectivityManager
import android.net.LinkProperties
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.VpnService
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import android.widget.Toast
import com.arshia.vpn.core.mobile.Mobile
import java.io.File
import java.util.Locale
import java.util.concurrent.Callable
import java.util.concurrent.ExecutionException
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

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
 *
 * Threads: nothing here calls into the core on the main thread (the Flutter
 * UI's too). The start, the tunnel, the network and the stop run in order on
 * the control thread; the status poll and the watchdog on the watch thread;
 * and every call into the core goes through [ask], with a time limit, so a
 * hung core is restarted instead of freezing the app.
 */
class CoreService : VpnService() {
    private val main = Handler(Looper.getMainLooper())

    /**
     * The thread the status poll runs on. Never the main thread: every
     * status read asks the core, a hung core holds the lock those reads
     * take, and on the main thread (the Flutter UI's too) that was an ANR
     * before the watchdog below could ever see the hang.
     */
    private val watchThread = HandlerThread("core-watch").apply { start() }
    private val watch = Handler(watchThread.looper)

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
     * The start finished on the control thread: the core runs, the network
     * is watched and, in VPN mode, the tunnel is up. A start while it is up
     * (Connect tapped again, the tile) keeps the tunnel as it is.
     */
    @Volatile
    private var up = false

    /** The screen is on: someone may look at the notification and the widget. */
    @Volatile
    private var interactive = true

    /**
     * Keeps the notification on the country the traffic leaves from, the
     * connection retried (a bounded number of times), and a hung core
     * restarted. Runs on [watch]; every read of the core has a time limit
     * (ask), and a read that runs out of it is a hung core.
     */
    private val poll = object : Runnable {
        override fun run() {
            if (destroyed) return
            // Turned off: the notification goes with the service. Posting it
            // now, between Android removing it and onDestroy, would leave it
            // behind with no service.
            if (!on) return
            val uptime = SystemClock.uptimeMillis()
            // A restart of a hung core is under way on the control thread:
            // the core is not running for a moment, which is not the core
            // stopping.
            if (restartingSince != 0L) {
                if (uptime - restartingSince > RESTART_GIVE_UP_MS) {
                    Log.e(TAG, "restarting the core did not finish; turning the VPN off")
                    restartingSince = 0L
                    // Not queued behind the stuck restart: at once, on a thread of its own.
                    turnOff(this@CoreService, STOP_CORE_HUNG, "restart did not finish", urgent = true)
                    return
                }
                watch.postDelayed(this, COUNTRY_POLL_MS)
                return
            }
            // Still starting on the control thread: nothing to judge yet.
            if (!up) {
                watch.postDelayed(this, COUNTRY_POLL_MS)
                return
            }
            val running = ask(STATUS_MS, "running") { Mobile.running() } ?: return hung()
            if (!running) {
                Log.e(TAG, "the core stopped; turning the VPN off")
                turnOff(this@CoreService, STOP_CORE_STOPPED, ask(STATUS_MS, "lastError") { Mobile.lastError() } ?: "")
                return
            }
            // A core that stopped answering is not a core that stopped: the
            // tunnel stays up, carries nothing, and Running() still says true.
            // Judged before anything that takes the daemon's lock.
            val stalled = coreStalled() ?: return hung()
            if (stalled) {
                unansweredSince = 0L
                restartStalledCore()
                watch.postDelayed(this, COUNTRY_POLL_MS)
                return
            }
            val pending = ask(STATUS_MS, "connectPending") { Mobile.connectPending() } ?: return hung()
            val isConnected = ask(STATUS_MS, "connected") { Mobile.connected() } ?: return hung()
            // The core's switch, not the tunnel: off means the user turned it
            // off (or the connect was given up); a connection that is merely
            // failing leaves it on and retries.
            val coreOn = ask(STATUS_MS, "isOn") { Mobile.isOn() } ?: return hung()
            connected = on && isConnected
            if (!retry(coreOn, pending)) return
            // It could not start: without it the VPN would hold the phone's
            // traffic and carry none of it.
            if (Tun2Socks.ended()) {
                Log.e(TAG, "the VPN's tunnel ended; turning the VPN off")
                turnOff(this@CoreService, STOP_TUNNEL_ENDED)
                return
            }
            // tun.mtu changed in the settings: the VPN interface takes it
            // only when it is set up again.
            if (tunnelUp) {
                val userMtu = ask(STATUS_MS, "tunMTU") { Mobile.tunMTU() } ?: return hung()
                if (userMtu != builtUserMtu) {
                    Log.i(TAG, "tun.mtu changed ($builtUserMtu -> $userMtu); setting the VPN up again")
                    builtUserMtu = userMtu
                    control.post { rebuildTunnel() }
                }
            }
            if (on && usesVpn(this@CoreService) && routingEnabled(this@CoreService) && appMode(this@CoreService) == MODE_EXCLUDE) {
                checkSuggested()
            }
            val now = System.currentTimeMillis()
            // The notification and the widget only while someone can see
            // them; the screen coming on polls at once (screenReceiver).
            if (interactive) show(pending, now) ?: return hung()
            unansweredSince = 0L
            watch.postDelayed(this, interval(now))
        }
    }

    /**
     * Shows the state in the notification and the widget; null when the
     * core did not answer in time.
     */
    private fun show(pending: Boolean, now: Long): Unit? {
        // The country is shown only for a tunnel the core confirmed: a
        // known exit country stays set while a session is replaced or a
        // network change is not yet tested, and a flag then would say
        // "connected" when nothing is (it reads "Connecting…" instead).
        val code = when {
            pending -> ""
            offline -> NO_NETWORK
            connected -> ask(STATUS_MS, "exitCountry") { Mobile.exitCountry() } ?: return null
            else -> ""
        }
        ConnectWidget.updateAll(this)
        // Proxy mode names the address apps connect to; the VPN needs none.
        val proxy = if (usesVpn(this)) "" else ask(STATUS_MS, "proxyAddress") { Mobile.proxyAddress() } ?: return null
        val speed = if (showSpeed(this) && !offline) {
            trafficText(ask(STATUS_MS, "traffic") { Mobile.traffic() } ?: return null)
        } else {
            ""
        }
        val shownCode = if (backoff.waiting && !offline) RECONNECTING else code
        if (shownCode != shownCountry || proxy != shownProxy || speed != shownSpeed) {
            shownCountry = shownCode
            shownProxy = proxy
            shownSpeed = speed
            shownChangedAt = now
            getSystemService(NotificationManager::class.java).notify(NOTIFICATION_ID, notification(shownCode))
        }
        return Unit
    }

    /**
     * How long until the next poll. The speed changes all the time: shown,
     * it is read more often. A notification that has not changed for a
     * while is checked far less often, and with the screen off only the
     * watchdog and the retries run: every poll is a wake-up on a phone often
     * in a pocket.
     */
    private fun interval(now: Long): Long {
        val base = when {
            !interactive -> UNOBSERVED_POLL_MS
            showSpeed(this) || backoff.waiting -> SPEED_POLL_MS
            now - shownChangedAt < BUSY_WINDOW_MS -> COUNTRY_POLL_MS
            else -> IDLE_POLL_MS
        }
        // A retry that is due sooner is not left waiting for a quiet poll.
        val untilRetry = backoff.untilNext(SystemClock.elapsedRealtime())
        return if (untilRetry in 0L until base) untilRetry.coerceAtLeast(SPEED_POLL_MS) else base
    }

    /**
     * The core did not answer a status read in time, or its heartbeat
     * stopped. One slow answer is not a hang: the core is restarted (on the
     * control thread) once it has not answered for [WATCHDOG_MS], and polled
     * again soon meanwhile, to see it answer or the restart through.
     */
    private fun hung() {
        val uptime = SystemClock.uptimeMillis()
        if (unansweredSince == 0L) unansweredSince = uptime
        if (uptime - unansweredSince >= WATCHDOG_MS || coreStalledFor(uptime) >= WATCHDOG_MS) {
            unansweredSince = 0L
            restartStalledCore()
        }
        if (on && !destroyed) watch.postDelayed(poll, COUNTRY_POLL_MS)
    }

    /** When (uptime) the core first left a read unanswered since it last answered all; 0: none. */
    private var unansweredSince = 0L

    /**
     * The bounded retry policy (watch thread). The core gave the connect up
     * (its switch is off) or the tunnel is up with nothing confirming it:
     * ask the core for a new connect, waiting longer after each try, at most
     * [RECONNECT_ATTEMPTS] times or [RECONNECT_SPAN_MS]. Never while there
     * is no network: the network coming back (applyNetwork) retries at once.
     * False when the VPN was turned off.
     */
    private fun retry(coreOn: Boolean, pending: Boolean): Boolean {
        val now = SystemClock.elapsedRealtime()
        val uptime = SystemClock.uptimeMillis()
        when {
            !coreOn -> {
                if (!Automation.reconnect(this) || !usesVpn(this)) {
                    Log.w(TAG, "the connect was given up; turning the VPN off")
                    turnOff(this, STOP_CONNECT_FAILED)
                    return false
                }
                if (offline) {
                    // Nothing to reach: no retry is spent, none is scheduled.
                    if (!waitingForNetwork) Log.i(TAG, "the connect was given up with no network; waiting for one")
                    waitingForNetwork = true
                    backoff.pause()
                } else if (backoff.exhausted(now)) {
                    Log.w(TAG, "the connect failed ${backoff.attempts} times; giving up")
                    turnOff(this, STOP_GAVE_UP, "${backoff.attempts}")
                    suggestOtherServer(this)
                    return false
                } else if (backoff.due(now)) {
                    Log.w(TAG, "the connect was given up; retry ${backoff.attempts}/$RECONNECT_ATTEMPTS")
                    ask(CONNECT_MS, "connect") { Mobile.connect() }
                }
            }
            connected -> {
                backoff.reset()
                waitingForNetwork = false
                unconfirmedAt = 0L
                if (suggested) {
                    suggested = false
                    clearSuggestion(this)
                }
            }
            // A connect is being tried (it can take a minute on a slow
            // network, longer through WARP), or there is no network: not a
            // stuck session. Asking for another connect now would end the
            // one under way, and on a slow network none would finish.
            pending || offline -> unconfirmedAt = 0L
            tunnelUp -> {
                // The tunnel is up over a network, and nothing confirms it:
                // the core's session is stuck. Ask it for another one, a
                // bounded number of times.
                if (unconfirmedAt == 0L) unconfirmedAt = uptime
                if (uptime - unconfirmedAt >= UNCONFIRMED_WAIT_MS) {
                    if (backoff.exhausted(now)) {
                        // The core keeps its own retries; this stops adding
                        // to them and tells the user once.
                        if (!suggested) {
                            Log.w(TAG, "the tunnel was never confirmed after ${backoff.attempts} tries")
                            suggested = true
                            suggestOtherServer(this)
                        }
                    } else if (backoff.due(now)) {
                        Log.w(TAG, "the tunnel is up but the core confirms nothing; retry ${backoff.attempts}/$RECONNECT_ATTEMPTS")
                        unconfirmedAt = uptime
                        ask(CONNECT_MS, "connect") { Mobile.connect() }
                    }
                }
            }
        }
        reconnectAttempts = backoff.attempts
        reconnectWaitingForNetwork = waitingForNetwork
        return true
    }

    /** The bounded retries; used on the watch thread only. */
    private val backoff = Backoff(RECONNECT_FIRST_MS, RECONNECT_MAX_MS, RECONNECT_ATTEMPTS, RECONNECT_SPAN_MS)

    /** The core gave up with no network; the network coming back retries. */
    private var waitingForNetwork = false

    /** The "try another server" notification is shown. */
    private var suggested = false

    /**
     * A new network, or the same one with a new address (watch thread): a
     * fresh set of retries, and a connect the core gave up is tried now.
     */
    private fun networkBack() {
        if (destroyed || !on || !up) return
        backoff.reset()
        unconfirmedAt = 0L
        if (!waitingForNetwork) return
        waitingForNetwork = false
        if (ask(STATUS_MS, "isOn") { Mobile.isOn() } == false && Automation.reconnect(this)) {
            Log.i(TAG, "the network is back; connecting again")
            backoff.due(SystemClock.elapsedRealtime(), immediate = true)
            ask(CONNECT_MS, "connect") { Mobile.connect() }
        }
        refreshNotification()
    }

    /** When the tunnel came up with nothing confirming it (0: not waiting). */
    private var unconfirmedAt = 0L

    /** When the notification last changed; a quiet one is polled less. */
    private var shownChangedAt = 0L

    /** Restarts given to a core that stopped answering since it last answered. */
    private var stalledRestarts = 0

    /** The heartbeat last seen, and when (uptime) it was first seen at that value. */
    private var beatSeen = 0L
    private var beatSeenAt = 0L

    /** When (uptime) a restart of a hung core began; 0: none. */
    @Volatile
    private var restartingSince = 0L

    /**
     * Whether the core stopped answering: its heartbeat moves every couple of
     * seconds by taking the daemon's lock, so a hung daemon stops it while
     * Mobile.running() still says true (the tunnel stays up carrying nothing).
     * Null when even the heartbeat could not be read in time.
     */
    private fun coreStalled(): Boolean? {
        val beat = ask(STATUS_MS, "lastBeat") { Mobile.lastBeat() } ?: return null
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
        return coreStalledFor(uptime) >= WATCHDOG_MS
    }

    /** How long the heartbeat has stood still, as last read; 0 before it was read. */
    private fun coreStalledFor(uptime: Long): Long = if (beatSeen == 0L) 0L else uptime - beatSeenAt

    /**
     * Restarts a core that stopped answering, and after [WATCHDOG_ATTEMPTS]
     * gives up and turns the VPN off: a tunnel that carries nothing is worse
     * than one that is honestly off and says so. On the control thread, with
     * every call into the core bounded: the daemon's own stop may block on
     * the lock it is stuck holding.
     */
    private fun restartStalledCore() {
        if (restartingSince != 0L) return
        stalledRestarts++
        // The next judgement starts from the restarted core's first beat.
        beatSeen = 0L
        restartingSince = SystemClock.uptimeMillis()
        if (stalledRestarts > WATCHDOG_ATTEMPTS) {
            Log.e(TAG, "the core did not come back; turning the VPN off")
            restartingSince = 0L
            turnOff(this, STOP_CORE_HUNG, "", urgent = true)
            return
        }
        Log.e(TAG, "the core stopped answering; restarting it")
        control.post {
            try {
                if (ask(STOP_MS, "stop") { Mobile.stop() } == null) {
                    throw IllegalStateException("the hung core did not stop")
                }
                val problem = ask(START_MS, "start") { startCore(this, on = false) ?: "" }
                if (problem == null || problem.isNotEmpty()) throw IllegalStateException(problem ?: "the core did not start in time")
                ask(CONNECT_MS, "connect") { Mobile.connect() }
                if (on && usesVpn(this) && !startTunnel()) Log.e(TAG, "the tunnel did not come back")
            } catch (e: Throwable) {
                // The poll sees a core that is not running and turns the VPN off.
                Log.e(TAG, "restarting the stalled core failed", e)
            } finally {
                restartingSince = 0L
            }
        }
    }

    // ---- The network (control thread) ----

    private var networkCallback: ConnectivityManager.NetworkCallback? = null

    /** The network the callback last reported (control thread). */
    private var netCurrent: Network? = null

    /** What the core was last told about: the network, its addresses, its MTU. */
    private var applied: NetSnapshot? = null

    /**
     * Applies the network after it settled ([NETWORK_DEBOUNCE_MS]): Wi-Fi
     * to mobile data reports a loss and a new network within a second, and
     * a flapping Wi-Fi many; the core is told once, after the last.
     */
    private val applyNetworkLater = Runnable { applyNetwork() }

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
     *
     * Runs before the tunnel is first set up, and takes the network that is
     * there now at once (seedNetwork): the auto MTU needs it, and the
     * callback's first report would only come after the start.
     */
    private fun watchNetwork() {
        if (networkCallback != null) return
        val connectivity = getSystemService(ConnectivityManager::class.java)
        seedNetwork(connectivity)
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                if (destroyed) return
                // This VPN's own network is no underlying one.
                val caps = connectivity.getNetworkCapabilities(network)
                if (caps?.hasTransport(NetworkCapabilities.TRANSPORT_VPN) == true) return
                netCurrent = network
                underlying = network
                setUnderlyingNetworks(arrayOf(network))
                settleNetwork()
            }

            override fun onLost(network: Network) {
                if (destroyed || network != netCurrent) return // another one took over already
                netCurrent = null
                underlying = null
                setUnderlyingNetworks(null)
                settleNetwork()
            }

            override fun onLinkPropertiesChanged(network: Network, linkProperties: LinkProperties) {
                // A new address (DHCP, a new IPv6 prefix) or MTU on the same network.
                if (network == netCurrent) settleNetwork()
            }
        }
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val request = NetworkRequest.Builder()
                    .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                    .addCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
                    .build()
                connectivity.registerBestMatchingNetworkCallback(request, callback, control)
            } else {
                // With a Handler (API 26): the callbacks come on the control
                // thread, as on Android 12+, not on ConnectivityThread.
                connectivity.registerDefaultNetworkCallback(callback, control)
            }
            networkCallback = callback
        } catch (e: Exception) {
            Log.w(TAG, "watching the network failed", e)
        }
    }

    /**
     * The network there is now, taken before the callback's first report:
     * the core is told only about a change from it, and the first tunnel
     * gets its MTU.
     */
    private fun seedNetwork(connectivity: ConnectivityManager) {
        val network = bestNetwork(connectivity)
        if (network == null) {
            // With no network at all the callback reports nothing: say so now.
            ask(STATUS_MS, "networkChanged") { Mobile.networkChanged(false) }
            reportedDown = true
            offline = true
            applied = null
            return
        }
        netCurrent = network
        underlying = network
        // A "no network" report from an earlier run of the VPN is taken
        // back, or the core would wait for a network.
        if (reportedDown) {
            ask(STATUS_MS, "networkChanged") { Mobile.networkChanged(true) }
            reportedDown = false
        }
        offline = false
        applied = snapshot(connectivity, network)
    }

    /** The best network that is not a VPN and reaches the internet, or null. */
    @Suppress("DEPRECATION") // allNetworks: the one way to list them all
    private fun bestNetwork(connectivity: ConnectivityManager): Network? {
        fun usable(network: Network): Boolean {
            val caps = connectivity.getNetworkCapabilities(network) ?: return false
            return caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
                !caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN)
        }
        connectivity.activeNetwork?.takeIf(::usable)?.let { return it }
        val all = connectivity.allNetworks.filter(::usable)
        return all.firstOrNull {
            connectivity.getNetworkCapabilities(it)?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) == true
        } ?: all.firstOrNull()
    }

    private fun snapshot(connectivity: ConnectivityManager, network: Network): NetSnapshot {
        val properties = connectivity.getLinkProperties(network)
        return NetSnapshot(network.networkHandle, addressesOf(properties), properties?.mtu ?: 0)
    }

    private fun settleNetwork() {
        if (destroyed) return
        control.removeCallbacks(applyNetworkLater)
        control.postDelayed(applyNetworkLater, NETWORK_DEBOUNCE_MS)
    }

    /**
     * Tells the core about the settled network, only when it really changed:
     * another network, or new addresses on the same one. A flap back to the
     * same network costs nothing. A new MTU on the network sets the VPN up
     * again when the MTU is the app's own (auto).
     */
    private fun applyNetwork() {
        if (destroyed) return
        val connectivity = getSystemService(ConnectivityManager::class.java)
        val network = netCurrent
        if (network == null) {
            applied = null
            if (!reportedDown) {
                ask(STATUS_MS, "networkChanged") { Mobile.networkChanged(false) }
                reportedDown = true
            }
            if (!offline) {
                offline = true
                refreshNotification()
            }
            return
        }
        val now = snapshot(connectivity, network)
        val before = applied
        applied = now
        val changed = reportedDown || before == null || before.handle != now.handle || before.addresses != now.addresses
        if (changed) {
            Log.i(TAG, "the network changed; telling the core")
            ask(STATUS_MS, "networkChanged") { Mobile.networkChanged(true) }
            reportedDown = false
            watch.post { networkBack() }
        }
        if (before != null && before.mtu != now.mtu && tunnelUp && builtUserMtu <= 0 && underlyingMTU() != builtMtu) {
            Log.i(TAG, "the network's MTU changed (${before.mtu} -> ${now.mtu}); setting the VPN up again")
            rebuildTunnel()
        }
        if (offline) {
            offline = false
            refreshNotification()
        }
    }

    /** Shows the network state in the notification now, not at the next poll. */
    private fun refreshNotification() {
        if (destroyed) return
        watch.removeCallbacks(poll)
        watch.post(poll)
    }

    private fun stopWatchingNetwork() {
        control.removeCallbacks(applyNetworkLater)
        val callback = networkCallback ?: return
        networkCallback = null
        try {
            getSystemService(ConnectivityManager::class.java).unregisterNetworkCallback(callback)
        } catch (e: Exception) {
            // Not registered.
        }
    }

    /** The screen on and off: the notification is kept up to date only while it can be seen. */
    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            interactive = intent.action != Intent.ACTION_SCREEN_OFF
            if (interactive) refreshNotification()
        }
    }

    override fun onCreate() {
        super.onCreate()
        interactive = getSystemService(PowerManager::class.java)?.isInteractive != false
        val screen = IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_SCREEN_OFF)
        }
        // The system's own broadcasts; nothing else may send them here.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(screenReceiver, screen, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(screenReceiver, screen)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action
        if (action == ACTION_STOP) {
            turnOff(this, STOP_USER)
            return START_NOT_STICKY
        }
        if (action == ACTION_RESTART) {
            // The notification's Restart, when the connection seems stuck:
            // the core connects again from nothing (off, then connect, the
            // same fresh start the core's own restart makes), and the
            // VPN's tunnel is set up again on it.
            if (on) {
                CrashReport.note("the connection restarts (the notification's Restart)")
                control.post {
                    if (destroyed || !on) return@post
                    ask(OFF_MS, "setOn") { Mobile.setOn(false) }
                    ask(CONNECT_MS, "connect") { Mobile.connect() }
                    if (usesVpn(this) && !startTunnel()) {
                        fail(
                            if (prepare(this) != null) STOP_NO_PERMISSION
                            else STOP_TUNNEL_FAILED,
                            "",
                        )
                        return@post
                    }
                    refreshNotification()
                }
            }
            return START_STICKY
        }
        if (action == ACTION_RECONNECT) {
            // New settings: the apps left out of the VPN, or the mode.
            if (on) control.post { rebuildTunnel() }
            return START_STICKY
        }
        // Started by turnOn (ACTION_START), by Android's always-on VPN or the
        // VPN settings' "connect" (SERVICE_INTERFACE), or again by the system
        // after it ended the process (no intent): every one of them is a
        // start. The always-on one was turned straight off before whenever
        // the core already ran with its switch off (the app open).
        if (action != null && action != ACTION_START && action != VpnService.SERVICE_INTERFACE) {
            Log.w(TAG, "an unknown start ($action) is ignored")
            if (!on) stopSelf(startId)
            return if (on) START_STICKY else START_NOT_STICKY
        }
        // The foreground first, before the core turns on: Android may refuse
        // it (from the background on Android 12+), and a core on with no
        // foreground service would connect hidden, with no VPN and no
        // notification, until the system killed it.
        try {
            startInForeground()
        } catch (e: Exception) {
            Log.e(TAG, "Android refused the foreground service; the core stays off", e)
            turnOff(this, STOP_FGS_REFUSED, e.javaClass.simpleName)
            return START_NOT_STICKY
        }
        if (action == ACTION_START) {
            // turnOff came after this start's turnOn: the start is stale.
            if (intent?.getIntExtra(EXTRA_SESSION, -1) != session.get()) {
                Log.i(TAG, "a start turned off before it arrived is ignored")
                if (!up) stopSelf(startId)
                return START_NOT_STICKY
            }
            clearStop(this)
        } else {
            // Always-on or the system's restart: no turnOff before it counts.
            session.incrementAndGet()
            Log.i(TAG, if (intent == null) "restarted by the system" else "started by Android's VPN settings (always-on)")
            clearStop(this)
        }
        on = true
        stopAsked = false
        instance = this
        QuickTile.refresh(this)
        ConnectWidget.updateAll(this)
        val mine = session.get()
        control.post {
            if (destroyed || session.get() != mine) return@post
            if (up) keepUp() else bringUp()
        }
        return START_STICKY
    }

    /**
     * The start, on the control thread: the core (with its switch off), the
     * network watch, the connect, then the tunnel. The core is turned on
     * only here, after the foreground service is up.
     */
    private fun bringUp() {
        val problem = ask(START_MS, "start") { startCore(this, on = false) ?: "" } ?: "the core did not start in time"
        if (problem.isNotEmpty()) {
            fail(STOP_START_FAILED, problem)
            return
        }
        offline = reportedDown
        // Before the tunnel: the auto MTU is the network's, and the first
        // tunnel was set up with no network known (1500 under a 1492 path).
        watchNetwork()
        // The core owns the connection and its own retries.
        if (ask(STATUS_MS, "isOn") { Mobile.isOn() } != true) ask(CONNECT_MS, "connect") { Mobile.connect() }
        if (usesVpn(this) && !startTunnel()) {
            fail(if (prepare(this) != null) STOP_NO_PERMISSION else STOP_TUNNEL_FAILED, "")
            return
        }
        up = true
        Automation.clearOffer(this)
        QuickTile.refresh(this)
        ConnectWidget.updateAll(this)
        watch.post { backoff.reset() }
        refreshNotification()
    }

    /**
     * A start while the VPN is already up (Connect tapped again, the tile,
     * always-on): the tunnel is kept, which a new one would cut every open
     * connection of; a connect the core gave up is tried again.
     */
    private fun keepUp() {
        if (usesVpn(this) && !tunnelUp && !startTunnel()) {
            fail(if (prepare(this) != null) STOP_NO_PERMISSION else STOP_TUNNEL_FAILED, "")
            return
        }
        watch.post {
            backoff.reset()
            waitingForNetwork = false
        }
        // Connected, or a connect under way: nothing to do. Off (given up),
        // or on with nothing confirmed and nothing tried: a new connect,
        // which the user asked for; the VPN interface stays as it is.
        val coreOn = ask(STATUS_MS, "isOn") { Mobile.isOn() }
        val busy = coreOn == true && (
            ask(STATUS_MS, "connected") { Mobile.connected() } == true ||
                ask(STATUS_MS, "connectPending") { Mobile.connectPending() } == true
            )
        if (!busy) ask(CONNECT_MS, "connect") { Mobile.connect() }
        refreshNotification()
    }

    /** The start failed: off, with the reason kept for the app (serviceState). */
    private fun fail(reason: String, detail: String) {
        Log.e(TAG, "the VPN did not start: $reason $detail")
        turnOff(this, reason, detail)
    }

    /** Sets the VPN interface up again with the current settings (control thread). */
    private fun rebuildTunnel() {
        if (destroyed || !on || !up) return
        if (usesVpn(this)) {
            if (!startTunnel()) fail(if (prepare(this) != null) STOP_NO_PERMISSION else STOP_TUNNEL_FAILED, "")
        } else {
            stopTunnel()
        }
    }

    /** Another VPN took over, or the user ended this one in the settings. */
    override fun onRevoke() {
        CrashReport.note("Android revoked the VPN (another VPN, or the settings)")
        turnOff(this, STOP_REVOKED)
    }

    override fun onTrimMemory(level: Int) {
        CrashReport.noteTrim("the VPN service", level)
        super.onTrimMemory(level)
    }

    @Deprecated("Deprecated in Java")
    override fun onLowMemory() {
        CrashReport.note("Android is low on memory (the VPN service)")
        @Suppress("DEPRECATION")
        super.onLowMemory()
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        CrashReport.note("the app was removed from the recent apps")
        super.onTaskRemoved(rootIntent)
    }

    /** turnOff asked this service to stop: its end is not the system's doing. */
    @Volatile
    private var stopAsked = false

    override fun onDestroy() {
        CrashReport.note("the VPN service ends")
        destroyed = true
        up = false
        val bySystem = on && !stopAsked
        if (instance === this) instance = null
        watch.removeCallbacks(poll)
        watchThread.quitSafely()
        try {
            unregisterReceiver(screenReceiver)
        } catch (e: IllegalArgumentException) {
            // Not registered.
        }
        // A notification posted at the last moment goes too.
        getSystemService(NotificationManager::class.java).cancel(NOTIFICATION_ID)
        control.post { stopWatchingNetwork() }
        if (bySystem) {
            // The system ended the service while it was on (not turnOff):
            // the core must not stay on with no service, no VPN and no
            // notification. Kept as the system's doing, not the user's.
            Log.w(TAG, "the system stopped the service; turning the core off")
            turnOff(this, STOP_SYSTEM)
        } else {
            connected = false
            QuickTile.refresh(this)
            ConnectWidget.updateAll(this)
        }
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

    /** The network this VPN rides on, as the callback last saw it, or null. */
    @Volatile
    private var underlying: Network? = null

    /** The MTU the tunnel was set up with, and the tun.mtu it was set up from (0: auto). */
    @Volatile
    private var builtMtu = 0

    @Volatile
    private var builtUserMtu = 0

    /** Sets up the VPN interface and runs the tunnel to the core on its device (control thread). */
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
            val userMtu = ask(STATUS_MS, "tunMTU") { Mobile.tunMTU() } ?: throw IllegalStateException("the core does not answer")
            val mtu = userMtu.takeIf { it > 0 } ?: underlyingMTU()
            val config = ask(STATUS_MS, "tunConfig") { Mobile.tunConfig(mtu) }
                ?: throw IllegalStateException("the core did not open the tunnel's way in")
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
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                builder.setMetered(false)
                underlying?.let { builder.setUnderlyingNetworks(arrayOf(it)) }
            }
            val tun = builder.establish() ?: return false
            if (!Tun2Socks.start(config, tun)) {
                Log.e(TAG, "the VPN's tunnel did not start")
                return false
            }
            underlying?.let { setUnderlyingNetworks(arrayOf(it)) }
            builtMtu = mtu
            builtUserMtu = userMtu
            tunnelUpAt = System.currentTimeMillis()
            tunnelUp = true
            true
        } catch (e: Throwable) { // An Error too: the native library may not load.
            Log.e(TAG, "the VPN did not start", e)
            main.post { Toast.makeText(applicationContext, e.message ?: e.toString(), Toast.LENGTH_LONG).show() }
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
                    control.post { rebuildTunnel() }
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
        val restart = PendingIntent.getService(
            this, 2, Intent(this, CoreService::class.java).setAction(ACTION_RESTART),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val stopAction = Notification.Action.Builder(null, getString(R.string.notification_stop), stop)
        val restartAction = Notification.Action.Builder(null, getString(R.string.notification_restart), restart)
        // Not from the lock screen (security audit L6): the phone is
        // unlocked first, on Android 12 and later.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            stopAction.setAuthenticationRequired(true)
            restartAction.setAuthenticationRequired(true)
        }
        return builder
            .setSmallIcon(R.drawable.ic_stat_logo)
            .setContentTitle(getString(R.string.app_name))
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .addAction(stopAction.build())
            .addAction(restartAction.build())
            .build()
    }

    companion object {
        const val ACTION_STOP = "com.arshia.vpn.STOP"
        private const val ACTION_RECONNECT = "com.arshia.vpn.RECONNECT"
        private const val ACTION_RESTART = "com.arshia.vpn.RESTART"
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

        /** Retries before the VPN gives up (each is a connect of about a minute in the core). */
        const val RECONNECT_ATTEMPTS = 8

        /** Nor longer than this since the first retry. */
        private const val RECONNECT_SPAN_MS = 10L * 60 * 1000

        /**
         * How long the tunnel may be up with nothing confirming it before a
         * retry: longer than one connection test can take (15 s, and 20 s
         * for the exit check), or a slow but healthy test is cut short.
         */
        private const val UNCONFIRMED_WAIT_MS = 40_000L

        /** How long the network must stay as it is before the core is told. */
        private const val NETWORK_DEBOUNCE_MS = 2_500L

        // How long a call into the core may take before the core counts as
        // hung (ask): a status read, a connect, turning it off, a stop
        // (Shutdown is bounded, plus a 5 s wait), a start.
        private const val STATUS_MS = 5_000L
        private const val CONNECT_MS = 10_000L
        private const val OFF_MS = 10_000L
        private const val STOP_MS = 30_000L
        private const val START_MS = 30_000L

        /** A core that has not answered for this long is taken as hung. */
        private const val WATCHDOG_MS = 45_000L

        /** Restarts given to a hung core before the VPN is turned off instead. */
        private const val WATCHDOG_ATTEMPTS = 2

        /** A restart still running after this long is given up (its stop, start and connect are bounded: 70 s). */
        private const val RESTART_GIVE_UP_MS = 90_000L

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

        /**
         * The phone's own settings for the log, beside the core's settings
         * line: VPN or proxy alone, which apps the VPN takes (counts, no
         * names), and whether Android may stop the app to save battery.
         */
        fun noteSettings(context: Context) {
            try {
                val apps = when {
                    !routingEnabled(context) -> "all"
                    appMode(context) == MODE_INCLUDE -> "only(${appSet(context, ONLY).size})"
                    else -> "bypass(${appSet(context, BYPASS).size})"
                }
                val power = context.getSystemService(PowerManager::class.java)
                val battery = if (power?.isIgnoringBatteryOptimizations(context.packageName) == true) "unrestricted" else "optimized"
                CrashReport.note("settings mode=${connectionMode(context)} apps=$apps battery=$battery")
            } catch (_: Throwable) {
            }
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
            if (Mobile.running()) Mobile.directApps().lines().filter { it.isNotBlank() } else emptyList()

        /**
         * Sets the VPN interface up again, if on, with the current settings
         * (the apps, the mode; a changed tun.mtu is seen by the poll).
         */
        fun reconnect(@Suppress("UNUSED_PARAMETER") context: Context) {
            if (!on) return
            val service = instance ?: return
            control.post { service.rebuildTunnel() }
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

        /** The screen is off: only the watchdog and the retries run, this often. */
        private const val UNOBSERVED_POLL_MS = 30_000L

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
         * null). It throws when the core cannot start, or when Android does
         * not let the service start now (from the background on Android 12
         * and later); nothing is turned on then. Not on the main thread when
         * it can be helped: the core's start reads its files ([background]).
         */
        fun turnOn(context: Context) {
            // The core with its switch off: harmless (the UI runs it so),
            // and one that cannot start is said to the caller (the app's
            // start_failed, the tile and widget open the app) before a VPN
            // holds the phone's traffic with nothing behind it. It is turned
            // ON only by the service, once it runs in the foreground: on
            // Android 12+ the start below may be refused, and a core turned
            // on before it was left connecting with no service, no VPN and
            // no notification.
            val problem = ask(START_MS, "start") { startCore(context, on = false) ?: "" }
                ?: throw IllegalStateException("the core did not start in time")
            if (problem.isNotEmpty()) throw IllegalStateException(problem)
            val mine = session.incrementAndGet()
            val intent = Intent(context, CoreService::class.java).setAction(ACTION_START).putExtra(EXTRA_SESSION, mine)
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (e: Exception) {
                // ForegroundServiceStartNotAllowedException (Android 12+), or
                // IllegalStateException for a background start (8+): nothing
                // was turned on, and a core left on by an earlier run goes off.
                session.incrementAndGet()
                Log.w(TAG, "Android refused to start the VPN service: ${e.javaClass.simpleName}")
                recordStop(context, STOP_FGS_REFUSED, e.javaClass.simpleName)
                if (!on) control.post { ask(OFF_MS, "setOn") { if (Mobile.running() && Mobile.isOn()) Mobile.setOn(false) else Unit } }
                throw e
            }
            on = true
            connected = false
            clearSuggestion(context)
            QuickTile.refresh(context)
            ConnectWidget.updateAll(context)
        }

        /** Ends the VPN's tunnel and its device, and the core's side of it. */
        private fun stopTunnel() {
            tunnelUp = false
            Tun2Socks.stop()
            ask(STATUS_MS, "stopTun") { Mobile.stopTun() }
        }

        /**
         * Turns the VPN and the proxy off; the core keeps its API. [reason]
         * (STOP_*) is kept for the app to show. The calls into the core run
         * on the control thread, after anything queued there (a start), and
         * each with a time limit; [urgent] runs them on a thread of their
         * own, for when the control thread waits on a hung core.
         */
        fun turnOff(context: Context, reason: String = STOP_USER, detail: String = "", urgent: Boolean = false) {
            val app = context.applicationContext
            recordStop(app, reason, detail)
            instance?.stopAsked = true
            // A start still on its way is stale now (onStartCommand).
            session.incrementAndGet()
            on = false
            connected = false
            reconnectAttempts = 0
            reconnectWaitingForNetwork = false
            val work = Runnable {
                stopTunnel()
                ask(OFF_MS, "setOn") { if (Mobile.running()) Mobile.setOn(false) else Unit }
                QuickTile.refresh(app)
                ConnectWidget.updateAll(app)
            }
            if (urgent) Thread(work, "core-off").start() else control.post(work)
            app.stopService(Intent(app, CoreService::class.java))
            QuickTile.refresh(app)
            ConnectWidget.updateAll(app)
        }

        /**
         * Runs [work] on the thread the service's own changes run on, in
         * order with them: the tile, the widget and the app turn the VPN on
         * and off from here, never from the main thread.
         */
        fun background(work: () -> Unit) {
            control.post {
                try {
                    work()
                } catch (e: Throwable) {
                    Log.e(TAG, "a background change failed", e)
                }
            }
        }

        /**
         * Runs [block] (a call into the core) and waits for it at most
         * [timeoutMs]; null when it did not answer in time or threw. A core
         * call can block on the daemon's lock for as long as the daemon is
         * hung: bounded, the thread that asked goes on and the watchdog
         * restarts the core. A call that never returns keeps its pool thread.
         */
        fun <T> ask(timeoutMs: Long, what: String, block: () -> T): T? {
            val future = try {
                calls.submit(Callable { block() })
            } catch (e: RejectedExecutionException) {
                return null
            }
            return try {
                future.get(timeoutMs, TimeUnit.MILLISECONDS)
            } catch (e: TimeoutException) {
                Log.e(TAG, "the core did not answer $what within $timeoutMs ms")
                null
            } catch (e: ExecutionException) {
                Log.w(TAG, "$what failed", e.cause)
                null
            } catch (e: InterruptedException) {
                Thread.currentThread().interrupt()
                null
            }
        }

        /** Where [ask] runs the calls into the core. */
        private val calls = Executors.newCachedThreadPool { r -> Thread(r, "core-call").apply { isDaemon = true } }

        /** The service's own changes: start, tunnel, network, stop; in order, off the main thread. */
        private val controlThread = HandlerThread("core-control").apply { start() }
        private val control = Handler(controlThread.looper)

        /** Counts turnOn, turnOff and the system's starts: a start older than the last of them is stale. */
        private val session = AtomicInteger(0)

        private const val ACTION_START = "com.arshia.vpn.START"
        private const val EXTRA_SESSION = "session"

        // Why the VPN last went off (kept for the app's Home, serviceState).
        const val STOP_USER = "user"
        const val STOP_SYSTEM = "system"
        const val STOP_REVOKED = "revoked"
        const val STOP_FGS_REFUSED = "fgs_refused"
        const val STOP_START_FAILED = "start_failed"
        const val STOP_NO_PERMISSION = "no_permission"
        const val STOP_TUNNEL_FAILED = "tunnel_failed"
        const val STOP_TUNNEL_ENDED = "tunnel_ended"
        const val STOP_CORE_STOPPED = "core_stopped"
        const val STOP_CORE_HUNG = "core_hung"
        const val STOP_CONNECT_FAILED = "connect_failed"
        const val STOP_GAVE_UP = "gave_up"

        private const val STOP_REASON = "stop_reason"
        private const val STOP_DETAIL = "stop_detail"
        private const val STOP_AT = "stop_at"

        private fun recordStop(context: Context, reason: String, detail: String) {
            prefs(context).edit()
                .putString(STOP_REASON, reason)
                .putString(STOP_DETAIL, detail)
                .putLong(STOP_AT, System.currentTimeMillis())
                .apply()
        }

        private fun clearStop(context: Context) {
            prefs(context).edit().remove(STOP_REASON).remove(STOP_DETAIL).remove(STOP_AT).apply()
        }

        /** The retries spent since the connection last worked, for the app. */
        @Volatile
        private var reconnectAttempts = 0

        /** The core gave the connect up with no network, and waits for one. */
        @Volatile
        private var reconnectWaitingForNetwork = false

        /**
         * The service's state for the app: on, connected (only what the core
         * confirmed), why it last went off (kept until the next start, not
         * cleared by a retry), and the retries spent.
         */
        fun serviceState(context: Context): Map<String, Any> {
            val p = prefs(context)
            return mapOf(
                "on" to on,
                "connected" to connected,
                "stop_reason" to (p.getString(STOP_REASON, "") ?: ""),
                "stop_detail" to (p.getString(STOP_DETAIL, "") ?: ""),
                "stop_at" to p.getLong(STOP_AT, 0L),
                "reconnect_attempt" to reconnectAttempts,
                "reconnect_max" to RECONNECT_ATTEMPTS,
                "waiting_for_network" to reconnectWaitingForNetwork,
            )
        }

        private const val PROBLEM_CHANNEL = "problems"
        private const val PROBLEM_ID = 2

        /** After the retries: a notification that suggests another server, and opens the app. */
        private fun suggestOtherServer(context: Context) {
            val nm = context.getSystemService(NotificationManager::class.java) ?: return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                nm.createNotificationChannel(
                    NotificationChannel(PROBLEM_CHANNEL, context.getString(R.string.problem_channel), NotificationManager.IMPORTANCE_DEFAULT),
                )
            }
            val open = PendingIntent.getActivity(
                context, 4, Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_IMMUTABLE,
            )
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, PROBLEM_CHANNEL)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
            }
            val text = context.getString(R.string.notification_try_other_server)
            nm.notify(
                PROBLEM_ID,
                builder.setSmallIcon(R.drawable.ic_stat_logo)
                    .setContentTitle(context.getString(R.string.app_name))
                    .setContentText(text)
                    .setStyle(Notification.BigTextStyle().bigText(text))
                    .setContentIntent(open)
                    .setAutoCancel(true)
                    .build(),
            )
        }

        private fun clearSuggestion(context: Context) {
            context.getSystemService(NotificationManager::class.java)?.cancel(PROBLEM_ID)
        }

        /** Starts the core, with the proxy [on] or off, if it does not run. */
        @Synchronized
        fun startCore(context: Context, on: Boolean): String? {
            CrashReport.install(context)
            if (Mobile.running()) return null
            // Before the core starts, so its log takes in what ended the
            // last run (crash-app.txt, android-log.txt: core/mobile/crash.go).
            CrashReport.collectExits(context)
            CrashReport.collectLog(context)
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
                    Mobile.setTimeZone(it.id, it.getOffset(System.currentTimeMillis()) / 1000)
                }
                // The WARP backup's engine (Aether) ships as libaether.so, an
                // executable the core runs; Android unpacks it into the
                // native library folder (useLegacyPackaging). Missing, the
                // app has no WARP backup and says so.
                Mobile.setWarpEngine(
                    File(context.applicationInfo.nativeLibraryDir, "libaether.so").absolutePath,
                )
                // The key the stored passwords are encrypted under: a seed the
                // app keeps wrapped by the Android Keystore, so a copy of the
                // data folder cannot decrypt them (secret.key alone did).
                try {
                    Mobile.setSecretSeed(SecretSeed.base64(context))
                } catch (e: Exception) {
                    // No keystore (rare): the core keeps its key file, and the
                    // passwords stay as they were.
                    Log.w(TAG, "the keystore seed is unavailable; passwords stay under the key file", e)
                }
                Mobile.start(dataDir(context).absolutePath, on)
                CrashReport.noteDevice(context)
                noteSettings(context)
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

        /**
         * Stops the core once the UI is gone and the VPN is off: on the
         * control thread, in order with a start just asked for, and bounded.
         */
        fun stopCoreLater() {
            control.post { ask(STOP_MS, "stopCore") { stopCore() } }
        }

        @Synchronized
        fun stopCore() {
            // Turned on again meanwhile (the app reopened): the core stays.
            if (on) return
            Tun2Socks.stop()
            if (Mobile.running()) Mobile.stop()
        }
    }
}

/** What the core was last told about a network: which one, its addresses, its MTU. */
internal data class NetSnapshot(val handle: Long, val addresses: List<String>, val mtu: Int)

/** IFA_F_TEMPORARY: an IPv6 privacy address, which changes by itself every day or so. */
private const val TEMPORARY_ADDRESS = 0x01

/**
 * A network's addresses that say it changed: not link-local or loopback,
 * and not the IPv6 privacy addresses that rotate by themselves (each new
 * one would reconnect the VPN for nothing).
 */
internal fun addressesOf(properties: LinkProperties?): List<String> =
    properties?.linkAddresses.orEmpty()
        .filter {
            !it.address.isLinkLocalAddress && !it.address.isLoopbackAddress &&
                (it.flags and TEMPORARY_ADDRESS) == 0
        }
        .map { it.address.hostAddress ?: "" }
        .sorted()

/**
 * The bounded retry schedule: [first] doubling to [max] between tries, at
 * most [limit] tries or [span] since the first. Times on the elapsed-realtime
 * clock (the pauses count while the phone sleeps). Not thread-safe: the
 * service uses it on its watch thread only.
 */
internal class Backoff(
    private val first: Long,
    private val max: Long,
    private val limit: Int,
    private val span: Long,
) {
    /** The tries made since the last [reset]. */
    var attempts = 0
        private set

    private var delay = first

    /** When the next try is due; 0: none scheduled. */
    private var nextAt = 0L

    /** When the first try of this run was scheduled; 0: none yet. */
    private var startedAt = 0L

    /** A try is scheduled and not yet due. */
    val waiting: Boolean get() = nextAt != 0L

    fun reset() {
        attempts = 0
        delay = first
        nextAt = 0L
        startedAt = 0L
    }

    /** No network: the scheduled try is dropped, none is spent. */
    fun pause() {
        nextAt = 0L
    }

    /** No more tries: [limit] made, or [span] gone since the first. */
    fun exhausted(now: Long): Boolean = attempts >= limit || (startedAt != 0L && now - startedAt >= span)

    /**
     * Schedules the next try when none is, and reports whether one is due
     * now, counting it; [immediate]: due now (the network came back).
     */
    fun due(now: Long, immediate: Boolean = false): Boolean {
        if (startedAt == 0L) startedAt = now
        if (!immediate && nextAt == 0L) {
            nextAt = now + delay
            return false
        }
        if (!immediate && now < nextAt) return false
        nextAt = 0L
        attempts++
        delay = (delay * 2).coerceAtMost(max)
        return true
    }

    /** How long until the scheduled try, -1 when none is. */
    fun untilNext(now: Long): Long = if (nextAt == 0L) -1L else (nextAt - now).coerceAtLeast(0L)
}
