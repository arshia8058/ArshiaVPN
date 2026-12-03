package com.arshia.vpn

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.util.Log
import java.io.File
import java.security.KeyStore
import java.security.SecureRandom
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

    /** The seed in the keystore, or a new one written over a damaged file. */
    private fun read(file: File): ByteArray? {
        if (!file.isFile) return null
        return try {
            val raw = Base64.decode(file.readText().trim(), Base64.NO_WRAP)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(GCM_TAG_BITS, raw, 0, 12))
            val seed = cipher.doFinal(raw, 12, raw.size - 12)
            seed.takeIf { it.size == SEED_BYTES }
        } catch (e: Exception) {
            // The keystore key is gone (the app's data came from another
            // phone) or the file is damaged: a new seed is made, and the
            // passwords under the old one are asked for again.
            Log.w(TAG, "the stored seed cannot be read; making a new one", e)
            null
        }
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
        val store = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        (store.getEntry(ALIAS, null) as? KeyStore.SecretKeyEntry)?.let { return it.secretKey }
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
