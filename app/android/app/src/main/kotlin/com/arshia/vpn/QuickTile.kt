package com.arshia.vpn

import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.util.Log

/** The Quick Settings tile: turns the VPN on or off without the app. */
class QuickTile : TileService() {
    private val main = Handler(Looper.getMainLooper())

    override fun onStartListening() {
        super.onStartListening()
        show()
    }

    override fun onClick() {
        super.onClick()
        // Not turned off from the lock screen (security audit L6): the
        // phone is unlocked first. Turning it on needs no unlock.
        if (CoreService.on && isLocked) {
            unlockAndRun { toggle() }
            return
        }
        toggle()
    }

    private fun toggle() {
        if (CoreService.on) {
            // The core's side runs on the service's control thread.
            CoreService.turnOff(this)
        } else if (CoreService.usesVpn(this) && VpnService.prepare(this) != null) {
            // The VPN permission is asked in the app.
            openApp()
        } else {
            // Off the main thread: the core's start reads its files, and a
            // hung core would freeze the Quick Settings panel.
            val app = applicationContext
            CoreService.background {
                try {
                    CoreService.turnOn(app)
                } catch (e: Exception) {
                    // Android refused to start the service from here (nothing
                    // was turned on): the app opens, and its button turns it on.
                    Log.w("QuickTile", "starting the service failed; opening the app", e)
                    main.post { openApp() }
                }
                main.post { show() }
            }
        }
        show()
    }

    private fun show() {
        val tile = qsTile ?: return
        tile.state = if (CoreService.on) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        tile.updateTile()
    }

    private fun openApp() {
        val intent = Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startActivityAndCollapse(PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_IMMUTABLE))
            } else {
                @Suppress("DEPRECATION", "StartActivityAndCollapseDeprecated")
                startActivityAndCollapse(intent)
            }
        } catch (e: Exception) {
            // The panel closed meanwhile (the tile is no longer bound).
            Log.w("QuickTile", "opening the app failed", e)
        }
    }

    companion object {
        /** Asks the system to show the tile's state again. */
        fun refresh(context: Context) {
            TileService.requestListeningState(context, ComponentName(context, QuickTile::class.java))
        }
    }
}
