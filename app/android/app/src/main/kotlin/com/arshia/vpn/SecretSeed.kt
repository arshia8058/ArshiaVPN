package com.arshia.vpn

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.util.Base64
import android.util.Log
import java.io.File
import java.security.KeyStore
import java.security.SecureRandom
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * The seed the core's stored account passwords are encrypted under, kept
 * wrapped by a key that never leaves the Android Keystore (a hardware-backed
 * one where the phone has it). The wrapped copy beside the core's data is
 * useless without that key, so a cloud backup, a copied data folder or a
 * pulled app directory cannot decrypt a password the way the old key file
 * next to the accounts allowed.
 *
 * Loss of the keystore key (a factory reset, a restore onto another phone)
 * makes the stored passwords unreadable rather than exposed: the accounts
 * keep their tokens and ask for the password again when a sign-in is needed.
 */
object SecretSeed {
    private const val TAG = "SecretSeed"
    private const val ANDROID_KEYSTORE = "AndroidKeyStore"
    private const val ALIAS = "arshia_secret_seed_v1"
    private const val FILE = "secret.seed"
    private const val GCM_TAG_BITS = 128
    private const val SEED_BYTES = 32

    /** The seed as the core takes it, made on first use. */
    @Synchronized
    fun base64(context: Context): String {
        val file = File(CoreService.dataDir(context), FILE)
        read(file)?.let { return Base64.encodeToString(it, Base64.NO_WRAP) }
        val seed = ByteArray(SEED_BYTES).also { SecureRandom().nextBytes(it) }
        write(file, seed)
        return Base64.encodeToString(seed, Base64.NO_WRAP)
    }

    /**
     * The stored seed; null when there is none or it is gone for good (the
     * keystore key no longer exists, or the file is damaged or was sealed by
     * another key), and a new one is made. Any other failure is the keystore
     * failing now (it does, on some phones, for a moment): that throws, so
     * this start keeps the core's key file and the seed - and every password
     * under it - is still there next time. Making a new seed then would have
     * lost them for good.
     */
    private fun read(file: File): ByteArray? {
        if (!file.isFile) return null
        val raw = try {
            Base64.decode(file.readText().trim(), Base64.NO_WRAP)
        } catch (e: IllegalArgumentException) {
            Log.w(TAG, "the stored seed is damaged; making a new one", e)
            return null
        }
        if (raw.size <= 12) {
            Log.w(TAG, "the stored seed is damaged; making a new one")
            return null
        }
        val key = existingKey() ?: run {
            // The app's data came from another phone, or the keystore was
            // cleared: the passwords under the old seed are asked for again.
            Log.w(TAG, "the seed's keystore key is gone; making a new seed")
            return null
        }
        return try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(GCM_TAG_BITS, raw, 0, 12))
            cipher.doFinal(raw, 12, raw.size - 12).takeIf { it.size == SEED_BYTES }
        } catch (e: AEADBadTagException) {
            Log.w(TAG, "the stored seed was not sealed by this key; making a new one", e)
            null
        } catch (e: KeyPermanentlyInvalidatedException) {
            Log.w(TAG, "the seed's keystore key was invalidated; making a new seed", e)
            null
        }
    }

    /** The keystore key when it exists; never makes one. */
    private fun existingKey(): SecretKey? {
        val store = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        return (store.getEntry(ALIAS, null) as? KeyStore.SecretKeyEntry)?.secretKey
    }

    private fun write(file: File, seed: ByteArray) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        val sealed = cipher.iv + cipher.doFinal(seed)
        file.parentFile?.mkdirs()
        file.writeText(Base64.encodeToString(sealed, Base64.NO_WRAP))
        // Owner-only: the same as the core's other files.
        file.setReadable(false, false)
        file.setWritable(false, false)
        file.setReadable(true, true)
        file.setWritable(true, true)
    }

    private fun key(): SecretKey {
        existingKey()?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, ANDROID_KEYSTORE)
        generator.init(
            KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build(),
        )
        return generator.generateKey()
    }
}
