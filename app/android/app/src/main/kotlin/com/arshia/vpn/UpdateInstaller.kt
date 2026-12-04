package com.arshia.vpn

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.Uri
import android.net.VpnService
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.lang.ref.WeakReference
import java.security.MessageDigest
import java.util.concurrent.Executors
import java.util.zip.ZipFile

/**
 * The in-app update's Android side (channel "app/update"): the checks only
 * Android can make on a downloaded APK, and Android's own installer
 * (PackageInstaller), which always asks the user to confirm.
 *
 * Nothing here bypasses Android: the APK must be this app, newer, and signed
 * with the same key as the installed copy (Android refuses any other update
 * too; checking first gives a clear message), and the user allows
 * "Install unknown apps" for ArshiaVPN in Android's own settings.
 */
object UpdateInstaller {
    private const val TAG = "UpdateInstaller"
    private const val ACTION_STATUS = "com.arshia.vpn.UPDATE_STATUS"
    private const val PREFS = "update"
    private const val RECONNECT = "reconnect_after_update"

    /**
     * The SHA-256 of ArshiaVPN's official release certificate (the key in
     * the repository's ANDROID_KEYSTORE_BASE64 secret, alias arshiavpn).
     * An update must be signed with it, whatever GitHub's release says: a
     * file put on the release by someone else, or a debug build, is
     * refused. Changing the release key needs a new value here first.
     */
    const val OFFICIAL_CERT_SHA256 = "e02de6134662ca6ec24dcd3184300a3d5f44c3a84cd3cd720abc011219bff48c"

    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    /** The open UI's channel, for the installer's answers. */
    @Volatile
    private var channel: MethodChannel? = null
    private var activity: WeakReference<Activity>? = null

    fun attach(activity: Activity, channel: MethodChannel) {
        this.activity = WeakReference(activity)
        this.channel = channel
        channel.setMethodCallHandler { call, result ->
            val ctx = activity.applicationContext
            when (call.method) {
                "abi" -> result.success(Build.SUPPORTED_ABIS.firstOrNull() ?: "")
                "downloadDir" -> result.success(File(ctx.cacheDir, "updates").also { it.mkdirs() }.absolutePath)
                "canInstall" -> result.success(canInstall(ctx))
                "openInstallSettings" -> {
                    openInstallSettings(activity)
                    result.success(null)
                }
                "verify" -> {
                    val path = call.argument<String>("path") ?: ""
                    val sha = call.argument<String>("sha256")
                    val size = (call.argument<Number>("size") ?: 0).toLong()
                    worker.execute {
                        val problem = try {
                            verify(ctx, File(path), sha, size)
                        } catch (e: Exception) {
                            Log.w(TAG, "verify failed", e)
                            "corrupt"
                        }
                        main.post { result.success(problem) }
                    }
                }
                "downloadNotice" -> {
                    UpdateDownloadService.show(
                        ctx,
                        call.argument<Boolean>("on") == true,
                        (call.argument<Number>("received") ?: 0).toLong(),
                        (call.argument<Number>("total") ?: 0).toLong(),
                    )
                    result.success(null)
                }
                "install" -> {
                    val path = call.argument<String>("path") ?: ""
                    worker.execute {
                        val error = try {
                            install(ctx, File(path))
                            null
                        } catch (e: Exception) {
                            Log.w(TAG, "install failed", e)
                            e.message ?: e.javaClass.simpleName
                        }
                        main.post {
                            if (error == null) result.success(null) else result.error("install", error, null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    fun detach(channel: MethodChannel) {
        if (this.channel === channel) {
            this.channel = null
            // The app's download stops with it; the next start continues it.
            activity?.get()?.let { UpdateDownloadService.show(it, false, 0, 0) }
        }
        channel.setMethodCallHandler(null)
    }

    fun canInstall(c: Context): Boolean = c.packageManager.canRequestPackageInstalls()

    /** Android's "Install unknown apps" switch for this app. */
    private fun openInstallSettings(a: Activity) {
        val intent = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${a.packageName}"))
        try {
            a.startActivity(intent)
        } catch (e: Exception) {
            // Some phones have no such page: their general security settings.
            try {
                a.startActivity(Intent(Settings.ACTION_SECURITY_SETTINGS))
            } catch (_: Exception) {
            }
        }
    }

    /**
     * Checks the APK at [file]; null when it may be installed, else why not:
     * "size", "hash", "corrupt", "package", "notNewer", "incompatible",
     * "notOfficial", "signature".
     */
    fun verify(c: Context, file: File, sha256: String?, size: Long): String? {
        if (!file.isFile) return "corrupt"
        if (size > 0 && file.length() != size) return "size"
        if (sha256 != null && sha256.isNotEmpty()) {
            if (!sha256.equals(sha256Of(file), ignoreCase = true)) return "hash"
        }
        val pm = c.packageManager
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            @Suppress("DEPRECATION")
            PackageManager.GET_SIGNATURES
        }
        val archive = pm.getPackageArchiveInfo(file.absolutePath, flags) ?: return "corrupt"
        if (archive.packageName != c.packageName) return "package"
        val installed = pm.getPackageInfo(c.packageName, flags)
        if (versionCode(archive) <= versionCode(installed)) return "notNewer"
        if (!compatible(archive, file)) return "incompatible"
        val mine = certificates(installed)
        var theirs = certificates(archive)
        if (theirs.isEmpty() && Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            // Some Android versions read an archive's signers only this way.
            @Suppress("DEPRECATION")
            theirs = pm.getPackageArchiveInfo(file.absolutePath, PackageManager.GET_SIGNATURES)
                ?.let { certificates(it) } ?: emptySet()
        }
        if (theirs.isEmpty()) return "corrupt"
        // The official key, built in here, not taken from the release.
        if (OFFICIAL_CERT_SHA256 !in theirs) return "notOfficial"
        if (mine.isEmpty() || mine != theirs) return "signature"
        return null
    }

    /**
     * Whether the APK runs on this phone: its minimum Android version, and
     * native code for one of the phone's processors when it has any.
     */
    private fun compatible(archive: PackageInfo, file: File): Boolean {
        val min = archive.applicationInfo?.minSdkVersion ?: 0
        if (min > Build.VERSION.SDK_INT) return false
        val abis = HashSet<String>()
        ZipFile(file).use { zip ->
            val entries = zip.entries()
            while (entries.hasMoreElements()) {
                val name = entries.nextElement().name
                if (name.startsWith("lib/") && name.endsWith(".so")) {
                    val parts = name.split('/')
                    if (parts.size >= 3) abis.add(parts[1])
                }
            }
        }
        return abis.isEmpty() || Build.SUPPORTED_ABIS.any { it in abis }
    }

    private fun versionCode(p: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) p.longVersionCode else {
            @Suppress("DEPRECATION")
            p.versionCode.toLong()
        }

    /** The SHA-256 of each signing certificate (the current signer's line). */
    private fun certificates(p: PackageInfo): Set<String> {
        val sigs = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P && p.signingInfo != null) {
            val info = p.signingInfo!!
            if (info.hasMultipleSigners()) info.apkContentsSigners else info.signingCertificateHistory
        } else {
            @Suppress("DEPRECATION")
            p.signatures
        } ?: return emptySet()
        val digest = MessageDigest.getInstance("SHA-256")
        return sigs.map { s -> digest.digest(s.toByteArray()).joinToString("") { "%02x".format(it) } }.toSet()
    }

    private fun sha256Of(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        FileInputStream(file).use { input ->
            val buf = ByteArray(1 shl 16)
            while (true) {
                val n = input.read(buf)
                if (n < 0) break
                digest.update(buf, 0, n)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    /**
     * Gives the APK to Android's installer. Android shows its confirmation
     * ([StatusReceiver]); the user may cancel. Installing replaces the app's
     * code only: its data and settings stay. A VPN on now is turned on
     * again once the new version is in ([afterUpdate]).
     */
    private fun install(c: Context, file: File) {
        val installer = c.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(c.packageName)
        params.setSize(file.length())
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // The user always confirms.
            params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_REQUIRED)
        }
        val id = installer.createSession(params)
        val session = installer.openSession(id)
        try {
            session.openWrite("base.apk", 0, file.length()).use { out ->
                FileInputStream(file).use { it.copyTo(out, 1 shl 16) }
                session.fsync(out)
            }
            c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putBoolean(RECONNECT, CoreService.on)
                .apply()
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val status = PendingIntent.getBroadcast(
                c, id,
                Intent(c, StatusReceiver::class.java).setAction(ACTION_STATUS).setPackage(c.packageName),
                flags,
            )
            session.commit(status.intentSender)
        } catch (e: Exception) {
            session.abandon()
            throw e
        } finally {
            session.close()
        }
    }

    /** Tells the UI what the installer did. */
    private fun report(status: String, message: String?) {
        main.post {
            channel?.invokeMethod("installResult", mapOf("status" to status, "message" to message))
        }
    }

    /** The installer's answers. */
    class StatusReceiver : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
            val message = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)
            when (status) {
                PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                    @Suppress("DEPRECATION")
                    val confirm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                    } else {
                        intent.getParcelableExtra(Intent.EXTRA_INTENT)
                    }
                    if (confirm == null) {
                        report("failure", "no confirmation")
                        return
                    }
                    val a = activity?.get()
                    try {
                        if (a != null && !a.isFinishing) {
                            a.startActivity(confirm)
                        } else {
                            context.startActivity(confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        }
                        report("pending", null)
                    } catch (e: Exception) {
                        Log.w(TAG, "confirmation not shown", e)
                        report("failure", e.message)
                    }
                }
                PackageInstaller.STATUS_SUCCESS -> report("success", null)
                PackageInstaller.STATUS_FAILURE_ABORTED -> {
                    clearReconnect(context)
                    report("aborted", message)
                }
                PackageInstaller.STATUS_FAILURE_CONFLICT,
                PackageInstaller.STATUS_FAILURE_INCOMPATIBLE -> {
                    clearReconnect(context)
                    report("signature", message)
                }
                PackageInstaller.STATUS_FAILURE_STORAGE -> {
                    clearReconnect(context)
                    report("storage", message)
                }
                else -> {
                    clearReconnect(context)
                    report("failure", message)
                }
            }
        }
    }

    private fun clearReconnect(c: Context) =
        c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().remove(RECONNECT).apply()

    /**
     * The new version is in (MY_PACKAGE_REPLACED): the update's leftovers
     * go, and a VPN that was on when the install started comes back on, as
     * auto-connect starts it (a notification offers it when Android refuses
     * a start from the background).
     * Call it off the main thread: turnOn waits for the core to start
     * (BootReceiver runs it on CoreService's control thread).
     */
    fun afterUpdate(c: Context) {
        File(c.cacheDir, "updates").deleteRecursively()
        val prefs = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val reconnect = prefs.getBoolean(RECONNECT, false)
        prefs.edit().remove(RECONNECT).apply()
        if (!reconnect || CoreService.on) return
        if (CoreService.usesVpn(c) && VpnService.prepare(c) != null) return
        try {
            CoreService.turnOn(c)
        } catch (e: Exception) {
            Log.w(TAG, "reconnect after update refused by Android: ${e.javaClass.simpleName}", e)
        }
    }
}
